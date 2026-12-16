import simd

enum IndustrialHomeCheck {
    private static let metres = RiverGraph.metresPerUnit

    static func run(_ renderer: Renderer, near focus: SIMD2<Float>) throws {
        let scene = renderer.scene
        // Door landings can now carry the dedicated approach paving. Test
        // them against the street itself, with approach clearance checked by IND-04.
        let surfaces = [FieldSurface.Mask(mesh: scene.streetMesh), scene.activityRoads, scene.riverBankFootprint,
                        FieldSurface.Mask(mesh: scene.railMesh), FieldSurface.Mask(mesh: scene.fieldMesh),
                        FieldSurface.Mask(mesh: scene.yardMesh)]
        let submitted = renderer.submittedBuildings()
        let footprints = submitted.map {
            RiverPlacement.transformed(RiverPlacement.authoredBounds($0.path), by: $0.instance.model)
        }
        for form in IndustrialHome.allCases {
            let homes = submitted.indices.filter { submitted[$0].path == form.path }
            guard !homes.isEmpty,
                  let mesh = scene.buildingMeshes.first(where: { $0.path == form.path })?.mesh,
                  let indexBuffer = mesh.indexBuffer else {
                throw SnapshotError.write("IND-03 missing submitted \(form.rawValue)")
            }
            let buffer = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
            let vertices = Array(UnsafeBufferPointer(start: buffer, count: mesh.vertexCount))
            let indices = indexBuffer.contents().assumingMemoryBound(to: UInt32.self)
            let bounds = RiverPlacement.bounds(vertices)
            guard bounds.count == 4, let base = vertices.map(\.position.y).min(), base < 0 else {
                throw SnapshotError.write("IND-03 missing foundation for \(form.rawValue)")
            }
            let roofVertices = vertices.map { vertex in
                var copy = vertex
                copy.position /= metres
                return copy
            }
            let eaves: Float
            switch form {
            case .terrace: eaves = 5.15
            case .shop: eaves = 4.65
            case .villa: eaves = 5.65
            }
            var roofIndices: [UInt32] = []
            for offset in stride(from: 0, to: mesh.indexCount, by: 3) {
                let triangle = [indices[offset], indices[offset + 1], indices[offset + 2]]
                if triangle.allSatisfy({ vertices[Int($0)].position.y >= eaves - 0.001 }) {
                    roofIndices += triangle
                }
            }
            let roof = FieldSurface.Mask(vertices: roofVertices, indices: roofIndices)
            let centre = (bounds[0] + bounds[2]) * 0.5
            let interior = bounds.map { (centre + ($0 - centre) * 0.86) / metres }
            guard roof.coversFootprint(interior) else {
                throw SnapshotError.write("IND-03 incomplete roof for \(form.rawValue)")
            }
            for index in homes {
                let model = submitted[index].instance.model
                let outline = footprints[index]
                let bottom = (model * SIMD4(0, base, 0, 1)).y
                let ground = scene.renderedTerrainHeight(at:)
                let thresholds = form.entranceClearance(bounds: bounds, model: model)
                for area in [outline] + thresholds {
                    guard area.count == 4, !surfaces.contains(where: { $0.intersectsFootprint(area) }),
                          !scene.riverField.intersectsFootprint(area),
                          !footprints.indices.contains(where: { $0 != index &&
                              RiverPlacement.rectanglesOverlap(area, footprints[$0]) }) else {
                        throw SnapshotError.write("IND-03 \(form.rawValue) at \(model.columns.3) has obstructed geometry or entrance")
                    }
                }
                guard BronzeHome.foundationSamples(outline).allSatisfy({
                    ground($0) >= bottom && ground($0) <= model.columns.3.y + 0.001 / metres
                }) else { throw SnapshotError.write("IND-03 unsupported \(form.rawValue) foundation") }
            }
            let nearest = homes.min {
                simd_distance(NeolithicPeople.xz(submitted[$0].instance.model.columns.3), focus)
                    < simd_distance(NeolithicPeople.xz(submitted[$1].instance.model.columns.3), focus)
            }!
            let model = submitted[nearest].instance.model
            let origin = model.columns.3
            let front = simd_normalize(NeolithicPeople.xz(model.columns.2))
            print("PASS IND-03 \(form.rawValue): \(homes.count) grounded, clear instances with continuous roof")
            print("IND-03 \(form.rawValue) \(origin.x) \(origin.y) \(origin.z) \(front.x) \(front.y)")
        }
    }
}
