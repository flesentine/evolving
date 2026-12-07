import simd

/// A gatehouse and dry sections of curtain wall beside a submitted town approach.
enum ClassicalFortification {
    private static let metres = RiverGraph.metresPerUnit
    private static let stone = SIMD3<Float>(0.73, 0.68, 0.58)

    struct Gate {
        let town: Int32
        let centre: SIMD2<Float>
        let outward: SIMD2<Float>
        let roadWidth: Float
        let route: [SIMD2<Float>]
        /// The routed road from the town-side end up to the centre of the gate.
        var townRoad: [SIMD2<Float>] = []
        let wingLengths: [Int]
        let foundations: [InstanceData]
        let boxes: [InstanceData]
        let arch: InstanceData
    }

    enum Rejection: Error { case road, bank, tower, wing }

    static func place(towns: [Settlement], segments: [RoadBuilder.Segment], scene: WorldScene,
                      site: BronzeLayout.Site, reserved: FieldSurface.Mask, era: Era = .classical) -> [Gate] {
        let minimumPopulation: Float
        switch era {
        case .medieval: minimumPopulation = 350
        case .renaissance: minimumPopulation = 260
        default: minimumPopulation = 300
        }
        let eligible = towns.filter { $0.population > minimumPopulation }.sorted { $0.id < $1.id }
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        var site = site
        var gates: [Gate] = []
        for town in eligible {
            if let gate = fit(town, towns: towns, segments: segments, scene: scene, site: site,
                              fields: fields, reserved: reserved, era: era, earlierGates: gates) {
                gates.append(gate)
                for piece in gate.foundations {
                    site.solid.insertFootprint(RiverPlacement.transformed(RiverPlacement.unitBoxBounds,
                                                                          by: piece.model))
                }
            }
        }
        return gates
    }

    private static func fit(_ town: Settlement, towns: [Settlement], segments: [RoadBuilder.Segment],
                            scene: WorldScene, site: BronzeLayout.Site, fields: FieldSurface.Mask,
                            reserved: FieldSurface.Mask, era: Era, earlierGates: [Gate]) -> Gate? {
        let origin = SIMD2(town.x, town.z)
        let radius = CityBuilder.cityRadius(town.population)
        let neighbours = towns.filter { $0.id != town.id }.map { SIMD2($0.x, $0.z) }
        let limit = radius + 52 / metres
        let sharesApproach = era == .medieval || era == .renaissance
        let search: Float = sharesApproach ? 93 : 65
        let fractions: [Float] = sharesApproach ? [0.5, 0.25, 0.75] : [0.5]
        // Give neighbouring towns room for their separate approaches even
        // where both reach the same road segment.
        let separation = 38 / metres
        for segment in segments where segment.from == town.id || segment.to == town.id {
            let path = WorldScene.roadPath(segment, field: scene.riverField)
            let ordered = segment.from == town.id ? path : Array(path.reversed())
            guard let start = ordered.first else { continue }
            for i in ordered.indices.dropLast() {
                let a = ordered[i], b = ordered[i + 1]
                if simd_distance(a, start) > search / metres { break }
                let delta = b - a
                guard simd_length(delta) > 0.4 / metres else { continue }
                let outward = simd_normalize(delta)
                for fraction in fractions {
                    let centre = sharesApproach ? a + delta * fraction : (a + b) * 0.5
                    let offset = centre - origin
                    let distance = simd_length(offset)
                    guard distance >= radius * 0.65, distance <= limit,
                          neighbours.allSatisfy({ simd_distance(centre, $0) >= distance + 3 / metres }),
                          simd_dot(outward, offset) >= distance * 0.58,
                          (!sharesApproach || earlierGates.allSatisfy({
                              simd_distance(centre, $0.centre) >= separation
                          })) else { continue }
                    let inside = reach(centre, along: ordered[...i].reversed())
                    let outside = reach(centre, along: ordered[(i + 1)...])
                    guard let inside, let outside else { continue }
                    let route = Array(inside.reversed()) + [centre] + outside
                    let width = Renderer.roadStyle(for: era).width * segment.widthScale
                    if var gate = try? gatehouse(town: town.id, centre: centre, outward: outward, roadWidth: width,
                                                  route: route, scene: scene, site: site, fields: fields,
                                                  reserved: reserved, era: era) {
                        gate.townRoad = Array(ordered[...i]) + [centre]
                        return gate
                    }
                }
            }
        }
        return nil
    }

    private static func reach(_ centre: SIMD2<Float>, along points: some Sequence<SIMD2<Float>>) -> [SIMD2<Float>]? {
        var result: [SIMD2<Float>] = []
        var remaining = 6 / metres
        var last = centre
        for point in points {
            let length = simd_distance(point, last)
            guard length > 0.001 / metres else { continue }
            if length >= remaining {
                result.append(last + (point - last) * (remaining / length))
                return result
            }
            result.append(point)
            last = point
            remaining -= length
        }
        return nil
    }

    static func gatehouse(town: Int32, centre: SIMD2<Float>, outward: SIMD2<Float>,
                          roadWidth: Float, route: [SIMD2<Float>], scene: WorldScene,
                          site: BronzeLayout.Site, fields: FieldSurface.Mask, reserved: FieldSurface.Mask,
                          era: Era = .classical) throws -> Gate {
        let across = SIMD2(-outward.y, outward.x)
        let renaissance = era == .renaissance
        // Gravel shoulders extend beyond the carriageway. The towers must
        // straddle both, and each foundation still checks the submitted road.
        let width = renaissance ? max(4.4 / metres, roadWidth * 1.8 + 1 / metres)
            : max(3.6 / metres, roadWidth + 1.3 / metres)
        let span = rectangle(centre, along: across, length: width, depth: 3.8 / metres)
        guard !site.solid.intersectsFootprint(span),
              !site.banks.intersectsFootprint(span),
              site.river?.intersectsFootprint(span, margin: 0.7 / metres) != true,
              BronzeHome.foundationSamples(span).allSatisfy(site.dry) else { throw Rejection.bank }

        let maximumFoundationRelief: Float = era == .classical ? 1 : 1.35
        var high = -Float.infinity
        for (a, b) in zip(route, route.dropFirst()) {
            let part = BronzeLayout.Walk(a: a, b: b)
            guard ClassicalPaving.connected(part, on: [site.roads]),
                  !site.solid.intersectsFootprint(part.outline),
                  (era == .classical || !site.communal.intersectsFootprint(part.outline)),
                  site.river?.intersectsFootprint(part.outline) != true else { throw Rejection.road }
            let direction = simd_normalize(b - a)
            let side = SIMD2(-direction.y, direction.x)
            let drive = [Float(-0.30), 0, 0.30].flatMap { fraction in
                part.samples(step: 0.25 / metres).map { $0 + side * (roadWidth * fraction) }
            }
            let road = drive.compactMap(site.roads.height)
            guard road.count == drive.count, let top = road.max() else { throw Rejection.road }
            high = max(high, top)
        }
        guard high.isFinite else { throw Rejection.road }
        let spring = high + 3.45 / metres
        let angle = atan2(across.x, across.y)
        let towerWidth = (renaissance ? Float(3.5) : 3.0) / metres
        let towerDepth = (renaissance ? Float(4.8) : 4.3) / metres
        let bayDepth = (renaissance ? Float(4.2) : 3.3) / metres
        let wallColour = renaissance ? SIMD3<Float>(0.63, 0.41, 0.30) : stone
        let streets = scene.activityStreets

        func support(_ p: SIMD2<Float>, length: Float, depth: Float) -> (Float, Float)? {
            let outline = rectangle(p, along: across, length: length, depth: depth)
            guard site.clear(outline, margin: 0.6 / metres),
                  !streets.intersectsFootprint(outline), !fields.intersectsFootprint(outline),
                  !site.communal.intersectsFootprint(outline), !reserved.intersectsFootprint(outline)
            else { return nil }
            let samples = BronzeHome.foundationSamples(outline)
            let y = samples.map(site.ground)
            guard samples.allSatisfy(site.dry), let low = y.min(), let high = y.max(),
                  high - low <= maximumFoundationRelief / metres else { return nil }
            return (low - 0.20 / metres, high)
        }

        var foundations: [InstanceData] = []
        var details: [InstanceData] = []
        var wingLengths: [Int] = []
        for sign: Float in [-1, 1] {
            let t = width * 0.5 + towerWidth * 0.5
            let tower = centre + across * (sign * t)
            guard let (base, high) = support(tower, length: towerWidth, depth: towerDepth),
                  spring - high <= 6.2 / metres else { throw Rejection.tower }
            let top = spring + 2.12 / metres
            let course = (renaissance ? Float(0.40) : 0.27) / metres
            foundations.append(box(tower, angle, base, top - course,
                                   length: towerWidth, depth: towerDepth, tint: 0.94, colour: wallColour))
            details.append(box(tower, angle, top - course, top, length: towerWidth,
                               depth: towerDepth, tint: 1.13))
            if renaissance {
                details.append(box(tower, angle, top, top + 0.40 / metres,
                                   length: towerWidth * 0.87, depth: towerDepth * 0.86, tint: 1.03))
            } else {
                for corner: Float in [-1, 1] {
                    for edge: Float in [-1, 1] {
                        let p = tower + across * (corner * 1.0 / metres) + outward * (edge * 1.60 / metres)
                        details.append(box(p, angle, top, top + 0.68 / metres,
                                           length: 0.85 / metres, depth: 0.9 / metres, tint: 1.04))
                    }
                }
            }
            let length = (renaissance ? Float(3.2) : 2.8) / metres
            let depth = (renaissance ? Float(2.05) : 1.55) / metres
            var spans = 0
            var previous = high
            for i in 0..<4 {
                let p = centre + across * (sign * (width * 0.5 + towerWidth
                    + (Float(i) + 0.5) * length - 0.035 / metres))
                guard let (base, high) = support(p, length: length, depth: depth),
                      abs(high - previous) < 1.0 / metres else { break }
                let top = high + 2.8 / metres
                foundations.append(box(p, angle, base, top, length: length, depth: depth,
                                       tint: 0.88, colour: wallColour))
                details.append(box(p, angle, top, top + 0.18 / metres,
                                   length: length, depth: depth, tint: 1.06))
                previous = high
                spans += 1
            }
            guard spans >= 2 else { throw Rejection.wing }
            wingLengths.append(spans)
        }
        let model = translation(SIMD3(centre.x, spring, centre.y)) * rotationY(angle)
            * scaleMatrix(SIMD3(bayDepth, 1.95 / metres, width * 0.5 / 0.84))
        let arch = InstanceData(model: model, color: SIMD4(stone, 0), material: SIMD4(2, 0, 0, 0))
        return Gate(town: town, centre: centre, outward: outward, roadWidth: roadWidth, route: route,
                    wingLengths: wingLengths, foundations: foundations, boxes: foundations + details, arch: arch)
    }

    private static func rectangle(_ p: SIMD2<Float>, along: SIMD2<Float>,
                                  length: Float, depth: Float) -> [SIMD2<Float>] {
        let a = along * (length * 0.5), b = SIMD2(along.y, -along.x) * (depth * 0.5)
        return [p - a - b, p + a - b, p + a + b, p - a + b]
    }

    private static func box(_ p: SIMD2<Float>, _ angle: Float, _ bottom: Float, _ top: Float,
                            length: Float, depth: Float, tint: Float, colour: SIMD3<Float> = stone) -> InstanceData {
        let model = translation(SIMD3(p.x, (bottom + top) * 0.5, p.y)) * rotationY(angle)
            * scaleMatrix(SIMD3(depth, top - bottom, length))
        return InstanceData(model: model, color: SIMD4(colour * tint, 0), material: SIMD4(2, 0, 0, 0))
    }
}
