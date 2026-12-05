import simd

/// Dress a surveyed landing with a Medieval store, cargo, and a shallow-draft coaster.
enum MedievalQuay {
    static let storePath = "variants/medieval-quay-store"
    static let coasterPath = "variants/medieval-moored-coaster"
    static let paths = [storePath, coasterPath]
    private static let metres = RiverGraph.metresPerUnit

    struct Landing {
        let port: ClassicalWaterfront.Port
        let storehouse: InstanceData
        let coaster: InstanceData
        let cargo: [InstanceData]
        let mooring: InstanceData
    }

    static func place(towns: [Settlement], scene: WorldScene, site: BronzeLayout.Site,
                      streets: FieldSurface.Mask, reserved: FieldSurface.Mask) -> Landing? {
        guard let port = ClassicalWaterfront.place(towns: towns, scene: scene, site: site,
                                                   streets: streets, clearance: reserved, era: .medieval) else { return nil }
        let shore = port.survey.shore
        let outward = shore.outward
        let heading = atan2(outward.x, outward.y)
        let sea = RiverGraph.seaLevel
        // The hull's draft and full width fit inside the surveyed berth from
        // the stern aft of the first bench through the stem.
        let berth = port.berth.a + outward * (3.12 / metres)
        let boat = translation(SIMD3(berth.x, sea, berth.y)) * rotationY(heading)
            * scaleMatrix(SIMD3(repeating: 1 / metres))
        let landing = port.survey.tip - outward * (0.42 / metres)
        let cleat = landing + shore.side * (1.12 / metres)
        let stern = berth - outward * (2.78 / metres)
        let slackStart = SIMD3(cleat.x, port.survey.deck + 0.15 / metres, cleat.y)
        let slackEnd = SIMD3(stern.x, sea + 0.66 / metres, stern.y)
        let rope = timberLink(slackStart, slackEnd)

        let apron = port.route.a
        var keepClear = reserved
        keepClear.insert(site.solid)
        keepClear.insert(site.banks)
        keepClear.insertFootprint(port.route.outline)
        keepClear.insertFootprint(port.doorway.outline)
        let toDeck = BronzeLayout.Walk(a: apron, b: port.survey.root)
        keepClear.insertFootprint(toDeck.outline)
        let surface = port.paving.mask
        var cargo: [InstanceData] = []
        func stack(at centre: SIMD2<Float>, width: Float, depth: Float, on support: FieldSurface.Mask) {
            let base = translation(SIMD3(centre.x, 0, centre.y)) * rotationY(heading)
                * scaleMatrix(SIMD3(width / metres, 1, depth / metres))
            let outline = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: base)
            guard !keepClear.intersectsFootprint(outline),
                  site.river?.intersectsFootprint(outline, margin: 0.3 / metres) != true else { return }
            let probes = BronzeHome.foundationSamples(outline)
            let samples = probes.compactMap(support.height)
            guard samples.count == probes.count, let low = samples.min(), let high = samples.max(),
                  high - low < 0.17 / metres else { return }
            let height = high - low + (cargo.count.isMultiple(of: 2) ? 0.58 : 0.47) / metres
            var model = base
            model.columns.1.y = height
            model.columns.3.y = low + height * 0.5
            cargo.append(InstanceData(model: model, color: SIMD4(0.45, 0.29, 0.15, 0)))
            keepClear.insertFootprint(outline)
        }
        for sign: Float in [-1, 1] {
            for (across, along) in [(Float(2.1), Float(-0.9)), (2.1, 0.6), (1.60, -1.45),
                                      (2.48, -1.45), (2.48, 1.30), (1.60, 1.30)] {
                let centre = apron + shore.side * (sign * across / metres) + outward * (along / metres)
                stack(at: centre, width: 0.58, depth: 0.64, on: surface)
                if cargo.count >= 2 { break }
            }
            if cargo.count >= 3 { break }
        }
        // A narrow apron can share its dry working space with the deck.
        // Reserve the middle of the deck and the pile heads.
        if cargo.isEmpty {
            let end = port.survey.tip
            keepClear.insertFootprint(BronzeLayout.Walk(a: port.survey.root, b: end).outline)
            for pile in port.piles {
                keepClear.insertFootprint(RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: pile.model))
            }
            let deck = port.deck.mask
            for side: Float in [-1, 1] {
                for setback: Float in [1.12, 1.58, 1.94] {
                    let centre = end - outward * (setback / metres) + shore.side * (side * 1.05 / metres)
                    stack(at: centre, width: 0.41, depth: 0.48, on: deck)
                    if !cargo.isEmpty { break }
                }
                if !cargo.isEmpty { break }
            }
        }

        return Landing(port: port,
            storehouse: InstanceData(model: port.warehouseModel, color: SIMD4(1, 1, 1, 0), material: SIMD4(9, 0, 0, 0)),
            coaster: InstanceData(model: boat, color: SIMD4(1, 1, 1, 0), material: SIMD4(9, 0, 0, 0)),
            cargo: cargo, mooring: rope)
    }

    private static func timberLink(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> InstanceData {
        let forward = simd_normalize(b - a)
        let side = simd_normalize(simd_cross(SIMD3<Float>(0, 1, 0), forward))
        let up = simd_cross(forward, side)
        let braid = 0.037 / metres
        let model = simd_float4x4(columns: (SIMD4(side * braid, 0), SIMD4(up * braid, 0),
                                          SIMD4(b - a, 0), SIMD4((a + b) * 0.5, 1)))
        return InstanceData(model: model, color: SIMD4(0.42, 0.32, 0.20, 0))
    }
}
