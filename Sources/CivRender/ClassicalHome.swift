import simd

enum ClassicalHome: String, CaseIterable {
    case timber = "timber-house"
    case shop = "shop-house"
    case courtyard = "courtyard-house"

    var path: String { "variants/classical-" + rawValue }

    // Authored metres. The shop keeps the CLA-01 foundation after shortening its room.
    var skirt: Float { self == .shop ? 1.0 : 1.12 }
    private var threshold: Float {
        switch self {
        case .timber: return 0.25
        case .shop: return 0.194
        case .courtyard: return 0.29
        }
    }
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
            let corner = (plot.cellIndex.x + 2 * plot.cellIndex.y).isMultiple(of: 2)
            // A domestic street can support a small shop even where the
            // reserved forum plots have no room between their paving.
            let shopFrontage = (2 * plot.cellIndex.x + plot.cellIndex.y).isMultiple(of: 5)
            if shopFrontage { return [.shop, .timber] }
            return larger && corner ? [.courtyard, .timber] : [.timber]
        default: return [.timber]
        }
    }

    struct Entrance {
        let form: ClassicalHome
        let walk: BronzeLayout.Walk
        let threshold: Float
        let step: InstanceData?
    }

    static func place(in geometry: inout CityBuilder.Geometry, scene: WorldScene,
                      site: inout BronzeLayout.Site, clearance: inout FieldSurface.Mask,
                      paving: inout ClassicalPaving.MeshData) -> [Entrance] {
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        let streets = scene.activityStreets
        var entrances: [Entrance] = []
        for plot in geometry.classicalPlots {
            guard let (form, instance, footprint, entrance, surface) = fit(plot, scene: scene, site: site,
                streets: streets, fields: fields, inherited: clearance) else { continue }
            geometry.buildings[form.path, default: []].append(instance)
            site.solid.insertFootprint(footprint)
            site.communal.insertFootprint(entrance.walk.outline)
            paving.append(surface)
            if let step = entrance.step { geometry.boxes.append(step) }
            entrances.append(entrance)
        }
        // Keep existing ambient routes out of the new houses. This is applied
        // after the street mesh is built, so the streets themselves stay intact.
        for form in allCases {
            let bounds = RiverPlacement.authoredBounds(form.path)
            for instance in geometry.buildings[form.path, default: []] {
                clearance.insertFootprint(RiverPlacement.transformed(bounds, by: instance.model))
            }
        }
        return entrances
    }

    private static func fit(_ plot: Plot, scene: WorldScene, site: BronzeLayout.Site, streets: FieldSurface.Mask,
                            fields: FieldSurface.Mask, inherited: FieldSurface.Mask)
        -> (ClassicalHome, InstanceData, [SIMD2<Float>], Entrance, ClassicalPaving.MeshData)? {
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
                          !site.communal.intersectsFootprint(walk.outline),
                          !inherited.intersectsFootprint(walk.outline),
                          site.river?.intersectsFootprint(walk.outline, margin: 0.25 / metres) != true
                    else { continue }

                    // Stop the pavement at the doorstep instead of laying it
                    // through the house. The forward end overlaps the street
                    // for clipping to the same submitted terrain triangles.
                    let side = SIMD2(front.y, -front.x) * (0.75 / metres)
                    let end = street + front * (0.12 / metres)
                    // A millimetre gap keeps the two independently clipped
                    // boundaries from overlapping after float interpolation.
                    let edge = threshold + front * (0.004 / metres)
                    let patch = ClassicalPaving.patch([edge - side, end - side, end + side, edge + side],
                        centre: threshold, across: simd_normalize(side), colour: SIMD3(0.66, 0.63, 0.55))
                    let surface = ClassicalPaving.drape([patch], scene: scene, streets: streets, reserved: inherited)
                    let masks = [surface.mask, streets, site.roads]
                    let approach = BronzeLayout.Walk(a: threshold + front * (0.02 / metres), b: street)
                    let door = high + form.threshold * scale
                    guard ClassicalPaving.connected(approach, on: masks),
                          let foot = ClassicalPaving.height(approach.a, in: masks),
                          !surface.mask.intersectsFootprint(bounds) else { continue }
                    let step = doorstep(at: threshold, heading: heading, forward: front, door: door,
                                        masks: masks, scene: scene, streets: streets)
                    guard abs(door - foot) <= 0.35 / metres || step != nil else { continue }

                    model.columns.3.y = high
                    let instance = InstanceData(model: model, color: SIMD4(1, 1, 1, 0),
                                                material: SIMD4(9, 0, 0, 0))
                    return (form, instance, bounds, Entrance(form: form, walk: approach, threshold: door, step: step), surface)
                }
            }
        }
        return nil
    }

    private static func doorstep(at point: SIMD2<Float>, heading: Float, forward: SIMD2<Float>,
                                 door: Float, masks: [FieldSurface.Mask], scene: WorldScene,
                                 streets: FieldSurface.Mask) -> InstanceData? {
        let outer = point + forward * (0.36 / metres)
        guard let foot = ClassicalPaving.height(outer, in: masks),
              door - foot > 0.29 / metres, door - foot <= 0.56 / metres else { return nil }
        let top = (door + foot) * 0.5
        guard let near = ClassicalPaving.height(point + forward * (0.02 / metres), in: masks),
              top >= near, top - near <= 0.33 / metres else { return nil }
        let centre = point + forward * (0.19 / metres)
        let rotation = rotationY(heading)
        let footprint = translation(SIMD3(centre.x, 0, centre.y)) * rotation
            * scaleMatrix(SIMD3(1.24, 1, 0.32) / metres)
        let corners = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: footprint)
        guard !streets.intersectsFootprint(corners), !scene.activityRoads.intersectsFootprint(corners),
              corners.allSatisfy({ ClassicalPaving.height($0, in: masks).map { $0 < top } == true })
        else { return nil }
        let bottom = corners.map { scene.renderedTerrainHeight(at: $0) }.min()!
        let model = translation(SIMD3(centre.x, (bottom + top) * 0.5, centre.y)) * rotation
            * scaleMatrix(SIMD3(1.24 / metres, top - bottom, 0.32 / metres))
        return InstanceData(model: model, color: SIMD4(0.66, 0.62, 0.55, 0), material: SIMD4(2, 0, 0, 0))
    }
}
