import simd

enum IndustrialWorksCheck {
    static func run(_ renderer: Renderer, seed: UInt64) throws {
        let scene = renderer.scene
        let buildings = renderer.submittedBuildings()
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        let paving = FieldSurface.Mask(mesh: scene.classicalPavingMesh)
        let roads = scene.activityRoads
        let rail = FieldSurface.Mask(mesh: scene.railMesh)
        let resources = ResourceMap(terrain: scene.terrain, seed: seed)
        let metres = RiverGraph.metresPerUnit
        for kind in IndustrialWorks.allCases {
            guard let work = renderer.industrialWorks.first(where: { $0.kind == kind }),
                  let uploaded = buildings.first(where: { $0.path == kind.path }),
                  uploaded.instance.model == work.instance.model,
                  let mesh = scene.buildingMeshes.first(where: { $0.path == kind.path })?.mesh else {
                throw SnapshotError.write("IND-05 missing submitted \(kind.rawValue)")
            }
            let buffer = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
            let vertices = Array(UnsafeBufferPointer(start: buffer, count: mesh.vertexCount))
            let model = uploaded.instance.model
            guard let base = vertices.map(\.position.y).min(), base < 0,
                  work.footprint == RiverPlacement.transformed(RiverPlacement.bounds(vertices), by: model) else {
                throw SnapshotError.write("IND-05 \(kind.rawValue) submitted footprint differs")
            }
            let bottom = (model * SIMD4(0, base, 0, 1)).y
            guard BronzeHome.foundationSamples(work.footprint).allSatisfy({
                let height = scene.renderedTerrainHeight(at: $0)
                return height >= bottom && height <= model.columns.3.y + 0.002 / metres
            }), [work.footprint, work.yard].allSatisfy({ area in
                !scene.riverField.intersectsFootprint(area) && !scene.riverBankFootprint.intersectsFootprint(area)
                    && !rail.intersectsFootprint(area) && !roads.intersectsFootprint(area)
                    && !buildings.contains { item in
                        item.path != kind.path && RiverPlacement.rectanglesOverlap(area,
                            RiverPlacement.transformed(RiverPlacement.authoredBounds(item.path), by: item.instance.model))
                    }
            }), !streets.intersectsFootprint(work.footprint),
                streets.covers(work.walk.b), paving.covers(work.walk.a),
                ClassicalPaving.connected(work.walk, on: [streets, paving]),
                kind.resource(at: work.candidate.centre, scene: scene, resources: resources) == work.resource else {
                throw SnapshotError.write("IND-05 \(kind.rawValue) lacks support, resource context, or clear street access")
            }
            var blocked = BronzeLayout.Site.rendered(in: scene, roads: roads, treeOrigins: [])
            blocked.solid.insertFootprint(work.footprint)
            guard kind.fit(work.candidate, resource: work.resource, scene: scene,
                           site: blocked, streets: streets) == nil else {
                throw SnapshotError.write("IND-05 a blocked \(kind.rawValue) site was accepted")
            }
            let p = model.columns.3
            let front = work.candidate.front
            let context = kind == .mill ? "\(work.resource) m to submitted river" : "ore score \(work.resource)"
            print("PASS IND-05 \(kind.rawValue): grounded, dry connected yard, \(context), blocked fixture rejected")
            print("IND-05 view \(kind.rawValue) \(p.x) \(p.y) \(p.z) \(front.x) \(front.y)")
        }
    }
}
