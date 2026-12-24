import simd

enum ModernFactoryCheck {
    static func run(_ renderer: Renderer, time: Float, expectEmpty: Bool) throws {
        let drawn = renderer.submittedFactory()
        let wheels = renderer.submittedFactoryWheels()
        if expectEmpty {
            guard renderer.factory == nil && drawn.isEmpty && wheels.isEmpty else { throw SnapshotError.write("MOD-14 unexpected works") }
            print("PASS MOD-14 omitted")
            return
        }
        guard let works = renderer.factory, let road = renderer.scene.roadMesh else {
            throw SnapshotError.write("MOD-14 no works")
        }
        let p = works.frame.columns.3, z = works.frame.columns.2
        print("factory",p.x,p.y,p.z,z.x,z.z)
        let expected = works.instances(time:time)
        let expectedWheels = works.wheels(time: time)
        guard drawn.count == expected.count, drawn.count > 2, wheels.count == 20,
              zip(wheels,expectedWheels).allSatisfy({ $0.model == $1.model && $0.color == $1.color }),
              zip(drawn,expected).allSatisfy({ $0.model == $1.model && $0.color == $1.color }),
              !renderer.submittedAirfieldAnimals().contains(where: { works.excludes($0.model) }) else {
            throw SnapshotError.write("MOD-14 replay or livestock intrusion")
        }
        let site = BronzeLayout.Site.rendered(in: renderer.scene, roads: renderer.scene.activityRoads, treeOrigins: [])
        let asphalt = ModernTraffic.Surface(road)
        let m = ModernFactory.m
        let lip = drawn[1].model * SIMD4<Float>(0,0.5,0.5,1)
        guard site.clear(works.yard,margin:1/m),
              let height = asphalt.height(at: SIMD2(lip.x+z.x*0.2,lip.z+z.z*0.2)),
              abs(height-lip.y)*m < 0.08 else { throw SnapshotError.write("MOD-14 disconnected driveway") }
        let inverse = works.frame.inverse
        // Work in metres relative to the pavement top read from the draw buffer.
        let slab = inverse * drawn[0].model
        let top = (slab * SIMD4<Float>(0,0.5,0,1)).y
        for tyre in stride(from:0,to:wheels.count,by:2) {
            let local = inverse * wheels[tyre].model
            let centre = local * SIMD4<Float>(0,0.5,0,1)
            let radius = simd_length(local.columns.0)/2
            guard abs(centre.y-radius-top) < 0.001,
                  abs(centre.x)+radius < 13, abs(centre.z)+radius < 12 else {
                throw SnapshotError.write("MOD-14 tyre off slab")
            }
        }
        let start = works.instances(time:0), end = works.instances(time:16)
        guard zip(start,end).allSatisfy({ $0.model == $1.model }) else {
            throw SnapshotError.write("MOD-14 shuttle loop seam")
        }
        var nearest: Float = .infinity, farthest: Float = -.infinity
        for i in 0...160 {
            let parts = works.instances(time: Float(i)/10)
            let pallet = inverse * parts[parts.count-4].model
            if i == 80 {
                let skid = inverse * parts[parts.count-5].model
                let base = skid * SIMD4<Float>(0,-0.5,0,1)
                let frontWheel = inverse * works.wheels(time:8)[14].model
                guard abs(base.y-1.12) < 0.001, frontWheel.columns.3.z < 5.1 else {
                    throw SnapshotError.write("MOD-14 pallet not handed off")
                }
            }
            let centre = pallet.columns.3
            nearest = min(nearest,centre.z)
            farthest = max(farthest,centre.z)
            guard centre.z > 3 && centre.z < 8, centre.y > 0.28,
                  centre.z < 6.6 || centre.y > 1.25 else { throw SnapshotError.write("MOD-14 pallet clearance") }
        }
        guard farthest-nearest > 4.7 else { throw SnapshotError.write("MOD-14 stationary forklift") }
        print("PASS MOD-14",drawn.count,"instances")
    }
}
