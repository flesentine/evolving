import simd

/// A terrain-supported public square and a paved walk to the retained churchyard.
enum RenaissanceSquare {
    private static let metres = RiverGraph.metresPerUnit

    struct Request {
        let town: Int32
        let centre: SIMD2<Float>
        let axis: Float
        let cell: Float
        let quarter: HistoricQuarter?
    }

    struct Placement {
        let town: Int32
        let centre: SIMD2<Float>
        let outline: [SIMD2<Float>]
        let street: BronzeLayout.Walk
        let quarter: [BronzeLayout.Walk]
        let church: SIMD2<Float>?
    }

    static func place(in geometry: inout CityBuilder.Geometry, scene: WorldScene,
                      inherited: FieldSurface.Mask, paving: inout ClassicalPaving.MeshData) -> [Placement] {
        var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        ClassicalPaving.reserve(geometry, in: &site)
        site.solid.insert(site.banks)
        site.solid.insert(inherited)
        site.solid.insert(FieldSurface.Mask(mesh: scene.fieldMesh))
        site.solid.insert(paving.mask)
        let streets = scene.activityStreets
        var squares: [Placement] = []
        for request in geometry.renaissanceSquares {
            guard let (square, mesh) = fit(request, scene: scene, site: site, streets: streets) else { continue }
            squares.append(square)
            paving.append(mesh)
            site.solid.insertFootprint(square.outline)
            for walk in [square.street] + square.quarter { site.solid.insertFootprint(walk.outline) }
            addFountain(to: &geometry, square: square, floor: mesh.mask, scene: scene)
        }
        return squares
    }

    private static func fit(_ request: Request, scene: WorldScene, site: BronzeLayout.Site,
                            streets: FieldSurface.Mask) -> (Placement, ClassicalPaving.MeshData)? {
        let axis = SIMD2(cos(request.axis), sin(request.axis))
        let across = SIMD2(-axis.y, axis.x)
        let directions = [axis, across, -axis, -across]
        let diagonals = directions.indices.map { directions[$0] + directions[($0 + 1) % directions.count] }
        let sectors = directions.flatMap { [$0 + SIMD2(-$0.y, $0.x) * 0.45,
                                            $0 - SIMD2(-$0.y, $0.x) * 0.45] }
        let offsets = [SIMD2<Float>.zero] + directions.map { $0 * request.cell * 0.55 }
            + diagonals.map { $0 * request.cell * 0.55 } + directions.map { $0 * request.cell * 1.15 }
            + sectors.map { $0 * request.cell * 1.15 }
        let reserved = site.solid
        var fallback: (Placement, ClassicalPaving.MeshData)?

        for size in [max(8 / metres, request.cell * 1.08), 5 / metres, 3.75 / metres] {
            for offset in offsets {
                let centre = request.centre + offset
                let a = axis * size, b = across * size
                let outline = [centre - a - b, centre + a - b, centre + a + b, centre - a + b]
                guard !site.solid.intersectsFootprint(outline), !site.banks.intersectsFootprint(outline),
                      !site.roads.covers(centre), outline.allSatisfy(site.dry),
                      site.river?.intersectsFootprint(outline, margin: 0.75 / metres) != true else { continue }
                let inner = outline.map { centre + ($0 - centre) * 0.81 }
                let patches = [
                    ClassicalPaving.patch(inner, centre: centre, across: axis, colour: SIMD3(0.78, 0.72, 0.61)),
                    ClassicalPaving.patch(outline, centre: centre, across: axis, colour: SIMD3(0.56, 0.51, 0.44))
                ]
                let floor = ClassicalPaving.drape(patches, scene: scene, streets: streets, reserved: reserved)
                let surface = floor.mask
                let probes = BronzeHome.foundationSamples(outline).map { centre + ($0 - centre) * 0.90 }
                guard surface.covers(centre),
                      probes.allSatisfy({ surface.covers($0) || streets.covers($0) }) else { continue }
                guard let street = link(centre, directions: directions + diagonals.map { simd_normalize($0) },
                                        scene: scene, site: site, streets: streets,
                                        floor: surface, reserved: reserved) else { continue }
                var mesh = floor
                mesh.append(street.mesh)
                var quarter: [BronzeLayout.Walk] = []
                if let historic = request.quarter, let church = oldQuarter(centre, historic: historic, axes: [axis, across],
                    scene: scene, site: site, streets: streets, floor: mesh.mask, reserved: reserved) {
                    mesh.append(church.mesh)
                    quarter = church.walks
                }
                let result = (Placement(town: request.town, centre: centre, outline: outline, street: street.walk,
                                        quarter: quarter, church: request.quarter?.church.center), mesh)
                if request.quarter == nil || !quarter.isEmpty { return result }
                if fallback == nil { fallback = result }
            }
        }
        return fallback
    }

    private static func link(_ centre: SIMD2<Float>, directions: [SIMD2<Float>], scene: WorldScene,
                             site: BronzeLayout.Site, streets: FieldSurface.Mask, floor: FieldSurface.Mask,
                             reserved: FieldSurface.Mask) -> (walk: BronzeLayout.Walk, mesh: ClassicalPaving.MeshData)? {
        for direction in directions {
            for distance in stride(from: Float(4), through: 28, by: 0.75) {
                let end = centre + direction * (distance / metres)
                guard streets.covers(end), !floor.covers(end) else { continue }
                let walk = BronzeLayout.Walk(a: centre, b: end)
                if let mesh = route([walk], scene: scene, site: site, streets: streets,
                                    floor: floor, reserved: reserved) { return (walk, mesh) }
            }
        }
        return nil
    }

    private static func oldQuarter(_ centre: SIMD2<Float>, historic: HistoricQuarter, axes: [SIMD2<Float>],
                                   scene: WorldScene, site: BronzeLayout.Site, streets: FieldSurface.Mask,
                                   floor: FieldSurface.Mask, reserved: FieldSurface.Mask)
        -> (walks: [BronzeLayout.Walk], mesh: ClassicalPaving.MeshData)? {
        let church = historic.church.center
        let delta = church - centre
        guard simd_length(delta) > historic.yardRadius else { return nil }
        let radial = simd_normalize(delta)
        let tangent = SIMD2(-radial.y, radial.x)
        for turn: Float in [0, -0.6, 0.6, -1.25, 1.25] {
            let direction = simd_normalize(radial + tangent * turn)
            let end = church - direction * historic.yardRadius
            let offset = end - centre
            let bends = axes.map { centre + $0 * simd_dot($0, offset) }
            for points in [[centre, end]] + bends.map({ [centre, $0, end] }) {
                let walks = zip(points, points.dropFirst()).map { BronzeLayout.Walk(a: $0, b: $1) }
                if let mesh = route(walks, scene: scene, site: site, streets: streets,
                                    floor: floor, reserved: reserved) { return (walks, mesh) }
            }
        }
        return nil
    }

    private static func route(_ walks: [BronzeLayout.Walk], scene: WorldScene, site: BronzeLayout.Site,
                              streets: FieldSurface.Mask, floor: FieldSurface.Mask, reserved: FieldSurface.Mask)
        -> ClassicalPaving.MeshData? {
        for walk in walks {
            guard simd_distance(walk.a, walk.b) > 0.6 / metres,
                  site.clear(walk.outline, margin: 0.25 / metres) else { return nil }
            let samples = walk.samples()
            guard samples.allSatisfy(site.dry),
                  zip(samples, samples.dropFirst()).allSatisfy({
                      abs(site.ground($0) - site.ground($1)) <= simd_distance($0, $1) * 0.43
                  }) else { return nil }
        }

        var existing = streets
        existing.insert(floor)
        let mesh = ClassicalPaving.drape(walks.map(ClassicalPaving.path), scene: scene,
                                        streets: existing, reserved: reserved)
        let surfaces = [mesh.mask, floor, streets]
        guard walks.allSatisfy({ isWalkable($0, on: surfaces) }) else { return nil }
        return mesh
    }

    static func isWalkable(_ walk: BronzeLayout.Walk, on surfaces: [FieldSurface.Mask]) -> Bool {
        let along = simd_normalize(walk.b - walk.a)
        let side = SIMD2(along.y, -along.x) * (0.3 / metres)
        return [SIMD2<Float>.zero, side, -side].allSatisfy {
            ClassicalPaving.connected(.init(a: walk.a + $0, b: walk.b + $0), on: surfaces)
        }
    }

    private static func addFountain(to geometry: inout CityBuilder.Geometry, square: Placement,
                                    floor: FieldSurface.Mask, scene: WorldScene) {
        let side = simd_normalize(square.outline[1] - square.outline[0])
        let path = [square.street] + square.quarter
        for corner in square.outline {
            let p = square.centre + (corner - square.centre) * 0.56
            let x = side * (1.3 / metres), z = SIMD2(-x.y, x.x)
            let outline = [p - x - z, p + x - z, p + x + z, p - x + z]
            guard floor.coversFootprint(outline),
                  !path.contains(where: { RiverPlacement.rectanglesOverlap(outline, $0.outline) }) else { continue }
            let grades = outline.map(scene.renderedTerrainHeight(at:))
            guard let high = grades.max(), let low = grades.min(), high - low <= 0.22 / metres else { continue }
            let turn = atan2(-side.y, side.x)
            func box(_ offset: SIMD3<Float>, size: SIMD3<Float>, colour: SIMD3<Float>, material: Float) {
                let model = translation(SIMD3(p.x, high, p.y)) * rotationY(turn)
                    * translation(offset / metres) * scaleMatrix(size / metres)
                geometry.boxes.append(.init(model: model, color: SIMD4(colour, 0),
                                             material: SIMD4(material, 0, 0, 0)))
            }
            let stone = SIMD3<Float>(0.60, 0.57, 0.50)
            box(SIMD3(0, 0.02, 0), size: SIMD3(2.6, 0.48, 2.6), colour: stone, material: 2)
            box(SIMD3(0, 0.27, 0), size: SIMD3(2.24, 0.035, 2.24), colour: SIMD3(0.23, 0.38, 0.41), material: 0)
            box(SIMD3(0, 0.65, 0), size: SIMD3(0.42, 1.3, 0.42), colour: stone, material: 2)
            return
        }
    }
}
