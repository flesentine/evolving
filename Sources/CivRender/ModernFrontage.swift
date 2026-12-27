import simd

enum ModernFrontage: String, CaseIterable {
    case courts, exchange, lantern, spire, terraces, twins
    static let towers: [Self] = [.courts, .exchange, .lantern, .spire, .terraces, .twins]
    static let detailDistance = Float(180) / RiverGraph.metresPerUnit
    var isTower: Bool { Self.towers.contains(self) }

    case espresso, produce, books
    static let informationShops: [Self] = [.espresso, .produce, .books]
    var isInformationShop: Bool { Self.informationShops.contains(self) }

    case solar, pair, garden, flats
    static let informationHomes: [Self] = [.solar, .pair, .garden, .flats]

    case terrace, semi, bungalow, detached
    case bakeryCafe = "bakery-cafe"
    case booksNews = "books-news"
    case chemistBarber = "chemist-barber"

    case walkup, office
    case balconyFlats = "balcony-flats"

    static let blocks: [Self] = [.walkup, .balconyFlats, .office]
    static let homes: [Self] = [.terrace, .semi, .bungalow, .detached]
    static let shops: [Self] = [.bakeryCafe, .booksNews, .chemistBarber]

    private static let metres = RiverGraph.metresPerUnit
    var path: String {
        if isTower { return "variants/information-tower-" + rawValue }
        return (isInformationShop || Self.informationHomes.contains(self) ? "variants/information-" : "variants/modern-") + rawValue
    }

    struct Lot {
        let plot: Plot
        let cell: Float
        let seed: UInt64
        let town: Int32
        let population: Float

        // Restrict taller buildings to busier streets and larger settlements.
        var block: ModernFrontage? {
            guard population >= 500, plot.frontageRank <= 1 else { return nil }
            if population >= 5_000 && plot.ring <= 4 { return .office }
            guard plot.district == .residential else { return nil }
            if population >= 2_000 && plot.ring <= 4 { return .balconyFlats }
            return .walkup
        }

        func choice(from options: [ModernFrontage]) -> ModernFrontage {
            let x = UInt64(truncatingIfNeeded: plot.cellIndex.x) & 0xffff_ffff
            let z = UInt64(truncatingIfNeeded: plot.cellIndex.y) << 32
            let townKey = UInt64(truncatingIfNeeded: town) &* 0x9E37_79B9_7F4A_7C15
            var rng = SplitMix64(seed: seed ^ townKey ^ x ^ z)
            return options[Int(rng.next() % UInt64(options.count))]
        }
    }

    // Authored path centres in metres, at the garden gate or pavement edge.
    var doors: [Float] {
        switch self {
        case .espresso, .produce, .books: return [-2.85, 0]
        case .courts, .exchange, .lantern, .spire, .terraces, .twins: return [0]
        case .pair: return [-0.83, 0.83]
        case .solar, .garden, .flats: return [0]
        case .terrace: return [-3.9, -0.8, 2.3]
        case .semi: return [-3.39, 3.39]
        case .bungalow, .walkup, .balconyFlats, .office: return [0]
        case .detached: return [0.33]
        case .bakeryCafe, .booksNews, .chemistBarber: return [-3, 3]
        }
    }

    func entranceClearance(bounds: [SIMD2<Float>], model: simd_float4x4) -> [[SIMD2<Float>]] {
        let lip = bounds[2].y
        return doors.map { door in
            RiverPlacement.transformed([
                SIMD2(door - 0.52, lip), SIMD2(door + 0.52, lip),
                SIMD2(door + 0.52, lip + 0.85), SIMD2(door - 0.52, lip + 0.85),
            ], by: model)
        }
    }

    static func place(in geometry: inout CityBuilder.Geometry, scene: WorldScene,
                      site: inout BronzeLayout.Site, clearance: inout FieldSurface.Mask,
                      layout: inout ModernNeighbourhood.Layout, information: Bool = false) {
        // Keep each fallback plot occupied until its turn. Exclude only its own
        // original rectangle so a failed fit never costs a neighbour its house.
        var originals = FieldSurface.Mask()
        typealias Entry = (String, Lot, InstanceData, Range<Int>)
        var lots: [Entry] = []
        var remaining: [Entry] = []
        for path in geometry.modernPlots.keys.sorted() {
            guard let plots = geometry.modernPlots[path], let entries = geometry.buildings[path] else { continue }
            let bounds = RiverPlacement.authoredBounds(path)
            geometry.buildings[path] = entries.filter { entry in
                guard let lot = plots[entry.model.columns.3] else { return true }
                let first = originals.polygonCount
                originals.insertFootprint(RiverPlacement.transformed(bounds, by: entry.model))
                lots.append((path, lot, entry, first..<originals.polygonCount))
                return false
            }
        }
        ClassicalPaving.reserve(geometry, in: &site)
        site.solid.insert(FieldSurface.Mask(mesh: scene.railMesh))
        site.solid.insert(FieldSurface.Mask(mesh: scene.fieldMesh))
        site.solid.insert(FieldSurface.Mask(mesh: scene.yardMesh))

        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        let options = information ? Self.informationShops : Self.shops
        // Preserve accepted homes before trying commercial plots. Only failed
        // residential fits on a main street may take a mixed-use fallback.
        if information {
            var infill: [Entry] = []
            var commercial: [Entry] = []
            for entry in lots {
                let (_, lot, original, own) = entry
                if lot.plot.district == .commercial {
                    commercial.append(entry)
                    continue
                }
                let form = lot.choice(from: Self.informationHomes)
                guard let fit = form.fit(lot, original: original, scene: scene, site: site,
                                         streets: streets, originals: originals, excluding: own) else {
                    infill.append(entry)
                    continue
                }
                accept(form, original, fit)
            }
            lots = commercial + infill
        }
        func accept(_ form: Self, _ original: InstanceData,
                    _ fit: (simd_float4x4, [SIMD2<Float>], [ModernNeighbourhood.Link])) {
            let (model, outline, links) = fit
            var building = original
            building.model = model
            // Identify authored glass on these buildings only, excluding vehicle glass.
            if information { building.material.y = form.isTower ? 2 : 1 }
            geometry.buildings[form.path, default: []].append(building)
            if form.isTower { layout.towerLinks += links } else { layout.links += links }
            for area in [outline] + links.map(\.patch.outline) {
                site.solid.insertFootprint(area)
                clearance.insertFootprint(area)
            }
        }
        var shopTowns = Set<Int32>()
        var shopCounts = [Self: Int]()
        for (path, lot, original, own) in lots {
            // Main-street flats can also carry shops below. Limit mixed-use
            // infill to one site per town, with residential fallback.
            let commercial = lot.plot.district == .commercial
            var form = lot.choice(from: Self.homes)
            var fit = information || commercial ? nil : form.fit(lot, original: original, scene: scene, site: site,
                streets: streets, originals: originals, excluding: own)
            let mixed = lot.plot.frontageRank <= 1 && !shopTowns.contains(lot.town)
                && (fit == nil || lot.plot.frontageRank == 0)
            if commercial || mixed {
                let preferred = lot.choice(from: options)
                let least = options.map { shopCounts[$0, default: 0] }.min()!
                if let shop = ([preferred] + options).first(where: { shopCounts[$0, default: 0] == least }),
                   let shopFit = shop.fit(lot, original: original, scene: scene, site: site,
                       streets: streets, originals: originals, excluding: own) {
                    form = shop
                    fit = shopFit
                    shopCounts[form, default: 0] += 1
                    shopTowns.insert(lot.town)
                }
            }
            guard let fit else {
                remaining.append((path, lot, original, own))
                continue
            }
            accept(form, original, fit)
        }

        // Honour existing home and shop reservations first. Only replace a
        // fallback building when its entire block and landing fit.
        var counts: [Int32: Int] = [:]
        var towerCounts: [Self: Int] = [:]
        var offices = Set<Int32>()
        for (path, lot, original, own) in remaining {
            if information {
                // Reuse vacant grid interiors only after every street-level fit.
                // Equal footprints let us balance successful placements without
                // consuming simulation randomness or forcing an unsuitable site.
                let fewest = Self.towers.map { towerCounts[$0, default: 0] }.min()!
                let form = lot.choice(from: Self.towers.filter { towerCounts[$0, default: 0] == fewest })
                if let fit = form.fit(lot, original: original, scene: scene, site: site,
                                      streets: streets, originals: originals, excluding: own) {
                    accept(form, original, fit)
                    towerCounts[form, default: 0] += 1
                } else {
                    geometry.buildings[path, default: []].append(original)
                }
                continue
            }
            guard let preferred = lot.block, counts[lot.town, default: 0] < 3 else {
                geometry.buildings[path, default: []].append(original)
                continue
            }
            // A residential site can still take flats if it lacks office access.
            var form = preferred
            var fit = preferred == .office && offices.contains(lot.town) ? nil :
                preferred.fit(lot, original: original, scene: scene, site: site, streets: streets,
                              originals: originals, excluding: own)
            if fit == nil && preferred == .office && lot.plot.district == .residential {
                form = .balconyFlats
                fit = form.fit(lot, original: original, scene: scene, site: site, streets: streets,
                               originals: originals, excluding: own)
            }
            guard let fit else {
                geometry.buildings[path, default: []].append(original)
                continue
            }
            counts[lot.town, default: 0] += 1
            if form == .office { offices.insert(lot.town) }
            accept(form, original, fit)
        }
    }

    static func facesRoad(_ lip: SIMD2<Float>, _ front: SIMD2<Float>,
                          streets: FieldSurface.Mask, roads: FieldSurface.Mask) -> Bool {
        (1...12).contains { step in
            let p = lip + front * (Float(step) * 0.5 / metres)
            return streets.covers(p) || roads.covers(p)
        }
    }

    private func fit(_ lot: Lot, original: InstanceData, scene: WorldScene, site: BronzeLayout.Site,
                     streets: FieldSurface.Mask, originals: FieldSurface.Mask,
                     excluding own: Range<Int>) -> (simd_float4x4, [SIMD2<Float>], [ModernNeighbourhood.Link])? {
        let bounds = RiverPlacement.authoredBounds(path)
        guard bounds.count == 4 else { return nil }
        let dimensions = bounds[2] - bounds[0]
        let plot = lot.plot
        let forward = plot.frontage
        let across = SIMD2(forward.y, -forward.x)
        let half = lot.cell * 0.5
        // The legacy grid sometimes crosses the original plot centre. Try
        // the adjacent block interiors while keeping the door on its near side.
        var placements: [(SIMD2<Float>, SIMD2<Float>)] = [
            (NeolithicPeople.xz(original.model.columns.3), forward),
            (plot.center + (across - forward) * half, forward),
            (plot.center - (across + forward) * half, forward),
            (plot.center + (across + forward) * half, -forward),
            (plot.center - (across - forward) * half, -forward),
        ]
        if isTower || isInformationShop || Self.shops.contains(self) || Self.blocks.contains(self) || Self.informationHomes.contains(self) {
            // Corner buildings can face either street. Try both sides of the block
            // before declining a tight site, without reducing any clearance.
            for side in [forward, -forward, across, -across] {
                let tangent = SIMD2(side.y, -side.x)
                let depths: [Float]
                if isTower { depths = [1, -1, 0, 1.5, -1.5, 2, -2] }
                else if isInformationShop { depths = [1, -1, 0, 1.5, -1.5] }
                else if plot.district == .commercial { depths = [0, 1, -1, 1.5, -1.5, 2, -2] }
                else { depths = [0, 1, -1] }
                for depth in depths {
                    for lateral in depths {
                        let offset = (tangent * lateral - side * depth) * half
                        placements.append((plot.center + offset, side))
                    }
                }
            }
        }
        // Centre the full shop or tower footprint, then reserve half a metre more
        // behind the block centre for the front path to the street.
        let setback = isInformationShop || isTower ? (bounds[2].y + bounds[0].y) * 0.5 + 0.5 : 0.75
        // Keep shop door and canopy heights unchanged on the compact footprint.
        let sizes: [Float] = isTower ? [1] : isInformationShop ? [1, 0.94] : [1, 0.92, 0.84]
        for (position, front) in placements {
            let right = SIMD2(front.y, -front.x)
            let origin = position - front * (setback / Self.metres)
            for size in sizes {
                let scale = size / Self.metres
                guard dimensions.x * scale <= plot.width, dimensions.y * scale <= plot.depth else { continue }
                var model = simd_float4x4(columns: (
                    SIMD4(right.x * scale, 0, right.y * scale, 0), SIMD4(0, isInformationShop ? 1 / Self.metres : scale, 0, 0),
                    SIMD4(front.x * scale, 0, front.y * scale, 0), SIMD4(origin.x, 0, origin.y, 1)))
                let outline = RiverPlacement.transformed(bounds, by: model)
                guard !streets.intersectsFootprint(outline),
                      !originals.intersectsFootprint(outline, excluding: own),
                      site.clear(outline, margin: 0.65 / Self.metres) else { continue }
                let samples = BronzeHome.foundationSamples(outline)
                let heights = samples.map(site.ground)
                guard samples.allSatisfy(site.dry), let low = heights.min(), let high = heights.max(),
                      high - low <= 1.55 * scale else { continue }
                let thresholds = entranceClearance(bounds: bounds, model: model)
                guard thresholds.allSatisfy({ threshold in
                    site.clear(threshold, margin: 0.25 / Self.metres)
                        && !originals.intersectsFootprint(threshold, excluding: own)
                        && !streets.intersectsFootprint(threshold)
                        && BronzeHome.foundationSamples(threshold).allSatisfy {
                            site.dry($0) && abs(high - site.ground($0)) <= 0.18 / Self.metres
                        }
                }) else { continue }
                if self == .office {
                    let lip = origin + front * (bounds[2].y * scale)
                    guard Self.facesRoad(lip, front, streets: streets, roads: site.roads) else { continue }
                }
                model.columns.3.y = high
                guard let links = ModernNeighbourhood.connect(thresholds, form: self, scene: scene,
                    site: site, streets: streets, originals: originals, own: own,
                    shopLevel: isInformationShop || isTower ? high + 0.04 / Self.metres : nil) else { continue }
                return (model, outline, links)
            }
        }
        return nil
    }
}
