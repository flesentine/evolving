import simd

enum ModernFarmCheck {
    static func run(_ renderer: Renderer,time: Float,empty: Bool) throws {
        let (boxes,rounds) = renderer.submittedFarm()
        if empty {
            guard boxes.isEmpty, rounds.isEmpty, renderer.modernFarm == nil, renderer.harvestMesh == nil else {
                throw SnapshotError.write("MOD-19 stale farm")
            }
            print("PASS MOD-19 omitted")
            return
        }
        guard let farm = renderer.modernFarm, let pose = farm.pose(time) else {
            throw SnapshotError.write("MOD-19 no farm")
        }
        let expected = farm.instances(time)
        let actual = boxes+rounds
        guard !boxes.isEmpty, rounds.count == 37, boxes.count == expected.0.count,
              zip(actual,expected.0+expected.1).allSatisfy({ $0.model == $1.model && $0.color == $1.color }) else {
            throw SnapshotError.write("MOD-19 instance replay")
        }
        let scene = renderer.scene, m = ModernFarm.m
        let field = FieldSurface.Mask(mesh:renderer.harvestMesh)
        guard !scene.riverField.intersectsFootprint(farm.outline,margin:1/m),
              !scene.activityRoads.intersectsFootprint(farm.outline),
              !scene.activityStreets.intersectsFootprint(farm.outline) else {
            throw SnapshotError.write("MOD-19 wet or paved plot")
        }
        func contact(_ part: InstanceData) throws {
            let model = part.model
            let bottom = model * SIMD4<Float>(-0.5,0.5,0,1)
            let p = SIMD2(bottom.x,bottom.z)
            guard let h = field.height(at:p), abs(h-bottom.y)*m < 0.005 else {
                throw SnapshotError.write("MOD-19 missing support")
            }
        }
        for i in stride(from:12,to:37,by:5) { try contact(rounds[i]) }
        for i in 0...256 {
            let t = Float(i)*ModernFarm.period/256
            let tyres = farm.instances(t).1
            guard let point = farm.pose(t)?.point, tyres.count == rounds.count,
                  farm.bales.allSatisfy({ simd_distance(point,$0)*m > 3 }) else {
                throw SnapshotError.write("MOD-19 blocked pass at sample \(i) with \(tyres.count) parts")
            }
            for wheel in [0,3,6,9] { try contact(tyres[wheel]) }
        }
        print("tractor",pose.point.x,pose.height,pose.point.y,sin(pose.heading),cos(pose.heading))
        print("field",farm.centre.x,pose.height,farm.centre.y,0,1)
        print("PASS MOD-19 257 poses, 5 bales")
    }
}
