import simd

enum ClassicalHome: String, CaseIterable {
    case timber = "timber-house"
    case shop = "shop-house"
    case courtyard = "courtyard-house"

    var path: String { "variants/classical-" + rawValue }

    // Authored metres. The shop keeps the CLA-01 foundation after shortening its room.
    var skirt: Float { self == .shop ? 1.0 : 1.12 }
    private var scale: Float { self == .courtyard ? 0.92 : 1 }
    private static let metres = RiverGraph.metresPerUnit

    static func uses(_ district: District) -> Bool {
        switch district {
        case .residential, .commercial, .port, .agricultural: return true
        default: return false
        }
    }

    static func candidates(for plot: Plot) -> [Self] {
        switch plot.district {
        case .commercial, .port: return [.shop, .timber]
        case .residential:
            // A larger house requires enough space for its frontage and court.
            let larger = min(plot.width, plot.depth) >= 8.3 / metres
            let corner = (plot.cellIndex.x + 2 * plot.cellIndex.y).isMultiple(of: 3)
            // A domestic street can support a small shop even where the
            // reserved forum plots have no room between their paving.
            let shopFrontage = (2 * plot.cellIndex.x + plot.cellIndex.y).isMultiple(of: 5)
            if shopFrontage { return [.shop, .timber] }
            return larger && corner ? [.courtyard, .timber] : [.timber]
        default: return [.timber]
        }
    }

    static func place(in geometry: inout CityBuilder.Geometry, scene: WorldScene,
                      site: BronzeLayout.Site, clearance: inout FieldSurface.Mask) {
        var site = site
        for path in geometry.buildings.keys.sorted() {
            let bounds = RiverPlacement.authoredBounds(path)
            for instance in geometry.buildings[path, default: []] {
                site.solid.insertFootprint(RiverPlacement.transformed(bounds, by: instance.model))
            }
        }
        for (instances, bounds) in [(geometry.boxes, RiverPlacement.unitBoxBounds),
                                    (geometry.arches, RiverPlacement.bounds(Geometry.arch())),
                                    (geometry.cones, RiverPlacement.bounds(Geometry.cone())),
                                    (geometry.gables, RiverPlacement.bounds(Geometry.gable()))] {
            for instance in instances {
                site.solid.insertFootprint(RiverPlacement.transformed(bounds, by: instance.model))
            }
        }
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        let streets = scene.activityStreets
        for plot in geometry.classicalPlots {
            guard let (form, instance, footprint, walk) = fit(plot, site: site, streets: streets, fields: fields,
                                                               inherited: clearance) else { continue }
            geometry.buildings[form.path, default: []].append(instance)
            site.solid.insertFootprint(footprint)
            site.communal.insertFootprint(walk.outline)
        }
        // Keep existing ambient routes out of the new houses. This is applied
        // after the street mesh is built, so the streets themselves stay intact.
        for form in allCases {
            let bounds = RiverPlacement.authoredBounds(form.path)
            for instance in geometry.buildings[form.path, default: []] {
                clearance.insertFootprint(RiverPlacement.transformed(bounds, by: instance.model))
            }
        }
    }

    private static func fit(_ plot: Plot, site: BronzeLayout.Site, streets: FieldSurface.Mask,
                            fields: FieldSurface.Mask, inherited: FieldSurface.Mask)
        -> (ClassicalHome, InstanceData, [SIMD2<Float>], BronzeLayout.Walk)? {
        let halfCell = plot.depth / (2 * 0.92)
        let side = SIMD2(plot.frontage.y, -plot.frontage.x)
        for form in candidates(for: plot) {
            let authored = RiverPlacement.authoredBounds(form.path)
            guard let lip = authored.map(\.y).max(), let rear = authored.map(\.y).min() else { continue }
            let scale = form.scale / metres
            let depthCentre = (lip + rear) * scale * 0.5
            for offset in [Float(1), -1] {
                let street = plot.center + offset * side * halfCell
                guard streets.covers(street) || site.roads.covers(street) else { continue }
                for flip in [Float(1), -1] {
                    let front = plot.frontage * flip
                    // Plot centres sit on grid axes. Fit the house in the
                    // adjoining block and face its entrance back to the lane.
                    let point = street - front * (halfCell + depthCentre)
                    let heading = atan2(front.x, front.y)
                    var model = translation(SIMD3(point.x, 0, point.y))
                        * rotationY(heading) * scaleMatrix(SIMD3(repeating: scale))
                    let bounds = RiverPlacement.transformed(authored, by: model)
                    guard site.clear(bounds, margin: 2 / metres),
                          !streets.intersectsFootprint(bounds), !fields.intersectsFootprint(bounds),
                          !site.communal.intersectsFootprint(bounds), !inherited.intersectsFootprint(bounds)
                    else { continue }

                    let probes = BronzeHome.foundationSamples(bounds)
                    let heights = probes.map(site.ground)
                    guard probes.allSatisfy(site.dry), let high = heights.max(), let low = heights.min(),
                          high - low <= form.skirt * scale else { continue }

                    let threshold = point + front * (lip * scale)
                    let walk = BronzeLayout.Walk(a: threshold, b: street)
                    guard simd_distance(threshold, street) > 0.45 / metres,
                          (walk.samples() + walk.outline).allSatisfy(site.dry),
                          !site.solid.intersectsFootprint(walk.outline),
                          !site.banks.intersectsFootprint(walk.outline), !fields.intersectsFootprint(walk.outline),
                          !inherited.intersectsFootprint(walk.outline),
                          site.river?.intersectsFootprint(walk.outline, margin: 0.25 / metres) != true
                    else { continue }

                    model.columns.3.y = high
                    let instance = InstanceData(model: model, color: SIMD4(1, 1, 1, 0),
                                                material: SIMD4(9, 0, 0, 0))
                    return (form, instance, bounds, walk)
                }
            }
        }
        return nil
    }
}
