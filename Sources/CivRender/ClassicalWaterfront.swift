import simd

/// A sheltered timber quay with a dry yard and a paved connection to town.
enum ClassicalWaterfront {
    private static let metres = RiverGraph.metresPerUnit
    private static let deckHalf: Float = 1.45 / metres
    private static let wood = SIMD3<Float>(0.48, 0.33, 0.20)
    private static let stone = SIMD3<Float>(0.67, 0.59, 0.46)

    enum Rejection: String, Error { case riverMouth, exposed, steep, shallows }

    struct Shore {
        let town: Int32
        let point: SIMD2<Float>
        let outward: SIMD2<Float>
        var side: SIMD2<Float> { SIMD2(outward.y, -outward.x) }
    }

    struct Survey {
        let shore: Shore
        let root: SIMD2<Float>
        let tip: SIMD2<Float>
        let deck: Float
    }

    struct Port {
        let survey: Survey
        let berth: BronzeLayout.Walk
        let route: BronzeLayout.Walk
        let doorway: BronzeLayout.Walk
        let store: [SIMD2<Float>]
        let apron: [SIMD2<Float>]
        let boxes: [InstanceData]
        let roof: InstanceData
        let piles: [InstanceData]
        let paving: ClassicalPaving.MeshData
        let deck: ClassicalPaving.MeshData
        let deckSupports: [InstanceData]
        let warehouseBoxes: [InstanceData]
        let warehouseModel: simd_float4x4
    }

    static func shores(for town: Settlement, scene: WorldScene) -> [Shore] {
        let origin = SIMD2(town.x, town.z)
        var candidates: [Shore] = []
        for i in 0..<64 {
            let angle = Float(i) * .pi / 32
            let direction = SIMD2(cos(angle), sin(angle))
            for step in 4...62 {
                let p = origin + direction * (Float(step) * 4 / metres)
                guard scene.renderedTerrainHeight(at: p) <= RiverGraph.seaLevel,
                      scene.riverField.originalTerrain.originalTriangleHeight(at: p) <= RiverGraph.seaLevel
                else { continue }
                var wet = p, dry = p - direction * (4 / metres)
                guard scene.renderedTerrainHeight(at: dry) > RiverGraph.seaLevel else { break }
                for _ in 0..<9 {
                    let middle = (wet + dry) * 0.5
                    if scene.renderedTerrainHeight(at: middle) > RiverGraph.seaLevel {
                        dry = middle
                    } else {
                        wet = middle
                    }
                }
                let point = (wet + dry) * 0.5
                let d: Float = 1.25 / metres
                let dx = scene.renderedTerrainHeight(at: point + SIMD2(d, 0))
                    - scene.renderedTerrainHeight(at: point - SIMD2(d, 0))
                let dz = scene.renderedTerrainHeight(at: point + SIMD2(0, d))
                    - scene.renderedTerrainHeight(at: point - SIMD2(0, d))
                let gradient = SIMD2(dx, dz)
                guard simd_length_squared(gradient) > 0 else { break }
                candidates.append(Shore(town: town.id, point: point, outward: -simd_normalize(gradient)))
                break
            }
        }
        return candidates.enumerated().sorted {
            let a = simd_distance_squared($0.element.point, origin), b = simd_distance_squared($1.element.point, origin)
            return a == b ? $0.offset < $1.offset : a < b
        }.map(\.element)
    }

    static func survey(_ shore: Shore, scene: WorldScene, modern: Bool = false) throws -> Survey {
        let sea = RiverGraph.seaLevel
        let original = scene.riverField.originalTerrain
        let mouth = scene.riverField.network.contains { reach in
            reach.endpoint == .coastalMouth && reach.samples.last.map {
                simd_distance(shore.point, $0.position) < 28 / metres
            } == true
        }
        guard !mouth else { throw Rejection.riverMouth }

        func offshore(_ point: SIMD2<Float>, depth: Float) -> Bool {
            scene.renderedTerrainHeight(at: point) < sea - depth / metres
                && original.originalTriangleHeight(at: point) < sea
        }
        let axis = shore.outward, side = shore.side
        let water = shore.point + axis * (6 / metres)
        guard (1...10).allSatisfy({ offshore(water + axis * (Float($0) * 4 / metres), depth: 0.8) })
        else { throw Rejection.shallows }
        // A headland or spit must screen a perceptible part of the seaward
        // horizon. Test both flanks, above the high-water line.
        let lee = [Float(-1), 1].contains { sign in
            let blocked = [Float(68), 78, 88].filter { bearing in
                let angle = bearing * .pi / 180
                let ray = axis * cos(angle) + side * (sin(angle) * sign)
                return (4...25).contains {
                    let q = water + ray * (Float($0) * 5 / metres)
                    return original.originalTriangleHeight(at: q) >= 1.6 / metres
                }
            }
            return blocked.count >= 2
        }
        guard lee else { throw Rejection.exposed }

        for land: Float in [1.55, 2.25, 3.0, 4.5, 6, 7.5, 9] {
            let root = shore.point - axis * (land / metres)
            let row = [Float(-1), 0, 1].map { scene.renderedTerrainHeight(at: root + side * ($0 * deckHalf)) }
            guard let high = row.max(), let low = row.min(), low > 0.4 / metres,
                  high < 2.6 / metres, high - low < 0.46 / metres else { continue }
            let lengths: [Float] = modern ? [1.25, 1.55, 1.9, 2.6, 3.3, 4.2, 5.3, 6.5, 8, 10, 12, 15, 18]
                : [1.25, 1.55, 1.9, 2.6, 3.3, 4.2, 5.3, 6.5, 8]
            for distance in lengths {
                let tip = shore.point + axis * (distance / metres)
                // The first shallow landing can suit rowing craft but leave
                // the crane or stern aground. Continue the same survey offshore.
                if modern && (!offshore(tip - axis * (0.12 / metres), depth: 0.45)
                    || !offshore(tip + axis * (0.55 / metres), depth: 0.80)) { continue }
                let berth = tip + axis * (2.1 / metres)
                let berthWidth: Float = 1.3 / metres
                guard (0...22).allSatisfy({ row in
                    [Float(-1), 0, 1].allSatisfy {
                        offshore(berth + axis * (Float(row) / metres) + side * ($0 * berthWidth), depth: 0.85)
                    }
                }), !scene.riverField.intersectsFootprint(
                    rect(berth + axis * (10 / metres), shore: shore, halfWidth: berthWidth, halfDepth: 11 / metres),
                    margin: 1 / metres) else { continue }
                let pileRow = tip - axis * (0.50 / metres)
                let load = [Float(-1), 1].map { scene.renderedTerrainHeight(at: pileRow + side * ($0 * deckHalf * 0.78)) }
                guard load.min()! >= sea - 7 / metres else { continue }
                let deck = high + 0.08 / metres
                let length = simd_distance(root, tip)
                let supportsDeck = (0...12).allSatisfy { i in
                    let f = Float(i) / 12
                    let centre = root + (tip - root) * f
                    return [Float(-1), 1].allSatisfy {
                        scene.renderedTerrainHeight(at: centre + side * ($0 * deckHalf)) <= deck + 0.025 / metres
                    }
                }
                if supportsDeck, length >= 2.8 / metres {
                    return Survey(shore: shore, root: root, tip: tip, deck: deck)
                }
            }
        }
        throw Rejection.steep
    }

    static func place(towns: [Settlement], scene: WorldScene, site: BronzeLayout.Site,
                      streets: FieldSurface.Mask, clearance: FieldSurface.Mask, era: Era = .classical) -> Port? {
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        for town in towns.sorted(by: { $0.id < $1.id }) where town.population >= 100 {
            for shore in shores(for: town, scene: scene) {
                guard let survey = try? survey(shore, scene: scene, modern: era == .modern),
                      let port = fit(survey, town: town, scene: scene, site: site, streets: streets,
                                     fields: fields, clearance: clearance, era: era) else { continue }
                return port
            }
        }
        return nil
    }

    private static func fit(_ survey: Survey, town: Settlement, scene: WorldScene, site: BronzeLayout.Site,
                            streets: FieldSurface.Mask, fields: FieldSurface.Mask,
                            clearance: FieldSurface.Mask, era: Era) -> Port? {
        let shore = survey.shore
        let dir = shore.outward, side = shore.side
        let root = survey.root
        let apronCentre = root - dir * (2.4 / metres)
        let apron = rect(apronCentre, shore: shore, halfWidth: 2.95 / metres, halfDepth: 2.4 / metres)
        let deckFoot = rect((root + survey.tip) * 0.5, shore: shore, halfWidth: deckHalf,
                            halfDepth: simd_distance(root, survey.tip) * 0.5)
        func clear(_ footprint: [SIMD2<Float>]) -> Bool {
            !site.solid.intersectsFootprint(footprint) && !clearance.intersectsFootprint(footprint)
                && !fields.intersectsFootprint(footprint) && !site.banks.intersectsFootprint(footprint)
                && site.river?.intersectsFootprint(footprint, margin: 0.45 / metres) != true
        }
        func dry(_ p: SIMD2<Float>) -> Bool { site.ground(p) > 0.35 / metres }
        guard clear(deckFoot), clear(apron), !site.roads.intersectsFootprint(deckFoot),
              !streets.intersectsFootprint(deckFoot), BronzeHome.foundationSamples(apron).allSatisfy(dry)
        else { return nil }

        if era == .industrial || era == .modern {
            let lip = survey.tip - dir * (0.12 / metres)
            let near = survey.tip + dir * (0.55 / metres)
            guard site.ground(lip) < RiverGraph.seaLevel - 0.45 / metres,
                  site.ground(near) < RiverGraph.seaLevel - 0.80 / metres,
                  !streets.intersectsFootprint(apron), !site.roads.intersectsFootprint(apron)
            else { return nil }
        }
        if era == .modern {
            guard simd_distance(survey.root,survey.tip) * metres >= 3.5,
                  ModernPort.navigable(survey, scene: scene) else { return nil }
        }
        let quay = makeDeck(survey, scene: scene)
        let centre = SIMD2(town.x, town.z)
        let inward = simd_normalize(centre - apronCentre)
        let lateral = SIMD2(-inward.y, inward.x)
        let apronPatch: FieldSurface.GroundPatch
        if era == .modern {
            apronPatch = .init(outline: apron, colour: SIMD4(0.52,0.54,0.55,Float(RoadSurface.macadam.rawValue)),
                               centre: apronCentre, across: side)
        } else if era == .renaissance || era == .industrial {
            apronPatch = .init(outline: apron, colour: SIMD4(0.63, 0.48, 0.37, Float(RoadSurface.brick.rawValue)),
                               centre: apronCentre, across: side)
        } else if era == .medieval {
            apronPatch = .init(outline: apron, colour: SIMD4(0.48, 0.41, 0.31, Float(RoadSurface.gravel.rawValue)),
                               centre: apronCentre, across: side)
        } else {
            apronPatch = ClassicalPaving.patch(apron, centre: apronCentre, across: side, colour: stone)
        }
        let apronToDeck = BronzeLayout.Walk(a: apronCentre, b: root + dir * (1.5 / metres))
        let storeOffsets: [Float] = [0, 1.4, 2.8]
        for (offset, sign) in storeOffsets.flatMap({ offset in [Float(-1), 1].map { (offset, $0) } }) {
            let storeCentre = apronCentre + side * (sign * 5.0 / metres) - dir * (offset / metres)
            let store = rect(storeCentre, shore: shore, halfWidth: 1.77 / metres, halfDepth: 2.12 / metres)
            let storeProbes = BronzeHome.foundationSamples(store)
            let grades = storeProbes.map(site.ground)
            guard clear(store), !site.roads.intersectsFootprint(store), !streets.intersectsFootprint(store),
                  storeProbes.allSatisfy(dry), let high = grades.max(), let low = grades.min(),
                  high - low < 2.15 / metres else { continue }
            let door = storeCentre - side * (sign * 1.77 / metres)
            let doorway = BronzeLayout.Walk(a: door - side * (sign * 0.16 / metres),
                                            b: apronCentre - dir * (min(offset, 1.8) / metres))
            let doorPatch = ClassicalPaving.path(doorway)
            guard clear(doorway.outline), !intersects(doorway.outline, store),
                  abs(high + 0.09 / metres - site.ground(doorway.a)) < 0.62 / metres
            else { continue }
            for degrees: Float in [0, -12, 12, -24, 24, -36, 36, -48, 48, -65, 65] {
                let angle = degrees * .pi / 180
                let direction = inward * cos(angle) + lateral * sin(angle)
                let maxDistance = min(190, Int(simd_distance(apronCentre, centre) * metres + 12))
                guard maxDistance >= 4 else { continue }
                for length in 4...maxDistance {
                    let end = apronCentre + direction * (Float(length) / metres)
                    let radius = CityBuilder.cityRadius(town.population)
                    guard simd_distance(end, centre) <= radius * 1.22, streets.covers(end) else { continue }
                    let route = BronzeLayout.Walk(a: apronCentre, b: end)
                    guard clear(route.outline), !intersects(route.outline, store),
                          route.samples(step: 1.0 / metres).allSatisfy(dry) else { continue }
                    var obstacle = clearance
                    obstacle.insertFootprint(store)
                    let paving = ClassicalPaving.drape([apronPatch, doorPatch, ClassicalPaving.path(route)],
                                                        scene: scene, streets: streets, reserved: obstacle)
                    let paved = [paving.mask, streets, site.roads]
                    func connected(_ walk: BronzeLayout.Walk, on surfaces: [FieldSurface.Mask]) -> Bool {
                        if era == .classical { return ClassicalPaving.connected(walk, on: surfaces) }
                        let heading = simd_normalize(walk.b - walk.a)
                        let cross = SIMD2(heading.y, -heading.x)
                        let laneOffset: Float = era == .renaissance || era == .industrial ? 0.30 : 0.28
                        return [-laneOffset, 0, laneOffset].allSatisfy { shift in
                            let offset = cross * (shift / metres)
                            return ClassicalPaving.connected(.init(a: walk.a + offset, b: walk.b + offset), on: surfaces)
                        }
                    }
                    guard connected(route, on: paved), connected(doorway, on: paved),
                          connected(apronToDeck, on: paved + [quay.mesh.mask]) else { continue }
                    let warehouse = storehouse(storeCentre, facing: -side * sign, base: low, grade: high,
                                               era: era)
                    let floor = high + 0.09 / metres
                    guard let threshold = ClassicalPaving.height(doorway.a, in: paved),
                          floor - threshold >= -0.25 / metres, floor - threshold < 0.62 / metres else { continue }
                    let step: [InstanceData]
                    if floor - threshold > 0.33 / metres {
                        let facing = -side * sign
                        let p = door + facing * (0.20 / metres)
                        let base = min(site.ground(p), threshold) - 0.12 / metres
                        step = [box(p, base, (floor + threshold) * 0.5, width: 1.35, depth: 0.40,
                                    heading: atan2(facing.x, facing.y), colour: stone)]
                    } else {
                        step = []
                    }
                    let berth = BronzeLayout.Walk(a: survey.tip + dir * (2.1 / metres),
                                                b: survey.tip + dir * (24 / metres))
                    let crane = era == .industrial ? IndustrialWharf.crane(survey) : []
                    return Port(survey: survey, berth: berth, route: route, doorway: doorway,
                                store: store, apron: apron, boxes: quay.boxes + warehouse.boxes + step + crane,
                                roof: warehouse.roof, piles: quay.piles, paving: paving, deck: quay.mesh,
                                deckSupports: quay.boxes + step,
                                warehouseBoxes: warehouse.boxes + step,
                                warehouseModel: translation(SIMD3(storeCentre.x, floor, storeCentre.y))
                                    * rotationY(atan2(-side.x * sign, -side.y * sign))
                                    * scaleMatrix(SIMD3(repeating: 1 / metres)))
                }
            }
        }
        return nil
    }

    private static func intersects(_ a: [SIMD2<Float>], _ b: [SIMD2<Float>]) -> Bool {
        var mask = FieldSurface.Mask()
        mask.insertFootprint(b)
        return mask.intersectsFootprint(a)
    }

    private static func rect(_ p: SIMD2<Float>, shore: Shore, halfWidth: Float, halfDepth: Float) -> [SIMD2<Float>] {
        let a = shore.side * halfWidth, b = shore.outward * halfDepth
        return [p - a - b, p + a - b, p + a + b, p - a + b]
    }

    private static func makeDeck(_ survey: Survey, scene: WorldScene)
        -> (mesh: ClassicalPaving.MeshData, boxes: [InstanceData], piles: [InstanceData]) {
        let axis = survey.shore.outward, side = survey.shore.side
        let length = simd_distance(survey.root, survey.tip)
        let heading = atan2(axis.x, axis.y)
        let rootEnds = [Float(-1), 0, 1].map {
            scene.renderedTerrainHeight(at: survey.root + side * ($0 * deckHalf)) + FieldSurface.cropLift
        }
        let count = Int(ceil(length / (0.33 / metres)))
        func point(_ t: Float, _ edge: Int) -> SIMD3<Float> {
            let p = survey.root + axis * t + side * (Float(edge - 1) * deckHalf)
            let f = min(t / (1.65 / metres), 1)
            return SIMD3(p.x, rootEnds[edge] * (1 - f) + survey.deck * f, p.y)
        }
        var mesh = ClassicalPaving.MeshData()
        for i in 0..<count {
            let a = Float(i) * length / Float(count), b = Float(i + 1) * length / Float(count)
            let tone: Float = [0.89, 1.02, 0.96, 1.08, 1.0][i % 5]
            for edge in 0..<2 {
                quad(point(a, edge), point(a, edge + 1), point(b, edge + 1), point(b, edge),
                     colour: wood * tone, into: &mesh)
            }
        }
        var piles: [InstanceData] = []
        for row: Float in [1.2 / metres, length * 0.48, length - 0.5 / metres] {
            for edge: Float in [-1, 1] {
                let p = survey.root + axis * row + side * (edge * deckHalf * 0.78)
                let foot = rect(p, shore: survey.shore, halfWidth: 0.19 / metres, halfDepth: 0.19 / metres)
                let ground = BronzeHome.foundationSamples(foot).map(scene.renderedTerrainHeight(at:)).min()!
                piles.append(box(p, ground - 0.18 / metres, survey.deck + 0.35 / metres,
                                 width: 0.38, depth: 0.38, heading: heading, colour: wood * 0.69))
            }
        }
        var boxes = piles
        if length > 2 / metres {
            for sign: Float in [-1, 1] {
                let p = survey.root + axis * ((length + 1.65 / metres) * 0.5) + side * (sign * deckHalf * 0.86)
                boxes.append(box(p, survey.deck - 0.34 / metres, survey.deck - 0.025 / metres,
                                 width: 0.21, depth: (length - 1.65 / metres) * metres,
                                 heading: heading, colour: wood * 0.75))
            }
        }
        return (mesh, boxes, piles)
    }

    private static func storehouse(_ p: SIMD2<Float>, facing: SIMD2<Float>, base: Float,
                                   grade: Float, era: Era)
        -> (boxes: [InstanceData], roof: InstanceData) {
        let angle = atan2(facing.x, facing.y)
        let side = SIMD2(facing.y, -facing.x)
        let floor = grade + 0.09 / metres
        let eave = floor + 2.55 / metres
        var boxes = [box(p, base - 0.16 / metres, floor, width: 3.96, depth: 3.39, heading: angle, colour: stone * 0.85)]
        let plaster = era == .modern ? SIMD3<Float>(0.39,0.48,0.52)
            : era == .industrial ? SIMD3<Float>(0.51, 0.23, 0.16)
            : era == .renaissance ? SIMD3<Float>(0.65, 0.45, 0.37) : SIMD3(0.77, 0.68, 0.52)
        for sign: Float in [-1, 1] {
            boxes.append(box(p + side * (sign * 1.84 / metres), floor, eave,
                             width: 0.28, depth: 3.39, heading: angle, colour: plaster))
            boxes.append(box(p + (side * (sign * 1.33) + facing * 1.57) / metres, floor, eave,
                             width: 1.28, depth: 0.25, heading: angle, colour: plaster))
        }
        boxes.append(box(p - facing * (1.57 / metres), floor, eave,
                         width: 3.40, depth: 0.26, heading: angle, colour: plaster * 0.88))
        boxes.append(box(p + facing * (1.57 / metres), floor + 1.88 / metres, eave,
                         width: 1.54, depth: 0.30, heading: angle, colour: wood * 0.66))
        for sign: Float in [-1, 1] {
            let post = p + (facing * 1.60 + side * (sign * 0.70)) / metres
            boxes.append(box(post, floor, eave, width: 0.13, depth: 0.18, heading: angle, colour: wood * 0.65))
        }
        if era == .industrial || era == .modern {
            for sign: Float in [-1, 1] {
                let wall = p + side * (sign * 1.99 / metres)
                for z: Float in [-0.83, 0.83] {
                    let window = wall + facing * (z / metres)
                    boxes.append(box(window, floor + 1.05 / metres, floor + 2.14 / metres,
                                     width: 0.08, depth: 1.06, heading: angle, colour: SIMD3(0.16, 0.22, 0.26)))
                    boxes.append(box(window, floor + 2.14 / metres, floor + 2.3 / metres,
                                     width: 0.16, depth: 1.2, heading: angle, colour: stone))
                    boxes.append(box(window, floor + 1.05 / metres, floor + 2.14 / metres,
                                     width: 0.11, depth: 0.07, heading: angle, colour: stone))
                }
            }
        }
        let roofColour = era == .industrial || era == .modern ? SIMD4<Float>(0.22, 0.24, 0.27, 0) : SIMD4(0.63, 0.27, 0.15, 0)
        let roof = InstanceData(model: translation(SIMD3(p.x, eave, p.y)) * rotationY(angle)
            * scaleMatrix(SIMD3(4.24, 1.15, 3.54) / metres),
            color: roofColour, material: SIMD4(3, 0, 0, 0))
        return (boxes, roof)
    }

    private static func box(_ p: SIMD2<Float>, _ base: Float, _ top: Float, width: Float, depth: Float,
                            heading: Float, colour: SIMD3<Float>) -> InstanceData {
        InstanceData(model: translation(SIMD3(p.x, (base + top) / 2, p.y)) * rotationY(heading)
            * scaleMatrix(SIMD3(width / metres, top - base, depth / metres)), color: SIMD4(colour, 0))
    }

    private static func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>,
                             colour: SIMD3<Float>, into mesh: inout ClassicalPaving.MeshData) {
        let normal = simd_normalize(simd_cross(b - a, c - a))
        let base = UInt32(mesh.vertices.count)
        mesh.vertices += [a, b, c, d].map { Vertex(position: $0, normal: normal.y < 0 ? -normal : normal,
                                                    color: SIMD4(colour, 0)) }
        mesh.indices += normal.y < 0 ? [base, base + 2, base + 1, base, base + 3, base + 2]
                                      : [base, base + 1, base + 2, base, base + 2, base + 3]
    }
}
