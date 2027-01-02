import simd

enum InformationRailCheck {
    static func run(_ renderer: Renderer, time: Float) throws {
        guard let plan = renderer.modernRail, plan.commuter, plan.access.count == 2 else {
            throw SnapshotError.write("INF-10 missing two connected platforms")
        }
        // Also verify submitted rail triangles, station boxes, tread contact,
        // grade, street connections, blocked alignment and both dwells.
        try ModernRailCheck.run(renderer, time: time)
        for i in plan.stations.indices {
            let area = plan.stations[i]
            let centre = (area[0] + area[2]) / 2
            let link = plan.access[i].walk
            let frame = plan.track.bodyFrame(i == 0 ? 9 : 9 + plan.travel)
            let local = frame.inverse * SIMD4(link.a.x, frame.columns.3.y, link.a.y, 1)
            guard abs(local.x - 3.9 * plan.platformSign(i)) < 0.02,
                  abs(abs(local.z) - 7.4) < 0.03 else {
                throw SnapshotError.write("INF-10 detached stair")
            }
            print("BRANCH", i, centre.x, centre.y, link.a.x, link.a.y, link.b.x, link.b.y)
        }
        func check(_ body: [InstanceData], at t: Float) throws {
            let frame = plan.track.bodyFrame(plan.distance(t)).inverse
            let cycle = t - floor(t / plan.period) * plan.period
            let nearest = min(cycle, plan.period - cycle)
            let other = abs(cycle - plan.period / 2)
            let station = nearest < other ? 0 : 1
            let dwell = min(nearest, other)
            // Identify actual tall yellow leaves, independently of batch order.
            let leaves = body.filter { $0.color.x == 1 && $0.color.y == 0.62 }.map {
                frame * $0.model.columns.3
            }
            for side: Float in [-1,1] {
                for end: Float in [-1,1] {
                    let pair = leaves.filter { $0.x * side > 1.3 && $0.z * end > 0 }
                    guard pair.count == 2 else { throw SnapshotError.write("INF-10 missing door") }
                    let opening = abs(pair[1].z - pair[0].z) - 0.6
                    let platform = plan.platformSign(station) == side
                    if !platform || dwell >= 1.5 {
                        guard abs(opening) < 0.002 else { throw SnapshotError.write("INF-10 unsafe opening") }
                    } else if dwell <= 1 {
                        guard abs(opening - 1.18) < 0.002 else { throw SnapshotError.write("INF-10 blocked opening") }
                    }
                }
            }
        }
        try check(renderer.submittedModernRail().body, at: time)
        for i in 0...260 {
            let t = plan.period * Float(i) / 260
            try check(plan.sample(t).body, at: t)
        }
        print("PASS INF-10", plan.track.distances.last!, "m, two connected stations, period", plan.period)
    }
}
