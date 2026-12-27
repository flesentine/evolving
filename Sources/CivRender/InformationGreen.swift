import simd

/// Information Age pedestrian links and planted squares. Local dimensions in metres.
enum InformationGreen {
    typealias Point = SIMD2<Float>
    typealias Walk = BronzeLayout.Walk
    typealias Layout = ModernNeighbourhood.Layout
    static let metres = RiverGraph.metresPerUnit
    static let stone = SIMD3<Float>(0.67, 0.63, 0.54)

    struct Garden {
        let walk: Walk
        let outline: [Point]
        let compact: Bool
    }

    static func connected(_ walk: Walk, streets: FieldSurface.Mask, surface: FieldSurface.Mask) -> Bool {
        let axis = simd_normalize(walk.b - walk.a)
        let side = Point(-axis.y, axis.x)
        return [Float(-0.55), 0, 0.55].allSatisfy { x in
            let offset = side * (x / metres)
            return streets.covers(walk.a + offset) &&
                ClassicalPaving.connected(Walk(a: walk.a + offset, b: walk.b + offset), on: [surface, streets])
        }
    }

    static func plan(_ geometry: inout CityBuilder.Geometry, scene: WorldScene, site: inout BronzeLayout.Site,
                     layout: inout Layout, clearance: inout FieldSurface.Mask,
                     paving: inout ClassicalPaving.MeshData) {
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        func reserve(_ outline: [Point], _ mesh: ClassicalPaving.MeshData) {
            site.solid.insertFootprint(outline)
            clearance.insertFootprint(outline)
            layout.greenPaving.append(mesh)
        }

        let buildings = geometry.buildings.keys.sorted().flatMap { path in
            geometry.buildings[path, default: []].map { NeolithicPeople.xz($0.model.columns.3) }
        }
        // Reserve large, open sites before infilling tighter street edges.
        for compact in [false, true] {
            for line in geometry.streetLines {
                guard let a = line.points.first, let b = line.points.last else { continue }
                let length = simd_distance(a, b) * metres
                guard length >= 8 else { continue }
                let along = simd_normalize(b - a)
                search: for sign: Float in [1, -1] {
                    let out = Point(-along.y, along.x) * sign
                    for distance in stride(from: Float(4), through: length - 4, by: 2) {
                        let kerb = a + along * (distance / metres) + out * (line.width * 0.5)
                        func point(_ x: Float, _ z: Float) -> Point { kerb + (along * x + out * z) / metres }
                        guard streets.covers(point(0, -0.25)),
                              !layout.gardens.contains(where: { simd_distance($0.walk.a, kerb) < 24 / metres })
                        else { continue }
                        // Measure the actual built surroundings, including inherited buildings.
                        let dense = buildings.lazy.filter { simd_distance($0, kerb) < 35 / metres }.prefix(16).count == 16
                        if dense && !compact { continue }
                        let width: Float = compact ? 6 : 10
                        let depth: Float = compact ? 5 : 9
                        let half = width / 2
                        let outline = [point(-half, 0.02), point(half, 0.02), point(half, depth), point(-half, depth)]
                        guard !streets.intersectsFootprint(outline), site.clear(outline, margin: 0.5 / metres) else { continue }
                        let heights = BronzeHome.foundationSamples(outline).map(site.ground)
                        guard let lo = heights.min(), let hi = heights.max(), hi - lo < depth * 0.09 / metres else { continue }
                        let walk = Walk(a: point(0, -0.25), b: point(0, depth - 0.8))
                        guard site.clear(walk.outline, margin: 0.4 / metres) else { continue }
                        let patches = [
                            ModernNeighbourhood.strip(walk.a, point(0, depth), side: along, width: 1.6, colour: stone),
                            ModernNeighbourhood.strip(point(-half, depth - 0.8), point(half, depth - 0.8),
                                                      side: out, width: 1.6, colour: stone),
                            ModernNeighbourhood.strip(point(0, 0.01), point(0, depth), side: along, width: width,
                                                      colour: SIMD3(0.29, 0.53, 0.19), material: .dirt)
                        ]
                        let mesh = ClassicalPaving.drape(patches, scene: scene, streets: streets)
                        let surface = mesh.mask
                        guard surface.coversFootprint(outline), connected(walk, streets: streets, surface: surface) else { continue }
                        reserve(outline, mesh)
                        layout.gardens.append(Garden(walk: walk, outline: outline, compact: compact))
                        furnish(&geometry, site: site, layout: &layout, surface: surface, compact: compact,
                                depth: depth, along: along, out: out, sign: sign, point: point)
                        break search
                    }
                }
            }
        }
        // Only bridge a clear gap between two existing asphalt faces. A street
        // stopping at water, a building or an empty field remains a dead end.
        for line in geometry.streetLines {
            guard let a = line.points.first, let b = line.points.last,
                  simd_distance(a, b) > 2 / metres else { continue }
            for (from, end) in [(a, b), (b, a)] {
                let axis = simd_normalize(end - from)
                let side = Point(-axis.y, axis.x)
                let start = end - axis * (0.3 / metres)
                guard streets.covers(start), !streets.covers(end + axis * (0.5 / metres)) else { continue }
                for step in 2...36 {
                    let finish = end + axis * (Float(step) * 0.5 / metres)
                    guard streets.covers(finish) else { continue }
                    let walk = Walk(a: start, b: finish)
                    let patch = ModernNeighbourhood.strip(start, finish, side: side, width: 1.6, colour: stone)
                    guard site.walkable(walk), site.clear(patch.outline, margin: 0.4 / metres) else { break }
                    let mesh = ClassicalPaving.drape([patch], scene: scene, streets: streets)
                    guard !mesh.indices.isEmpty, connected(walk, streets: streets, surface: mesh.mask) else { break }
                    reserve(patch.outline, mesh)
                    layout.shortcuts.append(walk)
                    break
                }
            }
        }

        paving.append(layout.greenPaving)
        ModernNeighbourhood.footways(geometry, scene: scene, site: site, layout: &layout,
                                     clearance: &clearance, paving: &paving)
    }

    private static func furnish(_ geometry: inout CityBuilder.Geometry, site: BronzeLayout.Site,
                                layout: inout Layout, surface: FieldSurface.Mask, compact: Bool,
                                depth: Float, along: Point, out: Point, sign: Float,
                                point: (Float, Float) -> Point) {
        // Furniture sits outside the central lane, facing the street.
        // Use two independently grounded supports on the cross path.
        let seatX: Float = compact ? -1.86 : -2.95
        let seatZ = depth - 0.43
        func ground(_ x: Float, _ z: Float) -> Float {
            let p = point(x, z)
            return surface.height(at: p) ?? site.ground(p)
        }
        func box(_ x: Float, _ z: Float, _ y: Float, _ size: SIMD3<Float>, _ rgb: SIMD3<Float>) {
            let p = point(x, z)
            let axis = along * (size.x / metres)
            let normal = out * (size.z * sign / metres)
            let model = simd_float4x4(columns: (
                SIMD4(axis.x, 0, axis.y, 0), SIMD4(0, size.y / metres, 0, 0),
                SIMD4(normal.x, 0, normal.y, 0), SIMD4(p.x, y, p.y, 1)))
            geometry.boxes.append(InstanceData(model: model, color: SIMD4(rgb, 0)))
        }
        let top = ground(seatX, seatZ) + 0.46 / metres
        let oak = SIMD3<Float>(0.57, 0.30, 0.12)
        for dx: Float in [-0.55, 0.55] {
            let bottom = ground(seatX + dx, seatZ) - 0.08 / metres
            box(seatX + dx, seatZ, (top + bottom) / 2,
                SIMD3(0.12, (top - bottom) * metres, 0.4), SIMD3(repeating: 0.13))
        }
        box(seatX, seatZ, top, SIMD3(1.64, 0.11, 0.48), oak)
        box(seatX, seatZ + 0.22, top + 0.21 / metres, SIMD3(1.64, 0.48, 0.08), oak * 0.83)
        layout.benches.append(translation(SIMD3(point(seatX, seatZ).x, top + 0.055 / metres,
                                               point(seatX, seatZ).y))
            * rotationY(atan2(-out.x, -out.y)) * scaleMatrix(SIMD3(repeating: 1 / metres)))
        for side: Float in [-1, 1] {
            let bed = side * (compact ? 1.9 : 2.96)
            let base = ground(bed, 0.51)
            let span: Float = compact ? 1.64 : 3
            box(bed, 0.51, base + 0.095 / metres, SIMD3(span, 0.52, 0.55), SIMD3(0.52, 0.39, 0.26))
            for j in -2...2 {
                let x = bed + Float(j) * span * 0.18
                box(x, 0.51, base + 0.43 / metres, SIMD3(span * 0.18, 0.23, 0.45), SIMD3(0.15, 0.32, 0.07))
                box(x, 0.51, base + 0.57 / metres, SIMD3(0.21, 0.1, 0.25),
                    j.isMultiple(of: 2) ? SIMD3(0.94, 0.63, 0.14) : SIMD3(0.77, 0.22, 0.24))
            }
            for z: Float in compact ? [1.8] : [1.95, 5.5] {
                let root = point(side * (compact ? 1.9 : 2.96), z)
                let size = SIMD3<Float>(compact ? 2.3 : 3.8, compact ? 3.4 : 5.2, compact ? 2.3 : 3.8)
                let model = translation(SIMD3(root.x, site.ground(root), root.y)) * scaleMatrix(size / metres)
                let colour = side > 0 ? SIMD4<Float>(1, 1, 0.87, 0) : SIMD4<Float>(0.66, 0.85, 1.12, 0)
                // Tag the planted canopy for seasonal leaves in the scene shader.
                layout.trees.append(InstanceData(model: model, color: colour, material: SIMD4(0,3,0,0)))
            }
        }
    }
}
