import simd

enum ClassicalForum {
    private static let metres = RiverGraph.metresPerUnit
    static let basilica = "variants/classical-forum-basilica"

    struct Request {
        let town: Int32
        let centre: SIMD2<Float>
        let axis: Float
        let population: Float
    }

    struct Plaza {
        let town: Int32
        let centre: SIMD2<Float>
        let outline: [SIMD2<Float>]
        let access: BronzeLayout.Walk
        let hallAccess: BronzeLayout.Walk?
        let stall: [SIMD2<Float>]
    }

    static func place(in geometry: inout CityBuilder.Geometry, scene: WorldScene,
                      site: inout BronzeLayout.Site, clearance: FieldSurface.Mask,
                      paving: inout ClassicalPaving.MeshData) -> [Plaza] {
        let streets = scene.activityStreets
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        var plazas: [Plaza] = []
        for request in geometry.classicalForums {
            let axis = SIMD2(cos(request.axis), sin(request.axis))
            let cross = SIMD2(-axis.y, axis.x)
            let directions = [axis, cross, -axis, -cross]
            var offsets: [SIMD2<Float>] = [.zero]
            for radius: Float in [10, 17, 24, 33] {
                offsets += directions.map { $0 * (radius / metres) }
                offsets += directions.indices.map { (directions[$0] + directions[($0 + 1) % 4]) * (radius / metres) }
            }
            let tiers = request.population >= 160 ? [true, false] : [false]
            var placed = false
            for civic in tiers where !placed {
                for offset in offsets where !placed {
                    let centre = request.centre + offset
                    for forward in directions {
                        guard let proposal = fit(request, centre: centre, forward: forward, civic: civic,
                                                 scene: scene, site: site, streets: streets, fields: fields,
                                                 clearance: clearance) else { continue }
                        let (plaza, mesh, hall, market) = proposal
                        paving.append(mesh)
                        site.communal.insertFootprint(plaza.outline)
                        site.communal.insertFootprint(plaza.access.outline)
                        if let hall, let access = plaza.hallAccess {
                            geometry.buildings[basilica, default: []].append(hall)
                            site.solid.insertFootprint(RiverPlacement.transformed(RiverPlacement.authoredBounds(basilica),
                                                                                  by: hall.model))
                            site.communal.insertFootprint(access.outline)
                            geometry.boxes.append(contentsOf: market)
                            site.solid.insertFootprint(plaza.stall)
                        }
                        plazas.append(plaza)
                        placed = true
                        break
                    }
                }
            }
        }
        return plazas
    }

    private static func rectangle(_ centre: SIMD2<Float>, side: SIMD2<Float>, forward: SIMD2<Float>,
                                  width: Float, depth: Float) -> [SIMD2<Float>] {
        let x = side * (width * 0.5 / metres), z = forward * (depth * 0.5 / metres)
        return [centre - x - z, centre + x - z, centre + x + z, centre - x + z]
    }

    private static func fit(_ request: Request, centre: SIMD2<Float>, forward: SIMD2<Float>, civic: Bool,
                            scene: WorldScene, site: BronzeLayout.Site, streets: FieldSurface.Mask,
                            fields: FieldSurface.Mask, clearance: FieldSurface.Mask)
        -> (Plaza, ClassicalPaving.MeshData, InstanceData?, [InstanceData])? {
        let side = SIMD2(forward.y, -forward.x)
        let halfDepth: Float = civic ? 5.0 : 3.8
        let outline = rectangle(centre, side: side, forward: forward, width: civic ? 15 : 8.5, depth: halfDepth * 2)
        guard site.clear(outline, margin: 1 / metres), !site.communal.intersectsFootprint(outline),
              !fields.intersectsFootprint(outline), !clearance.intersectsFootprint(outline) else { return nil }

        let start = centre + forward * ((halfDepth - 0.2) / metres)
        let fieldMasks = [streets, site.roads]
        guard let reach = (1...36).first(where: {
            ClassicalPaving.height(start + forward * (Float($0) * 0.55 / metres), in: fieldMasks) != nil
        }) else { return nil }
        let lane = BronzeLayout.Walk(a: centre, b: start + forward * (Float(reach) * 0.55 / metres))
        guard !site.solid.intersectsFootprint(lane.outline), !site.banks.intersectsFootprint(lane.outline),
              !site.communal.intersectsFootprint(lane.outline), !fields.intersectsFootprint(lane.outline),
              !clearance.intersectsFootprint(lane.outline),
              site.river?.intersectsFootprint(lane.outline, margin: 0.5 / metres) != true else { return nil }

        let floor = ClassicalPaving.patch(outline, centre: centre, across: side, colour: SIMD3(0.80, 0.76, 0.66))
        let paving = ClassicalPaving.drape([floor, ClassicalPaving.path(lane)], scene: scene,
                                           streets: streets, reserved: clearance)
        let floorMask = paving.mask
        let paved = [floorMask, streets, site.roads]
        // A clipped forum must still have a usable interior, not just a connected centre.
        let probes = BronzeHome.foundationSamples(outline).map { centre + ($0 - centre) * 0.91 }
        guard probes.allSatisfy({
            ClassicalPaving.height($0, in: paved) != nil && !scene.terrain.isWater(x: $0.x, z: $0.y)
        }), ClassicalPaving.connected(lane, on: paved) else { return nil }
        if !civic {
            return (Plaza(town: request.town, centre: centre, outline: outline, access: lane,
                          hallAccess: nil, stall: []), paving, nil, [])
        }

        let bounds = RiverPlacement.authoredBounds(basilica)
        guard let lip = bounds.map(\.y).max() else { return nil }
        let hallCentre = centre - forward * ((halfDepth + lip - 0.05) / metres)
        let angle = atan2(forward.x, forward.y)
        var model = translation(SIMD3(hallCentre.x, 0, hallCentre.y))
            * rotationY(angle) * scaleMatrix(SIMD3(repeating: 1 / metres))
        let hallArea = RiverPlacement.transformed(bounds, by: model)
        guard site.clear(hallArea, margin: 2 / metres), !fields.intersectsFootprint(hallArea),
              !streets.intersectsFootprint(hallArea), !clearance.intersectsFootprint(hallArea),
              !site.communal.intersectsFootprint(hallArea) else { return nil }
        let grade = BronzeHome.foundationSamples(hallArea).map(site.ground)
        guard let top = grade.max(), let bottom = grade.min(), top - bottom <= 0.95 / metres else { return nil }
        model.columns.3.y = top
        let hallAccess = BronzeLayout.Walk(a: centre, b: hallCentre + forward * (lip / metres))
        guard ClassicalPaving.connected(hallAccess, on: paved),
              let threshold = ClassicalPaving.height(hallAccess.b, in: paved),
              abs(top + 0.16 / metres - threshold) <= 0.34 / metres,
              let (stall, market) = marketEdge(centre, side: side, forward: forward, angle: angle,
                                             floor: floorMask, site: site)
        else { return nil }
        let hall = InstanceData(model: model, color: SIMD4(1, 1, 1, 0), material: SIMD4(9, 0, 0, 0))
        return (Plaza(town: request.town, centre: centre, outline: outline, access: lane,
                      hallAccess: hallAccess, stall: stall), paving, hall, market)
    }

    private static func marketEdge(_ centre: SIMD2<Float>, side: SIMD2<Float>, forward: SIMD2<Float>,
                                   angle: Float, floor: FieldSurface.Mask, site: BronzeLayout.Site)
        -> ([SIMD2<Float>], [InstanceData])? {
        for sign: Float in [1, -1] {
            let point = centre + side * (sign * 5.35 / metres)
            let span = rectangle(point, side: side, forward: forward, width: 3.2, depth: 1.95)
            let grades = span.compactMap(floor.height)
            guard grades.count == 4, let high = grades.max(), let low = grades.min(),
                  high - low <= 0.24 / metres, !site.solid.intersectsFootprint(span) else { continue }
            var stalls: [InstanceData] = []
            func box(_ p: SIMD2<Float>, height: Float, size: SIMD3<Float>, colour: SIMD3<Float>, material: Float) {
                let model = translation(SIMD3(p.x, height, p.y)) * rotationY(angle) * scaleMatrix(size / metres)
                stalls.append(InstanceData(model: model, color: SIMD4(colour, 0), material: SIMD4(material, 0, 0, 0)))
            }
            let wood = SIMD3<Float>(0.42, 0.29, 0.17)
            box(point, height: high + 0.38 / metres, size: SIMD3(2.3, 0.76, 0.8), colour: wood, material: 1)
            for (corner, ground) in zip(span, grades) {
                let pole = point + (corner - point) * 0.89
                let foot = floor.height(at: pole) ?? ground
                let roof = high + 2.12 / metres
                box(pole, height: (roof + foot) * 0.5, size: SIMD3(0.11, (roof - foot) * metres, 0.11),
                    colour: wood, material: 1)
            }
            box(point, height: high + 2.12 / metres, size: SIMD3(3.2, 0.09, 1.95),
                colour: SIMD3(0.64, 0.28, 0.19), material: 0)
            return (span, stalls)
        }
        return nil
    }
}
