import simd

/// Fit the new Industrial frontage on existing plots without moving the town grid.
enum IndustrialHome: String, CaseIterable {
    case terrace = "brick-terrace"
    case shop = "street-shop"
    case villa = "garden-villa"

    private static let metres = RiverGraph.metresPerUnit
    var path: String { "variants/industrial-" + rawValue }

    struct Lot {
        let plot: Plot
        let cell: Float
    }

    static func form(for plot: Plot) -> Self? {
        switch plot.district {
        case .commercial: return .shop
        case .residential: return plot.scaleMultiplier > 1.1 ? .villa : .terrace
        default: return nil
        }
    }

    var entrances: [SIMD2<Float>] {
        switch self {
        case .terrace: return [SIMD2(-2.67, 3.29), SIMD2(1.13, 3.29)]
        case .shop: return [SIMD2(1.78, 3.44)]
        case .villa: return [SIMD2(0, 4.15)]
        }
    }

    func entranceClearance(bounds: [SIMD2<Float>], model: simd_float4x4) -> [[SIMD2<Float>]] {
        let lip = bounds[2].y + 0.06
        return entrances.map { door in
            RiverPlacement.transformed([
                SIMD2(door.x - 0.52, lip), SIMD2(door.x + 0.52, lip),
                SIMD2(door.x + 0.52, lip + 0.85), SIMD2(door.x - 0.52, lip + 0.85),
            ], by: model)
        }
    }

    static func place(in geometry: inout CityBuilder.Geometry, scene: WorldScene,
                      site: inout BronzeLayout.Site) -> [IndustrialAccess.Link] {
        var lots: [(path: String, form: Self, lot: Lot, original: InstanceData)] = []
        for path in geometry.industrialPlots.keys.sorted() {
            guard let plots = geometry.industrialPlots[path], let originals = geometry.buildings[path] else { continue }
            geometry.buildings[path] = originals.filter { original in
                guard let lot = plots[original.model.columns.3], let form = form(for: lot.plot) else { return true }
                lots.append((path, form, lot, original))
                return false
            }
        }
        ClassicalPaving.reserve(geometry, in: &site)
        site.solid.insert(FieldSurface.Mask(mesh: scene.railMesh))
        site.solid.insert(FieldSurface.Mask(mesh: scene.fieldMesh))
        site.solid.insert(FieldSurface.Mask(mesh: scene.yardMesh))

        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        var newFootprints = FieldSurface.Mask()
        var fallback: [(String, InstanceData)] = []
        var links: [IndustrialAccess.Link] = []
        for lot in lots {
            guard let (model, outline, thresholds) = lot.form.fit(lot.lot, original: lot.original,
                                                                   site: site, streets: streets) else {
                fallback.append((lot.path, lot.original))
                continue
            }
            let front = simd_normalize(SIMD2(model.columns.2.x, model.columns.2.z))
            var approaches: [IndustrialAccess.Link] = []
            for threshold in thresholds {
                let start = (threshold[0] + threshold[1]) * 0.5 + front * (0.19 / Self.metres)
                guard let approach = IndustrialAccess.link(from: start, outward: front, rangeMetres: 8,
                    scene: scene, site: site, streets: streets,
                    excluding: [outline] + approaches.map(\.walk.outline)) else { break }
                approaches.append(approach)
            }
            guard approaches.count == thresholds.count else {
                fallback.append((lot.path, lot.original))
                continue
            }
            var house = lot.original
            house.model = model
            geometry.buildings[lot.form.path, default: []].append(house)
            links += approaches
            for area in [outline] + thresholds + approaches.map(\.walk.outline) {
                site.solid.insertFootprint(area)
                newFootprints.insertFootprint(area)
            }
        }
        for (path, house) in fallback {
            let outline = RiverPlacement.transformed(RiverPlacement.authoredBounds(path), by: house.model)
            if !newFootprints.intersectsFootprint(outline) {
                geometry.buildings[path, default: []].append(house)
            }
        }
        return links
    }

    private func fit(_ lot: Lot, original: InstanceData, site: BronzeLayout.Site,
                     streets: FieldSurface.Mask) -> (simd_float4x4, [SIMD2<Float>], [[SIMD2<Float>]])? {
        let bounds = RiverPlacement.authoredBounds(path)
        guard bounds.count == 4 else { return nil }
        let dimensions = bounds[2] - bounds[0]
        let plot = lot.plot
        let forward = plot.frontage
        let across = SIMD2(forward.y, -forward.x)
        let half = lot.cell * 0.5
        // The legacy grid sometimes crosses the original plot centre. Try
        // the adjacent block interiors while keeping the door on its near side.
        let placements: [(SIMD2<Float>, SIMD2<Float>)] = [
            (NeolithicPeople.xz(original.model.columns.3), forward),
            (plot.center + (across - forward) * half, forward),
            (plot.center - (across + forward) * half, forward),
            (plot.center + (across + forward) * half, -forward),
            (plot.center - (across - forward) * half, -forward),
        ]
        for (position, front) in placements {
            let right = SIMD2(front.y, -front.x)
            // Keep the deeper villa's porch landing inside the block.
            let origin = position - front * (self == .villa ? 0.45 / Self.metres : 0)
            for size: Float in [1, 0.92, 0.84] {
                let scale = size / Self.metres
                guard dimensions.x * scale <= plot.width, dimensions.y * scale <= plot.depth else { continue }
                var model = simd_float4x4(columns: (
                    SIMD4(right.x * scale, 0, right.y * scale, 0), SIMD4(0, scale, 0, 0),
                    SIMD4(front.x * scale, 0, front.y * scale, 0), SIMD4(origin.x, 0, origin.y, 1)))
                let outline = RiverPlacement.transformed(bounds, by: model)
                guard site.clear(outline, margin: 0.65 / Self.metres),
                      !streets.intersectsFootprint(outline) else { continue }
                let samples = BronzeHome.foundationSamples(outline)
                let heights = samples.map(site.ground)
                guard samples.allSatisfy(site.dry), let low = heights.min(), let high = heights.max(),
                      high - low <= 1.55 * scale else { continue }
                let thresholds = entranceClearance(bounds: bounds, model: model)
                guard thresholds.allSatisfy({ threshold in
                    site.clear(threshold, margin: 0.25 / Self.metres)
                        && !streets.intersectsFootprint(threshold)
                        && BronzeHome.foundationSamples(threshold).allSatisfy {
                            site.dry($0) && abs(high - site.ground($0)) <= 0.55 / Self.metres
                        }
                }) else { continue }
                model.columns.3.y = high
                return (model, outline, thresholds)
            }
        }
        return nil
    }
}
