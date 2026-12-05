import simd

/// A single fortified hall and open court, fitted to a dry street approach.
enum MedievalManor {
    static let path = "variants/medieval-fortified-manor"
    static let firstYear: Float = 4700
    private static let metres = RiverGraph.metresPerUnit
    static let foundationDepth: Float = 1.55 / metres

    struct Placement {
        let town: Int32
        let manor: InstanceData
        let precinct: [SIMD2<Float>]
        let approach: BronzeLayout.Walk
        let entrance: SIMD2<Float>
        let court: SIMD2<Float>
        let paving: ClassicalPaving.MeshData
    }

    static func place(year: Float, seed: UInt64, towns: [Settlement], lines: [CityBuilder.StreetLine],
                      scene: WorldScene, site: BronzeLayout.Site, streets: FieldSurface.Mask,
                      occupied: FieldSurface.Mask) -> Placement? {
        guard year >= firstYear, year < Era.renaissance.startYear, !streets.isEmpty else { return nil }
        let bounds = RiverPlacement.authoredBounds(path)
        guard bounds.count == 4 else { return nil }
        var blocked = occupied
        blocked.insert(site.solid)
        blocked.insert(site.banks)
        blocked.insert(site.communal)
        blocked.insert(scene.activityFields)
        let ordered = towns.sorted { a, b in
            a.population == b.population ? a.id < b.id : a.population > b.population
        }
        for town in ordered where town.population >= 420 {
            let centre = SIMD2(town.x, town.z)
            let radius = CityBuilder.cityRadius(town.population)
            let reach = radius * 1.5 + 14 / metres
            let identity = UInt64(bitPattern: Int64(town.id))
            let signs: [Float] = ((identity ^ seed) & 1) == 0 ? [1, -1] : [-1, 1]
            for line in lines {
                guard let a = line.points.first, let b = line.points.last,
                      RiverPolygon.segmentDistance(centre, a, b) <= reach else { continue }
                let delta = b - a
                let length = simd_length(delta)
                guard length > 4 / metres else { continue }
                let along = delta / length
                let normal = SIMD2(-along.y, along.x)
                let shoulder = max(0, line.width * 0.5 - 0.62 / metres)
                for distance in stride(from: Float(2), through: length * metres - 2, by: 4.8) {
                    let midline = a + along * (distance / metres)
                    let range = simd_distance(centre, midline)
                    guard range > radius * 0.42, range < reach,
                          towns.allSatisfy({ $0.id == town.id ||
                              simd_distance(midline, SIMD2($0.x, $0.z)) >= range }) else { continue }
                    for sign in signs {
                        let out = normal * sign
                        let anchor = midline + out * shoulder
                        guard streets.covers(anchor) else { continue }
                        for setback: Float in [4.1, 6.4, 9.2] {
                            if let result = fit(town: town.id, anchor: anchor, front: -out,
                                setback: setback, bounds: bounds, scene: scene, site: site,
                                streets: streets, blocked: blocked) { return result }
                        }
                    }
                }
            }
        }
        return nil
    }

    private static func fit(town: Int32, anchor: SIMD2<Float>, front: SIMD2<Float>, setback: Float,
                            bounds: [SIMD2<Float>], scene: WorldScene, site: BronzeLayout.Site,
                            streets: FieldSurface.Mask, blocked: FieldSurface.Mask) -> Placement? {
        let centre = anchor - front * ((11.8 + setback) / metres)
        let side = SIMD2(front.y, -front.x)
        let rotation = rotationY(atan2(front.x, front.y))
        var model = translation(SIMD3(centre.x, 0, centre.y)) * rotation
            * scaleMatrix(SIMD3(repeating: 1 / metres))
        let precinct = RiverPlacement.transformed(bounds, by: model)
        guard site.clear(precinct, margin: 1.2 / metres),
              !blocked.intersectsFootprint(precinct), !streets.intersectsFootprint(precinct) else { return nil }
        let grades = BronzeHome.foundationSamples(precinct)
        guard grades.allSatisfy(site.dry) else { return nil }
        let heights = grades.map(site.ground)
        guard let low = heights.min(), let high = heights.max(),
              high - low < foundationDepth - 0.18 / metres else { return nil }

        let entrance = centre + front * (10.2 / metres)
        let court = centre - front * (0.65 / metres)
        let lane = BronzeLayout.Walk(a: anchor, b: court)
        func point(_ x: Float, _ z: Float) -> SIMD2<Float> {
            centre + (side * x + front * z) / metres
        }
        let courtOutline = [point(-4.6, -1.85), point(4.6, -1.85), point(4.6, 5.6), point(-4.6, 5.6)]
        guard !blocked.intersectsFootprint(lane.outline),
              site.river?.intersectsFootprint(lane.outline, margin: 0.42 / metres) != true else { return nil }
        let finish = SIMD4<Float>(0.47, 0.39, 0.30, Float(RoadSurface.gravel.rawValue))
        let patches = [
            FieldSurface.GroundPatch(outline: lane.outline, colour: finish, centre: anchor, across: side),
            FieldSurface.GroundPatch(outline: courtOutline, colour: finish, centre: court, across: side)
        ]
        let paving = ClassicalPaving.drape(patches, scene: scene, streets: streets, reserved: blocked)
        let mask = paving.mask
        guard mask.covers(entrance), mask.covers(court),
              BronzeHome.foundationSamples(courtOutline).allSatisfy({ site.dry($0) }),
              [-0.40, 0, 0.40].allSatisfy({ (offset: Float) in
                  let shift = side * (offset / metres)
                  return ClassicalPaving.connected(.init(a: anchor + shift, b: court + shift),
                                                    on: [mask, streets])
              }) else { return nil }

        model.columns.3.y = high
        let instance = InstanceData(model: model, color: SIMD4(1, 1, 1, 0), material: SIMD4(9, 0, 0, 0))
        return Placement(town: town, manor: instance, precinct: precinct, approach: lane,
                         entrance: entrance, court: court, paving: paving)
    }
}
