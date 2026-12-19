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
        try checkThinFace()
        try checkFootways(layout.pavement, scene: scene)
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

    // Clipped faces can be narrower than one Float step at their centroid.
    // Count exact indexed positions, including grade, winding and multiplicity.
    private struct Faces {
        var counts: [[SIMD3<Float>]: Int] = [:]

        mutating func take(_ face: [SIMD3<Float>]) -> Bool {
            guard let n = counts[face], n > 0 else { return false }
            counts[face] = n - 1
            return true
        }
    }

    private static func checkFootways(_ planned: ClassicalPaving.MeshData, scene: WorldScene) throws {
        guard !planned.indices.isEmpty, let mesh = scene.classicalPavingMesh, let buffer = mesh.indexBuffer else {
            throw SnapshotError.write("MOD-06 missing footways")
        }
        let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let indices = buffer.contents().assumingMemoryBound(to: UInt32.self)
        var submitted = Faces()
        for i in stride(from: 0, to: mesh.indexCount, by: 3) {
            let face = (0..<3).map { vertices[Int(indices[i + $0])].position }
            submitted.counts[face, default: 0] += 1
        }
        for i in stride(from: 0, to: planned.indices.count, by: 3) {
            let face = (0..<3).map { planned.vertices[Int(planned.indices[i + $0])] }
            guard submitted.take(face.map(\.position)) else {
                throw SnapshotError.write("MOD-06 missing or changed pavement face at \(face[0].position)")
            }
            guard RiverPolygon.area(face) < -RiverPolygon.areaEpsilon else {
                throw SnapshotError.write("MOD-06 degenerate or inverted pavement at \(face[0].position)")
            }
            let footprint = face.map { SIMD2($0.position.x, $0.position.z) }
            guard !scene.riverField.intersectsFootprint(footprint) else {
                throw SnapshotError.write("MOD-06 wet pavement at \(footprint[0])")
            }
        }
        print("MOD-06 matched \(planned.indices.count / 3) dry footway faces in paving buffers")
    }

    private static func checkThinFace() throws {
        // Seed 1, year 7800. XZ in world units, flattened for the matching test.
        let face: [SIMD3<Float>] = [SIMD3(0.17118338, 0, -0.007832885),
                                    SIMD3(0.17124788, 0, -0.007992517),
                                    SIMD3(0.17151158, 0, -0.0086451145)]
        var shifted = face
        shifted[1].y += 0.001 / RiverGraph.metresPerUnit // 1 mm
        var submitted = Faces(counts: [face: 1])
        guard !submitted.take(shifted), !submitted.take(Array(face.reversed())),
              submitted.take(face), !submitted.take(face) else {
            throw SnapshotError.write("MOD-06 thin pavement face matching failed")
        }
    }
}
