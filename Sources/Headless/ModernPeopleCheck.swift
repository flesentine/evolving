import simd

enum ModernPeopleCheck {
    static func run(_ renderer: Renderer, time: Float, empty: Bool) throws {
        let drawn = renderer.submittedModernWalkers()
        if empty {
            guard drawn.isEmpty && renderer.modernWalkers.isEmpty else { throw SnapshotError.write("MOD-17 stale figures") }
            print("PASS MOD-17 omitted")
            return
        }
        let m = ModernPeople.m, scene = renderer.scene
        var offset = 0, styles = Set<Int>()
        guard !drawn.isEmpty, renderer.legacyWalkerCount() == 0 else { throw SnapshotError.write("MOD-17 missing or duplicate figures") }
        for route in renderer.modernWalkers {
            var pose: [InstanceData] = []
            ModernPeople.sample(route,time:time,scene:scene,into:&pose)
            guard offset+pose.count <= drawn.count,
                  zip(drawn.dropFirst(offset),pose).allSatisfy({ $0.model == $1.model && $0.color == $1.color })
            else { throw SnapshotError.write("MOD-17 replay") }
            let head = drawn[offset].model
            let p = head.columns.3
            let h = ((head * SIMD4<Float>(0,0.5,0,1)).y-route.height(SIMD2(p.x,p.z),scene))*m
            guard (route.style == 5 ? 1.24...1.33 : 1.60...1.85).contains(h),
                  scene.riverField.waterLevel(at:SIMD2(p.x,p.z)) == nil else {
                throw SnapshotError.write("MOD-17 height or wet ground")
            }
            var grounded = false
            for index in [11,18] {
                let foot = drawn[offset+index].model
                let sole = foot * SIMD4<Float>(0,-0.5,-0.038/0.262,1)
                let gap = (sole.y-route.height(SIMD2(sole.x,sole.z),scene))*m
                grounded = grounded || abs(gap) < 0.001
                guard gap >= -0.001 && gap < 0.08 else {
                    throw SnapshotError.write("MOD-17 ungrounded shoe")
                }
            }
            guard grounded else { throw SnapshotError.write("MOD-17 both shoes airborne") }
            if styles.insert(route.style).inserted || route.ramp != nil {
                let facing = route.pose(time).facing
                print("walker",route.style,p.x,p.y,p.z,facing,h)
            }
            offset += pose.count
        }
        guard offset == drawn.count else { throw SnapshotError.write("MOD-17 extra instances") }
        print("PASS MOD-17",renderer.modernWalkers.count,"people",styles.sorted())
    }
}
