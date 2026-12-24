import Foundation
import simd

/// A single opt-in shopfront for the saved Harimfell transition. All local
/// dimensions are metres. The root converts the complete model to world units.
struct InformationReference {
    typealias P = SIMD2<Float>
    typealias V = SIMD3<Float>
    static let m = RiverGraph.metresPerUnit

    static let path = "variants/information-reference-cafe"
    static var enabled: Bool {
        let env = ProcessInfo.processInfo.environment
        return env["EVOLVING_DEV"] == "1" && env["EVOLVING_INF01"] == "1"
    }

    static func applies(seed: UInt64, year: Float) -> Bool {
        seed == 7 && year == 8610 && enabled
    }

    let building: InstanceData
    let footprint: [P]
    let contacts: [P]
    let parts: [InstanceData]

    func contains(_ point: P) -> Bool {
        let displacement = point - Self.location
        let right = simd_normalize(footprint[1] - footprint[0])
        let front = P(-right.y, right.x)
        let limit = (4.2 + 0.25) / Self.m  // half slab plus pedestrian clearance in metres
        return abs(simd_dot(displacement, right)) <= limit && abs(simd_dot(displacement, front)) <= limit
    }

    // Surveyed west block, 30 m from the Harimfell centre. The original
    // plots straddle the street intersections. Replace only the building
    // instances overlapping this parcel, and only if the full site fits.
    static let location = P(110.49982, -228.33514) / m

    static func plan(
        site: BronzeLayout.Site, streets: FieldSurface.Mask,
        geometry: inout CityBuilder.Geometry
    ) -> Self? {
        let p = location
        let front = simd_normalize(P(-0.19664235, 0.9804753))
        let right = P(front.y, -front.x)
        let contacts = [p + front * (5.4 / m), p - right * (5.4 / m)]
        let area = ModernStreet.rectangle(p, along: right, length: 8.4, width: 8.4)
        var block = geometry
        for path in block.buildings.keys.sorted()
        where path.hasPrefix("variants/information-") || path.hasPrefix("variants/modern-") {
            let bounds = RiverPlacement.authoredBounds(path)
            block.buildings[path]?.removeAll {
                RiverPlacement.rectanglesOverlap(area, RiverPlacement.transformed(bounds, by: $0.model))
            }
        }
        // Keep this a one-block fixture if the default layout changes.
        let before = geometry.buildings.values.reduce(0) { $0 + $1.count }
        let after = block.buildings.values.reduce(0) { $0 + $1.count }
        guard before - after <= 4 else { return nil }
        var reserved = site
        ClassicalPaving.reserve(block, in: &reserved)
        let samples = BronzeHome.foundationSamples(area)
        let levels = samples.map(site.ground)
        guard contacts.allSatisfy(streets.covers), reserved.clear(area, margin: 1 / m),
            samples.allSatisfy(site.dry), let high = levels.max(), let low = levels.min(),
            high - low < 0.65 / m
        else { return nil }
        let centre = V(p.x, high, p.y)
        let root =
            translation(centre) * rotationY(atan2(front.x, front.y))
            * scaleMatrix(V(repeating: 1 / m))
        // The slab follows terrain. The Blender shell seats on its top at local y = 0.
        guard let bounds = try? CivMesh.bounds(named: path + ".civmesh"),
            abs(bounds.min.y) <= 0.001, // one millimetre in authored metres
            max(abs(bounds.min.x), abs(bounds.max.x), abs(bounds.min.z), abs(bounds.max.z)) <= 4.2
        else { return nil }
        let building = InstanceData(model: root, color: SIMD4(1, 1, 1, 0), material: SIMD4(9, 0, 0, 0))
        geometry.buildings = block.buildings
        geometry.buildings[path, default: []].append(building)
        return Self(
            building: building, footprint: area, contacts: contacts,
            parts: model(root, depth: (high - low) * m + 0.2))
    }

    private static let cream = V(0.91, 0.83, 0.65), wood = V(0.64, 0.29, 0.105)
    private static let steel = V(0.055, 0.09, 0.12)
    private static let teal = V(0.02, 0.37, 0.34), leaf = V(0.17, 0.42, 0.10)
    private static let clay = V(0.68, 0.20, 0.09), gold = V(1, 0.57, 0.06)
    private typealias Figure = ModernLeisure.Figure

    private static func model(_ root: simd_float4x4, depth: Float) -> [InstanceData] {
        var f = Figure(root: root)
        // A continuous plinth supports both the shop and its outdoor tables.
        f.box(V(0, -depth / 2, 0), V(8.4, depth, 8.4), V(0.62, 0.57, 0.48))
        // Menu and handles on the authored shopfront.
        f.box(V(-1.87, 1.38, 1.03), V(0.78, 1.02, 0.08), wood)
        f.box(V(-1.87, 1.38, 1.08), V(0.7, 0.92, 0.04), steel)
        for i in 0..<5 {
            f.box(V(-1.9, 1.68 - Float(i) * 0.15, 1.11), V(i == 0 ? 0.49 : 0.35, 0.038, 0.02), cream)
        }
        for x: Float in [-2.85, -0.89] {
            f.box(V(x, 1.03, 1.03), V(0.04, 0.5, 0.07), cream)
        }
        // Sloped canvas, striped valance and projecting cup sign.
        for i in 0..<15 {
            let x = -2.43 + Float(i) * 0.38
            let colour = i % 3 == 2 ? cream : teal
            f.box(V(x, 2.67, 1.71), V(0.38, 0.09, 1.66), colour, 0.24)
            f.box(V(x, 2.38, 2.49), V(0.38, 0.19, 0.08), colour)
        }
        f.box(V(3.68, 2.95, 0.85), V(0.96, 0.08, 0.08), steel)
        f.box(V(3.74, 2.46, 0.85), V(0.79, 0.82, 0.13), teal)
        f.box(V(3.69, 2.44, 0.93), V(0.35, 0.23, 0.06), cream)
        f.box(V(3.9, 2.46, 0.93), V(0.14, 0.12, 0.04), cream)
        f.box(V(3.72, 2.27, 0.93), V(0.55, 0.045, 0.05), cream)
        // Balcony and roof planters share the terrace palette.
        for y: Float in [3.3, 6.3] {
            let x: Float = y < 5 ? -1.73 : 2.48
            f.box(V(x, y + 0.28, 1.55), V(1.32, 0.36, 0.48), steel)
            f.box(V(x, y + 0.61, 1.55), V(1.23, 0.4, 0.42), leaf)
        }
        f.box(V(0, 9.69, 1.62), V(7.6, 0.38, 0.72), wood)
        f.box(V(0, 9.99, 1.62), V(7.49, 0.35, 0.65), leaf)
        terrace(&f)
        return f.parts + patrons(root)
    }

    private static func terrace(_ f: inout Figure) {
        for x: Float in [-1.92, 1.71] {
            f.box(V(x, 0.38, 3.02), V(0.09, 0.76, 0.09), steel)
            f.box(V(x, 0.76, 3.02), V(0.8, 0.07, 0.74), wood)
            f.box(V(x, 0.87, 3.02), V(0.13, 0.15, 0.13), cream)
            f.box(V(x, 0.948, 3.02), V(0.10, 0.009, 0.10), V(0.14, 0.06, 0.02))
            for side: Float in [-1, 1] {
                let seat = x + side * 0.72
                f.box(V(seat, 0.45, 3.02), V(0.44, 0.07, 0.46), gold)
                f.box(V(seat + side * 0.2, 0.68, 3.02), V(0.065, 0.44, 0.46), gold)
                for dx: Float in [-0.16, 0.16] {
                    for dz: Float in [-0.17, 0.17] {
                        f.box(V(seat + dx, 0.22, 3.02 + dz), V(0.045, 0.44, 0.045), steel)
                    }
                }
            }
        }
        for x: Float in [-3.67, 3.64] {
            f.box(V(x, 0.26, 3.37), V(0.84, 0.52, 1.46), clay)
            f.box(V(x, 0.65, 3.37), V(0.78, 0.41, 1.36), leaf)
            for z: Float in [2.91, 3.3, 3.82] {
                f.box(V(x, 0.89, z), V(0.18, 0.11, 0.19), gold)
            }
        }
        f.box(V(-3.67, 1.38, 3.44), V(0.14, 2, 0.14), wood)
        f.box(V(-3.67, 2.63, 3.44), V(0.94, 1.16, 1.32), leaf)
        f.box(V(-3.38, 2.73, 3.14), V(0.73, 0.92, 0.97), V(0.26, 0.49, 0.08))
        f.box(V(-3.55, 3.19, 3.29), V(0.81, 0.69, 0.98), V(0.36, 0.57, 0.11))
    }

    private static func patrons(_ root: simd_float4x4) -> [InstanceData] {
        // Seated diner and a walking customer in the clear central aisle.
        let jeans = ModernLeisure.denim
        let skin = ModernLeisure.skin
        var guest = Figure(root: root * translation(V(2.43, 0.49, 3.02)) * rotationY(-.pi / 2))
        guest.box(V(0, 0.28, 0), V(0.4, 0.56, 0.24), teal)
        guest.face(V(0, 0.69, 0.02), helmet: false)
        var visitor = Figure(root: root * translation(V(0, 0, 2.11)) * rotationY(.pi - 0.16))
        visitor.box(V(0, 1.15, 0), V(0.42, 0.62, 0.26), clay)
        visitor.face(V(0, 1.59, 0.02), helmet: false)
        visitor.box(V(0, 1.19, -0.18), V(0.32, 0.4, 0.17), jeans)
        for s: Float in [-1, 1] {
            let x = s * 0.108
            guest.bar(V(x, 0.08, 0), V(x, 0.08, 0.42), 0.14, jeans)
            guest.bar(V(x, 0.08, 0.42), V(x, -0.41, 0.43), 0.13, jeans)
            guest.box(V(x, -0.44, 0.5), V(0.14, 0.10, 0.23), steel)
            guest.bar(V(2 * x, 0.49, 0), V(2 * x, 0.32, 0.24), 0.12, teal)
            guest.bar(V(2 * x, 0.32, 0.24), V(x, 0.37, 0.54), 0.1, skin)
            visitor.bar(V(x, 0.89, 0), V(x, 0.1, s * 0.22), 0.15, jeans)
            visitor.box(V(x, 0.07, s * 0.22 + 0.035), V(0.16, 0.14, 0.27), cream)
            visitor.bar(V(2 * x, 1.39, 0), V(2.25 * x, 1.03, -s * 0.15), 0.12, clay)
            visitor.bar(V(2.25 * x, 1.03, -s * 0.15), V(2 * x, 0.78, 0.09 - s * 0.22), 0.10, skin)
        }
        return guest.parts + visitor.parts
    }
}
