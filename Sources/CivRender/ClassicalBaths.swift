import simd

enum ClassicalBaths {
    static let path = "variants/classical-public-bath"
    private static let metres = RiverGraph.metresPerUnit
    private static let courtEntrance = SIMD2<Float>(-0.69, 5.14)
    private static let poolCentre = SIMD2<Float>(2.235, 2.55)
    private static let poolSize = SIMD2<Float>(1.77, 1.62)
    private static let poolLevel: Float = 0.272 / metres
    static let poolMaterial: Float = 24

    struct Bath {
        let town: Int32
        let model: InstanceData
        let pool: InstanceData
        let steps: [InstanceData]
        let outline: [SIMD2<Float>]
        let access: BronzeLayout.Walk
        let threshold: Float
        let waterHead: Float
        let paving: ClassicalPaving.MeshData
    }

    static func place(requests: [ClassicalForum.Request], supplies: [ClassicalAqueduct.Supply],
                      scene: WorldScene, site: BronzeLayout.Site, streets: FieldSurface.Mask,
                      clearance: FieldSurface.Mask) -> [Bath] {
        guard !supplies.isEmpty, scene.buildingMeshes.contains(where: { $0.path == path }) else { return [] }
        let bounds = RiverPlacement.authoredBounds(path)
        guard bounds.count == 4 else { return [] }
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        var occupied = clearance
        var baths: [Bath] = []
        for request in requests.sorted(by: { $0.town < $1.town }) where request.population >= 300 {
            guard let supply = supplies.first(where: { $0.town == request.town }),
                  let basin = supply.stations.last?.point else { continue }
            let directions = (0..<8).map { i -> SIMD2<Float> in
                let a = request.axis + Float(i) * .pi / 4
                return SIMD2(cos(a), sin(a))
            }
            let placements = ([12, 18, 24, 30, 36, 42] as [Float]).flatMap { radius in
                directions.map { basin + $0 * (radius / metres) }
            }
            for centre in placements where !baths.contains(where: { $0.town == request.town }) {
                // A bath stays in the supplied town rather than across the valley.
                guard simd_distance(request.centre, centre) < 64 / metres else { continue }
                for facing in directions {
                    guard let bath = fit(town: request.town, point: centre, forward: facing, bounds: bounds,
                                         waterHead: supply.basinGround + 0.63 / metres,
                                         scene: scene, site: site, streets: streets, fields: fields,
                                         reserve: occupied) else { continue }
                    occupied.insertFootprint(bath.outline)
                    occupied.insertFootprint(bath.access.outline)
                    baths.append(bath)
                    break
                }
            }
        }
        return baths
    }

    private static func fit(town: Int32, point: SIMD2<Float>, forward: SIMD2<Float>, bounds: [SIMD2<Float>],
                            waterHead: Float,
                            scene: WorldScene, site: BronzeLayout.Site, streets: FieldSurface.Mask,
                            fields: FieldSurface.Mask, reserve: FieldSurface.Mask) -> Bath? {
        let angle = atan2(forward.x, forward.y)
        let side = SIMD2(forward.y, -forward.x)
        let rot = rotationY(angle)
        let toWorld = translation(SIMD3(point.x, 0, point.y)) * rot
            * scaleMatrix(SIMD3(repeating: 1 / metres))
        let outline = RiverPlacement.transformed(bounds, by: toWorld)
        let probes = BronzeHome.foundationSamples(outline)
        let grades = probes.map(site.ground)
        guard let low = grades.min(), let ground = grades.max(), ground - low <= 0.99 / metres,
              waterHead - (ground + poolLevel) >= 0.12 / metres,
              probes.allSatisfy(site.dry), site.clear(outline, margin: 0.9 / metres),
              !site.communal.intersectsFootprint(outline), !streets.intersectsFootprint(outline),
              !fields.intersectsFootprint(outline), !reserve.intersectsFootprint(outline)
        else { return nil }
        let opening = point + (side * courtEntrance.x + forward * courtEntrance.y) / metres
        let start = opening + forward * (0.13 / metres)
        let streetMasks = [streets, site.roads]
        for reach in 2...26 {
            let end = start + forward * (Float(reach) * 0.55 / metres)
            guard ClassicalPaving.height(end, in: streetMasks) != nil else { continue }
            let walk = BronzeLayout.Walk(a: start, b: end)
            guard !site.solid.intersectsFootprint(walk.outline), !reserve.intersectsFootprint(walk.outline),
                  !site.banks.intersectsFootprint(walk.outline), !fields.intersectsFootprint(walk.outline),
                  site.river?.intersectsFootprint(walk.outline, margin: 0.45 / metres) != true
            else { continue }
            var reservation = reserve
            reservation.insertFootprint(outline)
            let paving = ClassicalPaving.drape([ClassicalPaving.path(walk)], scene: scene,
                                               streets: streets, reserved: reservation)
            let masks = [paving.mask, streets, site.roads]
            let sill = ground + 0.108 / metres
            guard ClassicalPaving.connected(walk, on: masks),
                  let grade = ClassicalPaving.height(start, in: masks),
                  grade - sill < 0.16 / metres, sill - grade < 0.57 / metres else { continue }
            var steps: [InstanceData] = []
            if sill - grade > 0.30 / metres {
                let stepCentre = start + forward * (0.12 / metres)
                let stepModel = translation(SIMD3(stepCentre.x, 0, stepCentre.y))
                    * rot * scaleMatrix(SIMD3(1.52, 1, 0.39) / metres)
                let feet = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: stepModel)
                guard !streets.intersectsFootprint(feet), !site.roads.intersectsFootprint(feet),
                      !reserve.intersectsFootprint(feet) else { continue }
                let bottom = (BronzeHome.foundationSamples(feet).map(site.ground).min() ?? grade) - 0.10 / metres
                let top = (sill + grade) * 0.5
                var model = stepModel
                model.columns.1.y = top - bottom
                model.columns.3.y = (top + bottom) * 0.5
                steps.append(InstanceData(model: model, color: SIMD4(0.75, 0.68, 0.56, 0),
                                          material: SIMD4(2, 0, 0, 0)))
            }
            var model = toWorld
            model.columns.3.y = ground
            let building = InstanceData(model: model, color: SIMD4(1, 1, 1, 0), material: SIMD4(9, 0, 0, 0))
            let poolPoint = point + (side * poolCentre.x + forward * poolCentre.y) / metres
            let water = translation(SIMD3(poolPoint.x, ground + poolLevel - 0.021 / metres, poolPoint.y))
                * rot * scaleMatrix(SIMD3(poolSize.x, 0.042, poolSize.y) / metres)
            let pool = InstanceData(model: water, color: SIMD4(0.11, 0.36, 0.43, 0),
                                    material: SIMD4(poolMaterial, 0, 0, 0))
            return Bath(town: town, model: building, pool: pool, steps: steps, outline: outline, access: walk,
                        threshold: sill, waterHead: waterHead, paving: paving)
        }
        return nil
    }

    static func steam(_ baths: [Bath], eye: SIMD3<Float>, time: Float, sun: Float, rain: Float) -> [InstanceData] {
        let cool = 1 - smoothstep(0.06, 0.30, sun)
        guard cool > 0 else { return [] }
        var puffs: [(instance: InstanceData, distance: Float, order: Int)] = []
        for (index, bath) in baths.enumerated() {
            let base = SIMD3(bath.pool.model.columns.3.x, bath.pool.model.columns.3.y,
                             bath.pool.model.columns.3.z)
            guard simd_distance_squared(eye, base) < pow(105 / metres, 2) else { continue }
            let phase = Float((Int(bath.town) * 17) % 31) / 31
            for strand in 0..<2 {
                for layer in 0..<6 {
                    let clock = time * 0.27 + Float(layer) / 6 + Float(strand) * 0.31 + phase
                    let age = clock - floor(clock)
                    let drift = SIMD3(Float(strand) * 0.53 - 0.27 + age * age * 0.91,
                                      0.10 + age * 1.83,
                                      Float(strand) * 0.33 - 0.17 + sin(age * 3.8 + phase * 6.28) * age * 0.24)
                    let centre = base + drift / metres
                    let width = (0.39 + age * 0.76) / metres
                    let fade = smoothstep(0, 0.13, age) * (1 - smoothstep(0.53, 1, age))
                    let alpha = 0.26 * fade * cool * (1 - rain * 0.35)
                    let matrix = translation(centre) * scaleMatrix(SIMD3(width, width * 1.30, width))
                    let puff = InstanceData(model: matrix, color: SIMD4(0.92, 0.94, 0.94, alpha))
                    puffs.append((puff, simd_distance_squared(eye, centre), index * 12 + strand * 6 + layer))
                }
            }
        }
        return puffs.sorted { a, b in
            a.distance == b.distance ? a.order < b.order : a.distance > b.distance
        }.map(\.instance)
    }
}
