import simd

extension ModernTraffic {
    // Local dimensions in metres. The authored sliding door is on the left at z = 0.
    struct Stop {
        let lane, arrival: Int
        let pole, passenger: SIMD3<Float>
        let along: SIMD2<Float>
    }
    static let dwell = 20 // four seconds at five ticks per second

    mutating func addService(_ bus: Lane, pavement: FieldSurface.Mask, obstacles: FieldSurface.Mask) -> Bool {
        var path: [Pose] = []
        let first = stops.count
        for (i, pose) in bus.poses.enumerated() {
            path.append(pose)
            guard i >= 6, i + 6 < bus.poses.count, stops.count < 6, stops.count - first < 2 else { continue }
            let p = pose.centre
            let along = simd_normalize(SIMD2(pose.model.columns.2.x, pose.model.columns.2.z))
            let left = SIMD2(-along.y, along.x)
            let kerb = SIMD2(p.x, p.z) + left * (1.96 / Self.metres)
            let pole = kerb + along * (1.15 / Self.metres)
            guard !stops.contains(where: { simd_distance($0.pole, p) * Self.metres < 18 }),
                  let h = pavement.height(at: kerb), let y = pavement.height(at: pole),
                  abs(h - p.y) * Self.metres < 0.22 else { continue }
            let area = ModernStreet.rectangle((kerb + pole) / 2, along: along, length: 2.1, width: 0.72)
            guard pavement.coversFootprint(area), !obstacles.intersectsFootprint(area) else { continue }
            // Ease in and out on the already validated segments. Reservations
            // include every stationary tick, even across the period boundary.
            let previous = path[path.count - 2]
            path.insert(previous.interpolated(to: pose, t: 0.67), at: path.count - 1)
            stops.append(Stop(lane: lanes.count, arrival: path.count - 1, pole: SIMD3(pole.x,y,pole.y),
                              passenger: SIMD3(kerb.x,h,kerb.y), along: along))
            path += Array(repeating: pose, count: Self.dwell)
            path.append(pose.interpolated(to: bus.poses[i+1], t: 0.33))
        }
        guard stops.count > first else { return false }
        lanes.append(Lane(road: bus.road, forward: bus.forward, kind: .minibus, poses: path, deckTicks: []))
        return true
    }

    func furniture(time: Float) -> [InstanceData] {
        var result: [InstanceData] = []
        for stop in stops {
            guard let trip = trips.first(where: { $0.lane == stop.lane }) else { continue }
            let along = stop.along, right = SIMD2(along.y, -along.x)
            func box(_ base: SIMD3<Float>, _ x: Float, _ y: Float, _ z: Float,
                     _ w: Float, _ h: Float, _ d: Float, _ colour: SIMD3<Float>) {
                let a = right * (w / Self.metres), b = along * (d / Self.metres)
                let offset = (right * x + along * z) / Self.metres
                let centre = base + SIMD3(offset.x, y / Self.metres, offset.y)
                let m = simd_float4x4(columns: (SIMD4(a.x,0,a.y,0), SIMD4(0,h / Self.metres,0,0),
                                               SIMD4(b.x,0,b.y,0), SIMD4(centre,1)))
                result.append(InstanceData(model: m, color: SIMD4(colour,0)))
            }
            let dark = SIMD3<Float>(0.09,0.13,0.18), white = SIMD3<Float>(0.94,0.91,0.77)
            let pole = stop.pole
            box(pole,0,1.32,0,0.08,2.64,0.08,dark)
            box(pole,0,2.48,0,0.11,0.67,0.81,SIMD3(0.03,0.22,0.62))
            box(pole,0,2.49,0,0.13,0.33,0.59,white)
            box(pole,0,2.55,0,0.14,0.14,0.48,dark)
            for z: Float in [-0.18,0.18] { box(pole,0,2.31,z,0.14,0.1,0.1,dark) }
            box(pole,0,1.46,0,0.12,0.49,0.34,white)
            let cycle = Float(period)
            let elapsed = time * Self.ticksPerSecond - Float(trip.departure + stop.arrival)
            let tick = elapsed - floor(elapsed / cycle) * cycle
            // The next passenger arrives halfway through the headway.
            if tick > 14 && tick < cycle / 2 { continue }
            let t = tick > 14 ? 0 : min(1, max(0, (tick - 6) / 8))
            let base = stop.passenger
            let stride = sin(t * 2 * Float.pi)
            let x = t * 0.97, lift = t * 0.28 + abs(stride) * 0.035
            for side: Float in [-1,1] {
                let step = stride * side
                box(base,x + step * 0.08,lift + 0.39,side * 0.11,0.17,0.78,0.16,dark)
                box(base,x - step * 0.09,lift + 1.06,side * 0.245,0.16,0.57,0.12,SIMD3(0.66,0.27,0.05))
            }
            box(base,x,lift + 1.08,0,0.32,0.68,0.41,SIMD3(0.85,0.4,0.08))
            box(base,x,lift + 1.55,0,0.24,0.29,0.25,SIMD3(0.74,0.46,0.29))
            box(base,x,lift + 1.7,0,0.26,0.1,0.27,dark)
        }
        return result
    }
}
