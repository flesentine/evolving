import simd

/// A dry connection into the submitted Industrial street network.
enum IndustrialAccess {
    private static let metres = RiverGraph.metresPerUnit

    struct Link {
        let walk: BronzeLayout.Walk
        let paving: ClassicalPaving.MeshData
        var joinsRoad = false
    }

    static func link(from start: SIMD2<Float>, outward: SIMD2<Float>, rangeMetres: Int,
                     scene: WorldScene, site: BronzeLayout.Site, streets: FieldSurface.Mask,
                     source: FieldSurface.Mask = FieldSurface.Mask(),
                     excluding: [[SIMD2<Float>]] = []) -> Link? {
        let across = SIMD2(outward.y, -outward.x)
        var paved = streets
        paved.insert(source)
        for degrees: Float in [0, -20, 20, -40, 40, -60, 60] {
            let angle = degrees * .pi / 180
            let forward = cos(angle) * outward + sin(angle) * across
            for step in 2...(rangeMetres * 4) {
                let end = start + forward * (Float(step) * 0.25 / metres)
                guard streets.covers(end) else { continue }
                let walk = BronzeLayout.Walk(a: start, b: end)
                guard site.walkable(walk),
                      !excluding.contains(where: { RiverPlacement.rectanglesOverlap(walk.outline, $0) })
                else { break }
                let side = SIMD2(forward.y, -forward.x)
                let patch = FieldSurface.GroundPatch(outline: walk.outline,
                    colour: SIMD4(0.60, 0.55, 0.46, Float(RoadSurface.gravel.rawValue)),
                    centre: start, across: side, roadWidthMetres: 1.5)
                let paving = ClassicalPaving.drape([patch], scene: scene, streets: paved)
                let masks = [paving.mask, paved]
                let continuous = [Float(-0.25), 0, 0.25].allSatisfy { offset in
                    let shift = side * (offset / metres)
                    return ClassicalPaving.connected(.init(a: start + shift, b: end + shift), on: masks)
                }
                if continuous { return Link(walk: walk, paving: paving) }
            }
        }
        return nil
    }

    static func mill(_ mill: RenaissanceMill.Placement, scene: WorldScene,
                     site: BronzeLayout.Site, streets: FieldSurface.Mask) -> Link? {
        yard(mill.yard, surface: FieldSurface.Mask(mesh: scene.yardMesh),
             scene: scene, site: site, streets: streets)
    }

    static func yard(_ yard: [SIMD2<Float>], surface source: FieldSurface.Mask,
                     scene: WorldScene, site: BronzeLayout.Site, streets: FieldSurface.Mask) -> Link? {
        let centre = (yard[0] + yard[2]) * 0.5
        for index in yard.indices {
            let edge = (yard[index] + yard[(index + 1) % yard.count]) * 0.5
            let outward = simd_normalize(edge - centre)
            let start = edge - outward * (0.45 / metres)
            if let walk = link(from: start, outward: outward, rangeMetres: 30,
                               scene: scene, site: site, streets: streets, source: source) {
                return walk
            }
        }
        // The inherited yard may face an island road instead of a town street.
        // Use the existing approach ramp fitter for a raised crossing or road.
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        for index in yard.indices {
            let edge = (yard[index] + yard[(index + 1) % yard.count]) * 0.5
            let outward = simd_normalize(edge - centre)
            let across = SIMD2(outward.y, -outward.x)
            let start = edge - outward * (0.75 / metres)
            for degrees: Float in [0, -20, 20, -40, 40, -60, 60] {
                let angle = degrees * .pi / 180
                let forward = cos(angle) * outward + sin(angle) * across
                for step in 6...48 {
                    let end = start + forward * (Float(step) * 0.25 / metres)
                    guard site.roads.covers(end) else { continue }
                    let reverse = BronzeLayout.Walk(a: end, b: start)
                    if let (_, paving) = ClassicalApproach.ramp(reverse, scene: scene, site: site,
                        streets: source, fields: fields, occupied: FieldSurface.Mask()) {
                        return Link(walk: .init(a: start, b: end), paving: paving, joinsRoad: true)
                    }
                }
            }
        }
        return nil
    }
}
