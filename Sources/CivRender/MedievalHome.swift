import simd

/// Houses on the frontage of Medieval burgage plots, with room behind them.
enum MedievalHome: String, CaseIterable {
    case longhouse
    case shop = "reference-shop"
    case merchant = "merchant-house"

    var path: String { "variants/medieval-" + rawValue }

    struct Lots {
        let plots: [Plot]
        let target: Int
    }

    // Authored dimensions and entrance centres in metres.
    var skirt: Float {
        switch self {
        case .longhouse: return 1.25
        case .shop: return 0.64
        case .merchant: return 1.5
        }
    }

    var foundationBounds: [SIMD2<Float>] {
        let dimensions: SIMD2<Float>
        switch self {
        case .longhouse: dimensions = SIMD2(9.1, 5.1)
        case .shop: dimensions = SIMD2(5.8, 7.0)
        case .merchant: dimensions = SIMD2(8.2, 10.8)
        }
        return RiverPlacement.unitBoxBounds.map { $0 * dimensions }
    }

    private var doorX: Float {
        switch self {
        case .longhouse: return -1.6
        case .shop: return 1.36
        case .merchant: return 1.85
        }
    }

    private static let metres = RiverGraph.metresPerUnit

    static func uses(_ district: District) -> Bool {
        district == .residential || district == .commercial || district == .agricultural
    }

    private static func candidates(for plot: Plot) -> [Self] {
        if plot.ring == 0 && plot.district == .commercial {
            return plot.cellIndex.x.isMultiple(of: 3)
                ? [.merchant, .shop, .longhouse] : [.shop, .longhouse]
        }
        if plot.ring == 0 && plot.width >= 10 / metres {
            return [.longhouse, .shop]
        }
        return [.longhouse]
    }

    struct Frontage {
        let plot: Plot
        let apron: BronzeLayout.Walk
        let foundation: [SIMD2<Float>]
        let step: InstanceData?
        let outline: [SIMD2<Float>]
    }

    static func place(in geometry: inout CityBuilder.Geometry, scene: WorldScene,
                      site: inout BronzeLayout.Site, occupied: inout FieldSurface.Mask) -> [Frontage] {
        var frontages: [Frontage] = []
        let streets = scene.activityStreets
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        for lots in geometry.medievalLots {
            var placed = 0
            for plot in lots.plots {
                guard placed < lots.target else { break }
                guard let fitted = fit(plot, site: site, streets: streets, fields: fields) else { continue }
                geometry.buildings[fitted.form.path, default: []].append(fitted.instance)
                if let step = fitted.step { geometry.boxes.append(step) }
                site.solid.insertFootprint(fitted.outline)
                site.communal.insertFootprint(fitted.entry)
                occupied.insertFootprint(fitted.outline)
                frontages.append(Frontage(plot: plot, apron: fitted.apron, foundation: fitted.foundation,
                                           step: fitted.step, outline: fitted.outline))
                placed += 1
            }
        }
        return frontages
    }

    private static func fit(_ plot: Plot, site: BronzeLayout.Site,
                            streets: FieldSurface.Mask, fields: FieldSurface.Mask)
        -> (form: Self, instance: InstanceData, outline: [SIMD2<Float>], entry: [SIMD2<Float>], apron: BronzeLayout.Walk, foundation: [SIMD2<Float>], step: InstanceData?)? {
        let front = plot.frontage
        let cross = SIMD2(front.y, -front.x)
        let heading = rotationY(plot.facing)
        for form in candidates(for: plot) {
            let authored = RiverPlacement.authoredBounds(form.path)
            guard authored.count == 4 else { continue }
            let width = authored[1].x - authored[0].x
            let rear = authored[0].y
            let lip = authored[2].y
            let scale = min(1 / metres, (plot.width - 0.9 / metres) / width)
            guard scale >= 0.82 / metres else { continue }
            let depth = (lip - rear) * scale
            let backRoom = plot.depth - depth - 3 / metres
            guard backRoom >= 0.7 / metres else { continue }
            let sideRoom = (plot.width - width * scale) * 0.5 - 0.35 / metres
            let centre = min(backRoom, (plot.depth - depth) * 0.5)
            // Work from the frontage back toward the plot centre. Use a
            // lateral shift where the plot has room beside a narrow form.
            for (setback, along) in [(0.7 / metres, Float(0)), (2 / metres, 0),
                                    (3.4 / metres, 0), (5.5 / metres, 0),
                                    (2 / metres, sideRoom), (2 / metres, -sideRoom),
                                    (5.5 / metres, sideRoom), (5.5 / metres, -sideRoom),
                                    (8 / metres, 0), (centre, 0),
                                    (centre, sideRoom), (centre, -sideRoom),
                                    (backRoom, 0)] {
                guard setback <= backRoom else { continue }
                let point = plot.frontPoint + cross * along - front * (setback + lip * scale)
                var model = translation(SIMD3(point.x, 0, point.y))
                    * heading * scaleMatrix(SIMD3(repeating: scale))
                let outline = RiverPlacement.transformed(authored, by: model)
                guard site.clear(outline, margin: 1.5 / metres),
                      !streets.intersectsFootprint(outline), !fields.intersectsFootprint(outline),
                      !site.communal.intersectsFootprint(outline) else { continue }
                let door = point + cross * (form.doorX * scale)
                let wallFront = form.foundationBounds[2].y
                let threshold = door + front * (wallFront * scale)
                let approach = BronzeLayout.Walk(a: threshold, b: door + front * (lip * scale + 1.45 / metres))
                let entry = approach.outline
                guard entry.allSatisfy(site.dry), !site.solid.intersectsFootprint(entry),
                      !site.banks.intersectsFootprint(entry), !fields.intersectsFootprint(entry),
                      !site.communal.intersectsFootprint(entry),
                      site.river?.intersectsFootprint(entry, margin: 0.25 / metres) != true else { continue }

                // Check rendered ground under the stone skirt, which is
                // smaller than the bounding rectangle of the eaves.
                let foundation = RiverPlacement.transformed(form.foundationBounds, by: model)
                let probes = BronzeHome.foundationSamples(foundation)
                let heights = probes.map(site.ground)
                guard probes.allSatisfy(site.dry),
                      let high = heights.max(), let low = heights.min(),
                      high - low <= form.skirt * scale else { continue }
                let foot = site.ground(threshold + front * (0.55 / metres))
                let rise = high - foot
                guard rise >= -0.12 / metres, rise <= 0.52 / metres else { continue }
                var step: InstanceData?
                if rise > 0.24 / metres {
                    let base = threshold + front * (0.28 / metres)
                    let top = foot + rise * 0.5
                    let width: Float = 1.12 / metres
                    let tread: Float = 0.50 / metres
                    let stepModel = translation(SIMD3(base.x, 0, base.y)) * heading
                        * scaleMatrix(SIMD3(width, 1, tread))
                    let stepBounds = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: stepModel)
                    guard !streets.intersectsFootprint(stepBounds), !site.roads.intersectsFootprint(stepBounds)
                    else { continue }
                    let grades = BronzeHome.foundationSamples(stepBounds).map(site.ground)
                    guard let bottom = grades.min(), let highest = grades.max(),
                          top >= highest, top - bottom <= 0.43 / metres else { continue }
                    let supportedStep = translation(SIMD3(base.x, (top + bottom) * 0.5, base.y))
                        * heading * scaleMatrix(SIMD3(width, top - bottom, tread))
                    step = InstanceData(model: supportedStep, color: SIMD4(0.66, 0.62, 0.55, 0),
                                        material: SIMD4(2, 0, 0, 0))
                }
                model.columns.3.y = high
                let instance = InstanceData(model: model, color: SIMD4(1, 1, 1, 0),
                                            material: SIMD4(9, 0, 0, 0))
                let apronStart = threshold + front * ((step == nil ? 0.05 : 0.58) / metres)
                let apron = BronzeLayout.Walk(a: apronStart, b: approach.b)
                return (form, instance, outline, entry, apron, foundation, step)
            }
        }
        return nil
    }
}
