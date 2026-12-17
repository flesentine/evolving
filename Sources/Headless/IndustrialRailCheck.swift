import simd

enum IndustrialRailCheck {
    static func run(_ renderer: Renderer) throws {
        let scene = renderer.scene
        guard let plan = renderer.industrialRail, let mesh = scene.railMesh, let indexBuffer = mesh.indexBuffer,
              plan.rows.count >= 3, mesh.vertexCount >= 6 * plan.rows.count else {
            throw SnapshotError.write("IND-06 no eligible submitted Industrial freight route")
        }
        let rows = plan.rows
        let metres = IndustrialRail.metres
        let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let indices = indexBuffer.contents().assumingMemoryBound(to: UInt32.self)
        let roads = scene.activityRoads
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        let paving = FieldSurface.Mask(mesh: scene.classicalPavingMesh)
        let rail = FieldSurface.Mask(mesh: mesh)
        for i in rows.indices {
            let row = rows[i]
            let centre = (vertices[2 * i].position + vertices[2 * i + 1].position) * 0.5
            let railY = row.height + IndustrialRail.railRise
            let left = (vertices[(rows.count + i) * 2].position + vertices[(rows.count + i) * 2 + 1].position) * 0.5
            let right = (vertices[(rows.count * 2 + i) * 2].position + vertices[(rows.count * 2 + i) * 2 + 1].position) * 0.5
            let epsilon = 0.002 / metres
            guard simd_distance(centre, SIMD3(row.point.x, row.height, row.point.y)) <= epsilon,
                  simd_distance((left + right) * 0.5, SIMD3(row.point.x, railY, row.point.y)) <= epsilon,
                  abs(simd_distance(left, right) - 1.8 / metres) <= epsilon else {
                throw SnapshotError.write("IND-06 rail mesh diverges from the shared profile")
            }
        }
        for offset in stride(from: 0, to: mesh.indexCount, by: 3) {
            let outline = (0..<3).map { i -> SIMD2<Float> in
                let point = vertices[Int(indices[offset + i])].position
                return SIMD2(point.x, point.z)
            }
            guard !scene.riverField.intersectsFootprint(outline), !scene.riverBankFootprint.intersectsFootprint(outline),
                  !roads.intersectsFootprint(outline), !streets.intersectsFootprint(outline) else {
                throw SnapshotError.write("IND-06 submitted track overlaps a wet area or crossing")
            }
        }
        if let link = plan.depotAccess {
            let target = link.joinsRoad ? roads : streets
            guard target.covers(link.walk.b), paving.covers(link.walk.a),
                  ClassicalPaving.connected(link.walk, on: [paving, target]) else {
                throw SnapshotError.write("IND-06 depot access does not meet the submitted road or street")
            }
        }
        var structures = CityBuilder.Geometry()
        _ = renderer.readSubmittedStaticInstances(into: &structures)
        guard renderer.submittedBuildings().contains(where: {
            $0.path == plan.origin.path && $0.instance.model == plan.origin.model
        }), plan.boxes.allSatisfy({ part in structures.boxes.contains { $0.model == part.model } }),
            structures.gables.contains(where: { $0.model == plan.roof.model }),
            paving.coversFootprint(plan.loadingYard.outline), paving.coversFootprint(plan.depot.outline),
            !rail.isEmpty else {
            throw SnapshotError.write("IND-06 freight endpoints or depot access are incomplete")
        }

        let largestGrade = zip(rows, rows.dropFirst()).map {
            abs($0.height - $1.height) / simd_distance($0.point, $1.point)
        }.max()!
        let radius = (1..<(rows.count - 1)).map {
            IndustrialRail.radius(rows[$0 - 1].point, rows[$0].point, rows[$0 + 1].point)
        }.min()!
        var blocked = BronzeLayout.Site.rendered(in: scene, roads: roads, treeOrigins: [])
        blocked.solid.insertFootprint(IndustrialRail.envelopes(rows)[rows.count / 2])
        guard largestGrade <= IndustrialRail.maximumGrade + 0.00001, radius >= IndustrialRail.minimumRadius,
              IndustrialRail.profile(rows.map(\.point), site: blocked) == nil else {
            throw SnapshotError.write("IND-06 rail grade, curve, or blocked-corridor fixture failed")
        }
        let start = rows[0].point, end = rows[rows.count - 1].point
        let length = zip(rows, rows.dropFirst()).reduce(Float(0)) { total, pair in
            total + simd_distance(pair.0.point, pair.1.point)
        }
        let access = plan.depotAccess == nil ? "rail-served depot" : "rail and street access"
        print("PASS IND-06 submitted freight route: \(length * metres) m, grade \(largestGrade * 100)%, minimum radius \(radius * metres) m; \(access)")
        print("PASS IND-06 blocked corridor fixture suppressed the route")
        print("IND-06 view \(start.x) \(rows[0].height) \(start.y) \(end.x) \(rows[rows.count - 1].height) \(end.y)")
    }
}
