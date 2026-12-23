import Foundation
import simd

enum ModernTrafficCheck {
    private static let metres = RiverGraph.metresPerUnit

    static func run(_ renderer: Renderer, time: Float) throws {
        try fixture()
        let traffic = renderer.modernTraffic
        let scene = renderer.scene
        guard let mesh = scene.roadMesh, !traffic.trips.isEmpty else {
            throw SnapshotError.write("MOD-09 missing traffic")
        }
        let expected = traffic.sample(time: time)
        for kind in ModernTraffic.fleet {
            let drawn = renderer.submittedMotors(kind)
            let planned = expected.filter { $0.0 == kind }
            guard drawn.count == planned.count,
                  zip(drawn, planned).allSatisfy({ $0.model == $1.1.model }) else {
                throw SnapshotError.write("MOD-09 submitted \(kind) differs from replay")
            }
        }
        if ProcessInfo.processInfo.environment["EVOLVING_MOD10_CHECK"] == "1" {
            let submitted = renderer.submittedStops()
            let replay = traffic.furniture(time: time)
            guard !traffic.stops.isEmpty, submitted.count == replay.count,
                  zip(submitted, replay).allSatisfy({ $0.model == $1.model && $0.color == $1.color }) else {
                throw SnapshotError.write("MOD-10 missing stops or replay mismatch")
            }
            for stop in traffic.stops {
                let lane = traffic.lanes[stop.lane], i = stop.arrival
                let pose = lane.poses[i], end = i + ModernTraffic.dwell
                let pavement = renderer.modernLayout.pavement.mask
                let door = pose.model * SIMD4<Float>(-1,0,0,1)
                guard let trip = traffic.trips.first(where: { $0.lane == stop.lane }),
                      lane.kind == .minibus, lane.poses[i...end].allSatisfy({ $0.model == pose.model }),
                      lane.poses[i-1].centre != pose.centre, lane.poses[end+1].centre != pose.centre,
                      simd_distance(SIMD2(door.x,door.z), SIMD2(stop.passenger.x,stop.passenger.z)) * metres < 1.1,
                      [stop.passenger, stop.pole].allSatisfy({ pavement.height(at: SIMD2($0.x,$0.z)) == $0.y }) else {
                    throw SnapshotError.write("MOD-10 invalid boarding or dwell on lane \(stop.lane)")
                }
                let t = Float((trip.departure + i) % traffic.period) / ModernTraffic.ticksPerSecond
                let f = pose.model.columns.2 * metres, p = pose.centre
                print("camera bus", stop.lane, t, p.x,p.y,p.z,f.x,f.z)
            }
            print("MOD-10 stops", traffic.stops.count, "services", Set(traffic.stops.map(\.lane)).count,
                  "instances", submitted.count)
        }
        let gap = try separation(traffic)
        let town = FieldSurface.Mask(mesh: scene.streetMesh)
        var road = FieldSurface.Mask()
        guard let indexBuffer = mesh.indexBuffer else { throw SnapshotError.write("MOD-09 unindexed roads") }
        let v = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let ids = indexBuffer.contents().assumingMemoryBound(to: UInt32.self)
        for i in stride(from: 0, to: mesh.indexCount, by: 3) {
            let face = (0..<3).map { v[Int(ids[i+$0])] }
            if face[0].color.w == Float(RoadSurface.asphalt.rawValue), RiverPolygon.area(face) < 0 {
                road.insert(face)
            }
        }
        var worst: Float = 0
        var wet = 0, samples = 0
        for (i, lane) in traffic.lanes.enumerated() {
            guard let trip = traffic.trips.first(where: { $0.lane == i }) else { continue }
            let local = lane.road >= scene.motorRoads.count
            let surface = local ? town : road
            let axle = lane.kind.axles
            let bounds = RiverPlacement.authoredBounds(lane.kind.path)
            var turn: Float = 0
            var bend = 0
            for j in 0...((lane.poses.count - 1) * 4) {
                let pose = lane.pose(Float(j) / 4)!
                let m = pose.model
                samples += 1
                if j % 4 == 0, j > 20, j / 4 + 5 < lane.poses.count {
                    let curve = 1 - abs(simd_dot(lane.poses[j/4-5].rotation.vector, lane.poses[j/4+5].rotation.vector))
                    if curve > turn { turn = curve; bend = j / 4 }
                }
                for x in [-axle.x, axle.x] {
                    for z in [-axle.y, axle.y] {
                        let p = m * SIMD4(x, 0, z, 1)
                        guard let h = surface.height(at: SIMD2(p.x,p.z)) else {
                            throw SnapshotError.write("MOD-09 wheel off asphalt, lane \(i) sample \(j)")
                        }
                        worst = max(worst, abs(h - p.y) * metres)
                    }
                }
                let corners = RiverPlacement.transformed(bounds, by: m)
                guard corners.allSatisfy(surface.covers) else {
                    throw SnapshotError.write("MOD-09 body off asphalt, lane \(i) sample \(j)")
                }
                let centre = SIMD2(pose.centre.x, pose.centre.z)
                if let water = scene.riverField.surface(at: centre)?.water {
                    guard !local, lane.deckTicks.contains(where: { abs($0 * 4 - j) <= 4 }),
                          (pose.centre.y - water) * metres > 1 else {
                        throw SnapshotError.write("MOD-09 unbridged vehicle at \(centre)")
                    }
                    wet += 1
                }
            }
            func camera(_ name: String, _ step: Int) {
                let pose = lane.poses[step]
                let f = pose.model.columns.2 * metres, p = pose.centre
                let time = Float((step + trip.departure) % traffic.period) / ModernTraffic.ticksPerSecond
                print("camera", name, i, time, p.x, p.y, p.z, f.x, f.z, lane.kind.rawValue)
            }
            if !lane.deckTicks.isEmpty { camera("bridge", lane.deckTicks[lane.deckTicks.count/2]) }
            if !local && turn > 0.01 { camera("bend", bend) }
            if local {
                for other in traffic.lanes.prefix(i) where other.road != lane.road {
                    if let j = lane.poses.indices.first(where: { k in
                        other.poses.contains { p in
                            simd_distance(p.centre,lane.poses[k].centre) * metres < 1 &&
                            abs(simd_dot(p.model.columns.2, lane.poses[k].model.columns.2)) * metres * metres < 0.6
                        }
                    }) {
                        camera("junction", j)
                        break
                    }
                }
            }
        }
        print("MOD-09", traffic.lanes.count, "lanes", traffic.trips.count, "trips", traffic.delayed, "delayed",
              expected.count, "submitted", samples, "samples", wet, "over water, worst tyre error", worst, "m, spacing", gap, "m")
        guard worst < 0.055 else { throw SnapshotError.write("MOD-09 excessive tyre error") }
        print("PASS MOD-09")
    }

    // Minimum distance over each continuous linear interval, including wrap.
    private static func separation(_ traffic: ModernTraffic) throws -> Float {
        typealias Point = SIMD2<Float>
        var ticks = [[(Point,Point)]](repeating: [], count: traffic.period)
        for trip in traffic.trips {
            let poses = traffic.lanes[trip.lane].poses
            for i in poses.indices {
                let a = poses[i].centre, b = poses[min(i+1, poses.count-1)].centre
                let p = Point(a.x, a.z) * metres
                ticks[(trip.departure+i) % traffic.period].append((p,Point(b.x,b.z) * metres - p))
            }
        }
        var gap: Float = .infinity
        for tick in ticks {
            for i in tick.indices {
                for j in 0..<i {
                    let p = tick[i].0 - tick[j].0, d = tick[i].1 - tick[j].1
                    let t = simd_length_squared(d) == 0 ? 0 : max(0, min(1, -simd_dot(p,d) / simd_length_squared(d)))
                    gap = min(gap, simd_length(p + t * d))
                }
            }
        }
        guard gap >= 6.5 else { throw SnapshotError.write("MOD-09 vehicle separation \(gap) m") }
        return gap
    }

    private static func fixture() throws {
        var traffic = ModernTraffic()
        for axis in 0...1 {
            let samples = (-15...15).map { step -> ModernTraffic.Pose in
                let p = Float(step) / metres
                return .init(centre: axis == 0 ? SIMD3(p,0,0) : SIMD3(0,0,p),
                             rotation: simd_quatf(angle: axis == 0 ? .pi / 2 : 0, axis: SIMD3(0,1,0)))
            }
            traffic.lanes.append(.init(road: axis, forward: true, kind: .saloon, poses: samples, deckTicks: []))
        }
        traffic.schedule([90,90])
        guard traffic.delayed == 1, traffic.trips.count == 2 else {
            throw SnapshotError.write("MOD-09 simultaneous junction entries were not staggered")
        }
        _ = try separation(traffic)
    }
}
