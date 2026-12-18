import simd

enum ModernHomeCheck {
    private static let metres = RiverGraph.metresPerUnit

    static func run(_ renderer: Renderer, near focus: SIMD2<Float>, shops: Bool = false) throws {
        let ticket = shops ? "MOD-04" : "MOD-03"
        let scene = renderer.scene
        let surfaces = [FieldSurface.Mask(mesh: scene.streetMesh), scene.activityRoads, scene.riverBankFootprint,
                        FieldSurface.Mask(mesh: scene.railMesh), FieldSurface.Mask(mesh: scene.fieldMesh),
                        FieldSurface.Mask(mesh: scene.yardMesh)]
        let submitted = renderer.submittedBuildings()
        let footprints = submitted.map {
            RiverPlacement.transformed(RiverPlacement.authoredBounds($0.path), by: $0.instance.model)
        }
        for form in shops ? ModernFrontage.shops : ModernFrontage.homes {
            let homes = submitted.indices.filter { submitted[$0].path == form.path }
            guard !homes.isEmpty,
                  let mesh = scene.buildingMeshes.first(where: { $0.path == form.path })?.mesh,
                  let indexBuffer = mesh.indexBuffer else {
                throw SnapshotError.write("\(ticket) missing submitted \(form.rawValue)")
            }
            let buffer = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
            let vertices = Array(UnsafeBufferPointer(start: buffer, count: mesh.vertexCount))
            let indices = indexBuffer.contents().assumingMemoryBound(to: UInt32.self)
            let bounds = RiverPlacement.bounds(vertices)
            guard bounds.count == 4, let base = vertices.map(\.position.y).min(), base < 0 else {
                throw SnapshotError.write("\(ticket) missing foundation for \(form.rawValue)")
            }
            let roofVertices = vertices.map { vertex in
                var copy = vertex
                copy.position /= metres
                return copy
            }
            let eaves: Float
            let half: Float
            switch form {
            case .terrace: (eaves, half) = (5.3, 4.65)
            case .semi: (eaves, half) = (5.2, 4.2)
            case .bungalow: (eaves, half) = (2.8, 3.3)
            case .detached: (eaves, half) = (5.6, 3.8)
            case .bakeryCafe, .booksNews, .chemistBarber: (eaves, half) = (5.8, 4)
            }
            var roofIndices: [UInt32] = []
            for offset in stride(from: 0, to: mesh.indexCount, by: 3) {
                let triangle = [indices[offset], indices[offset + 1], indices[offset + 2]]
                let heights = triangle.map { vertices[Int($0)].position.y }
                // Sloped faces only. The flat ceiling cannot stand in for missing roof tiles.
                if let low = heights.min(), let high = heights.max(), low >= eaves - 0.001, high > low + 1 {
                    roofIndices += triangle
                }
            }
            let roof = FieldSurface.Mask(vertices: roofVertices, indices: roofIndices)
            let interior = [SIMD2(-half, -2.6), SIMD2(half, -2.6), SIMD2(half, 2.6), SIMD2(-half, 2.6)]
                .map { $0 / metres }
            guard roof.coversFootprint(interior) else {
                throw SnapshotError.write("\(ticket) incomplete roof for \(form.rawValue)")
            }
            if shops {
                // Local metres. Test the level pavement and the walkable volume
                // above it using triangles from the submitted shop mesh.
                var slab: [UInt32] = []
                var obstacles: [UInt32] = []
                for offset in stride(from: 0, to: mesh.indexCount, by: 3) {
                    let face = [indices[offset], indices[offset + 1], indices[offset + 2]]
                    let y = face.map { vertices[Int($0)].position.y }
                    if y.allSatisfy({ abs($0 - 0.04) < 0.001 }) { slab += face }
                    if y.min()! < 2.15 && y.max()! > 0.05 { obstacles += face }
                }
                let paving = FieldSurface.Mask(vertices: roofVertices, indices: slab)
                let blocked = FieldSurface.Mask(vertices: roofVertices, indices: obstacles)
                for x in form.doors {
                    let lane = [SIMD2(x - 0.55, 2.77), SIMD2(x + 0.55, 2.77),
                                SIMD2(x + 0.55, 4.39), SIMD2(x - 0.55, 4.39)].map { $0 / metres }
                    guard paving.coversFootprint(lane), !blocked.intersectsFootprint(lane) else {
                        throw SnapshotError.write("MOD-04 missing or obstructed pavement at \(form.rawValue) \(x)")
                    }
                }
            }
            for index in homes {
                let model = submitted[index].instance.model
                let outline = footprints[index]
                let bottom = (model * SIMD4(0, base, 0, 1)).y
                let ground = scene.renderedTerrainHeight(at:)
                let thresholds = form.entranceClearance(bounds: bounds, model: model)
                for gate in thresholds {
                    guard BronzeHome.foundationSamples(gate).allSatisfy({
                        abs(ground($0) - model.columns.3.y) <= 0.18 / metres
                    }) else { throw SnapshotError.write("\(ticket) inaccessible entrance") }
                }
                for area in [outline] + thresholds {
                    guard area.count == 4, !surfaces.contains(where: { $0.intersectsFootprint(area) }),
                          !scene.riverField.intersectsFootprint(area),
                          !footprints.indices.contains(where: { $0 != index &&
                              RiverPlacement.rectanglesOverlap(area, footprints[$0]) }) else {
                        throw SnapshotError.write("\(ticket) \(form.rawValue) at \(model.columns.3) has obstructed geometry or entrance")
                    }
                }
                guard BronzeHome.foundationSamples(outline).allSatisfy({
                    ground($0) >= bottom && ground($0) <= model.columns.3.y + 0.001 / metres
                }) else { throw SnapshotError.write("\(ticket) unsupported \(form.rawValue) foundation") }
            }
            let nearest = homes.min {
                simd_distance(NeolithicPeople.xz(submitted[$0].instance.model.columns.3), focus)
                    < simd_distance(NeolithicPeople.xz(submitted[$1].instance.model.columns.3), focus)
            }!
            let model = submitted[nearest].instance.model
            let origin = model.columns.3
            let front = simd_normalize(NeolithicPeople.xz(model.columns.2))
            print("PASS \(ticket) \(form.rawValue): \(homes.count) grounded, clear instances with continuous roof")
            print("\(ticket) \(form.rawValue) \(origin.x) \(origin.y) \(origin.z) \(front.x) \(front.y)")
        }
    }
}
