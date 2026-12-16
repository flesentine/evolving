import simd

enum IndustrialStationCheck {
    static func run(_ renderer: Renderer, year: Float, expected: Bool) throws {
        let scene = renderer.scene
        guard let rail = renderer.industrialRail else {
            throw SnapshotError.write("IND-12 fixture requires an existing freight route")
        }
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        let track = FieldSurface.Mask(mesh: scene.railMesh)
        let paving = FieldSurface.Mask(mesh: scene.classicalPavingMesh)
        let metres = IndustrialStation.metres
        var blocked = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        for area in IndustrialRail.envelopes(rail.rows) { blocked.solid.insertFootprint(area) }
        guard IndustrialStation.place(year: 7250, rail: rail, scene: scene, site: blocked, streets: streets) == nil else {
            throw SnapshotError.write("IND-12 blocked track still admitted a station")
        }
        guard let station = renderer.industrialStation else {
            guard !expected else { throw SnapshotError.write("IND-12 eligible station missing") }
            print("PASS IND-12 suppressed station on existing freight line, blocked corridor rejected")
            return
        }
        guard expected, year >= 7100, year < 7400 else { throw SnapshotError.write("IND-12 unexpected station") }
        let empty = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        guard IndustrialStation.place(year: year, rail: rail, scene: scene, site: empty, streets: .init()) == nil,
              IndustrialStation.place(year: 7099, rail: rail, scene: scene, site: empty, streets: streets) == nil,
              IndustrialStation.place(year: 7400, rail: rail, scene: scene, site: empty, streets: streets) == nil
        else { throw SnapshotError.write("IND-12 station without streets or outside late Industrial era") }
        try IndustrialRailCheck.run(renderer)
        var submitted = CityBuilder.Geometry()
        _ = renderer.readSubmittedStaticInstances(into: &submitted)
        guard station.boxes.count > 0, station.roofs.count == 2,
              station.boxes.allSatisfy({ part in submitted.boxes.filter { $0.model == part.model }.count == 1 }),
              station.roofs.allSatisfy({ roof in submitted.gables.filter { $0.model == roof.model }.count == 1 }) else {
            throw SnapshotError.write("IND-12 missing or duplicated submitted station parts")
        }
        let walk = station.access.walk
        guard paving.coversFootprint(station.platform) else { throw SnapshotError.write("IND-12 incomplete platform") }
        guard streets.covers(walk.b) else { throw SnapshotError.write("IND-12 missing public street") }
        guard ClassicalPaving.connected(walk, on: [paving, streets]) else {
            throw SnapshotError.write("IND-12 disconnected entrance path")
        }
        guard !track.intersectsFootprint(station.platform), !track.intersectsFootprint(walk.outline)
        else { throw SnapshotError.write("IND-12 track encroachment") }
        for area in [station.outline, walk.outline] {
            guard !scene.riverField.intersectsFootprint(area), !scene.riverBankFootprint.intersectsFootprint(area)
            else { throw SnapshotError.write("IND-12 wet station") }
        }
        for z: Float in [-0.5, 0, 0.5] {
            let lane = BronzeLayout.Walk(a: station.point(3.32, z), b: station.point(6.08, z))
            guard ClassicalPaving.connected(lane, on: [paving]) else {
                throw SnapshotError.write("IND-12 broken entrance paving")
            }
        }
        for z in -5...5 {
            guard track.covers(station.point(0, Float(z))),
                  track.covers(station.point(2.85, Float(z))),
                  paving.covers(station.point(3.17, Float(z))) else {
                throw SnapshotError.write("IND-12 platform not alongside the submitted railway")
            }
        }
        var contacts = 0
        for box in station.boxes {
            let bottom = (box.model * SIMD4(0, -0.5, 0, 1)).y
            let area = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: box.model)
            if bottom < station.height {
                let samples = BronzeHome.foundationSamples(area)
                guard samples.allSatisfy({ scene.renderedTerrainHeight(at: $0) >= bottom }),
                      !track.intersectsFootprint(area),
                      !RiverPlacement.rectanglesOverlap(area, walk.outline),
                      !RiverPlacement.rectanglesOverlap(area, BronzeLayout.Walk(a: station.point(3.32, 0), b: walk.a).outline)
                else { throw SnapshotError.write("IND-12 unsupported or obstructing station foundation") }
                contacts += 1
            }
            if track.intersectsFootprint(area) {
                guard bottom >= station.height + 4.2 / metres else {
                    throw SnapshotError.write("IND-12 low crossbeam")
                }
            }
        }
        guard contacts == 6 else { throw SnapshotError.write("IND-12 expected six grounded supports") }
        print("PASS IND-12 six supports, open shed and connected platform, blocked corridor rejected")
    }
}
