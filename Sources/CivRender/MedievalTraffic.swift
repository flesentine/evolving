import simd

/// Fit farm animals and the loading cart against the same submitted surfaces
/// and reservations as Medieval buildings, work areas and paths.
enum MedievalTraffic {
    private static let metres = RiverGraph.metresPerUnit

    static func plan(farms: [MedievalFarm.Holding], access: [MedievalPublicSpace.Access],
                     quay: MedievalQuay.Landing?, scene: WorldScene, site: BronzeLayout.Site,
                     seed: UInt64, occupied: FieldSurface.Mask) -> ClassicalTraffic.Plan {
        var reserved = occupied
        reserved.insert(site.solid)
        reserved.insert(site.communal)
        let laneCandidates = (quay.map { [$0.port.route] } ?? [])
            + access.filter { $0.kind == .market }.map(\.walk)
            + farms.map(\.headland)
        let cart = loadingCart(lanes: laneCandidates, scene: scene, site: site,
                               reserved: reserved, seed: seed)
        for outline in cart?.swept ?? [] { reserved.insertFootprint(outline) }

        let streets = scene.activityStreets
        let fields = scene.activityFields
        var herds: [BronzeHerdMotion.Route] = []
        for farm in farms {
            let barn = NeolithicPeople.xz(farm.barn.model.columns.3)
            let back = simd_normalize(farm.entry.a - farm.entry.b)
            let across = SIMD2(back.y, -back.x)
            let town = UInt64(bitPattern: Int64(farm.town))
            for species in NeolithicLivestock.Species.allCases {
                var rng = SplitMix64(seed: seed ^ (town &* 0xD2EE_5FAC) ^ UInt64(species.rawValue))
                let scale = rng.nextFloat(in: 0.90...1.04) / metres
                let radius = NeolithicLivestock.sweptRadii[species.rawValue] * scale + 0.12 / metres
                let run: Float = species == .cattle ? 3.6 : species == .sheep ? 2.7 : 1.9
                let phase = rng.nextFloat(in: 0...24)
                let rows: [Float] = species == .pig ? [5.6, 7.8, 11, 15] : [9, 13, 17, 5.8]
                search: for row in rows {
                    for offset: Float in [0, 3.3, -3.3, 6.1, -6.1] {
                        let centre = barn + (back * row + across * offset) / metres
                        let half = across * (run * 0.5 / metres)
                        let start = centre - half, end = centre + half
                        let a = start - across * radius, b = end + across * radius
                        let side = back * radius
                        let outline = [a - side, b - side, b + side, a + side]
                        guard site.clear(outline, margin: 0.42 / metres),
                              BronzeHome.foundationSamples(outline).allSatisfy(site.dry),
                              !reserved.intersectsFootprint(outline), !streets.intersectsFootprint(outline),
                              !fields.intersectsFootprint(outline) else { continue }
                        let route = BronzeHerdMotion.Route(start: start, end: end, outline: outline,
                            scale: scale, species: species, phase: phase, gateTown: nil)
                        guard supported(route, in: scene) else { continue }
                        herds.append(route)
                        reserved.insertFootprint(outline)
                        break search
                    }
                }
            }
        }
        return ClassicalTraffic.Plan(herds: herds, cart: cart)
    }

    private static func supported(_ route: BronzeHerdMotion.Route, in scene: WorldScene) -> Bool {
        let heading = atan2(route.direction.x, route.direction.y)
        let points = BronzeLayout.Walk(a: route.start, b: route.end).samples(step: 0.18 / metres)
        let poses = NeolithicLivestock.poses.filter { $0.species == route.species }
        let slope = NeolithicHerds.Habitat.forSpecies(route.species).slope
        for index in points.indices {
            let turns = index == 0 || index == points.count - 1
            for angle in turns ? (0..<16).map({ heading + Float($0) * .pi / 8 }) : [heading, heading + .pi] {
                let model = NeolithicLivestock.model(at: points[index], heading: angle,
                                                     scale: route.scale, in: scene)
                let up = model.columns.1
                guard hypot(up.x, up.z) / route.scale <= slope,
                      poses.allSatisfy({ pose in
                          guard let relief = NeolithicLivestock.hoofRelief(pose, by: model, in: scene)
                          else { return false }
                          return relief.upperBound - relief.lowerBound <= 0.16 / metres
                      }) else { return false }
            }
        }
        return true
    }

    static func loadingCart(lanes: [BronzeLayout.Walk], scene: WorldScene, site: BronzeLayout.Site,
                            reserved: FieldSurface.Mask, seed: UInt64) -> ClassicalTraffic.Cart? {
        let streets = scene.activityStreets
        let surfaces = [streets]
        let fields = scene.activityFields
        var rng = SplitMix64(seed: seed ^ 0xCA47_4250)
        let phase = rng.nextFloat(in: 0...14)
        for lane in lanes {
            let delta = lane.b - lane.a
            let span = simd_length(delta) * metres
            guard span > 5.8 else { continue }
            let forward = simd_normalize(delta)
            let side = SIMD2(forward.y, -forward.x)
            // The cart pulls into a loading stretch and backs out along the
            // same lane, with room for the ox at both ends.
            for offset in stride(from: Float(0.85), through: min(span - 4.0, 18), by: 0.8) {
                for shift: Float in [0, 0.55, -0.55] {
                    let a = lane.a + (forward * offset + side * shift) / metres
                    for run: Float in [5.0, 3.8, 2.7] where offset + run + 1.72 < span {
                        let b = a + forward * (run / metres)
                        let length = simd_distance(a, b)
                        let candidate = ClassicalTraffic.Cart(points: [a, b], distance: [0, length],
                            surfaces: surfaces, swept: [], phase: phase)
                        guard let first = candidate.pose(distance: 0, supportReserveMetres: 0.015),
                              let last = candidate.pose(distance: length, supportReserveMetres: 0.015)
                        else { continue }
                        let front = ClassicalTraffic.draftFootprint(last)
                        let back = ClassicalTraffic.draftFootprint(first)
                        // The heading stays fixed throughout this straight pass.
                        let swept = [back[0], back[1], front[2], front[3]]
                        guard site.clear(swept, margin: 0.24 / metres),
                              !reserved.intersectsFootprint(swept), !fields.intersectsFootprint(swept),
                              BronzeHome.foundationSamples(swept).allSatisfy(site.dry),
                              streets.coversFootprint(swept) else { continue }
                        let count = Int(ceil(length / (0.009 / metres)))
                        guard (1..<count).allSatisfy({ i in
                            candidate.pose(distance: length * Float(i) / Float(count), supportReserveMetres: 0.015)
                                != nil
                        }) else { continue }
                        return ClassicalTraffic.Cart(points: [a, b], distance: [0, length],
                            surfaces: surfaces, swept: [swept], phase: phase)
                    }
                }
            }
        }
        return nil
    }
}
