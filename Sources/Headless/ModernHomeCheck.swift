import simd

enum ModernHomeCheck {
    private static let metres = RiverGraph.metresPerUnit

    static func run(_ renderer: Renderer, near focus: SIMD2<Float>, shops: Bool = false, blocks: Bool = false,
                    information: Bool = false, towers: Bool = false) throws {
        let ticket = towers ? "INF-05" : information ? (shops ? "INF-04" : "INF-03") : blocks ? "MOD-05" : shops ? "MOD-04" : "MOD-03"
        let scene = renderer.scene
        let surfaces = [FieldSurface.Mask(mesh: scene.streetMesh), scene.activityRoads, scene.riverBankFootprint,
                        FieldSurface.Mask(mesh: scene.railMesh), FieldSurface.Mask(mesh: scene.fieldMesh),
                        FieldSurface.Mask(mesh: scene.yardMesh)]
        let submitted = renderer.submittedBuildings()
        let footprints = submitted.map {
            RiverPlacement.transformed(RiverPlacement.authoredBounds($0.path), by: $0.instance.model)
        }
        let forms = towers ? ModernFrontage.towers : information
            ? (shops ? ModernFrontage.informationShops : ModernFrontage.informationHomes)
            : (blocks ? ModernFrontage.blocks : shops ? ModernFrontage.shops : ModernFrontage.homes)
        var gates: [(point: SIMD2<Float>, level: Float)] = []
        for form in forms {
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
            case .espresso: (eaves, half) = (9.5, 3.7)
            case .produce: (eaves, half) = (6.5, 3.7)
            case .books: (eaves, half) = (12.5, 3.7)
            // Upper face of the first full-width setback slab, in local metres.
            case .courts: (eaves, half) = (21.74, 3.5)
            case .exchange: (eaves, half) = (9.74, 3.5)
            case .lantern: (eaves, half) = (18.74, 3.5)
            case .spire: (eaves, half) = (24.74, 3.5)
            case .terraces, .twins: (eaves, half) = (12.74, 3.5)
            case .solar: (eaves, half) = (3, 3.25)
            case .garden, .pair: (eaves, half) = (6, 3.8)
            case .flats: (eaves, half) = (12, 3.8)
            case .walkup: (eaves, half) = (9, 4.2)
            case .balconyFlats: (eaves, half) = (15, 4.2)
            case .office: (eaves, half) = (21, 4.2)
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
                if information && form != .pair {
                    if heights.allSatisfy({ abs($0 - eaves - (towers ? 0 : 0.20)) < 0.001 }) { roofIndices += triangle }
                    continue
                }
                // Flat blocks have a 24 cm roof slab. Count its top, never the ceiling.
                if form == .office || form == .balconyFlats {
                    if heights.allSatisfy({ abs($0 - eaves - 0.24) < 0.001 }) { roofIndices += triangle }
                    continue
                }
                if let low = heights.min(), let high = heights.max(), low >= eaves - 0.001, high > low + 1 {
                    roofIndices += triangle
                }
            }
            let roof = FieldSurface.Mask(vertices: roofVertices, indices: roofIndices)
            let depth: Float = towers ? 2.8 : blocks ? 3 : 2.6
            let interior = [SIMD2(-half, -depth), SIMD2(half, -depth), SIMD2(half, depth), SIMD2(-half, depth)]
                .map { $0 / metres }
            guard roof.coversFootprint(interior) else {
                throw SnapshotError.write("\(ticket) incomplete roof for \(form.rawValue)")
            }
            if form == .garden {
                var top: [UInt32] = []
                for offset in stride(from: 0, to: mesh.indexCount, by: 3) {
                    let face = [indices[offset], indices[offset + 1], indices[offset + 2]]
                    if face.allSatisfy({ abs(vertices[Int($0)].position.y - 8.97) < 0.001 }) { top += face }
                }
                let room: [SIMD2<Float>] = [SIMD2(-3.52, -2.53), SIMD2(0.88, -2.53),
                                            SIMD2(0.88, 1.13), SIMD2(-3.52, 1.13)]
                guard FieldSurface.Mask(vertices: roofVertices, indices: top).coversFootprint(room.map { $0 / metres })
                else { throw SnapshotError.write("INF-03 incomplete garden penthouse roof") }
            }
            if shops || blocks || towers {
                // Local metres. Test the level pavement and the walkable volume
                // above it using triangles from the submitted building mesh.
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
                if form.isInformationShop {
                    let lane: [SIMD2<Float>] = [SIMD2(-3.98, 3.79), SIMD2(3.98, 3.79),
                                                SIMD2(3.98, 4.79), SIMD2(-3.98, 4.79)]
                    let strip = lane.map { $0 / metres }
                    guard paving.coversFootprint(strip), !blocked.intersectsFootprint(strip) else {
                        throw SnapshotError.write("INF-04 obstructed pavement across \(form.rawValue)")
                    }
                }
                for x in form.doors {
                    let start: Float = towers ? 2.97 : blocks ? 3.18 : 2.77
                    let end: Float = towers ? 4.19 : form.isInformationShop ? 4.79 : (blocks ? 4.29 : 4.39)
                    let lane = [SIMD2(x - 0.55, start), SIMD2(x + 0.55, start),
                                SIMD2(x + 0.55, end), SIMD2(x - 0.55, end)].map { $0 / metres }
                    guard paving.coversFootprint(lane), !blocked.intersectsFootprint(lane) else {
                        throw SnapshotError.write("\(ticket) missing or obstructed pavement at \(form.rawValue) \(x)")
                    }
                }
            }
            for index in homes {
                let model = submitted[index].instance.model
                let outline = footprints[index]
                let bottom = (model * SIMD4(0, base, 0, 1)).y
                let ground = scene.renderedTerrainHeight(at:)
                let thresholds = form.entranceClearance(bounds: bounds, model: model)
                if form == .office {
                    let lip = (outline[2] + outline[3]) * 0.5
                    let front = simd_normalize(NeolithicPeople.xz(model.columns.2))
                    guard ModernFrontage.facesRoad(lip, front, streets: surfaces[0], roads: scene.activityRoads) else {
                        throw SnapshotError.write("MOD-05 office faces away from road")
                    }
                }
                for gate in thresholds {
                    if information { gates.append(((gate[0] + gate[1]) * 0.5, model.columns.3.y + 0.04 / metres)) }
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
        if information {
            let paths = towers ? renderer.modernLayout.towerLinks : renderer.modernLayout.links.filter { $0.shop == shops }
            let pavement = FieldSurface.Mask(mesh: scene.classicalPavingMesh)
            guard paths.count == gates.count else { throw SnapshotError.write("\(ticket) missing paths") }
            for path in paths {
                guard let gate = gates.firstIndex(where: { simd_distance($0.point, path.walk.a) < 0.001 / metres }),
                      ModernNeighbourhood.connected(path, streets: surfaces[0], paving: pavement),
                      !scene.riverField.intersectsFootprint(path.patch.outline),
                      !scene.riverBankFootprint.intersectsFootprint(path.patch.outline)
                else { throw SnapshotError.write("\(ticket) disconnected or wet front path") }
                if shops || towers {
                    let forward = simd_normalize(path.walk.b - path.walk.a)
                    for offset: Float in [-0.4, 0, 0.4] {
                        let point = path.walk.a + (path.side * offset + forward * 0.002) / metres
                        guard let y = pavement.height(at: point), abs(y - gates[gate].level) <= 0.002 / metres else {
                            throw SnapshotError.write("\(ticket) pavement step at \(point) exceeds 2 mm")
                        }
                    }
                }
                gates.remove(at: gate)
            }
            print("PASS \(ticket) \(paths.count) entrances connected to submitted streets")
        }
    }
}
