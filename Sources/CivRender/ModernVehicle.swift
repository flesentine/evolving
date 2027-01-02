import simd

/// Authored in metres, +Z towards the bonnet, tyre contacts on Y = 0.
enum ModernVehicle: String, CaseIterable {
    case saloon, minibus, bicycle, lorry, estate
    var path: String { "variants/modern-" + rawValue }

    // Half track and half wheelbase in metres, matching author_modern_vehicles.py.
    var axles: SIMD2<Float> {
        switch self {
        case .saloon: return SIMD2(0.77, 1.28)
        case .estate: return SIMD2(0.77, 1.37)
        case .minibus: return SIMD2(0.87, 1.62)
        case .lorry: return SIMD2(0.84, 1.52)
        case .bicycle: return SIMD2(0, 0.55)
        }
    }

    static func park(in geometry: inout CityBuilder.Geometry, lot: FieldSurface.GroundPatch,
                     paving: FieldSurface.Mask, index: Int) {
        // Stable bay order, with spare kerb space and more cars than service vehicles.
        let mix: [Self?] = [.saloon, .minibus, .bicycle, .lorry, .estate, nil, .saloon, .estate, nil]
        guard let kind = mix[index % mix.count] else { return }
        let metres = RiverGraph.metresPerUnit
        let forward = lot.across * (index.isMultiple(of: 2) ? 1 : -1)
        let side = SIMD2(forward.y, -forward.x)
        let inward = simd_normalize(lot.outline[3] - lot.outline[0])
        let p = lot.centre + inward * (1.24 / metres)
        let a = kind.axles
        guard let model = parkedModel(at: p, side: side, forward: forward, axles: a, paving: paving) else { return }
        geometry.buildings[kind.path, default: []].append(
            InstanceData(model: model, color: SIMD4(1, 1, 1, 0), material: SIMD4(9, 0, 0, 0)))
    }

    // Fit a rigid tangent frame to the actual draped bay. Use a short
    // transverse sample for the bicycle, whose two contacts are collinear.
    static func parkedModel(at p: SIMD2<Float>, side: SIMD2<Float>, forward: SIMD2<Float>,
                            axles a: SIMD2<Float>, paving: FieldSurface.Mask) -> simd_float4x4? {
        fittedModel(at: p, side: side, forward: forward, axles: a, height: paving.height(at:))
    }

    static func fittedModel(at p: SIMD2<Float>, side: SIMD2<Float>, forward: SIMD2<Float>,
                            axles a: SIMD2<Float>, height: (SIMD2<Float>) -> Float?) -> simd_float4x4? {
        let metres = RiverGraph.metresPerUnit
        let x = side * (max(a.x, 0.22) / metres)
        let z = forward * (a.y / metres)
        guard let fl = height(p + z - x), let fr = height(p + z + x),
              let bl = height(p - z - x), let br = height(p - z + x) else { return nil }
        let right = simd_normalize(SIMD3(x.x, ((fr - fl) + (br - bl)) / 4, x.y))
        let up = simd_normalize(simd_cross(SIMD3(z.x, ((fl - bl) + (fr - br)) / 4, z.y), right))
        let front = simd_cross(right, up)
        let model = simd_float4x4(columns: (
            SIMD4(right / metres, 0), SIMD4(up / metres, 0), SIMD4(front / metres, 0),
            SIMD4(p.x, (fl + fr + bl + br) / 4, p.y, 1)))
        for dx in [-a.x, a.x] {
            for dz in [-a.y, a.y] {
                let tyre = model * SIMD4(dx, 0, dz, 1)
                guard let h = height(SIMD2(tyre.x, tyre.z)),
                      abs(h - tyre.y) * metres < 0.025 else { return nil }
            }
        }
        return model
    }
}
