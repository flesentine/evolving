import simd

enum InformationTelecomCheck {
    static func run(_ renderer: Renderer, allowOmission: Bool) throws {
        guard let relay = renderer.relay else {
            guard allowOmission else { throw SnapshotError.write("INF-14 missing relay") }
            print("PASS INF-14 omitted")
            return
        }
        let scene = renderer.scene
        var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        for mesh in [scene.streetMesh,scene.fieldMesh,scene.classicalPavingMesh,scene.railMesh] {
            site.solid.insert(FieldSurface.Mask(mesh:mesh))
        }
        for (path, building) in renderer.submittedBuildings() {
            site.solid.insertFootprint(RiverPlacement.transformed(RiverPlacement.authoredBounds(path), by:building.model))
        }
        var geometry = CityBuilder.Geometry()
        _ = renderer.readSubmittedStaticInstances(into:&geometry)
        let tail = (renderer.modernRail?.boxes.count ?? 0) + (renderer.waterfront?.boxes.count ?? 0)
        let actual = geometry.boxes.dropLast(tail).suffix(relay.boxes.count)
        guard let base = actual.first, actual.count == relay.boxes.count,
              zip(actual,relay.boxes).allSatisfy({ $0.model == $1.model && $0.color == $1.color }),
              InformationTelecom.fit(relay.centre,site:site,airport:renderer.airport) != nil
        else { throw SnapshotError.write("INF-14 displaced or obstructed relay") }
        let m = InformationTelecom.m
        let top = (base.model * SIMD4(0,0.5,0,1)).y
        let bottom = (base.model * SIMD4(0,-0.5,0,1)).y
        for i in -10...10 {
            for j in -10...10 {
                let p = base.model * SIMD4(Float(i)/20,0,Float(j)/20,1)
                let y = site.ground(SIMD2(p.x,p.z))
                guard y < top, y > bottom else { throw SnapshotError.write("INF-14 foundation gap") }
            }
        }
        let feet = actual.dropFirst().filter { abs(($0.model * SIMD4(0,-0.5,0,1)).y-top)*m < 0.002 }
        let panels = actual.filter { abs(simd_length($0.model.columns.1)*m-2.72) < 0.002 }
        site.solid.insertFootprint(relay.outline)
        guard feet.count >= 10, panels.count == 9,
              InformationTelecom.fit(relay.centre,site:site,airport:renderer.airport) == nil
        else { throw SnapshotError.write("INF-14 supports, panel count or blocked-site rejection") }
        print("RELAY",relay.centre.x,top,relay.centre.y)
        print("PASS INF-14",actual.count,"parts, nine panels, grounded base")
    }
}
