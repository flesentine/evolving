import simd

enum InformationCivicCheck {
    static func run(_ renderer: Renderer, allowOmission: Bool) throws {
        let scene = renderer.scene
        let m = InformationCivic.m
        let buildings = renderer.facilities
        let streets = FieldSurface.Mask(mesh:scene.streetMesh)
        let paths = FieldSurface.Mask(mesh:scene.classicalPavingMesh)
        var site = BronzeLayout.Site.rendered(in:scene,roads:scene.activityRoads,treeOrigins:[])
        for mesh in [scene.streetMesh,scene.fieldMesh,scene.railMesh] {
            site.solid.insert(FieldSurface.Mask(mesh:mesh))
        }
        for (path, building) in renderer.submittedBuildings() {
            site.solid.insertFootprint(RiverPlacement.transformed(RiverPlacement.authoredBounds(path),by:building.model))
        }
        if let relay = renderer.relay { site.solid.insertFootprint(relay.outline) }
        if let energy = renderer.energy { site.solid.insertFootprint(energy.outline) }
        var geometry = CityBuilder.Geometry()
        _ = renderer.readSubmittedStaticInstances(into:&geometry)
        let tail = (renderer.modernRail?.boxes.count ?? 0) + (renderer.waterfront?.boxes.count ?? 0)
            + (renderer.relay?.boxes.count ?? 0)
        let expected = buildings.flatMap(\.boxes)
        var actual = geometry.boxes.dropLast(tail).suffix(expected.count)
        guard allowOmission || buildings.count == 2,
              actual.count == expected.count,
              zip(actual,expected).allSatisfy({ $0.model == $1.model && $0.color == $1.color }) else {
            throw SnapshotError.write("INF-16 missing facility or mismatched static batch")
        }
        for building in buildings {
            let walk = building.walk
            guard let base = actual.first, site.clear(building.plot,margin:0.6/m),
                  InformationGreen.connected(walk,streets:streets,surface:paths),
                  !renderer.submittedAirfieldAnimals().contains(where: {
                      RiverPlacement.rectanglesOverlap(building.plot,RiverPlacement.transformed(ModernAirport.animalBounds,by:$0.model))
                  }) else { throw SnapshotError.write("INF-16 blocked plot or disconnected entrance") }
            let foundation = base.model
            for i in -10...10 {
                for j in -8...8 {
                    let q = foundation * SIMD4(Float(i)/20,-0.5,Float(j)/16,1)
                    let ground = site.ground(SIMD2(q.x,q.z))
                    guard q.y < ground, ground < q.y+0.92/m else {
                        throw SnapshotError.write("INF-16 floating or buried foundation")
                    }
                }
            }
            for x: Float in [-0.08,0,0.08] {
                let door = foundation * SIMD4(x,0.5,0.5,1)
                guard let y = paths.height(at:SIMD2(door.x,door.z)), abs(y-door.y)*m < 0.021 else {
                    throw SnapshotError.write("INF-16 entrance step exceeds 21 mm")
                }
            }
            let out = simd_normalize(walk.b-walk.a)
            site.solid.insertFootprint(building.plot)
            guard InformationCivic.fit(building.kind,edge:walk.a+out*(0.25/m),out:out,
                    scene:scene,streets:streets,site:site,airport:renderer.airport) == nil else {
                throw SnapshotError.write("INF-16 accepted occupied site")
            }
            print("CIVIC \(building.kind) \(walk.b.x) \(foundation.columns.3.y+0.25/m) \(walk.b.y) \(out.x) \(out.y)")
            actual = actual.dropFirst(building.boxes.count)
        }
        print("PASS INF-16 \(buildings.count) civic buildings, \(expected.count) instances")
    }
}
