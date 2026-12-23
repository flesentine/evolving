import simd

/// Timetabled journeys between town edges. Distances are metres except for
/// road rows, mesh positions and transforms, which use world coordinates.
struct ModernTraffic {
    static let metres = RiverGraph.metresPerUnit
    static let ticksPerSecond: Float = 5
    static let spacing: Float = 8 // m between centres at consecutive reservation ticks
    static let ordinary: [ModernVehicle] = [.saloon, .estate, .lorry]

    static let fleet = ordinary + [.minibus]

    struct Road {
        let key: UInt64
        let rows: [RoadBridge.Row]
        let halfWidth: Float // metres
        let decks: [ClosedRange<Float>] // chainage in metres
    }

    /// Only the asphalt ribbon supports tyres. Exclude the marking overlays,
    /// bridge parapets, masonry and undersides in the same draw buffer.
    struct Surface {
        // Index submitted triangles once. Wheel probes only need the bucket
        // containing their point, including both faces along a shared edge.
        private struct Face {
            let a, b, c: SIMD3<Float>
        }
        private var cells: [SIMD2<Int32>: [Face]] = [:]
        private func cell(_ p: SIMD2<Float>) -> SIMD2<Int32> {
            SIMD2<Int32>((p * (metres / 4)).rounded(.down)) // 4 m buckets
        }

        init(_ mesh: Mesh, town: Bool = false) {
            guard let buffer = mesh.indexBuffer else { return }
            let v = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
            let ids = buffer.contents().assumingMemoryBound(to: UInt32.self)
            for i in stride(from: 0, to: mesh.indexCount, by: 3) {
                let material = v[Int(ids[i])].color.w
                guard material == Float(RoadSurface.asphalt.rawValue)
                    || (town && material == Float(RoadSurface.paint.rawValue)) else { continue }
                let a = v[Int(ids[i])].position, b = v[Int(ids[i+1])].position, c = v[Int(ids[i+2])].position
                let low = simd_min(a, simd_min(b, c)), high = simd_max(a, simd_max(b, c))
                let first = cell(SIMD2(low.x, low.z)), last = cell(SIMD2(high.x, high.z))
                for z in first.y...last.y {
                    for x in first.x...last.x {
                        cells[SIMD2(x,z), default: []].append(Face(a: a, b: b, c: c))
                    }
                }
            }
        }

        func height(at p: SIMD2<Float>) -> Float? {
            var h: Float?
            for face in cells[cell(p)] ?? [] {
                let a = face.a, u = face.b - a, v = face.c - a
                let dx = p.x - a.x, dz = p.y - a.z
                let area = u.x * v.z - u.z * v.x
                guard area < 0 else { continue }
                let t = (dx * v.z - dz * v.x) / area, s = (u.x * dz - u.z * dx) / area
                guard t >= 0, s >= 0, t + s <= 1 else { continue }
                let y = a.y + u.y * t + v.y * s
                h = max(h ?? y, y)
            }
            return h
        }
    }

    struct Pose {
        let centre: SIMD3<Float>
        let rotation: simd_quatf
        func interpolated(to b: Self, t: Float) -> Self {
            Pose(centre: centre + (b.centre - centre) * t,
                 rotation: simd_slerp(rotation, b.rotation, t))
        }

        var model: simd_float4x4 {
            var m = simd_float4x4(rotation)
            m.columns.0 /= metres
            m.columns.1 /= metres
            m.columns.2 /= metres
            m.columns.3 = SIMD4(centre, 1)
            return m
        }
    }

    struct Lane {
        let road: Int
        let forward: Bool
        let kind: ModernVehicle
        let poses: [Pose]
        let deckTicks: [Int]

        func pose(_ tick: Float) -> Pose? {
            guard tick >= 0, tick <= Float(poses.count - 1) else { return nil }
            let i = min(Int(tick), poses.count - 2)
            let t = tick - Float(i), a = poses[i], b = poses[i + 1]
            return a.interpolated(to: b, t: t)
        }
    }

    struct Trip {
        let lane: Int
        let departure: Int
    }

    var stops: [Stop] = []
    var lanes: [Lane] = []
    var trips: [Trip] = []
    var period = 1 // ticks
    var delayed = 0

    func sample(time: Float) -> [(ModernVehicle, Pose)] {
        let raw = (time * Self.ticksPerSecond).truncatingRemainder(dividingBy: Float(period))
        let clock = raw < 0 ? raw + Float(period) : raw
        return trips.compactMap { trip in
            let lane = lanes[trip.lane]
            var tick = clock - Float(trip.departure)
            if tick < 0 { tick += Float(period) }
            guard let pose = lane.pose(tick) else { return nil }
            return (lane.kind, pose)
        }
    }

    static func plan(roads: [Road], mesh: Mesh?, streets: [CityBuilder.StreetLine],
                     streetMesh: Mesh?, pavement: FieldSurface.Mask, seed: UInt64, obstacles: FieldSurface.Mask) -> Self {
        guard let mesh else { return Self() }
        let highway = Surface(mesh)
        var traffic = Self()
        var phases: [UInt64] = []
        func add(_ road: Road, id: Int, surface: Surface, local: Bool) {
            var rng = SplitMix64(seed: seed ^ road.key)
            for forward in local ? [true] : [true, false] {
                let phase = rng.next()
                let preferred = ordinary[Int(phase % UInt64(ordinary.count))]
                // Use the middle of a narrow road when the outer track would
                // put the vehicle through a parapet or off the cambered surface.
                let offset = min(1.15, max(0, road.halfWidth - 1.4))
                for track in offset > 0 ? [offset, Float(0)] : [0] {
                    guard let lane = lane(road, id: id, forward: forward, kind: preferred, on: surface,
                                          offset: track, obstacles: obstacles) else { continue }
                    traffic.lanes.append(lane)
                    phases.append(phase)
                    break
                }
            }
        }
        for (id, road) in roads.enumerated() {
            add(road, id: id, surface: highway, local: false)
        }
        if let streetMesh {
            let town = Surface(streetMesh, town: true)
            // Straight grid runs are clipped into individual asphalt faces.
            // Try the longest streets first, breaking ties by planning order.
            let candidates = streets.indices.filter { streets[$0].points.count >= 2 }
            let lengths = streets.map { line in
                line.points.count < 2 ? 0 : simd_distance(line.points.first!, line.points.last!)
            }
            let ordered = candidates.sorted { lengths[$0] == lengths[$1] ? $0 < $1 : lengths[$0] > lengths[$1] }
            let limit = traffic.lanes.count + 36
            for i in ordered.prefix(120) {
                if traffic.lanes.count >= limit || lengths[i] * metres < 30 { break }
                let line = streets[i]
                let path = [line.points.first!, line.points.last!]
                let rows = [RoadBridge.row(path, at: 0), RoadBridge.row(path, at: 1, distance: lengths[i])]
                let key = UInt64(path[0].x.bitPattern) << 32 | UInt64(path[0].y.bitPattern)
                let local = Road(key: key, rows: rows,
                                 halfWidth: line.width * metres / 2, decks: [])
                if traffic.stops.count < 6 {
                    var served = false
                    for forward in [true, false] {
                        guard let bus = lane(local, id: roads.count + i, forward: forward, kind: .minibus,
                                             on: town, offset: max(0, local.halfWidth - 1.38), obstacles: obstacles),
                              traffic.addService(bus, pavement: pavement, obstacles: obstacles) else { continue }
                        phases.append(key ^ seed)
                        served = true
                        break
                    }
                    if served { continue }
                }
                add(local, id: roads.count + i, surface: town, local: true)
            }
        }
        traffic.schedule(phases)
        let active = Set(traffic.trips.map(\.lane))
        traffic.stops.removeAll { !active.contains($0.lane) }
        return traffic
    }

    private static func lane(_ road: Road, id: Int, forward: Bool, kind: ModernVehicle,
                             on surface: Surface, offset distance: Float, obstacles: FieldSurface.Mask) -> Lane? {
        let rows = road.rows
        guard let last = rows.last else { return nil }
        let length = last.distance * metres
        guard length >= 22 else { return nil }
        // A single narrow deck cannot carry opposing vehicles side by side.
        // Keep the body inside the parapets and reserve shared space in time.
        let offset = distance * (forward ? Float(1) : -1)
        let bounds = RiverPlacement.authoredBounds(kind.path)
        guard bounds.count == 4 else { return nil }
        let a = kind.axles
        var row = 0
        func point(_ distance: Float) -> SIMD2<Float> {
            let d = distance / metres
            while row + 2 < rows.count && rows[row + 1].distance < d { row += 1 }
            let lo = rows[row], hi = rows[row + 1]
            let t = (d - lo.distance) / max(hi.distance - lo.distance, 0.0001 / metres)
            let start = lo.edge(offset / metres), end = hi.edge(offset / metres)
            return start + (end - start) * t
        }
        func frame(_ d: Float) -> Pose? {
            let back = point(d - a.y)
            let current = row
            let nose = point(d + a.y)
            row = current
            let centre = (nose + back) / 2
            guard simd_distance(nose, back) * metres > a.y else { return nil }
            let dir = simd_normalize(nose - back) * (forward ? Float(1) : -1)
            let side = SIMD2(dir.y, -dir.x)
            let x = side * (a.x / metres), z = dir * (a.y / metres)
            guard let fl = surface.height(at: centre + z - x), let fr = surface.height(at: centre + z + x),
                  let bl = surface.height(at: centre - z - x), let br = surface.height(at: centre - z + x)
            else { return nil }
            let right = simd_normalize(SIMD3(x.x, (fr - fl + br - bl) / 4, x.y))
            let up = simd_normalize(simd_cross(SIMD3(z.x, (fl - bl + fr - br) / 4, z.y), right))
            guard up.y > 0.94 else { return nil }
            let rotation = simd_quatf(simd_float3x3(columns: (right, up, simd_cross(right, up))))
            let p = SIMD3(centre.x, (fl + fr + bl + br) / 4, centre.y)
            return Pose(centre: p, rotation: rotation)
        }

        func supported(_ pose: Pose) -> Bool {
            let m = pose.model
            let hull = RiverPlacement.transformed(bounds, by: m)
            guard !obstacles.intersectsFootprint(hull), hull.allSatisfy({ surface.height(at: $0) != nil }) else { return false }
            for dx in [-a.x, a.x] {
                for dz in [-a.y, a.y] {
                    let tyre = m * SIMD4(dx, 0, dz, 1)
                    guard let h = surface.height(at: SIMD2(tyre.x, tyre.z)),
                          abs(h - tyre.y) * metres < 0.045 else { return false }
                }
            }
            return true
        }

        // Town-edge buildings can occupy a road end. Keep the longest complete
        // run, never connect across an obstruction or start on a bridge ramp.
        var samples: [Pose] = []
        var start = 0
        var best = 0..<0
        var bestStart = 0
        var startStep = 0
        for step in 0...Int(length - 6) {
            let d = Float(step) + 3
            guard let pose = frame(d), supported(pose) else {
                start = samples.count
                continue
            }
            if samples.count > start, let last = samples.last {
                let safe = simd_distance(last.centre, pose.centre) * metres <= 1.5
                    && [Float(0.25), 0.5, 0.75].allSatisfy { supported(last.interpolated(to: pose, t: $0)) }
                if !safe { start = samples.count }
            }
            let nearDeck = road.decks.contains { d >= $0.lowerBound - 3 && d <= $0.upperBound + 3 }
            if start == samples.count {
                if nearDeck { continue }
                startStep = step
            }
            samples.append(pose)
            if !nearDeck && samples.count - start > best.count {
                best = start..<samples.count
                bestStart = startStep
            }
        }
        guard best.count >= 23 else { return nil } // at least 22 m of uninterrupted travel
        var poses = Array(samples[best])
        var deckTicks = poses.indices.filter { i in
            road.decks.contains { $0.contains(Float(i + bestStart) + 3) }
        }
        if !forward {
            poses.reverse()
            deckTicks = deckTicks.reversed().map { poses.count - 1 - $0 }
        }
        return Lane(road: id, forward: forward, kind: kind, poses: poses, deckTicks: deckTicks)
    }

    /// Reserve every journey before drawing. Test all routes together, including
    /// crossings and shared approaches, so a seek needs no previous frame state.
    mutating func schedule(_ phases: [UInt64]) {
        period = max(100, (lanes.map { $0.poses.count }.max() ?? 0) + 20)
        var occupied = [[SIMD2<Float>]](repeating: [], count: period)
        // Every pose is at most 1.5 m from its successor. With both paths
        // interpolated on this clock the nearest tick bounds the combined
        // approach by 1.5 m, leaving at least 6.5 m between centres.
        for wave in 0..<3 {
            for (id, lane) in lanes.enumerated() {
                guard wave == 0 || (lane.kind != .minibus && lane.poses.count >= wave * 65) else { continue }
                let desired = (Int(phases[id] % UInt64(period)) + wave * period / 3) % period
                let points = lane.poses.map { SIMD2($0.centre.x, $0.centre.z) * Self.metres }
                for wait in 0..<period {
                    let start = (desired + wait) % period
                    guard !points.indices.contains(where: { i in
                        occupied[(start + i) % period].contains {
                            simd_distance_squared($0, points[i]) < Self.spacing * Self.spacing
                        }
                    }) else { continue }
                    for i in points.indices { occupied[(start + i) % period].append(points[i]) }
                    trips.append(Trip(lane: id, departure: start))
                    if wait > 0 { delayed += 1 }
                    break
                }
            }
        }
    }
}
