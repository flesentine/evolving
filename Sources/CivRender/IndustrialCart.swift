import Foundation
import simd

/// A loaded dray follows the wharf road and returns across its dry shoulder.
/// Dimensions, station distances and local coordinates are metres.
enum IndustrialCart {
    static let metres = RiverGraph.metresPerUnit
    static let radius: Float = 4
    static let straight = Float.pi * radius
    static let length = straight * 4
    static let period: Float = 44
    static let dwell: Float = 4
    static let hub: Float = 0.75

    enum Part: String, CaseIterable {
        case horse, upper, lower, hoof, dray, wheel, shaft
        var path: String { "variants/industrial-cart-" + rawValue }
    }

    struct Route: Equatable {
        let start: SIMD2<Float>
        let axis: SIMD2<Float>
        let sign: Float
        let phase: Float
        let clearance: [SIMD2<Float>]

        func distance(_ time: Float) -> Float {
            let clock = time + phase
            let t = clock - floor(clock / period) * period
            // Two seconds of constant acceleration and braking around a loading stop.
            let run = period - dwell
            let speed = length / (run - 2)
            if t < dwell { return 0 }
            let s = t - dwell
            if s < 2 { return speed * s * s / 4 }
            if s > run - 2 { return length - speed * (run - s) * (run - s) / 4 }
            return speed * (s - 1)
        }

        /// The wheel axle follows the tangent. The horse leads it by the shaft length.
        func pose(_ distance: Float) -> (point: SIMD2<Float>, forward: SIMD2<Float>, yaw: Float) {
            let d = distance - floor(distance / length) * length
            let right = SIMD2(axis.y, -axis.x)
            let offset = right * sign
            let back = d >= 2 * straight
            let t = back ? d - 2 * straight : d
            let a = max(0, t - straight) / radius
            let z = min(t, straight) + radius * sin(a)
            let x = radius * (1 - cos(a))
            let local = back ? axis * (straight - z) + offset * (2 * radius - x) : axis * z + offset * x
            let yaw = sign * (back ? Float.pi + a : a)
            return (start + local / metres, axis * cos(yaw) + right * sin(yaw), yaw)
        }
    }

    static func plan(port: ClassicalWaterfront.Port?, scene: WorldScene, site: BronzeLayout.Site,
                     seed: UInt64) -> Route? {
        guard let port else { return nil }
        let lane = port.route
        let axis = simd_normalize(lane.b - lane.a)
        let span = simd_distance(lane.a, lane.b) * metres
        var rng = SplitMix64(seed: seed ^ UInt64(bitPattern: Int64(port.survey.shore.town)) ^ 0xD4A7)
        let phase = rng.nextFloat() * period
        // At a turn the muzzle sweeps a radius of hypot(4, 2.4 + 1.43) m.
        // Reserve the whole court including the spaces between sampled poses.
        let extent: Float = 6.1
        for offset in stride(from: extent + 1, to: span - straight - extent, by: 1) {
            for sign: Float in [-1, 1] {
                let side = SIMD2(axis.y, -axis.x) * sign
                // Straddle the edge instead of running wheel centres on a paving seam.
                let start = lane.a + (axis * offset + side * 0.28) / metres
                let a = start + (side * radius - axis * extent) / metres
                let b = start + (side * radius + axis * (straight + extent)) / metres
                let half = side * (extent / metres)
                let area = [a - half, b - half, b + half, a + half]
                guard site.clear(area, margin: 0.35 / metres) else { continue }
                let route = Route(start: start, axis: axis, sign: sign, phase: phase, clearance: area)
                if supported(route, scene: scene) { return route }
            }
        }
        return nil
    }

    static func ground(_ p: SIMD2<Float>, _ scene: WorldScene) -> Float {
        MedievalPeople.ground(p, scene: scene)
    }

    private static func supported(_ route: Route, scene: WorldScene) -> Bool {
        for i in 0..<256 {
            let pose = route.pose(Float(i) * length / 256)
            let right = SIMD2(pose.forward.y, -pose.forward.x)
            let y = ground(pose.point, scene)
            // Measure transverse and longitudinal grades on the same scale.
            let halfTrack: Float = 0.86
            let gradeLimit: Float = 0.21
            for z: Float in [-1, 0, 1, 2.4, 3.9] {
                let p = pose.point + pose.forward * (z / metres)
                let edge = right * (halfTrack / metres)
                let l = ground(p - edge, scene), r = ground(p + edge, scene)
                guard min(l, r) > RiverGraph.seaLevel + 0.35 / metres,
                      abs(l - r) * metres < 2 * halfTrack * gradeLimit,
                      abs((l + r) * 0.5 - y) * metres < 0.10 + abs(z) * gradeLimit,
                      abs(ground(p, scene) - (l + r) * 0.5) * metres < 0.09 else { return false }
            }
        }
        return true
    }

    static func sample(_ route: Route, time: Float, scene: WorldScene) -> [Part: [InstanceData]] {
        let d = route.distance(time)
        let pose = route.pose(d)
        let right = SIMD2(pose.forward.y, -pose.forward.x)
        let yaw = atan2(pose.forward.x, pose.forward.y)
        let scale = scaleMatrix(SIMD3<Float>(repeating: 1 / metres))
        var result: [Part: [InstanceData]] = [:]
        func add(_ part: Part, _ model: simd_float4x4) {
            result[part, default: []].append(InstanceData(model: model, color: SIMD4(1, 1, 1, 0),
                                                         material: SIMD4(9, 0, 0, 0)))
        }
        func frame(_ p: SIMD2<Float>, angle: Float) -> simd_float4x4 {
            let side = SIMD2(cos(angle), -sin(angle))
            let along = SIMD2(sin(angle), cos(angle))
            func height(_ delta: SIMD2<Float>) -> Float { ground(p + delta / metres, scene) }
            let l = height(-side * hub), r = height(side * hub)
            let pitch = atan((height(along * 0.6) - height(-along * 0.6)) * metres / 1.2)
            let roll = atan((r-l) * metres / (2 * hub))
            return translation(SIMD3(p.x, (l+r)*0.5, p.y)) * rotationY(angle)
                * rotationX(-pitch) * rotationZ(roll) * scale
        }
        // Fit both tyres to the highest support under the bottom arc. The road edge
        // has a 4 cm lip, so a single height directly below a hub can miss contact.
        var cart = frame(pose.point, angle: yaw)
        func correction(_ side: Float) -> Float {
            var lift: Float = -.infinity
            for i in -6...6 {
                let angle = Float(i) * 0.08
                let v = cart * SIMD4(side * hub, 0.5 * (1 - cos(angle)), 0.5 * sin(angle), 1)
                lift = max(lift, ground(NeolithicPeople.xz(v), scene) - v.y)
            }
            return lift
        }
        let left = correction(-1), rightLift = correction(1)
        cart.columns.3.y += (left + rightLift) * 0.5
        cart = cart * rotationZ(atan((rightLift - left) * metres / (2 * hub)))
        add(.dray, cart)
        let horsePoint = pose.point + pose.forward * (2.4 / metres)
        let horse = frame(horsePoint, angle: yaw)
        add(.horse, horse)
        for s: Float in [-1, 1] {
            // Inside and outside wheels travel different distances on a bend.
            let travel = d - pose.yaw * s * hub
            add(.wheel, cart * translation(SIMD3(s * hub, 0.5, 0)) * rotationX(travel / 0.5))
            let a = NeolithicPeople.xyz(cart * SIMD4(s * 0.52, 0.70, 0.76, 1))
            let b = NeolithicPeople.xyz(horse * SIMD4(s * 0.40, 1.21, 0.53, 1))
            let z = simd_normalize(b-a)
            let x = SIMD3(right.x, 0, right.y)
            let y = simd_normalize(simd_cross(z, x))
            add(.shaft, simd_float4x4(columns: (SIMD4(simd_cross(y, z) / metres, 0), SIMD4(y / metres, 0),
                                                 SIMD4(b-a, 0), SIMD4((a+b)*0.5, 1))))
            for end: Float in [-1, 1] {
                // Four-beat walk. During stance the hoof stays at a fixed world point.
                let stride = length / 32
                let phase = (s > 0 ? Float(0.5) : 0) + (end > 0 ? 0.25 : 0)
                let step = d / stride + phase
                let t = step - floor(step)
                let swing = smoothstep(0.58, 1, t)
                let walking = smoothstep(0, 0.68, min(d, length - d))
                let planted = route.pose(d + (0.29 - t + swing) * stride * walking)
                let across = SIMD2(planted.forward.y, -planted.forward.x)
                let p = planted.point + (planted.forward * (2.4 + end * 0.56) + across * (s * 0.198)) / metres
                let lift = sin(Float.pi * swing) * 0.14 * walking
                let foot = SIMD3(p.x, ground(p, scene) + lift / metres, p.y)
                add(.hoof, translation(foot) * rotationY(atan2(planted.forward.x, planted.forward.y)) * scale)
                let hip = NeolithicPeople.xyz(horse * SIMD4(s * 0.198, 1.21, end * 0.53, 1))
                let ankle = foot + SIMD3(0, 0.14 / metres, 0)
                let bend = SIMD3(pose.forward.x, 0, pose.forward.y) * end
                // At rest a draft horse carries weight on nearly straight forelegs.
                // Flex the knee and hock as the hoof swings forward.
                let resting = end > 0 ? Float(0.012) : 0.043
                let reach = simd_distance(hip, ankle) * metres
                let leg = max(1.06, reach + resting + lift * 0.55)
                let knee = NeolithicPeople.joint(from: hip, to: ankle, upper: leg * 0.55,
                                                 lower: leg * 0.45, bend: bend)
                add(.upper, NeolithicPeople.segment(hip, knee, side: x))
                add(.lower, NeolithicPeople.segment(knee, ankle, side: x))
            }
        }
        return result
    }
}
