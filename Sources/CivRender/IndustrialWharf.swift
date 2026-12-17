import simd

/// A hand-operated jib over the outer starboard pile. Local dimensions in metres.
/// The suspended block stays inside the reserved gap before the berth.
enum IndustrialWharf {
    static func crane(_ survey: ClassicalWaterfront.Survey) -> [InstanceData] {
        let metres = RiverGraph.metresPerUnit
        let axis = survey.shore.outward
        let origin = survey.tip + (survey.shore.side * (1.45 * 0.78) - axis * 0.5) / metres
        let frame = translation(SIMD3(origin.x, survey.deck, origin.y))
            * rotationY(atan2(axis.x, axis.y)) * scaleMatrix(SIMD3(repeating: 1 / metres))
        let iron = SIMD3<Float>(0.16, 0.19, 0.20)
        let brass = SIMD3<Float>(0.71, 0.47, 0.20)
        var parts: [InstanceData] = []
        func beam(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ width: Float, _ colour: SIMD3<Float>) {
            let y = simd_normalize(b - a)
            let x = simd_normalize(simd_cross(y, SIMD3<Float>(0, 0, 1)))
            let basis = simd_float4x4(columns: (SIMD4(x * width, 0), SIMD4(b - a, 0),
                                                SIMD4(simd_cross(x, y) * width, 0), SIMD4((a + b) * 0.5, 1)))
            parts.append(InstanceData(model: frame * basis, color: SIMD4(colour, 0)))
        }
        let head = SIMD3<Float>(-0.85, 3.9, 1.95)
        beam(.zero, SIMD3(0, 0.52, 0), 0.52, iron)
        beam(SIMD3(0, 0.5, 0), SIMD3(0, 4.6, 0), 0.23, iron)
        beam(SIMD3(0, 1.6, 0), head, 0.18, iron)
        beam(SIMD3(0, 4.5, 0), head, 0.07, iron)
        beam(SIMD3(0, 1.04, 0), SIMD3(0, 1.38, 0), 0.43, brass)
        beam(head, SIMD3(head.x, 1.76, head.z), 0.045, iron)
        beam(SIMD3(head.x, 1.78, head.z), SIMD3(head.x, 1.43, head.z), 0.24, brass)
        return parts
    }
}
