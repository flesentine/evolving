import simd

/// One local journey per reserved street corridor. Distances are metres,
/// time is the same animation clock used by the signal shader.
struct InformationTraffic {
    typealias Point = SIMD2<Float>
    typealias Pose = ModernTraffic.Pose
    static let m = RiverGraph.metresPerUnit
    static let step: Float = 0.5
    static let speed: Float = 5 // m/s
    var trips: [Trip] = []

    struct Stop {
        let index: Int
        let crossing: Int
        let clock: InformationSignalClock
    }

    struct Trip {
        let kind: InformationVehicle
        let poses: [Pose]
        let stop: Stop?
        let midpoint: Int
        let start: Float
        let period: Float

        var turns: Bool {
            abs(simd_dot(poses[0].model.columns.2 * m, poses[poses.count - 1].model.columns.2 * m)) < 0.1
        }

        func pose(at index: Float) -> Pose {
            let i = min(Int(index), poses.count - 2)
            return poses[i].interpolated(to: poses[i + 1], t: index - Float(i))
        }

        // Reconstruct a trip directly, including the wait, without running a
        // simulation from the start of the year. Brake over the final 2 m.
        func sample(_ time: Float) -> Pose? {
            let begin = start + floor((time - start) / period) * period
            let elapsed = time - begin
            var distance = elapsed * speed
            if let stop {
                let line = Float(stop.index) * step
                let brake = line / speed - 0.4
                let arrival = begin + brake + 0.8
                let depart = stop.clock.departure(after: arrival)
                if elapsed >= brake {
                    if time < arrival {
                        let t = (arrival - time) / 0.8
                        distance = line - 2 * t * t
                    } else if time < depart {
                        distance = line
                    } else {
                        let dt = time - depart
                        distance = line + (dt < 0.8 ? 2 * pow(dt / 0.8, 2) : speed * (dt - 0.4))
                    }
                }
            }
            guard distance >= 0, distance <= Float(poses.count - 1) * step else { return nil }
            return pose(at: distance / step)
        }
    }

    static func plan(_ lines: [CityBuilder.StreetLine], scene: WorldScene,
                     layout: InformationStreet.Layout, obstacles: FieldSurface.Mask) -> Self {
        guard let mesh = scene.streetMesh else { return Self() }
        let surface = ModernTraffic.Surface(mesh, town: true)
        var result = Self()
        var reserved = FieldSurface.Mask()
        // Keep a 3.5 m radius clear around every path, even between trips.
        func reserve(_ trip: Trip) {
            result.trips.append(trip)
            for i in stride(from: 0, to: trip.poses.count, by: 4) {
                let p = trip.poses[i].centre
                reserved.insertFootprint(ModernStreet.rectangle(Point(p.x,p.z), along: Point(1,0),
                                                               length: 7, width: 7))
            }
        }
        func supported(_ pose: Pose, _ kind: InformationVehicle) -> Bool {
            let model = pose.model
            let a = kind.axles
            for x in [-a.x, a.x] {
                for z in [-a.y, a.y] {
                    for dx: Float in [-0.1025, 0.1025] { // 205 mm tyre
                        let tyre = model * SIMD4(x + dx, 0, z, 1)
                        guard let h = surface.height(at: Point(tyre.x,tyre.z)),
                              abs(h - tyre.y) * m <= 0.045 else { return false }
                    }
                }
            }
            return true
        }
        func continuous(_ poses: [Pose], _ kind: InformationVehicle) -> Bool {
            for (a,b) in zip(poses, poses.dropFirst()) {
                for t: Float in [0.25, 0.5, 0.75] {
                    if !supported(a.interpolated(to: b, t: t), kind) { return false }
                }
            }
            return true
        }
        func frame(_ p: Point, _ dir: Point, _ kind: InformationVehicle, _ bounds: [Point]) -> Pose? {
            guard !reserved.covers(p),
                  let model = ModernVehicle.fittedModel(at: p, side: Point(dir.y,-dir.x), forward: dir,
                      axles: kind.axles, height: surface.height(at:)) else { return nil }
            // Mirrors and bumpers may overhang the verge on tight bends.
            // Keep the entire body clear of solids and all tyres on asphalt.
            let hull = RiverPlacement.transformed(bounds, by: model)
            guard hull.count == 4, !reserved.intersectsFootprint(hull), !obstacles.intersectsFootprint(hull),
                  !scene.riverField.intersectsFootprint(hull), !scene.riverBankFootprint.intersectsFootprint(hull),
                  surface.height(at: p) != nil else { return nil }
            let x = model.columns.0, y = model.columns.1, z = model.columns.2, c = model.columns.3
            guard y.y * m > 0.94 else { return nil }
            let axes = simd_float3x3(columns: (SIMD3(x.x,x.y,x.z), SIMD3(y.x,y.y,y.z), SIMD3(z.x,z.y,z.z)))
            let pose = Pose(centre: SIMD3(c.x,c.y,c.z), rotation: simd_quatf(axes * m))
            return supported(pose, kind) ? pose : nil
        }

        // Start at the zebra and grow both approaches only over supported road.
        for (id, crossing) in layout.crossings.enumerated() {
            let clock = layout.signals[2 * id].clock
            for sign: Float in [1, -1] {
                let dir = crossing.along * sign
                let kind: InformationVehicle = id.isMultiple(of: 2) ? .hatch : .taxi
                let bounds = RiverPlacement.authoredBounds(kind.path)
                func approach(_ range: [Int]) -> [Pose] {
                    var poses = [Pose]()
                    for i in range {
                        let p = crossing.centre + dir * (Float(i) * step / m)
                        guard let pose = frame(p, dir, kind, bounds) else { break }
                        poses.append(pose)
                    }
                    return poses
                }
                let before = approach(Array((-36 ... -1).reversed()))
                let after = approach(Array(0...36))
                guard before.count >= 16, after.count >= 11 else { continue }
                let poses = before.reversed() + after
                guard continuous(poses, kind) else { continue }
                let stop = Stop(index: before.count - 8, crossing: id, clock: clock)
                // Target the red interval. A whole number of cycles between
                // journeys keeps the stop predictable when the camera scrubs.
                let start = (0.10 - clock.phase) / clock.frequency - Float(stop.index) * step / speed - 0.4
                let cycles = ceil((Float(poses.count) * step / speed + 3) * clock.frequency)
                reserve(Trip(kind: kind, poses: poses, stop: stop, midpoint: before.count,
                             start: start, period: cycles / clock.frequency))
                break
            }
        }
        // No unsignalled manoeuvre may use a controlled crossing.
        for crossing in layout.crossings {
            reserved.insertFootprint(crossing.walk.outline)
        }
        let roads = lines.filter { $0.width * m >= 2.65 && $0.points.count >= 2 }
        let fleet: [InformationVehicle] = [.hatch, .crossover, .taxi, .courier, .pickup, .shuttle]
        var turns = 0
        // Try both ends of each street. Only accept a complete bend with
        // room for at least 3 m of straight travel at each end.
        func bend(_ joint: Point, _ incoming: Point, _ outgoing: Point,
                  kind: InformationVehicle, offset: Float) -> Trip? {
            let bounds = RiverPlacement.authoredBounds(kind.path)
            let radius = 10 * step * 2 / Float.pi
            let pivot = (outgoing - incoming) * (radius - offset)
            func sample(_ i: Int) -> Pose? {
                let angle = Float(max(0, min(10,i))) * Float.pi / 20
                let dir = incoming * cos(angle) + outgoing * sin(angle)
                let radial = incoming * sin(angle) - outgoing * cos(angle)
                let extensionLength = Float(min(i,0) + max(i - 10,0)) * step
                let p = joint + (pivot + radial * radius + dir * extensionLength) / m
                return frame(p, dir, kind, bounds)
            }
            guard let middle = sample(5) else { return nil }
            var first = [Pose](), last = [Pose]()
            for i in 1...36 {
                guard let pose = sample(5-i) else { break }
                first.append(pose)
            }
            guard first.count >= 11 else { return nil }
            for i in 1...36 {
                guard let pose = sample(5+i) else { break }
                last.append(pose)
            }
            guard last.count >= 11 else { return nil }
            let poses = first.reversed() + [middle] + last
            guard continuous(poses, kind) else { return nil }
            return Trip(kind: kind, poses: poses, stop: nil, midpoint: first.count,
                        start: Float(turns % 8), period: Float(poses.count) * step / speed + 3)
        }
        for a in roads {
            if turns >= 16 { break }
            let origin = a.points[0], end = a.points.last!
            let length = simd_distance(end, origin) * m
            guard length >= 8 else { continue }
            let u = simd_normalize(end - origin)
            search: for (roadIndex,b) in roads.enumerated() {
                let from = b.points[0], to = b.points.last!
                let span = simd_distance(to, from) * m
                guard span >= 8, simd_distance(from, origin) * m < length + span else { continue }
                let v = simd_normalize(to - from)
                guard abs(simd_dot(u,v)) < 0.001 else { continue }
                let da = simd_dot(from - origin, u) * m
                let db = simd_dot(origin - from, v) * m
                guard (0...length).contains(da), (0...span).contains(db) else { continue }
                let joint = origin + u * (da / m)
                guard !reserved.covers(joint), !obstacles.covers(joint) else { continue }
                let preferred = fleet[roadIndex % fleet.count]
                let narrow = min(a.width, b.width) * m < 3.4
                let choices: [(InformationVehicle, Float)] = narrow
                    ? [(.hatch, Float(0.24))] : [(preferred, Float(0.24)), (.hatch, Float(0.24))]
                for (incoming, approach) in [(u, da), (-u, length-da)] where approach >= 8 {
                    for (outgoing, exit) in [(v, span-db), (-v, db)] where exit >= 8 {
                        for (kind, offset) in choices {
                            if let trip = bend(joint, incoming, outgoing, kind: kind, offset: offset) {
                                reserve(trip)
                                turns += 1
                                break search
                            }
                        }
                    }
                }
            }
        }
        // Larger vehicles favour uninterrupted avenues. Reserve the full run
        // against the previous trips and all crossings before adding traffic.
        let through: [InformationVehicle] = [.courier, .shuttle, .pickup, .crossover, .taxi]
        var runs = 0
        for (id, line) in roads.enumerated() where line.width * m >= 3.4 {
            if runs >= 16 { break }
            let a = line.points[0], b = line.points.last!
            let length = simd_distance(a,b) * m
            guard length >= 21 else { continue }
            let kind = through[id % through.count]
            let bounds = RiverPlacement.authoredBounds(kind.path)
            let dir = simd_normalize(b - a)
            let left = Point(-dir.y,dir.x)
            let offset: Float = line.width * m >= 6 ? 1.45 : 0
            let origin = a + left * (offset / m)
            var poses = [Pose]()
            for i in 0...Int(length / step) {
                let p = origin + dir * (Float(i) * step / m)
                if let pose = frame(p, dir, kind, bounds) {
                    poses.append(pose)
                } else if poses.count >= 31 { break }
                else { poses.removeAll(keepingCapacity: true) }
            }
            guard poses.count >= 31, continuous(poses, kind) else { continue }
            reserve(Trip(kind: kind, poses: poses, stop: nil, midpoint: poses.count / 2,
                         start: Float(runs % 7), period: Float(poses.count) * step / speed + 3))
            runs += 1
        }
        return result
    }
}
