import simd

/// Shop displays and dry cargo at the edge of the landing apron.
enum ClassicalMarket: String, CaseIterable {
    case pottery, amphora, basket, balance, stall

    var path: String { "variants/classical-market-" + rawValue }
    static let tableHeight: Float = 0.88 // Authored metres, measured at the stall's tabletop.
    private static let metres = RiverGraph.metresPerUnit

    enum Location { case shop, landing }

    struct Item {
        let kind: ClassicalMarket
        let instance: InstanceData
        let outline: [SIMD2<Float>]
    }

    struct Display {
        let location: Location
        let town: Int32
        let facing: SIMD2<Float>
        let items: [Item]
    }

    static func place(entrances: [ClassicalHome.Entrance], towns: [Settlement],
                      port: ClassicalWaterfront.Port?, scene: WorldScene, site: BronzeLayout.Site,
                      streets: FieldSurface.Mask, occupied: FieldSurface.Mask) -> [Display] {
        let loaded = Set(scene.buildingMeshes.map(\.path))
        guard allCases.allSatisfy({ loaded.contains($0.path) }) else { return [] }
        let bounds = Dictionary(uniqueKeysWithValues: allCases.map { ($0, RiverPlacement.authoredBounds($0.path)) })
        guard bounds.values.allSatisfy({ $0.count == 4 }) else { return [] }

        var reserved = occupied
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        var result: [Display] = []
        var fittedTowns: Set<Int32> = []
        for entrance in entrances where entrance.form == .shop {
            let start = entrance.walk.a
            guard let town = towns.min(by: {
                let a = simd_distance_squared(start, SIMD2($0.x, $0.z))
                let b = simd_distance_squared(start, SIMD2($1.x, $1.z))
                return a == b ? $0.id < $1.id : a < b
            }), !fittedTowns.contains(town.id) else { continue }

            let facing = simd_normalize(entrance.walk.b - start)
            let side = SIMD2(facing.y, -facing.x)
            let offsets: [Float] = [-2.1, 2.1, -2.6, 2.6, -3.1, 3.1]
            let candidates = ([0.84, 1.16, 1.52, 1.90] as [Float]).flatMap { depth in
                offsets.map { start + (facing * depth + side * $0) / metres }
            }
            for point in candidates {
                guard let stall = ground(.stall, at: point, facing: facing, bounds: bounds[.stall]!,
                    surface: { p in streets.covers(p) ? nil : site.ground(p) },
                    site: site, fields: fields, reserved: reserved),
                    !streets.intersectsFootprint(stall.outline) else { continue }
                let pottery = onTable(.pottery, offset: -0.39, stall: stall, bounds: bounds[.pottery]!)
                let balance = onTable(.balance, offset: 0.43, stall: stall, bounds: bounds[.balance]!)
                result.append(Display(location: .shop, town: town.id, facing: facing, items: [stall, pottery, balance]))
                reserved.insertFootprint(stall.outline)
                fittedTowns.insert(town.id)
                break
            }
        }

        if let port {
            let shore = port.survey.shore
            reserved.insertFootprint(port.route.outline)
            reserved.insertFootprint(port.doorway.outline)
            let toQuay = BronzeLayout.Walk(a: port.route.a, b: port.survey.root + shore.outward * (1.5 / metres))
            reserved.insertFootprint(toQuay.outline)

            let flanks: [Float] = [-2.28, 2.28, -1.63, 1.63, -2.54, 2.54, -1.29, 1.29]
            let candidates = ([1.13, 0.55, 1.69, -0.03, -0.61, -1.19, -1.77] as [Float]).flatMap { depth in
                flanks.map { port.route.a + (shore.side * $0 + shore.outward * depth) / metres }
            }
            var items: [Item] = []
            let apron = port.paving.mask
            for kind: Self in [.amphora, .basket, .amphora, .basket] {
                for point in candidates {
                    guard let item = ground(kind, at: point, facing: shore.outward, bounds: bounds[kind]!,
                        surface: apron.height(at:), site: site, fields: fields,
                        reserved: reserved, maxGrade: 0.32) else { continue }
                    reserved.insertFootprint(item.outline)
                    items.append(item)
                    break
                }
            }
            if !items.isEmpty { result.append(Display(location: .landing, town: shore.town, facing: shore.outward, items: items)) }
        }
        return result
    }

    private static func ground(_ kind: Self, at point: SIMD2<Float>, facing: SIMD2<Float>,
                               bounds: [SIMD2<Float>], surface: (SIMD2<Float>) -> Float?,
                               site: BronzeLayout.Site, fields: FieldSurface.Mask,
                               reserved: FieldSurface.Mask, maxGrade: Float = 0.18) -> Item? {
        let side = SIMD2(facing.y, -facing.x)
        var model = translation(SIMD3(point.x, 0, point.y))
            * rotationY(atan2(facing.x, facing.y)) * scaleMatrix(SIMD3(repeating: 1 / metres))
        let outline = RiverPlacement.transformed(bounds, by: model)
        guard site.clear(outline, margin: 0.25 / metres), !site.communal.intersectsFootprint(outline),
              !fields.intersectsFootprint(outline), !reserved.intersectsFootprint(outline),
              let base = surface(point) else { return nil }

        // Fit the feet to the support plane with vertical posts and modest grade.
        let run: Float = 0.20 / metres
        guard let across = surface(point + side * run), let ahead = surface(point + facing * run),
              abs(across - base) <= run * maxGrade, abs(ahead - base) <= run * maxGrade else { return nil }
        let dx = (across - base) / 0.20, dz = (ahead - base) / 0.20
        guard BronzeHome.foundationSamples(bounds).allSatisfy({ local in
            let p = point + (side * local.x + facing * local.y) / metres
            guard let y = surface(p) else { return false }
            return abs(y - (base + dx * local.x + dz * local.y)) <= 0.025 / metres
        }) else { return nil }
        model.columns.0.y = dx
        model.columns.2.y = dz
        model.columns.3.y = base
        return item(kind, model: model, bounds: bounds)
    }

    private static func onTable(_ kind: Self, offset: Float, stall: Item, bounds: [SIMD2<Float>]) -> Item {
        item(kind, model: stall.instance.model * translation(SIMD3(offset, tableHeight, 0)), bounds: bounds)
    }

    private static func item(_ kind: Self, model: simd_float4x4, bounds: [SIMD2<Float>]) -> Item {
        Item(kind: kind, instance: InstanceData(model: model, color: SIMD4(1, 1, 1, 0),
            material: SIMD4(9, 0, 0, 0)), outline: RiverPlacement.transformed(bounds, by: model))
    }
}
