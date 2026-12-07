import simd

/// Fit authored Renaissance homes into the blocks beside existing town streets.
enum RenaissanceHome: String, CaseIterable {
    case merchant = "merchant-house"
    case workshop = "printing-workshop"
    case courtyard = "courtyard-house"

    struct Lot {
        let plot: Plot
        let cell: Float

        var allowsCourtyard: Bool {
            plot.district == .residential && plot.width >= 10 / RenaissanceHome.metres
        }
    }

    var path: String { "variants/renaissance-" + rawValue }

    private var entrance: SIMD2<Float> {
        switch self {
        case .merchant: return SIMD2(1.12, 3.7)
        case .workshop: return SIMD2(0.75, 3.6)
        case .courtyard: return SIMD2(0, 0.55)
        }
    }

    private var skirt: Float { self == .workshop ? 1.67 : 1.36 }
    private static let metres = RiverGraph.metresPerUnit

    static func uses(_ district: District) -> Bool {
        district == .residential || district == .commercial
    }

    static func place(in geometry: inout CityBuilder.Geometry, scene: WorldScene,
                      paving: FieldSurface.Mask) {
        let surfaces = [scene.activityStreets, scene.activityRoads, scene.riverBankFootprint, paving]
        var occupied = FieldSurface.Mask()
        var lots: [(path: String, lot: Lot, house: InstanceData)] = []
        for path in geometry.buildings.keys.sorted() {
            let plots = geometry.renaissancePlots[path, default: [:]]
            let bounds = RiverPlacement.authoredBounds(path)
            guard bounds.count == 4, let houses = geometry.buildings[path] else { continue }
            geometry.buildings[path] = houses.filter { house in
                if let lot = plots[house.model.columns.3] {
                    lots.append((path, lot, house))
                    return false
                }
                occupied.insertFootprint(RiverPlacement.transformed(bounds, by: house.model))
                return true
            }
        }
        for box in geometry.boxes {
            occupied.insertFootprint(RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: box.model))
        }

        var fallback: [(String, InstanceData)] = []
        var replacements = FieldSurface.Mask()
        // Give larger plots the first chance to reserve an intact block.
        let ordered = lots.filter { $0.lot.allowsCourtyard } + lots.filter { !$0.lot.allowsCourtyard }
        for (path, lot, original) in ordered {
            guard let (form, model, outline, approach) = fit(lot, scene: scene, surfaces: surfaces,
                                                             occupied: occupied) else {
                fallback.append((path, original))
                continue
            }
            var house = original
            house.model = model
            geometry.buildings[form.path, default: []].append(house)
            occupied.insertFootprint(outline)
            replacements.insertFootprint(outline)
            replacements.insertFootprint(approach)
            occupied.insertFootprint(approach)
        }
        for (path, house) in fallback {
            let outline = RiverPlacement.transformed(RiverPlacement.authoredBounds(path), by: house.model)
            if !replacements.intersectsFootprint(outline) {
                geometry.buildings[path, default: []].append(house)
            }
        }
    }

    private static func fit(_ lot: Lot, scene: WorldScene, surfaces: [FieldSurface.Mask],
                            occupied: FieldSurface.Mask) -> (Self, simd_float4x4, [SIMD2<Float>], [SIMD2<Float>])? {
        let plot = lot.plot
        let ground = scene.renderedTerrainHeight(at:)
        let across = SIMD2(plot.frontage.y, -plot.frontage.x)
        let forms: [Self]
        switch plot.district {
        case .commercial: forms = [.workshop, .merchant]
        case .residential where lot.allowsCourtyard: forms = [.courtyard, .merchant]
        default: forms = [.merchant]
        }
        for form in forms {
            let bounds = RiverPlacement.authoredBounds(form.path)
            guard bounds.count == 4 else { continue }
            let dimensions = bounds[2] - bounds[0]
            let centre = (bounds[0] + bounds[2]) * 0.5
            let scales: [Float] = form == .courtyard ? [1, 0.9, 0.82, 0.76] : [1, 0.9, 0.82]
            for adjustment in scales {
                let scale = adjustment / metres
                guard dimensions.x * scale <= plot.width, dimensions.y * scale <= plot.depth else { continue }
                for side in [Float(1), -1] {
                    let lane = plot.center + across * (side * lot.cell * 0.5)
                    for direction in [Float(1), -1] {
                        let front = plot.frontage * direction
                        let right = SIMD2(front.y, -front.x)
                        let point = lane - front * (lot.cell * 0.5 + centre.y * scale)
                            - right * (centre.x * scale)
                        let street = lane + right * ((form.entrance.x - centre.x) * scale)
                        guard let streetHeight = scene.activityStreets.height(at: street),
                              abs(streetHeight - ground(street)) <= 0.10 / metres else { continue }
                        var model = simd_float4x4(columns: (SIMD4(right.x * scale, 0, right.y * scale, 0),
                            SIMD4(0, scale, 0, 0), SIMD4(front.x * scale, 0, front.y * scale, 0),
                            SIMD4(point.x, 0, point.y, 1)))
                        let outline = RiverPlacement.transformed(bounds, by: model)
                        guard !surfaces.contains(where: { $0.intersectsFootprint(outline) }),
                              !occupied.intersectsFootprint(outline),
                              !scene.riverField.intersectsFootprint(outline, margin: 0.65 / metres) else { continue }
                        let probes = BronzeHome.foundationSamples(outline)
                        let grades = probes.map(ground)
                        let entry = NeolithicPeople.xz(model * SIMD4(form.entrance.x, 0, form.entrance.y, 1))
                        guard let low = grades.min(), let high = grades.max(), low > 0.35 / metres,
                              high - low <= form.skirt * scale,
                              abs(high - ground(entry)) <= 0.38 / metres,
                              probes.allSatisfy({ !scene.terrain.isWater(x: $0.x, z: $0.y) }) else { continue }

                        // Reserve a clear pedestrian approach outside the building envelope.
                        let lip = entry + front * ((bounds[2].y - form.entrance.y) * scale)
                        let verge = lip + front * (0.15 / metres)
                        guard simd_dot(street - verge, front) > 0.25 / metres else { continue }
                        let edge = right * (0.5 / metres)
                        let approach = [verge - edge, street - edge, street + edge, verge + edge]
                        guard !occupied.intersectsFootprint(approach),
                              !scene.riverBankFootprint.intersectsFootprint(approach),
                              !scene.riverField.intersectsFootprint(approach, margin: 0.25 / metres) else { continue }
                        model.columns.3.y = high
                        return (form, model, outline, approach)
                    }
                }
            }
        }
        return nil
    }
}
