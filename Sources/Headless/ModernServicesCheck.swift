import simd

enum ModernServicesCheck {
    static func run(_ renderer: Renderer, mode: String) throws {
        let (boxes,wheels) = renderer.submittedServices()
        let plots = renderer.services
        if mode == "empty" {
            guard plots.isEmpty && boxes.isEmpty && wheels.isEmpty else { throw SnapshotError.write("MOD-16 stale draw") }
            print("PASS MOD-16 omitted")
            return
        }
        let scene = renderer.scene, m = ModernServices.m
        guard let mesh = scene.streetMesh else { throw SnapshotError.write("MOD-16 missing streets") }
        let streets = ModernTraffic.Surface(mesh,town:true)
        var site = BronzeLayout.Site.rendered(in:scene,roads:scene.activityRoads,treeOrigins:[])
        site.solid.insert(FieldSurface.Mask(mesh:scene.fieldMesh))
        var offset = 0
        for plot in plots {
            let c = plot.frame.columns.3, z = plot.frame.columns.2
            print("service",plot.kind.rawValue,c.x,c.y,c.z,z.x,z.z)
            let items = plot.instances()
            guard offset+items.count <= boxes.count,
                  zip(items,boxes.dropFirst(offset)).allSatisfy({ $0.model == $1.model && $0.color == $1.color }),
                  site.clear(plot.yard,margin:0.5/m), site.clear(plot.access,margin:0.5/m),
                  !renderer.submittedAirfieldAnimals().contains(where:{ plot.excludes($0.model) }) else {
                throw SnapshotError.write("MOD-16 footprint or replay")
            }
            let slab = boxes[offset].model, ramp = boxes[offset+1].model
            for x: Float in [-0.5,0,0.5] {
                for y: Float in [-0.5,0,0.5] {
                    let ground = slab * SIMD4<Float>(x,-0.5,y,1)
                    let h = site.ground(SIMD2(ground.x,ground.z))
                    guard h >= ground.y, h < c.y else { throw SnapshotError.write("MOD-16 foundation") }
                }
            }
            let lip = ramp * SIMD4<Float>(0,0.5,0.5,1)
            let start = ramp * SIMD4<Float>(0,0.5,-0.5,1)
            let edge = slab * SIMD4<Float>(0,0.5,0.5,1)
            guard simd_distance(start,edge)*m < 0.001,
                  let asphalt = streets.height(at:SIMD2(lip.x+z.x*0.06,lip.z+z.z*0.06)),
                  abs(lip.y-asphalt)*m < 0.01 else { throw SnapshotError.write("MOD-16 disconnected approach") }
            site.solid.insertFootprint(plot.yard)
            site.solid.insertFootprint(plot.access)
            offset += items.count
        }
        if let station = plots.first(where: { $0.kind == .fire }) {
            for i in stride(from:0,to:wheels.count,by:2) {
                let axis = wheels[i].model
                let centre = axis * SIMD4<Float>(0,0.5,0,1)
                let bottom = centre.y - simd_length(axis.columns.0)/2
                guard abs(bottom-station.frame.columns.3.y)*m < 0.001 else {
                    throw SnapshotError.write("MOD-16 pump tyre off apron")
                }
            }
        }
        let tyres = plots.flatMap { $0.wheels() }
        guard boxes.count == offset, wheels.count == tyres.count,
              zip(wheels,tyres).allSatisfy({ $0.model == $1.model }),
              Set(plots.map { $0.kind }).count == plots.count,
              mode != "1" || plots.count == 3 else { throw SnapshotError.write("MOD-16 incomplete service set") }
        print("PASS MOD-16",plots.count,"sites",offset,"boxes",wheels.count,"wheel parts")
    }
}
