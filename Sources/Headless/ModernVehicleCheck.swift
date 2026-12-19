import simd

enum ModernVehicleCheck {
    static func run(_ renderer: Renderer) throws {
        let scene = renderer.scene
        let paving = FieldSurface.Mask(mesh: scene.classicalPavingMesh)
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        let metres = RiverGraph.metresPerUnit
        var occupied = Set<Int>()
        var worst: Float = 0
        for kind in ModernVehicle.allCases {
            let instances = renderer.submittedHouseholdProps(kind.path)
            guard let mesh = scene.buildingMeshes.first(where: { $0.path == kind.path })?.mesh,
                  !instances.isEmpty else { throw SnapshotError.write("MOD-08 missing \(kind)") }
            let buffer = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
            let vertices = (0..<mesh.vertexCount).map { buffer[$0].position }
            let contacts = vertices.filter { abs($0.y) < 0.001 }
            for z in [-kind.axles.y, kind.axles.y] {
                for x in [-kind.axles.x, kind.axles.x] {
                    guard contacts.contains(where: { abs($0.z - z) < 0.002 && abs($0.x - x) < 0.13 }) else {
                        throw SnapshotError.write("MOD-08 missing tyre for \(kind)")
                    }
                }
            }
            for instance in instances {
                let m = instance.model
                let c = m.columns.3, f = m.columns.2
                let centre = SIMD2(c.x, c.z)
                let hull = RiverPlacement.transformed(RiverPlacement.authoredBounds(kind.path), by: m)
                guard hull.count == 4, paving.coversFootprint(hull), !streets.intersectsFootprint(hull),
                      !scene.riverField.intersectsFootprint(hull), !scene.riverBankFootprint.intersectsFootprint(hull),
                      let id = renderer.modernLayout.bays.firstIndex(where: { bay in
                          let inward = simd_normalize(bay.outline[3] - bay.outline[0])
                          return hull.allSatisfy {
                              let d = ($0 - bay.centre) * metres
                              return abs(simd_dot(d, bay.across)) < 2.8 && (0...2.48).contains(simd_dot(d, inward))
                          }
                      }), occupied.insert(id).inserted else {
                    throw SnapshotError.write("MOD-08 outside reserved parking at \(centre)")
                }
                for v in contacts {
                    let p = m * SIMD4(v, 1)
                    guard let h = paving.height(at: SIMD2(p.x, p.z)) else {
                        throw SnapshotError.write("MOD-08 unsupported wheel")
                    }
                    worst = max(worst, abs(p.y - h) * metres)
                }
                print("MOD-08 \(kind.rawValue) \(c.x) \(c.y) \(c.z) \(f.x * metres) \(f.z * metres)")
            }
        }
        guard worst <= 0.03 else { throw SnapshotError.write("MOD-08 wheel gap \(worst) m") }
        print("PASS MOD-08 \(occupied.count) vehicles, max tyre error \(worst) m")
    }
}
