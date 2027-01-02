import simd

enum ModernPeopleCheck {
    static func run(_ renderer: Renderer, time: Float, empty: Bool, information: Bool = false, routines: Bool = false) throws {
        let ticket = information ? "INF-17" : "MOD-17"
        let routes = information ? renderer.informationWalkers : renderer.modernWalkers
        let drawn = information ? renderer.submittedInformationWalkers() : renderer.submittedModernWalkers()
        if empty {
            guard drawn.isEmpty && routes.isEmpty else { throw SnapshotError.write("\(ticket) stale figures") }
            print("PASS \(ticket) omitted")
            return
        }
        let m = ModernPeople.m, scene = renderer.scene
        var offset = 0, styles = Set<Int>()
        guard !drawn.isEmpty, renderer.legacyWalkerCount() == 0 else { throw SnapshotError.write("\(ticket) missing or duplicate figures") }
        var counts = [Int](repeating:0,count:InformationRoutine.allCases.count)
        for route in routes {
            var pose: [InstanceData] = []
            ModernPeople.sample(route,time:time,scene:scene,information:information,into:&pose)
            guard offset+pose.count <= drawn.count,
                  zip(drawn.dropFirst(offset),pose).allSatisfy({ $0.model == $1.model && $0.color == $1.color })
            else { throw SnapshotError.write("\(ticket) replay") }
            let head = drawn[offset].model
            let p = head.columns.3
            let h = ((head * SIMD4<Float>(0,0.5,0,1)).y-route.height(SIMD2(p.x,p.z),scene))*m
            guard (route.style == 5 ? 1.24...1.33 : 1.60...1.85).contains(h),
                  scene.riverField.waterLevel(at:SIMD2(p.x,p.z)) == nil else {
                throw SnapshotError.write("\(ticket) height or wet ground")
            }
            var grounded = false
            for index in (information ? [14,24] : [11,18]) {
                let foot = drawn[offset+index].model
                let sole = foot * SIMD4<Float>(0,-0.5,information ? 0 : -0.038/0.262,1)
                let gap = (sole.y-route.height(SIMD2(sole.x,sole.z),scene))*m
                grounded = grounded || abs(gap) < 0.001
                guard gap >= -0.001 && gap < 0.08 else {
                    throw SnapshotError.write("\(ticket) ungrounded shoe")
                }
            }
            guard grounded else { throw SnapshotError.write("\(ticket) both shoes airborne") }
            if styles.insert(route.style).inserted || route.ramp != nil {
                let facing = route.pose(time).facing
                print("walker",route.style,p.x,p.y,p.z,facing,h)
            }
            if routines, let action = InformationRoutine(route) {
                let parts = Array(drawn[offset..<(offset+pose.count)])
                try checkAction(action, route, parts, scene)
                counts[action.rawValue] += 1
            }
            offset += pose.count
        }
        guard offset == drawn.count else { throw SnapshotError.write("\(ticket) extra instances") }
        print("PASS \(ticket)",routes.count,"people",styles.sorted())
        if routines {
            guard counts.allSatisfy({ $0 > 0 }) else { throw SnapshotError.write("INF-18 missing routine") }
            print("PASS INF-18 call, coffee, watch",counts)
        }
    }

    private static func checkAction(_ action: InformationRoutine, _ route: ModernPeople.Route,
                                    _ actual: [InstanceData], _ scene: WorldScene) throws {
        let hand = action.side < 0 ? 17 : 27
        let prop = actual.count - (action == .coffee ? 3 : 2)
        let m = ModernPeople.m
        let stature = (1.63+0.03*Float(route.style))/1.76
        func check(_ parts: [InstanceData]) throws -> Float {
            func centre(_ i: Int) -> SIMD3<Float> {
                let q = parts[i].model.columns.3
                return SIMD3(q.x,q.y,q.z)
            }
            let grip = simd_distance(centre(prop),centre(hand))*m/stature
            let expected: Float = action == .call ? 0.0644 : (action == .coffee ? 0.0899 : 0.091)
            guard abs(grip-expected) < 0.001 else { throw SnapshotError.write("INF-18 detached prop") }
            if action == .watch {
                let dial = centre(prop+1)-centre(prop)
                guard simd_dot(dial,centre(1)-centre(prop)) > 0 else {
                    throw SnapshotError.write("INF-18 watch turned away from wearer")
                }
            }
            for i in [hand-2,hand-1] {
                let model = parts[i].model
                let upper = model * SIMD4<Float>(0,0.29/0.616,0,1)
                let next = i == hand-1 ? parts[hand].model.columns.3
                    : parts[hand-1].model * SIMD4<Float>(0,-0.29/0.616,0,1)
                guard abs(simd_length(model.columns.1)*m/stature-0.308) < 0.001,
                      simd_distance(upper,next)*m < 0.001 else {
                    throw SnapshotError.write("INF-18 stretched or split arm")
                }
            }
            return (centre(hand).y-centre(5).y)*m/stature
        }
        _ = try check(actual)
        let start = (1-route.offset)*action.period
        var low: Float = 2, high: Float = -2
        for i in 0...48 {
            let t = start+action.period*Float(i)/48
            var parts = [InstanceData]()
            ModernPeople.sample(route,time:t,scene:scene,information:true,into:&parts)
            let h = try check(parts)
            low = min(low,h)
            high = max(high,h)
        }
        guard high-low > 0.35 else { throw SnapshotError.write("INF-18 static gesture") }
        let t = start+1.2
        let pose = route.pose(t)
        print("gesture",action,pose.position.x,route.height(pose.position,scene),pose.position.y,pose.facing,t)
    }
}
