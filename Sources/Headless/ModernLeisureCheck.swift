import simd

enum ModernLeisureCheck {
    static func run(_ renderer: Renderer,time: Float,empty: Bool) throws {
        let scene = renderer.scene, m = ModernLeisure.m
        let parts = renderer.submittedLeisure()
        let readers = renderer.modernLayout.benches.prefix(12)
        let shoppers = renderer.modernWalkers.filter { $0.shopper }
        if empty {
            guard parts.isEmpty, renderer.cycleLoop == nil, shoppers.isEmpty else { throw SnapshotError.write("MOD-18 stale activity") }
            print("PASS MOD-18 omitted")
            return
        }
        print("activities",shoppers.count,readers.count,parts.count)
        guard let loop = renderer.cycleLoop, let bike = loop.frame(time) else { throw SnapshotError.write("MOD-18 no cycle path") }
        func camera(_ name: String,_ frame: simd_float4x4) {
            let p = frame.columns.3, z = frame.columns.2
            print(name,p.x,p.y,p.z,z.x,z.z)
        }
        camera("ride",bike)
        let paving = FieldSurface.Mask(mesh: scene.classicalPavingMesh)
        var expected = ModernLeisure.cycling(loop,time:time)
        for (i,seat) in readers.enumerated() {
            let reader = ModernLeisure.reader(seat,time:time+Float(i),scene:scene)
            if i == 0 { camera("read",seat) }
            let base = reader[0].model * SIMD4<Float>(0,-0.5,0,1)
            guard abs(base.y-seat.columns.3.y)*m < 0.005 else { throw SnapshotError.write("MOD-18 bench") }
            expected += reader
        }
        guard parts.count == expected.count,
              zip(parts,expected).allSatisfy({$0.model == $1.model && $0.color == $1.color}) else {
            throw SnapshotError.write("MOD-18 replay")
        }
        for i in 0...256 {
            guard let frame = loop.frame(Float(i)/16) else { throw SnapshotError.write("MOD-18 missing path") }
            for z: Float in [-0.55,0.55] {
                let point = frame * SIMD4<Float>(0,0,z,1)
                let p = SIMD2(point.x,point.z)
                guard let road = paving.height(at:p), abs(road-point.y)*m < 0.01,
                      scene.riverField.waterLevel(at:p) == nil else { throw SnapshotError.write("MOD-18 tyre clearance") }
            }
        }
        for (i,route) in shoppers.enumerated() {
            let half = simd_distance(route.a,route.b)*m/1.18+0.8
            let start = (2-2*route.offset)*half
            var out: [InstanceData] = [], back: [InstanceData] = []
            ModernPeople.sample(route,time:start+half*0.4,scene:scene,into:&out)
            ModernPeople.sample(route,time:start+half*1.4,scene:scene,into:&back)
            guard out.count == back.count+5 else { throw SnapshotError.write("MOD-18 missing purchase") }
            if i == 0 {
                let pose = route.pose(start+half*0.4), p = pose.position
                print("shop",p.x,route.height(p,scene),p.y,sin(pose.facing),cos(pose.facing),start+half*0.4)
            }
        }
        guard !readers.isEmpty && !shoppers.isEmpty else { throw SnapshotError.write("MOD-18 missing readers or shoppers") }
        print("PASS MOD-18",shoppers.count,"shoppers",readers.count,"readers")
    }
}
