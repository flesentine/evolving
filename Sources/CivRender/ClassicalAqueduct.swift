import simd

/// A low masonry conduit cut into the contour, with raised spans over hollows.
enum ClassicalAqueduct {
    private static let metres = RiverGraph.metresPerUnit
    private static let stone = SIMD3<Float>(0.63, 0.55, 0.43)
    private static let flow = SIMD3<Float>(0.15, 0.38, 0.40)
    private static let floorHalf: Float = 0.30 / metres
    private static let wallHalf: Float = 0.53 / metres
    private static let bed: Float = 0.20 / metres
    // One floor quad plus three masonry quads on either side.
    static let verticesPerSpan = 42
    static let roadHeadroom: Float = 2.8 / metres

    struct Intake {
        let wet: SIMD2<Float>
        let bank: SIMD2<Float>
        let head: Float
    }

    struct Station: Equatable {
        let point: SIMD2<Float>
        let level: Float
    }

    struct Supply {
        let town: Int32
        let intake: Intake
        let stations: [Station]
        let basinGround: Float
        let boxes: [InstanceData]
        let supports: [InstanceData]
        let arches: [InstanceData]
        let channel: [Vertex]
    }

    private struct Basin {
        let point: SIMD2<Float>
        let ground: Float
        var level: Float { ground + 0.85 / metres }
    }

    private struct Pair {
        let intake: Intake
        let basin: Basin
        let distance: Float
        let fall: Float
    }

    static func place(towns: [Settlement], scene: WorldScene, site: BronzeLayout.Site,
                      streets: FieldSurface.Mask, reserved: FieldSurface.Mask) -> [Supply] {
        let sources = intakes(scene)
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        var solid = site.solid
        solid.insert(reserved)
        var result: [Supply] = []
        for town in towns.sorted(by: { $0.id < $1.id }) where town.population > 220 {
            let centre = SIMD2(town.x, town.z)
            let pairs = basins(town, site: site, solid: solid, streets: streets, fields: fields).flatMap { basin in
                sources.compactMap { intake -> Pair? in
                    let distance = simd_distance(intake.bank, basin.point)
                    let fall = intake.head - 0.10 / metres - basin.level
                    guard distance >= 20 / metres, distance <= 210 / metres,
                          fall >= 0.45 / metres, fall <= min(12 / metres, distance * 0.11),
                          simd_distance(intake.bank, centre) > simd_distance(basin.point, centre) + 5 / metres
                    else { return nil }
                    return Pair(intake: intake, basin: basin, distance: distance, fall: fall)
                }
            }
            // The enumerated index breaks equal scores in generation order.
            let sorted = pairs.enumerated().sorted { a, b in
                let lhs = a.element.distance + a.element.fall * 3
                let rhs = b.element.distance + b.element.fall * 3
                return lhs == rhs ? a.offset < b.offset : lhs < rhs
            }
            for (_, pair) in sorted.prefix(48) {
                guard let stations = route(pair, site: site, streets: streets, fields: fields, solid: solid),
                      let supply = assemble(town.id, pair: pair, stations: stations, site: site, streets: streets)
                else { continue }
                result.append(supply)
                solid.insertFootprint(square(pair.basin.point, half: 2.80 / metres))
                for (a, b) in zip(stations, stations.dropFirst()) {
                    solid.insertFootprint(span(a.point, b.point, half: 0.60 / metres))
                }
                break
            }
        }
        return result
    }

    private static func intakes(_ scene: WorldScene) -> [Intake] {
        let river = scene.riverField
        var result: [Intake] = []
        for reach in river.network {
            for i in stride(from: 3, to: max(3, reach.samples.count - 3), by: 6) {
                let p = reach.samples[i].position
                guard let level = river.surface(at: p)?.water,
                      level > RiverGraph.seaLevel + 2 / metres else { continue }
                let axis = simd_normalize(reach.samples[i + 1].position - reach.samples[i - 1].position)
                let side = SIMD2(-axis.y, axis.x)
                for sign: Float in [-1, 1] {
                    let direction = side * sign
                    var lastWet = p
                    for step in 1...37 {
                        let q = p + direction * (Float(step) * 0.65 / metres)
                        if river.surface(at: q)?.water != nil {
                            lastWet = q
                        } else if simd_distance(q, lastWet) >= 1.3 / metres,
                                  !scene.riverBankFootprint.intersectsFootprint(square(q, half: 0.65 / metres)),
                                  let head = river.surface(at: lastWet)?.water {
                            let ground = scene.renderedTerrainHeight(at: q)
                            if ground - head <= 1.7 / metres, ground - head >= -0.4 / metres,
                               !scene.terrain.isWater(x: q.x, z: q.y) {
                                result.append(Intake(wet: lastWet, bank: q, head: head))
                            }
                            break
                        }
                    }
                }
            }
        }
        return result
    }

    private static func basins(_ town: Settlement, site: BronzeLayout.Site, solid: FieldSurface.Mask,
                               streets: FieldSurface.Mask, fields: FieldSurface.Mask) -> [Basin] {
        let centre = SIMD2(town.x, town.z)
        let radius = CityBuilder.cityRadius(town.population)
        var result: [Basin] = []
        for ring: Float in [0.46, 0.64, 0.82, 1.0, 1.14] {
            for index in 0..<24 {
                let angle = Float(index) * .pi / 12
                let p = centre + SIMD2(cos(angle), sin(angle)) * radius * ring
                let outline = square(p, half: 2.80 / metres)
                let probes = BronzeHome.foundationSamples(outline)
                guard site.clear(outline, margin: 1.0 / metres), !solid.intersectsFootprint(outline),
                      !streets.intersectsFootprint(outline), !fields.intersectsFootprint(outline),
                      probes.allSatisfy(site.dry) else { continue }
                let grades = probes.map(site.ground)
                let access = square(p, half: 6.4 / metres)
                guard let ground = grades.max(), let low = grades.min(), ground - low <= 0.95 / metres,
                      streets.intersectsFootprint(access) || site.roads.intersectsFootprint(access) else { continue }
                result.append(Basin(point: p, ground: ground))
            }
        }
        return result
    }

    private static func route(_ pair: Pair, site: BronzeLayout.Site, streets: FieldSurface.Mask,
                              fields: FieldSurface.Mask, solid: FieldSurface.Mask) -> [Station]? {
        let start = pair.intake.bank, end = pair.basin.point
        let step: Float = 5 / metres
        func station(_ p: SIMD2<Float>) -> Station {
            let fraction = simd_distance(p, end) / pair.distance
            return Station(point: p, level: pair.basin.level + pair.fall * fraction)
        }
        func grade(_ a: Station, _ b: Station) -> Float? {
            let distance = simd_distance(a.point, b.point)
            let fall = a.level - b.level
            guard distance > 0.30 / metres, fall >= distance * 0.001 else { return nil }
            let trace = span(a.point, b.point, half: 0.75 / metres)
            let middle = (a.point + b.point) * 0.5
            let lift = (a.level + b.level) * 0.5 - site.ground(middle)
            guard lift >= -1.6 / metres, lift <= 6.0 / metres else { return nil }
            guard !solid.intersectsFootprint(trace), !site.banks.intersectsFootprint(trace),
                  !fields.intersectsFootprint(trace),
                  site.river?.intersectsFootprint(trace) != true else { return nil }
            let aPad = square(a.point, half: 0.65 / metres)
            let bPad = square(b.point, half: 0.65 / metres)
            guard ![aPad, bPad].contains(where: {
                site.roads.intersectsFootprint($0) || streets.intersectsFootprint($0)
                    || site.banks.intersectsFootprint($0) || solid.intersectsFootprint($0)
            }) else { return nil }
            let side = (trace[3] - trace[0]) * 0.5
            var cost: Float = 0
            var minimum = Float.infinity
            let divisions = max(2, Int(ceil(distance / (0.65 / metres))))
            for i in 0...divisions {
                let t = Float(i) / Float(divisions)
                let level = a.level - fall * t
                let p = a.point + (b.point - a.point) * t
                for offset in [SIMD2<Float>.zero, side, -side] {
                    let q = p + offset
                    guard site.dry(q) else { return nil }
                    let lift = (level - site.ground(q)) * metres
                    guard lift >= -1.6, lift <= 6.0 else { return nil }
                    cost += abs(lift - 0.18)
                    minimum = min(minimum, lift)
                }
            }
            let underside = b.level - bed - min(2.2 / metres, distance * 0.34)
            if let clearance = crossingClearance(under: underside, over: trace, roads: site.roads, streets: streets) {
                // Cross only where a true arcade has room below the trough.
                guard clearance >= roadHeadroom else { return nil }
            }
            return distance * (1 + 0.38 * cost / Float((divisions + 1) * 3) + (minimum > 2 ? 0.4 : 0))
        }

        // Try a surveyed direct line first, then search a fixed five-metre
        // grid for a contour route. Distance to the basin always decreases.
        let count = Int(ceil(pair.distance / step))
        let direct = (0...count).map { station(start + (end - start) * (Float($0) / Float(count))) }
        if zip(direct, direct.dropFirst()).allSatisfy({ grade($0, $1) != nil }) { return direct }

        let offsets: [SIMD2<Int>] = [SIMD2(1, 0), SIMD2(0, 1), SIMD2(-1, 0), SIMD2(0, -1),
            SIMD2(1, 1), SIMD2(-1, 1), SIMD2(-1, -1), SIMD2(1, -1)]
        func at(_ node: SIMD2<Int>) -> Station {
            station(start + SIMD2(Float(node.x), Float(node.y)) * step)
        }
        var frontier: [SIMD2<Int>] = [.zero]
        var cost: [SIMD2<Int>: Float] = [.zero: 0]
        var parent: [SIMD2<Int>: SIMD2<Int>] = [:]
        var closed: Set<SIMD2<Int>> = []
        let destination = Station(point: end, level: pair.basin.level)
        while !frontier.isEmpty, closed.count < 150 {
            let i = frontier.indices.min {
                let a = frontier[$0], b = frontier[$1]
                let ca = cost[a, default: 0] + simd_distance(at(a).point, end)
                let cb = cost[b, default: 0] + simd_distance(at(b).point, end)
                return ca == cb ? $0 < $1 : ca < cb
            }!
            let key = frontier.remove(at: i)
            let current = at(key)
            closed.insert(key)
            if simd_distance(current.point, end) <= step * 1.55, grade(current, destination) != nil {
                var path = [destination, current]
                var next = key
                while let previous = parent[next] {
                    path.append(at(previous))
                    next = previous
                }
                return Array(path.reversed())
            }
            for offset in offsets {
                let next = key &+ offset
                guard !closed.contains(next) else { continue }
                let target = at(next)
                guard let edge = grade(current, target) else { continue }
                let total = cost[key, default: 0] + edge
                guard total < cost[next, default: .infinity] else { continue }
                if cost[next] == nil { frontier.append(next) }
                cost[next] = total
                parent[next] = key
            }
        }
        return nil
    }

    private static func assemble(_ town: Int32, pair: Pair, stations: [Station], site: BronzeLayout.Site,
                                 streets: FieldSurface.Mask) -> Supply? {
        var supports: [InstanceData] = []
        var arches: [InstanceData] = []
        var boxes: [InstanceData] = []
        var channel: [Vertex] = []
        var pierTops: [Int: Float] = [:]
        for (index, item) in stations.dropLast().enumerated() {
            let next = stations[index + 1]
            let run = simd_distance(item.point, next.point)
            let forward = (next.point - item.point) / run
            let angle = atan2(forward.x, forward.y)
            let middle = (item.point + next.point) / 2
            let deck = min(item.level, next.level) - bed
            let footprint = span(item.point, next.point, half: wallHalf)
            let centreline = BronzeLayout.Walk(a: item.point, b: next.point)
            let samples = centreline.samples(step: 0.45 / metres)
            let ground = samples.map(site.ground)
            let rise = min(2.2 / metres, run * 0.34)
            let spring = deck - rise
            let road = crossingClearance(under: spring, over: footprint, roads: site.roads, streets: streets)
            let arcade = (ground.min() ?? deck) < deck - 2.0 / metres && run > 2.8 / metres
            if road != nil || arcade {
                if let road, road < roadHeadroom { return nil }
                let halfFall = (item.level - next.level) * 0.5
                var model = translation(SIMD3(middle.x, spring + halfFall, middle.y)) * rotationY(angle)
                    * scaleMatrix(SIMD3(wallHalf * 2, rise, run * 0.5))
                model.columns.2.y = -halfFall
                arches.append(InstanceData(model: model, color: SIMD4(stone, 0), material: SIMD4(2, 0, 0, 0)))
                // The arch springs on stone piers at the dry ends.
                for end in [index, index + 1] {
                    let endSpring = stations[end].level - bed - rise
                    pierTops[end] = max(pierTops[end] ?? -.infinity, endSpring + 0.10 / metres)
                }
            } else {
                let rows = max(1, Int(ceil(run / (0.80 / metres))))
                for i in 0..<rows {
                    let fraction = (Float(i) + 0.5) / Float(rows)
                    let p = item.point + (next.point - item.point) * fraction
                    let length = run / Float(rows)
                    let probes = BronzeHome.foundationSamples(span(p - forward * (length * 0.5),
                                                                    p + forward * (length * 0.5),
                                                                    half: wallHalf * 0.79))
                    let top = item.level + (next.level - item.level) * (Float(i) / Float(rows))
                        - bed + 0.015 / metres
                    let bottom = (probes.map(site.ground).min() ?? top) - 0.16 / metres
                    if top > bottom {
                        supports.append(box(p, bottom: bottom, top: top, width: wallHalf * 1.58,
                                             length: length, angle: angle, colour: stone * 0.92))
                    }
                }
            }

            // Add only the centreline once. Mitered station rows keep the open
            // waterway and masonry coping welded through contour turns.
            let a = across(stations, index: index)
            let b = across(stations, index: index + 1)
            func row(_ station: Station, _ side: SIMD2<Float>, _ width: Float, _ height: Float) -> SIMD3<Float> {
                let p = station.point + side * width
                return SIMD3(p.x, station.level + height, p.y)
            }
            func ribbon(_ left: Float, _ right: Float, _ low: Float, _ high: Float,
                        _ colour: SIMD3<Float>, flip: Bool = false) {
                quad(row(item, a, left, low), row(item, a, right, high),
                     row(next, b, right, high), row(next, b, left, low),
                     colour: colour, flip: flip, into: &channel)
            }
            ribbon(-floorHalf, floorHalf, 0, 0, flow)
            for side: Float in [-1, 1] {
                let inner = side * floorHalf, outer = side * wallHalf
                ribbon(min(inner, outer), max(inner, outer), 0.20 / metres, 0.20 / metres, stone)
                ribbon(inner, inner, 0, 0.20 / metres, stone * 0.89, flip: side < 0)
                ribbon(outer, outer, 0.20 / metres, -bed, stone * 0.86, flip: side < 0)
            }
        }
        for index in pierTops.keys.sorted() {
            addPier(stations[index].point, top: pierTops[index]!, site: site, to: &supports)
        }
        let b = pair.basin
        // A delivery end above a small open header basin.
        let basinTop = b.ground + 0.96 / metres
        let forward = simd_normalize(b.point - stations[stations.count - 2].point)
        let angle = atan2(forward.x, forward.y)
        let side = SIMD2(forward.y, -forward.x)
        let corners = span(b.point - forward * (1.95 / metres), b.point + forward * (1.95 / metres),
                           half: 1.95 / metres)
        let bottom = (BronzeHome.foundationSamples(corners).map(site.ground).min() ?? b.ground) - 0.15 / metres
        boxes.append(box(b.point, bottom: bottom, top: b.ground + 0.42 / metres,
                         width: 3.90 / metres, length: 3.90 / metres, angle: angle, colour: stone * 0.89))
        for sign: Float in [-1, 1] {
            boxes.append(box(b.point + side * (sign * 1.75 / metres), bottom: b.ground + 0.42 / metres,
                top: basinTop, width: 0.40 / metres, length: 3.90 / metres, angle: angle, colour: stone))
            let inlet = b.point + (side * (sign * 1.05) - forward * 1.75) / metres
            boxes.append(box(inlet, bottom: b.ground + 0.42 / metres,
                top: basinTop, width: 1.0 / metres, length: 0.40 / metres, angle: angle, colour: stone))
        }
        boxes.append(box(b.point + forward * (1.75 / metres), bottom: b.ground + 0.42 / metres,
            top: basinTop, width: 3.10 / metres, length: 0.40 / metres, angle: angle, colour: stone))
        let pool = span(b.point - forward * (1.55 / metres), b.point + forward * (1.55 / metres),
                        half: 1.55 / metres).map { SIMD3($0.x, b.ground + 0.63 / metres, $0.y) }
        quad(pool[0], pool[1], pool[2], pool[3], colour: flow, into: &channel)

        let head = pair.intake.bank
        let grades = BronzeHome.foundationSamples(square(head, half: 0.60 / metres)).map(site.ground)
        let rim = grades.max()! + 0.78 / metres
        boxes.append(box(head, bottom: grades.min()! - 0.15 / metres, top: rim,
                         width: 1.07 / metres, length: 1.07 / metres, angle: 0, colour: stone))
        boxes.append(box(head, bottom: rim, top: rim + 0.17 / metres,
                         width: 1.2 / metres, length: 1.2 / metres, angle: 0, colour: stone * 1.13))
        boxes.append(box(head, bottom: rim + 0.17 / metres, top: rim + 0.195 / metres,
                         width: 0.68 / metres, length: 0.64 / metres, angle: 0, colour: stone * 0.49))
        // The submerged feed enters the covered head box from the wet side.
        let neck = span(pair.intake.wet, head, half: 0.18 / metres)
        let wet = pair.intake.head - 0.05 / metres
        let intake = neck.enumerated().map { i, p in
            SIMD3(p.x, i == 0 || i == 3 ? wet : stations[0].level, p.y)
        }
        quad(intake[0], intake[1], intake[2], intake[3], colour: flow, into: &channel)
        return Supply(town: town, intake: pair.intake, stations: stations, basinGround: b.ground,
                      boxes: supports + boxes, supports: supports + [boxes[0], boxes[6]],
                      arches: arches, channel: channel)
    }

    private static func across(_ stations: [Station], index: Int) -> SIMD2<Float> {
        let p = stations[index].point
        let before = index == 0 ? stations[1].point - p : p - stations[index - 1].point
        let after = index == stations.count - 1 ? before : stations[index + 1].point - p
        let a = simd_normalize(before), b = simd_normalize(after)
        let tangent = simd_normalize(a + b)
        return SIMD2(-tangent.y, tangent.x) / max(0.72, simd_dot(a, tangent))
    }

    private static func square(_ p: SIMD2<Float>, half: Float) -> [SIMD2<Float>] {
        [p + SIMD2(-half, -half), p + SIMD2(half, -half),
         p + SIMD2(half, half), p + SIMD2(-half, half)]
    }

    static func crossingClearance(under soffit: Float, over trace: [SIMD2<Float>],
                                  roads: FieldSurface.Mask, streets: FieldSurface.Mask) -> Float? {
        let road = [roads.highestSurface(over: trace), streets.highestSurface(over: trace)].compactMap { $0 }.max()
        return road.map { soffit - $0 }
    }

    private static func span(_ a: SIMD2<Float>, _ b: SIMD2<Float>, half: Float) -> [SIMD2<Float>] {
        let d = simd_normalize(b - a)
        let side = SIMD2(-d.y, d.x) * half
        return [a - side, b - side, b + side, a + side]
    }

    private static func addPier(_ p: SIMD2<Float>, top: Float, site: BronzeLayout.Site, to boxes: inout [InstanceData]) {
        let grade = BronzeHome.foundationSamples(square(p, half: 0.50 / metres)).map(site.ground)
        let low = (grade.min() ?? top) - 0.20 / metres
        if top > low {
            boxes.append(box(p, bottom: low, top: top, width: 1.0 / metres, length: 1.0 / metres,
                             angle: 0, colour: stone * 0.92))
        }
    }

    private static func box(_ p: SIMD2<Float>, bottom: Float, top: Float, width: Float, length: Float,
                            angle: Float, colour: SIMD3<Float>) -> InstanceData {
        let model = translation(SIMD3(p.x, (top + bottom) * 0.5, p.y)) * rotationY(angle)
            * scaleMatrix(SIMD3(width, top - bottom, length))
        return InstanceData(model: model, color: SIMD4(colour, 0), material: SIMD4(2, 0, 0, 0))
    }

    private static func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>,
                             colour: SIMD3<Float>, flip: Bool = false, into mesh: inout [Vertex]) {
        let normal = simd_normalize(simd_cross(b - a, c - a))
        let reverse = flip || normal.y < -0.0001
        let winding = reverse ? [a, c, b, a, d, c] : [a, b, c, a, c, d]
        mesh += winding.map { Vertex(position: $0, normal: reverse ? -normal : normal,
                                     color: SIMD4(colour, 0)) }
    }
}
