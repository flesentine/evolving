import simd

/// A parish site is accepted with its walk to the existing street and a dry
/// churchyard. These features are fitted together before housing fills the lots.
enum MedievalParish {
    static let path = "variants/medieval-parish-church"
    static let markerPath = "variants/medieval-grave-marker"
    static let wallPath = "variants/medieval-churchyard-wall"
    static let paths = [path, markerPath, wallPath]
    private static let metres = RiverGraph.metresPerUnit
    private static let foundationMetres: [[SIMD2<Float>]] = [
        [SIMD2(-3.7, -7.7), SIMD2(3.7, -7.7), SIMD2(3.7, 2.1), SIMD2(-3.7, 2.1)],
        [SIMD2(-2.45, 2), SIMD2(2.45, 2), SIMD2(2.45, 7.3), SIMD2(-2.45, 7.3)]
    ]

    struct Request {
        let town: Int32
        let centre: SIMD2<Float>
        let axis: Float
        let historic: Landmark?
        let planned: Landmark?
    }

    struct Placement {
        let town: Int32
        let church: InstanceData
        let foundations: [[SIMD2<Float>]]
        let threshold: SIMD2<Float>
        let walk: BronzeLayout.Walk
        let gate: SIMD2<Float>
        let stones: [InstanceData]
        let walls: [InstanceData]
        let paving: ClassicalPaving.MeshData
    }

    static func place(_ requests: [Request], in scene: WorldScene,
                      site: inout BronzeLayout.Site, occupied: inout FieldSurface.Mask) -> [Placement] {
        let streets = scene.activityStreets
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        let bounds = RiverPlacement.authoredBounds(path)
        guard bounds.count == 4 else { return [] }
        var placements: [Placement] = []
        for request in requests {
            guard let parish = fit(request, bounds: bounds, scene: scene, site: site,
                                   streets: streets, fields: fields) else { continue }
            placements.append(parish)
            let outline = RiverPlacement.transformed(bounds, by: parish.church.model)
            site.solid.insertFootprint(outline)
            occupied.insertFootprint(outline)
            site.communal.insert(parish.paving.mask)
            for item in parish.stones + parish.walls {
                let footprint = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: item.model)
                site.solid.insertFootprint(footprint)
                occupied.insertFootprint(footprint)
            }
        }
        return placements
    }

    private static func fit(_ request: Request, bounds: [SIMD2<Float>], scene: WorldScene,
                            site: BronzeLayout.Site, streets: FieldSurface.Mask, fields: FieldSurface.Mask) -> Placement? {
        let along = SIMD2(cos(request.axis), sin(request.axis))
        let side = SIMD2(-along.y, along.x)
        let preferred = [request.historic, request.planned].compactMap { $0?.center }
        var candidates = preferred
        for offset in [SIMD2<Float>(14, 16), SIMD2(23, 15), SIMD2(26, 22), SIMD2(12, 24), SIMD2(33, 24)] {
            for flip: SIMD2<Float> in [SIMD2(1, 1), SIMD2(-1, 1), SIMD2(1, -1), SIMD2(-1, -1)] {
                let local = offset * flip
                candidates.append(request.centre + (along * local.x + side * local.y) / metres)
            }
        }
        var blocked = site.solid
        blocked.insert(site.banks)
        blocked.insert(site.communal)
        blocked.insert(fields)
        for centre in candidates where site.dry(centre) {
            guard site.river?.wetIntervals(from: request.centre, to: centre).isEmpty != false else { continue }
            let toward = request.centre - centre
            guard simd_length_squared(toward) > 0 else { continue }
            let directions = [along, -along, side, -side].sorted { simd_dot($0, toward) > simd_dot($1, toward) }
            for front in directions {
                let cross = SIMD2(front.y, -front.x)
                let scale: Float = (request.planned?.kind == .cathedral ? 1.08 : 0.88) / metres
                let heading = atan2(front.x, front.y)
                let basis = translation(SIMD3(centre.x, 0, centre.y))
                    * rotationY(heading) * scaleMatrix(SIMD3(repeating: scale))
                let outline = RiverPlacement.transformed(bounds, by: basis)
                guard site.clear(outline, margin: 1.25 / metres),
                      !blocked.intersectsFootprint(outline), !streets.intersectsFootprint(outline) else { continue }
                let foundations = foundationMetres.map { RiverPlacement.transformed($0, by: basis) }
                let grade = foundations.flatMap(BronzeHome.foundationSamples).map(site.ground)
                let threshold = centre + front * (7.3 * scale)
                let entry = threshold + front * (0.20 / metres)
                guard let high = grade.max(), let low = grade.min(),
                      high - low <= 1.5 * scale, site.dry(entry),
                      abs(high - site.ground(entry)) <= 0.29 / metres else { continue }
                for turn: Float in [0, -0.25, 0.25] {
                    let direction = simd_normalize(front + cross * turn)
                    for distance in stride(from: Float(3), through: 24, by: 0.75) {
                        let target = entry + direction * (distance / metres)
                        guard site.dry(target) else { break }
                        guard streets.covers(target) || site.roads.covers(target) else { continue }
                        if let parish = finish(request: request, basis: basis, height: high, threshold: threshold,
                            walk: .init(a: entry, b: target), heading: heading, front: front, cross: cross,
                            foundations: foundations, scene: scene, site: site, streets: streets, blocked: blocked) {
                            return parish
                        }
                        break
                    }
                }
            }
        }
        return nil
    }

    private static func finish(request: Request, basis: simd_float4x4, height: Float, threshold: SIMD2<Float>,
                               walk: BronzeLayout.Walk, heading: Float, front: SIMD2<Float>, cross: SIMD2<Float>,
                               foundations: [[SIMD2<Float>]], scene: WorldScene, site: BronzeLayout.Site,
                               streets: FieldSurface.Mask, blocked: FieldSurface.Mask) -> Placement? {
        let direction = simd_normalize(walk.b - walk.a)
        let side = SIMD2(direction.y, -direction.x)
        let half = side * (0.84 / metres)
        let end = walk.b + direction * (0.10 / metres)
        let start = walk.a - direction * (0.04 / metres)
        let lane = [start - half, end - half, end + half, start + half]
        guard !blocked.intersectsFootprint(lane),
              !foundations.contains(where: { RiverPlacement.rectanglesOverlap(lane, $0) }),
              site.river?.intersectsFootprint(lane, margin: 0.30 / metres) != true else { return nil }
        let patch = FieldSurface.GroundPatch(outline: lane, colour: SIMD4(0.46, 0.39, 0.30, Float(RoadSurface.gravel.rawValue)),
                                             centre: start, across: side)
        let paving = ClassicalPaving.drape([patch], scene: scene, streets: streets, reserved: blocked)
        let mask = paving.mask
        let paths = [mask, streets, site.roads]
        guard mask.covers(walk.a) else { return nil }
        for shift in [SIMD2<Float>.zero, side * (0.32 / metres), -side * (0.32 / metres)] {
            guard ClassicalPaving.connected(.init(a: walk.a + shift, b: walk.b + shift), on: paths) else { return nil }
        }

        let centre = SIMD2(basis.columns.3.x, basis.columns.3.z)
        let rotation = rotationY(heading)
        let scale = basis.columns.1.y
        let gate = walk.a + direction * (1.65 / metres)
        var yard = blocked
        for base in foundations { yard.insertFootprint(base) }
        yard.insertFootprint(lane)
        func masonry(at pos: SIMD2<Float>, width: Float, depth: Float, height: Float,
                     colour: SIMD3<Float>, yaw: Float = 0) -> InstanceData? {
            let alignment = rotation * rotationY(yaw)
            let model = translation(SIMD3(pos.x, 0, pos.y)) * alignment
                * scaleMatrix(SIMD3(width / metres, 1, depth / metres))
            let footprint = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: model)
            guard site.clear(footprint, margin: 0.40 / metres), !yard.intersectsFootprint(footprint),
                  !streets.intersectsFootprint(footprint),
                  BronzeHome.foundationSamples(footprint).allSatisfy(site.dry) else { return nil }
            let grade = BronzeHome.foundationSamples(footprint).map(site.ground)
            guard let low = grade.min(), let high = grade.max(), high - low <= 0.43 / metres else { return nil }
            let top = high + height / metres
            return InstanceData(model: translation(SIMD3(pos.x, (low + top) * 0.5, pos.y)) * alignment
                * scaleMatrix(SIMD3(width / metres, top - low, depth / metres)),
                color: SIMD4(colour, 0), material: SIMD4(9, 0, 0, 0))
        }

        var walls: [InstanceData] = []
        var stones: [InstanceData] = []
        for sign: Float in [-1, 1] {
            let wallEnd = gate + cross * (sign * 3.28 / metres)
            if let wall = masonry(at: wallEnd, width: 3.65, depth: 0.62, height: 0.68,
                                   colour: SIMD3(1.0, 0.96, 0.88)) {
                walls.append(wall)
                yard.insertFootprint(RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: wall.model))
            }
            for (column, x) in [Float(5.2), 6.45].enumerated() {
                let lateral = cross * (sign * x * scale)
                for row in 0..<3 {
                    let z: Float = -3.6 + Float(row) * 2.05 + Float(column) * 0.36
                    let point = centre + lateral + front * (z * scale)
                    let height: Float = row.isMultiple(of: 2) ? 0.75 : 0.92
                    if let stone = masonry(at: point, width: 0.53, depth: 0.25, height: height,
                                           colour: SIMD3(0.82, 0.77, 0.67)) {
                        stones.append(stone)
                    }
                }
            }
        }
        guard stones.count >= 3, walls.count == 2 else { return nil }
        for stone in stones {
            yard.insertFootprint(RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: stone.model))
        }
        for sign: Float in [-1, 1] {
            let corner = gate + cross * (sign * 4.83 / metres)
            let back = corner - front * (2.43 / metres)
            if let wall = masonry(at: back, width: 4.10, depth: 0.60, height: 0.63,
                                   colour: SIMD3(1.0, 0.96, 0.88), yaw: .pi / 2) {
                walls.append(wall)
            }
        }
        var model = basis
        model.columns.3.y = height
        let church = InstanceData(model: model, color: SIMD4(1, 1, 1, 0), material: SIMD4(9, 0, 0, 0))
        return Placement(town: request.town, church: church, foundations: foundations,
                         threshold: threshold, walk: walk, gate: gate, stones: stones, walls: walls, paving: paving)
    }
}
