import simd

enum ClassicalPaving {
    private static let metres = RiverGraph.metresPerUnit
    static let streetEndOverlapMetres: Float = 0.06
    private static let surface = Float(RoadSurface.romanStone.rawValue)

    struct MeshData {
        var vertices: [Vertex] = []
        var indices: [UInt32] = []

        mutating func append(_ other: Self) {
            let base = UInt32(vertices.count)
            vertices.append(contentsOf: other.vertices)
            indices.append(contentsOf: other.indices.map { base + $0 })
        }

        var mask: FieldSurface.Mask { FieldSurface.Mask(vertices: vertices, indices: indices) }
    }

    static func patch(_ outline: [SIMD2<Float>], centre: SIMD2<Float>, across: SIMD2<Float>,
                      colour: SIMD3<Float>) -> FieldSurface.GroundPatch {
        .init(outline: outline, colour: SIMD4(colour, surface), centre: centre, across: across)
    }

    static func path(_ walk: BronzeLayout.Walk) -> FieldSurface.GroundPatch {
        let d = simd_normalize(walk.b - walk.a)
        return patch(walk.outline, centre: walk.a, across: SIMD2(d.y, -d.x),
                     colour: SIMD3(0.66, 0.63, 0.55))
    }

    static func drape(_ patches: [FieldSurface.GroundPatch], scene: WorldScene, streets: FieldSurface.Mask,
                      reserved: FieldSurface.Mask = FieldSurface.Mask(), roads: FieldSurface.Mask? = nil) -> MeshData {
        let mesh = FieldSurface.drape(patches, scene: scene, roads: roads ?? scene.activityRoads,
                                     streets: streets, reserved: reserved, maximumSlope: 0.44, uvScale: 0.42)
        return MeshData(vertices: mesh.vertices, indices: mesh.indices)
    }

    static func streets(_ lines: [CityBuilder.StreetLine], colour: SIMD3<Float>, scene: WorldScene,
                        reserved: FieldSurface.Mask, material: RoadSurface) -> MeshData {
        let patches = lines.compactMap { line -> FieldSurface.GroundPatch? in
            guard line.points.count >= 2, let a = line.points.first, let b = line.points.last else { return nil }
            let delta = b - a
            let length = simd_length(delta)
            guard length > 0.20 / metres else { return nil }
            // Both Classical planners emit straight runs with intermediate probes.
            let d = delta / length
            let across = SIMD2(d.y, -d.x)
            let halfWidth = max(line.width * 0.5, 0.55 / metres)
            let side = across * halfWidth
            let join = d * (streetEndOverlapMetres / metres)
            return FieldSurface.GroundPatch(
                outline: [a - join - side, b + join - side, b + join + side, a - join + side],
                colour: SIMD4(colour, Float(material.rawValue)), centre: a, across: across,
                roadWidthMetres: material == .cobble ? 2 * halfWidth * metres : nil)
        }
        let mesh = FieldSurface.drapeStreetNetwork(patches, scene: scene, reserved: reserved,
                                                 maximumSlope: 0.44, uvScale: 0.42)
        return MeshData(vertices: mesh.vertices, indices: mesh.indices)
    }

    static func height(_ point: SIMD2<Float>, in masks: [FieldSurface.Mask]) -> Float? {
        masks.compactMap { $0.height(at: point) }.max()
    }

    /// Probe the actual upward faces on both sides of every join.
    static func connected(_ walk: BronzeLayout.Walk, on masks: [FieldSurface.Mask]) -> Bool {
        let samples = walk.samples(step: 0.18 / metres)
        let heights = samples.compactMap { height($0, in: masks) }
        guard heights.count == samples.count else { return false }
        return heights.indices.dropFirst().allSatisfy {
            let run = simd_distance(samples[$0 - 1], samples[$0])
            return abs(heights[$0] - heights[$0 - 1]) <= run * 0.46 + 0.035 / metres
        }
    }

    static func reserve(_ geometry: CityBuilder.Geometry, in site: inout BronzeLayout.Site) {
        for path in geometry.buildings.keys.sorted() {
            let bounds = RiverPlacement.authoredBounds(path)
            for instance in geometry.buildings[path, default: []] {
                site.solid.insertFootprint(RiverPlacement.transformed(bounds, by: instance.model))
            }
        }
        for (instances, bounds) in [(geometry.boxes, RiverPlacement.unitBoxBounds),
                                    (geometry.arches, RiverPlacement.bounds(Geometry.arch())),
                                    (geometry.cones, RiverPlacement.bounds(Geometry.cone())),
                                    (geometry.gables, RiverPlacement.bounds(Geometry.gable()))] {
            for instance in instances {
                site.solid.insertFootprint(RiverPlacement.transformed(bounds, by: instance.model))
            }
        }
    }
}
