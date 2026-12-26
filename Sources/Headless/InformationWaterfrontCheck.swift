import simd

enum InformationWaterfrontCheck {
    static func run(_ renderer: Renderer, allowOmission: Bool) throws {
        guard let front = renderer.waterfront else {
            guard allowOmission else { throw SnapshotError.write("INF-11 expected a waterfront") }
            print("PASS INF-11 suppressed")
            return
        }
        let scene = renderer.scene
        let m = InformationWaterfront.m
        var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        if let rail = renderer.modernRail { site.solid.insert(rail.reservation) }
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        let paving = FieldSurface.Mask(mesh: scene.classicalPavingMesh)
        guard site.walkable(front.walk), !streets.intersectsFootprint(front.outline),
              InformationGreen.connected(front.walk, streets: streets, surface: paving),
              InformationWaterfront.level(front.centre, shore: front.shore, half: front.half,
                                          area: front.outline, site: site) == front.deck else {
            throw SnapshotError.write("INF-11 invalid deck or disconnected approach")
        }
        site.solid.insertFootprint(front.outline)
        guard InformationWaterfront.level(front.centre, shore: front.shore, half: front.half,
                                          area: front.outline, site: site) == nil else {
            throw SnapshotError.write("INF-11 accepted occupied ground")
        }
        var geometry = CityBuilder.Geometry()
        _ = renderer.readSubmittedStaticInstances(into: &geometry)
        let parts = Array(geometry.boxes.dropLast(renderer.modernRail?.boxes.count ?? 0).suffix(front.boxes.count))
        let piers = 2 * (Int(front.half) + 1)
        guard parts.count == front.boxes.count, front.feet.count == piers + Int(front.half) + 7,
              zip(parts, front.boxes).allSatisfy({ $0.model == $1.model && $0.color == $1.color }) else {
            throw SnapshotError.write("INF-11 missing or displaced waterfront instances")
        }
        for (index, part) in front.feet.enumerated() {
            let base = parts[part].model * SIMD4<Float>(0,-0.5,0,1)
            let expected = index < piers ? scene.renderedTerrainHeight(at: SIMD2(base.x,base.z)) : front.deck/m
            guard abs(base.y - expected)*m < 0.002 else {
                throw SnapshotError.write("INF-11 unsupported part \(part)")
            }
        }
        print("FRONT", front.centre.x, front.centre.y, front.shore.outward.x, front.shore.outward.y,
              front.half, front.deck, front.walk.a.x, front.walk.a.y)
        print("PASS INF-11", parts.count, "parts,", front.feet.count, "supports and continuous street access")
    }
}
