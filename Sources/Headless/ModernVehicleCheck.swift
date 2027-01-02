import simd

enum ModernVehicleCheck {
    static func run(_ renderer: Renderer, information: Bool = false) throws {
        let ticket = information ? "INF-08" : "MOD-08"
        let scene = renderer.scene
        let paving = FieldSurface.Mask(mesh: scene.classicalPavingMesh)
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        let metres = RiverGraph.metresPerUnit
        var occupied = Set<Int>()
        var worst: Float = 0
        let fleet = information ? InformationVehicle.allCases.map { ($0.rawValue, $0.path, $0.axles) }
                                : ModernVehicle.allCases.map { ($0.rawValue, $0.path, $0.axles) }
        for (kind, path, axles) in fleet {
            let instances = renderer.submittedHouseholdProps(path)
            guard let mesh = scene.buildingMeshes.first(where: { $0.path == path })?.mesh,
                  !instances.isEmpty else { throw SnapshotError.write("\(ticket) missing \(kind)") }
            let buffer = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
            let vertices = (0..<mesh.vertexCount).map { buffer[$0].position }
            let contacts = vertices.filter { abs($0.y) < 0.001 }
            for z in [-axles.y, axles.y] {
                for x in [-axles.x, axles.x] {
                    guard contacts.contains(where: { abs($0.z - z) < 0.002 && abs($0.x - x) < 0.13 }) else {
                        throw SnapshotError.write("\(ticket) missing tyre for \(kind)")
                    }
                }
            }
            for instance in instances {
                let m = instance.model
                let c = m.columns.3, f = m.columns.2
                let centre = SIMD2(c.x, c.z)
                let hull = RiverPlacement.transformed(RiverPlacement.authoredBounds(path), by: m)
                guard hull.count == 4, paving.coversFootprint(hull), !streets.intersectsFootprint(hull),
                      !scene.riverField.intersectsFootprint(hull), !scene.riverBankFootprint.intersectsFootprint(hull),
                      let id = renderer.modernLayout.bays.firstIndex(where: { bay in
                          let inward = simd_normalize(bay.outline[3] - bay.outline[0])
                          return hull.allSatisfy {
                              let d = ($0 - bay.centre) * metres
                              let length: Float = information ? 3.1 : 2.8
                              let width: Float = information ? 2.76 : 2.48
                              return abs(simd_dot(d, bay.across)) < length && (0...width).contains(simd_dot(d, inward))
                          }
                      }), occupied.insert(id).inserted else {
                    throw SnapshotError.write("\(ticket) outside reserved parking at \(centre)")
                }
                for v in contacts {
                    let p = m * SIMD4(v, 1)
                    guard let h = paving.height(at: SIMD2(p.x, p.z)) else {
                        throw SnapshotError.write("\(ticket) unsupported wheel")
                    }
                    worst = max(worst, abs(p.y - h) * metres)
                }
                print("\(ticket) \(kind) \(c.x) \(c.y) \(c.z) \(f.x * metres) \(f.z * metres)")
            }
        }
        guard worst <= 0.03 else { throw SnapshotError.write("\(ticket) wheel gap \(worst) m") }
        print("PASS \(ticket) \(occupied.count) vehicles, max tyre error \(worst) m")
    }
}
