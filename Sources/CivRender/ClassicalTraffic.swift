import simd

/// Small-scale visual traffic. The route is accepted against the same road
/// and apron triangles that the renderer submits.
enum ClassicalTraffic {
    private static let metres = RiverGraph.metresPerUnit
    private static let cartScale: Float = 1.03 / metres
    private static let cartBounds = RiverPlacement.bounds(Geometry.cart())
    private static let draft = translation(SIMD3(0, 0, 1.107)) * scaleMatrix(SIMD3(0.68, 0.76, 0.46))
    private static let gait = (0..<4).map { NeolithicLivestock.Pose(species: .cattle, frame: $0) }
    private static let draftSoles = gait.flatMap(NeolithicLivestock.soleVertices).map {
        NeolithicPeople.xyz(draft * SIMD4($0, 1))
    }

    struct Plan {
        var herds: [BronzeHerdMotion.Route] = []
        var cart: Cart?
    }

    struct Cart {
        let points: [SIMD2<Float>]
        let distance: [Float]
        let surfaces: [FieldSurface.Mask]
        let swept: [[SIMD2<Float>]]
        let phase: Float
        var length: Float { distance.last! }

        func pose(at time: Float) -> simd_float4x4? {
            pose(distance: progress(at: time).distance)
        }

        func ox(at time: Float) -> NeolithicLivestock.Placement? {
            let state = progress(at: time)
            guard let model = pose(distance: state.distance) else { return nil }
            let stride = Int(state.distance * metres * 6.2)
            let frame = state.backing ? (4 - stride % 4) % 4 : stride % 4
            return .init(pose: ClassicalTraffic.gait[frame], instance: InstanceData(
                model: model * ClassicalTraffic.draft, color: SIMD4(1, 1, 1, 0),
                material: SIMD4(9, 0, 0, 0)))
        }

        private func progress(at time: Float) -> (distance: Float, backing: Bool) {
            // The ox pulls into the loading bay, pauses and backs out. The
            // shafts stay aligned with the route at both ends.
            let seconds = length * metres / 0.72
            let duration = 2.45 * seconds + 3.4
            let clock = time + phase
            let t = clock - duration * floor(clock / duration)
            let advance = smoothstep(0, seconds, t)
            let back = smoothstep(seconds + 1.7, 2.45 * seconds + 1.7, t)
            return ((advance - back) * length, t >= seconds + 1.7)
        }

        func pose(distance run: Float, supportReserveMetres: Float = 0) -> simd_float4x4? {
            let forward: SIMD2<Float>
            if points.count == 2 {
                forward = simd_normalize(points[1] - points[0])
            } else {
                let a = position(max(0, run - 0.33 / metres))
                let b = position(min(length, run + 0.33 / metres))
                forward = simd_normalize(b - a)
            }
            return ClassicalTraffic.support(at: position(run), forward: forward, on: surfaces,
                                            supportReserveMetres: supportReserveMetres)
        }

        private func position(_ run: Float) -> SIMD2<Float> {
            var low = 0, high = distance.count - 1
            while high - low > 1 {
                let m = (high + low) / 2
                if distance[m] > run { high = m } else { low = m }
            }
            return points[low] + (points[high] - points[low])
                * ((run - distance[low]) / (distance[high] - distance[low]))
        }
    }

    static func plan(towns: [Settlement], cart: Cart?, scene: WorldScene,
                     seed: UInt64, occupied: FieldSurface.Mask) -> Plan {
        var result = Plan(cart: cart)
        var reserved = occupied
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        let streets = scene.activityStreets
        let roads = scene.activityRoads
        for area in cart?.swept ?? [] { reserved.insertFootprint(area) }
        for town in towns.sorted(by: { $0.id < $1.id }) where town.population >= 60 {
            let centre = SIMD2(town.x, town.z)
            let edge = CityBuilder.cityRadius(town.population)
            var rng = SplitMix64(seed: seed ^ (UInt64(bitPattern: Int64(town.id)) &* 0x52A1_785B))
            let bearing = rng.nextFloat(in: 0...(2 * .pi))
            for species in [NeolithicLivestock.Species.sheep, .cattle] {
                search: for extra: Float in [6, 13, 21, 30] {
                    for direction in 0..<16 {
                        let a = bearing + Float(direction) * .pi / 8
                        let forward = SIMD2(cos(a), sin(a))
                        let side = SIMD2(forward.y, -forward.x)
                        let start = centre + forward * (edge + extra / metres)
                        let length: Float = species == .sheep ? 1.7 : 2.6
                        let end = start + side * (length / metres)
                        let scale = rng.nextFloat(in: 0.88...1.04) / metres
                        let pad = NeolithicLivestock.sweptRadii[species.rawValue] * scale + 0.16 / metres
                        let outline = [start - side * pad - forward * pad, end + side * pad - forward * pad,
                                       end + side * pad + forward * pad, start - side * pad + forward * pad]
                        guard !reserved.intersectsFootprint(outline), !fields.intersectsFootprint(outline),
                              !streets.intersectsFootprint(outline), !roads.intersectsFootprint(outline),
                              !scene.riverBankFootprint.intersectsFootprint(outline),
                              !scene.riverField.intersectsFootprint(outline, margin: 0.45 / metres),
                              BronzeHome.foundationSamples(outline).allSatisfy({
                                  scene.renderedTerrainHeight(at: $0) > 0.55 / metres
                              }) else { continue }
                        let route = BronzeHerdMotion.Route(start: start, end: end, outline: outline,
                            scale: scale, species: species, phase: rng.nextFloat(in: 0...24), gateTown: nil)
                        guard (0...32).allSatisfy({ i in
                            let placement = route.placement(at: route.period * Float(i) / 32, in: scene)
                            let up = placement.instance.model.columns.1
                            return hypot(up.x, up.z) / scale < 0.29
                                && NeolithicLivestock.hoovesSupported(placement.pose, by: placement.instance.model, in: scene)
                        }) else { continue }
                        reserved.insertFootprint(outline)
                        result.herds.append(route)
                        break search
                    }
                }
            }
        }
        return result
    }

    static func cart(at port: ClassicalWaterfront.Port, scene: WorldScene,
                     surfaces: [FieldSurface.Mask], fields: FieldSurface.Mask,
                     reserved: FieldSurface.Mask, seed: UInt64) -> Cart? {
        let join = port.route.a
        let towardStore = simd_normalize(port.doorway.a - join)
        let span = simd_distance(port.doorway.a, join) * metres
        let shore = port.survey.shore
        let towardTown = simd_normalize(port.route.b - join)
        let cross = SIMD2(towardStore.y, -towardStore.x)
        let arms = [shore.outward, -shore.outward, towardTown,
                    simd_normalize(-towardStore + cross * 0.45),
                    simd_normalize(-towardStore - cross * 0.45),
                    simd_normalize(shore.outward + towardTown),
                    simd_normalize(-shore.outward + towardTown), -towardStore]
        var rng = SplitMix64(seed: seed ^ UInt64(bitPattern: Int64(shore.town)))
        let phase = rng.nextFloat(in: 0...14)
        for arm in arms {
            guard simd_dot(arm, towardStore) < 0.67 else { continue }
            for reach: Float in [2.28, 1.92, 1.65, 2.7, 3.3] {
                let first = join + arm * (reach / metres)
                for stop: Float in [1.96, 2.20, 2.43, 1.72] where span - stop > 0.46 {
                    let end = join + towardStore * ((span - stop) / metres)
                    for radius: Float in [1.30, 1.0, 0.72, 0.48] {
                        let entry = join + arm * (radius / metres)
                        let exit = join + towardStore * (radius / metres)
                        guard simd_distance(exit, join) + 0.025 / metres < simd_distance(end, join) else { continue }
                        let curve = (1...22).map { i -> SIMD2<Float> in
                            let u = Float(i) / 22, v = 1 - u
                            return entry * (v * v) + join * (2 * u * v) + exit * (u * u)
                        }
                        let points = [first, entry] + curve + [end]
                        var distance: [Float] = [0]
                        for i in points.indices.dropFirst() {
                            distance.append(distance.last! + simd_distance(points[i - 1], points[i]))
                        }
                        guard let length = distance.last, length > 2.10 / metres else { continue }
                        let candidate = Cart(points: points, distance: distance, surfaces: surfaces, swept: [], phase: phase)
                        let count = Int(ceil(length / (0.036 / metres)))
                        var swept: [[SIMD2<Float>]] = []
                        for i in 0...count {
                            guard let model = candidate.pose(distance: length * Float(i) / Float(count)) else { break }
                            let area = footprint(model)
                            guard !reserved.intersectsFootprint(area), !fields.intersectsFootprint(area),
                                  !scene.riverBankFootprint.intersectsFootprint(area),
                                  !scene.riverField.intersectsFootprint(area, margin: 0.15 / metres),
                                  BronzeHome.foundationSamples(area).allSatisfy({
                                      scene.renderedTerrainHeight(at: $0) > 0.25 / metres
                                  }) else { break }
                            swept.append(area)
                        }
                        if swept.count == count + 1 {
                            return Cart(points: points, distance: distance, surfaces: surfaces, swept: swept, phase: phase)
                        }
                    }
                }
            }
        }
        return nil
    }

    static func footprint(_ model: simd_float4x4) -> [SIMD2<Float>] {
        // Allow a margin between consecutive swept samples for yaw and travel.
        let margin = SIMD2<Float>(0.12, 0.14)
        let lo = cartBounds[0] - margin, hi = cartBounds[2] + margin
        return RiverPlacement.transformed([lo, SIMD2(hi.x, lo.y), hi, SIMD2(lo.x, hi.y)], by: model)
    }

    /// The loaded cart and every draft gait, padded by 55 mm in authored metres.
    private static let draftBounds: [SIMD2<Float>] = {
        var points = Geometry.cart(withOx: false).map(\.position)
        for pose in gait {
            if let asset = try? CivMesh.load(named: pose.path + ".civmesh") {
                points += asset.vertices.map { NeolithicPeople.xyz(draft * SIMD4($0.position, 1)) }
            }
        }
        let xz = points.map { SIMD2($0.x, $0.z) }
        let margin = SIMD2<Float>(repeating: 0.055)
        let lo = xz.reduce(SIMD2<Float>(repeating: .infinity)) { simd_min($0, $1) } - margin
        let hi = xz.reduce(SIMD2<Float>(repeating: -.infinity)) { simd_max($0, $1) } + margin
        return [lo, SIMD2(hi.x, lo.y), hi, SIMD2(lo.x, hi.y)]
    }()

    static func draftFootprint(_ model: simd_float4x4) -> [SIMD2<Float>] {
        RiverPlacement.transformed(draftBounds, by: model)
    }

    private static func support(at point: SIMD2<Float>, forward: SIMD2<Float>,
                                on surfaces: [FieldSurface.Mask],
                                supportReserveMetres: Float) -> simd_float4x4? {
        let side = SIMD2(forward.y, -forward.x)
        func grade(x: Float, z: Float) -> Float? {
            ClassicalPaving.height(point + (side * x + forward * z) * cartScale, in: surfaces)
        }
        guard let left = grade(x: -0.36, z: 0), let right = grade(x: 0.36, z: 0),
              let front = grade(x: 0, z: 1.3), let back = grade(x: 0, z: -0.38) else { return nil }
        let dyX = (right - left) / 0.72, dyZ = (front - back) / 1.68
        let base = back + dyZ * 0.38
        guard abs(dyX) < cartScale * 0.36, abs(dyZ) < cartScale * 0.42 else { return nil }
        // Follow the axle and the soles in all four submitted ox poses.
        let axle = [SIMD3<Float>(-0.36, 0, 0), SIMD3<Float>(0.36, 0, 0)]
        guard !draftSoles.isEmpty, (axle + draftSoles).allSatisfy({ foot in
            guard let y = grade(x: foot.x, z: foot.z) else { return false }
            return abs(y - (base + dyX * foot.x + dyZ * foot.z)) <= (0.09 - supportReserveMetres) / metres
        }) else { return nil }
        return simd_float4x4(columns: (SIMD4(side.x * cartScale, dyX, side.y * cartScale, 0),
            SIMD4(0, cartScale, 0, 0), SIMD4(forward.x * cartScale, dyZ, forward.y * cartScale, 0),
            SIMD4(point.x, base, point.y, 1)))
    }
}
