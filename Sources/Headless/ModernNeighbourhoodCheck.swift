import simd

enum ModernNeighbourhoodCheck {
    static func run(_ renderer: Renderer) throws {
        let scene = renderer.scene
        let layout = renderer.modernLayout
        let metres = RiverGraph.metresPerUnit
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        let paving = FieldSurface.Mask(mesh: scene.classicalPavingMesh)
        let buildings = renderer.submittedBuildings()
        var gates: [SIMD2<Float>] = []
        for entry in buildings {
            guard let form = ModernFrontage.allCases.first(where: { $0.path == entry.path }) else { continue }
            let bounds = RiverPlacement.authoredBounds(form.path)
            for gate in form.entranceClearance(bounds: bounds, model: entry.instance.model) {
                gates.append((gate[0] + gate[1]) * 0.5)
            }
        }
        let drives = layout.links.filter { $0.width > 2 }
        print("MOD-06 counts: \(gates.count) gates, \(drives.count) drives, \(layout.parks.count) parks, \(layout.bays.count) bays")
        guard !gates.isEmpty, gates.count == layout.links.count else {
            throw SnapshotError.write("MOD-06 approach count differs from submitted entrances")
        }
        for link in layout.links {
            guard let gate = gates.firstIndex(where: { simd_distance($0, link.walk.a) < 0.001 / metres }),
                  ModernNeighbourhood.connected(link, streets: streets, paving: paving),
                  !scene.riverField.intersectsFootprint(link.patch.outline),
                  !scene.riverBankFootprint.intersectsFootprint(link.patch.outline) else {
                throw SnapshotError.write("MOD-06 disconnected entrance at \(link.walk.a)")
            }
            gates.remove(at: gate)
        }
        guard !layout.pavement.indices.isEmpty else { throw SnapshotError.write("MOD-06 missing footways") }
        for i in stride(from: 0, to: layout.pavement.indices.count, by: 3) {
            let triangle = (0..<3).map { j -> SIMD2<Float> in
                let v = layout.pavement.vertices[Int(layout.pavement.indices[i + j])].position
                return SIMD2(v.x, v.z)
            }
            let centre = (triangle[0] + triangle[1] + triangle[2]) / 3
            if abs(RiverPolygon.area(triangle.map { Vertex(position: SIMD3($0.x, 0, $0.y), normal: .zero, rgb: .zero) })) > RiverPolygon.areaEpsilon {
                guard paving.covers(centre), !scene.riverField.intersectsFootprint(triangle) else {
                    throw SnapshotError.write("MOD-06 missing or wet pavement at \(centre)")
                }
            }
        }
        guard let drive = drives.first, let park = layout.parks.first, let bay = layout.bays.first else {
            throw SnapshotError.write("MOD-06 missing driveway, park or parking bay")
        }
        for patch in layout.bays + layout.parks {
            let p = patch.outline
            let start = (p[0] + p[1]) * 0.5
            let direction = simd_normalize(p[3] - p[0])
            guard paving.coversFootprint(p),
                  streets.covers(start - direction * (0.13 / metres)),
                  !scene.riverField.intersectsFootprint(p), !scene.riverBankFootprint.intersectsFootprint(p) else {
                throw SnapshotError.write("MOD-06 incomplete or wet roadside site at \(start)")
            }
        }
        guard let mesh = scene.streetMesh, let buffer = mesh.indexBuffer else {
            throw SnapshotError.write("MOD-06 missing street mesh")
        }
        let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let indices = buffer.contents().assumingMemoryBound(to: UInt32.self)
        var worst: Float = 0
        for offset in stride(from: 0, to: mesh.indexCount, by: 3) {
            let points = (0..<3).map { vertices[Int(indices[offset + $0])].position }
            let outline = points.map { SIMD2($0.x, $0.z) }
            guard !scene.riverField.intersectsFootprint(outline) else {
                throw SnapshotError.write("MOD-06 street crosses water at \(outline[0])")
            }
            for p in points {
                let ground = scene.renderedTerrainHeight(at: SIMD2(p.x, p.z))
                worst = max(worst, abs(p.y - ground - FieldSurface.cropLift) * metres)
            }
        }
        guard worst < 0.025 else { throw SnapshotError.write("MOD-06 street grade error \(worst) m") }
        for (name, patch) in [("drive", drive.patch), ("park", park), ("bay", bay)] {
            let p = (patch.outline[0] + patch.outline[2]) * 0.5
            let front = simd_normalize(patch.outline[0] - patch.outline[3])
            print("MOD-06 \(name) \(p.x) \(scene.renderedTerrainHeight(at: p)) \(p.y) \(front.x) \(front.y)")
        }
        print("PASS MOD-06 \(layout.links.count) connected entrances, dry streets, max grade error \(worst) m")
    }
}
