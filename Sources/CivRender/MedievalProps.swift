import simd

/// Small work and household objects sit beside routes used to reach them.
enum MedievalProps {
    private static let metres = RiverGraph.metresPerUnit

    enum Kind: String, CaseIterable {
        case barrel, hamper, pitcher, crate
        var path: String { "variants/medieval-prop-" + rawValue }
    }

    enum Location: String, CaseIterable { case market, household, barn, quay }

    struct Item {
        let kind: Kind
        let location: Location
        let instance: InstanceData
        let outline: [SIMD2<Float>]
    }

    static func place(frontages: [MedievalHome.Frontage], access: [MedievalPublicSpace.Access],
                      farms: [MedievalFarm.Holding], quay: MedievalQuay.Landing?,
                      civic: FieldSurface.Mask, scene: WorldScene, site: BronzeLayout.Site,
                      occupied: FieldSurface.Mask) -> [Item] {
        let streets = scene.activityStreets
        let fields = scene.activityFields
        var blocked = site.solid
        blocked.insert(site.banks)
        blocked.insert(site.communal)
        blocked.insert(occupied)
        var ground = FieldSurface.Mask()
        ground.insert(streets)
        ground.insert(civic)
        ground.insert(fields)
        var result: [Item] = []
        let bounds = Dictionary(uniqueKeysWithValues: Kind.allCases.map {
            ($0, RiverPlacement.authoredBounds($0.path))
        })

        func place(_ kind: Kind, at point: SIMD2<Float>, facing: SIMD2<Float>,
                   location: Location) -> Bool {
            let heading = atan2(facing.x, facing.y)
            var model = translation(SIMD3(point.x, 0, point.y)) * rotationY(heading)
                * scaleMatrix(SIMD3(repeating: 1 / metres))
            guard let shape = bounds[kind], shape.count == 4 else { return false }
            let outline = RiverPlacement.transformed(shape, by: model)
            guard !blocked.intersectsFootprint(outline), !fields.intersectsFootprint(outline),
                  !site.roads.intersectsFootprint(outline),
                  site.river?.intersectsFootprint(outline, margin: 0.28 / metres) != true else { return false }
            let probes = BronzeHome.foundationSamples(outline)
            guard !ground.intersectsFootprint(outline), probes.allSatisfy(site.dry) else { return false }
            let grades = probes.map(site.ground)
            guard grades.count == probes.count, let low = grades.min(), let high = grades.max(),
                  high - low <= 0.10 / metres else { return false }
            model.columns.3.y = high
            let instance = InstanceData(model: model, color: SIMD4(1, 1, 1, 0), material: SIMD4(9, 0, 0, 0))
            result.append(.init(kind: kind, location: location, instance: instance, outline: outline))
            blocked.insertFootprint(outline)
            return true
        }

        func group(_ kinds: [Kind], beside point: SIMD2<Float>, toward facing: SIMD2<Float>,
                   location: Location, gap: Float) {
            let across = SIMD2(facing.y, -facing.x)
            for (index, kind) in kinds.enumerated() {
                let row = point + facing * (Float(index) * 0.75 / metres)
                for distance in [gap, gap + 0.55, gap + 1.10] {
                    let offset = across * (distance / metres)
                    if place(kind, at: row + offset, facing: facing, location: location)
                        || place(kind, at: row - offset, facing: facing, location: location) { break }
                }
            }
        }

        for market in access where market.kind == .market {
            let outward = simd_normalize(market.walk.a - market.walk.b)
            let centre = market.walk.a + outward * (0.70 / metres)
            group([.hamper, .barrel, .crate], beside: centre, toward: outward, location: .market, gap: 1.05)
        }
        for home in frontages {
            let outward = home.plot.frontage
            let point = home.apron.b + outward * (0.15 / metres)
            group([.pitcher, .hamper], beside: point, toward: outward, location: .household, gap: 1.20)
        }
        for farm in farms {
            let inward = simd_normalize(farm.entry.a - farm.entry.b)
            let barn = farm.barn.model.columns.3
            let rear = SIMD2(barn.x, barn.z) + inward * (4.30 / metres)
            group([.barrel, .crate], beside: rear, toward: inward, location: .barn, gap: 1.45)
        }
        if let quay {
            let shape = bounds[.crate] ?? []
            for stock in quay.cargo where shape.count == 4 {
                let crate = quayCrate(stock)
                let outline = RiverPlacement.transformed(shape, by: crate.model)
                result.append(.init(kind: .crate, location: .quay, instance: crate, outline: outline))
            }
        }
        return result
    }

    static func quayCrate(_ stock: InstanceData) -> InstanceData {
        // Match the envelope of the supported cargo box with the authored
        // crate. Both its lower surface and its clearance stay the same.
        let m = stock.model.columns
        let model = simd_float4x4(columns: (m.0 / 0.68, m.1 / 0.54, m.2 / 0.535,
                                          m.3 - m.1 * (0.15 / 0.54)))
        return InstanceData(model: model, color: SIMD4(1, 1, 1, 0), material: SIMD4(9, 0, 0, 0))
    }

}
