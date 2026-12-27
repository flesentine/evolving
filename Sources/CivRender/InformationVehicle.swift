import simd

/// Metres, +Z forward. Match the wheel centres in author_information_vehicles.py.
enum InformationVehicle: String, CaseIterable {
    case hatch, taxi, crossover, pickup, courier, shuttle
    var path: String { "variants/information-vehicle-" + rawValue }

    var axles: SIMD2<Float> {
        switch self {
        case .hatch: return SIMD2(0.75, 1.20)
        case .taxi: return SIMD2(0.80, 1.39)
        case .crossover: return SIMD2(0.83, 1.40)
        case .pickup: return SIMD2(0.86, 1.60)
        case .courier: return SIMD2(0.87, 1.60)
        case .shuttle: return SIMD2(0.90, 1.86)
        }
    }

    static func park(in geometry: inout CityBuilder.Geometry, scene: WorldScene, site: inout BronzeLayout.Site,
                     layout: inout ModernNeighbourhood.Layout, clearance: inout FieldSurface.Mask,
                     paving: inout ClassicalPaving.MeshData) {
        let m = RiverGraph.metresPerUnit
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        // Advance only after an accepted bay so failed sites cannot drop a type.
        let fleet: [Self] = [.hatch, .taxi, .crossover, .pickup, .courier, .shuttle,
                             .hatch, .crossover, .hatch, .taxi, .courier, .crossover]
        for line in geometry.streetLines {
            guard let a = line.points.first, let b = line.points.last else { continue }
            let length = simd_distance(a, b) * m
            guard length >= 8 else { continue }
            let along = simd_normalize(b - a)
            let index = layout.bays.count
            let kind = fleet[index % fleet.count]
            search: for sign: Float in [1, -1] {
                let out = SIMD2(-along.y, along.x) * sign
                for t in stride(from: Float(4), through: length - 4, by: 2) {
                    let edge = a + along * (t / m) + out * (line.width / 2)
                    let p = edge + out * (1.39 / m)
                    guard !layout.bays.contains(where: { simd_distance($0.centre, p) < 24 / m }) else { continue }
                    let lot = ModernNeighbourhood.strip(edge + out * (0.01 / m), edge + out * (2.8 / m),
                        side: along, width: 6.4, colour: SIMD3(0.23, 0.24, 0.25), material: .asphalt)
                    guard !streets.intersectsFootprint(lot.outline), site.clear(lot.outline, margin: 0.4 / m) else { continue }
                    guard streets.coversFootprint(ModernStreet.rectangle(edge - out * (0.15 / m), along: along,
                                                                      length: 6.3, width: 0.22)) else { continue }
                    var patches = [FieldSurface.GroundPatch]()
                    for end: Float in [-3.12, 3.12] {
                        let start = edge + along * (end / m)
                        patches.append(ModernNeighbourhood.strip(start, start + out * (2.75 / m), side: along,
                            width: 0.10, colour: SIMD3(0.90, 0.89, 0.8), material: .paint))
                    }
                    patches.append(ModernNeighbourhood.strip(edge - out * (0.1 / m), edge + out * (2.8 / m),
                        side: along, width: 6.4, colour: SIMD3(0.23, 0.24, 0.25), material: .asphalt))
                    let mesh = ClassicalPaving.drape(patches, scene: scene, streets: streets)
                    let surface = mesh.mask
                    let front = along * sign
                    guard surface.coversFootprint(lot.outline),
                          let model = ModernVehicle.parkedModel(at: p, side: SIMD2(front.y, -front.x),
                              forward: front, axles: kind.axles, paving: surface) else { continue }
                    // Check both edges of each 205 mm tyre on non-planar bays.
                    var supported = true
                    for x in [-kind.axles.x, kind.axles.x] {
                        for z in [-kind.axles.y, kind.axles.y] {
                            for dx: Float in [-0.1025, 0.1025] {
                                let tyre = model * SIMD4(x + dx, 0, z, 1)
                                guard let y = surface.height(at: SIMD2(tyre.x, tyre.z)),
                                      abs(y - tyre.y) <= 0.03 / m else { supported = false; continue }
                            }
                        }
                    }
                    guard supported else { continue }
                    geometry.buildings[kind.path, default: []].append(
                        InstanceData(model: model, color: SIMD4(1, 1, 1, 0), material: SIMD4(9, 0, 0, 0)))
                    layout.bays.append(lot)
                    site.solid.insertFootprint(lot.outline)
                    clearance.insertFootprint(lot.outline)
                    paving.append(mesh)
                    break search
                }
            }
        }
    }
}
