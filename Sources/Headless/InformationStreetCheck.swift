import simd

enum InformationStreetCheck {
    static func run(_ renderer: Renderer) throws {
        let scene = renderer.scene
        let layout = renderer.informationStreet
        print("STREET", layout.crossings.count, layout.signals.count, layout.tracks.count)
        func report(_ name: String, _ p: SIMD2<Float>, _ v: SIMD2<Float>) {
            print(name, p.x, scene.renderedTerrainHeight(at: p), p.y, v.x, v.y)
        }
        for crossing in layout.crossings { report("ZEBRA", crossing.centre, crossing.along) }
        for pole in layout.signals { report("LIGHT", pole.base, pole.facing) }
        for track in layout.tracks { report("CYCLE", (track.a + track.b) / 2, simd_normalize(track.b - track.a)) }
        guard !layout.crossings.isEmpty, layout.signals.count == 2 * layout.crossings.count,
              !layout.tracks.isEmpty else { throw SnapshotError.write("INF-07 street coverage") }
        try ModernNeighbourhoodCheck.checkFootways(layout.paving, scene: scene)
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        let paths = FieldSurface.Mask(mesh: scene.classicalPavingMesh)
        let m = RiverGraph.metresPerUnit
        try ModernStreetCheck.checkPaint(scene, marks: layout.crossings.flatMap(\.stripes), ticket: "INF-07")
        var submitted = CityBuilder.Geometry()
        _ = renderer.readSubmittedStaticInstances(into: &submitted)
        var blocked = FieldSurface.Mask()
        for outline in renderer.submittedStructureFootprints() { blocked.insertFootprint(outline) }
        for (path, instance) in renderer.submittedBuildings() {
            blocked.insertFootprint(RiverPlacement.transformed(RiverPlacement.authoredBounds(path), by: instance.model))
        }
        for (index, crossing) in layout.crossings.enumerated() {
            guard paths.covers(crossing.walk.a), paths.covers(crossing.walk.b),
                  !blocked.intersectsFootprint(crossing.walk.outline),
                  ModernStreet.continuous(crossing.walk, along: crossing.along, masks: [paths, streets])
            else { throw SnapshotError.write("INF-07 disconnected crossing at \(crossing.centre)") }
            let pair = layout.signals[(index * 2)..<(index * 2 + 2)]
            var phases = Set<Float>()
            for pole in pair {
                let lenses = pole.parts.filter { $0.material.x == 15 }
                phases.formUnion(lenses.map { $0.material.y })
                guard lenses.count == 3, let foot = pole.parts.first,
                      simd_dot(pole.base - crossing.centre, pole.facing) > 0,
                      pole.parts.allSatisfy({ part in submitted.boxes.contains {
                          $0.model == part.model && $0.color == part.color && $0.material == part.material
                      } }) else { throw SnapshotError.write("INF-07 missing or reversed signal at \(pole.base)") }
                let pad = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: foot.model)
                let bottom = (foot.model * SIMD4(0, -0.5, 0, 1)).y
                guard !paths.intersectsFootprint(pad), !streets.intersectsFootprint(pad),
                      !scene.riverField.intersectsFootprint(pad), !scene.riverBankFootprint.intersectsFootprint(pad),
                      pad.allSatisfy({ scene.renderedTerrainHeight(at: $0) >= bottom })
                else { throw SnapshotError.write("INF-07 signal footing at \(pole.base)") }
            }
            guard phases.count == 1, pair.first!.facing == -pair.last!.facing else {
                throw SnapshotError.write("INF-07 signal disagreement")
            }
        }
        // Use only triangles with the submitted cycle colours. A generic
        // pavement strip or an unpainted verge must not satisfy this test.
        guard let mesh = scene.classicalPavingMesh, let indexBuffer = mesh.indexBuffer else {
            throw SnapshotError.write("INF-07 missing cycle surface")
        }
        let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let indices = indexBuffer.contents().assumingMemoryBound(to: UInt32.self)
        var green = FieldSurface.Mask(), ink = FieldSurface.Mask()
        for i in stride(from: 0, to: mesh.indexCount, by: 3) {
            let face = (0..<3).map { vertices[Int(indices[i + $0])] }
            if face.allSatisfy({ $0.color == InformationStreet.green }) { green.insert(face) }
            if face.allSatisfy({ $0.color == ModernStreet.paint }) { ink.insert(face) }
        }
        var lanes = green
        lanes.insert(ink)
        for track in layout.tracks {
            let length = simd_distance(track.a, track.b) * m
            let along = simd_normalize(track.b - track.a)
            let lane = ModernStreet.rectangle((track.a + track.b) / 2, along: along, length: length - 2, width: 1.5)
            let mid = (track.a + track.b) / 2
            let side = SIMD2(-along.y, along.x)
            guard streets.covers(track.b), lanes.coversFootprint(lane),
                  green.covers(mid - along * (1.8 / m)),
                  ink.covers(mid + side * (0.73 / m)), ink.covers(mid - side * (0.73 / m)),
                  ink.covers(mid + (along * 1.53 + side * 0.21) / m),
                  ink.covers(mid + (along * 0.51 + side * 0.18) / m),
                  !blocked.intersectsFootprint(lane), !scene.riverBankFootprint.intersectsFootprint(lane),
                  InformationGreen.connected(track, streets: streets, surface: lanes)
            else { throw SnapshotError.write("INF-07 partial cycle lane at \(track.a)") }
        }
        print("PASS INF-07 street coverage")
    }
}
