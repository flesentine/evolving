import Foundation
import simd

/// Local poses and distances in metres. Positions on the island are world units.
enum IndustrialPeople {
    static let metres = RiverGraph.metresPerUnit
    enum Part: String, CaseIterable {
        case coat, cap, sleeve, forearm, leg, shoe, sack, barrel, trolley, wheel
        var path: String {
            switch self {
            case .sleeve: return ClassicalPeople.Part.sleeve.path
            case .forearm: return NeolithicPeople.Part.forearm.path
            case .leg: return ClassicalPeople.Part.leg.path
            case .shoe: return ClassicalPeople.Part.shoe.path
            default: return "variants/industrial-worker-" + rawValue
            }
        }
    }
    enum Kind: Int, CaseIterable {
        case barrel, sack, trolley
        var load: Part { [.barrel, .sack, .trolley][rawValue] }
        var offset: Float { [0.59, 0.36, 0.93][rawValue] }
        var period: Float { [8, 7, 9][rawValue] }
    }
    struct Routine: Equatable {
        let kind: Kind
        let start: SIMD2<Float>
        let forward: SIMD2<Float>
        let run: Float
        let phase: Float
        let clearance: [SIMD2<Float>]
    }

    static func plan(port: ClassicalWaterfront.Port?, works: [IndustrialWorks.Placement],
                     site: BronzeLayout.Site, scene: WorldScene, seed: UInt64) -> [Routine] {
        var result: [Routine] = []
        var occupied = site.solid
        let paving = scene.activityStreets
        func fit(_ kind: Kind, start: SIMD2<Float>, along axis: SIMD2<Float>, run: Float, id: UInt64) -> Bool {
            let side = SIMD2(axis.y, -axis.x)
            let half = side * (0.61 / metres)
            let a = start - axis * (0.61 / metres)
            let b = start + axis * ((run + kind.offset + 0.54) / metres)
            let area = [a - half, b - half, b + half, a + half]
            guard site.clear(area, margin: 0.20 / metres), !occupied.intersectsFootprint(area),
                  paving.coversFootprint(area) else { return false }
            let samples = BronzeLayout.Walk(a: a, b: b).samples(step: 0.15 / metres)
            var previous: Float?
            for p in samples {
                guard let y = paving.height(at: p), site.dry(p),
                      let l = paving.height(at: p - half), let r = paving.height(at: p + half),
                      abs(l-r) * metres <= 0.12, abs((previous ?? y) - y) * metres <= 0.032,
                      abs((l+r)*0.5 - y) * metres <= 0.025 else { return false }
                previous = y
            }
            var rng = SplitMix64(seed: seed ^ (id &* 0xAB31_80DF) ^ UInt64(kind.rawValue))
            result.append(Routine(kind: kind, start: start, forward: axis, run: run,
                                  phase: rng.nextFloat(), clearance: area))
            occupied.insertFootprint(area)
            return true
        }
        if let port {
            occupied.insertFootprint(port.store)
            occupied.insertFootprint(port.doorway.outline)
            let lane = port.route
            let axis = simd_normalize(lane.b - lane.a)
            let length = simd_distance(lane.a, lane.b) * metres
            let id = UInt64(bitPattern: Int64(port.survey.shore.town))
            for kind in Kind.allCases {
                for distance in stride(from: Float(3.2), to: length - 4.2, by: 0.45) {
                    if fit(kind, start: lane.a + axis * (distance / metres), along: axis,
                           run: 2.6, id: id) { break }
                }
            }
        }
        // Work in the yard on a separate strip, outside the door-to-street walk.
        for work in works {
            let axis = work.candidate.front
            let side = SIMD2(axis.y, -axis.x)
            let depth = simd_distance(work.walk.a, work.walk.b) * metres
            for sign: Float in [-1, 1] {
                let start = work.walk.a + (side * (sign * 1.4) + axis * 0.63) / metres
                let run = min(2.4, depth - 1.65)
                if run >= 1, fit(.sack, start: start, along: axis, run: run,
                                 id: work.kind == .mill ? 101 : 102) { break }
            }
        }
        return result
    }

    static func sample(_ worker: Routine, time: Float, scene: WorldScene,
                       emit: (Part, InstanceData) -> Void) {
        let kind = worker.kind
        let clock = time / kind.period + worker.phase
        let t = clock - floor(clock)
        let progress = smoothstep(0, 0.41, t) - smoothstep(0.5, 0.91, t)
        let distance = progress * worker.run
        let point = worker.start + worker.forward * (distance / metres)
        let turn: Float = kind == .sack ? .pi * (smoothstep(0.41, 0.5, t) + smoothstep(0.91, 1, t)) : 0
        let heading = atan2(worker.forward.x, worker.forward.y) + turn
        let face = rotationY(heading)
        let forward = SIMD3(sin(heading), 0, cos(heading))
        let right = SIMD3(forward.z, 0, -forward.x)
        let scale = scaleMatrix(SIMD3<Float>(repeating: 1 / metres))
        func ground(_ p: SIMD2<Float>) -> Float { MedievalPeople.ground(p, scene: scene) }
        func add(_ part: Part, _ model: simd_float4x4) {
            emit(part, InstanceData(model: model, color: SIMD4(1, 1, 1, 0), material: SIMD4(9, 0, 0, 0)))
        }
        let root = SIMD3(point.x, ground(point), point.y)
        let basis = translation(root) * face * scale
        let stride = sin(progress * 6 * .pi)
        let lean: Float = kind == .barrel ? 0.56 : kind == .trolley ? 0.20 : 0.05
        let hips = SIMD3<Float>(0, (kind == .barrel ? 0.70 : 0.78) + abs(stride)*0.018, 0)
        let torso = basis * translation(hips) * rotationX(lean)
        add(.coat, torso)
        add(.cap, torso * translation(SIMD3(0, 0.471, 0.014)) * rotationX(-lean * 0.60))

        // Fit the load to the local slope. Forward travel rolls about the local X axis.
        let centre = point + worker.forward * (kind.offset / metres)
        let across = SIMD2(worker.forward.y, -worker.forward.x)
        func grade(_ axis: SIMD2<Float>, _ radius: Float) -> Float {
            let delta = axis * (radius / metres)
            return (ground(centre + delta) - ground(centre - delta)) * metres / (2 * radius)
        }
        let load = translation(SIMD3(centre.x, ground(centre), centre.y)) * face * scale
            * rotationX(-atan(grade(worker.forward, 0.29))) * rotationZ(atan(grade(across, 0.34)))
        let grip: SIMD3<Float>
        let gripFrame: simd_float4x4
        switch kind {
        case .barrel:
            add(.barrel, load * translation(SIMD3(0, 0.38, 0)) * rotationX(distance / 0.38))
            gripFrame = load
            grip = SIMD3(0.19, 0.707, -0.174)
        case .sack:
            gripFrame = basis * translation(SIMD3(0, 0.76 + abs(stride)*0.026, kind.offset))
            add(.sack, gripFrame)
            grip = SIMD3(0.21, 0.16, -0.035)
        case .trolley:
            add(.trolley, load)
            for z: Float in [-0.19, 0.19] {
                add(.sack, load * translation(SIMD3(0, 0.369, z)))
            }
            for x: Float in [-0.34, 0.34] {
                for z: Float in [-0.29, 0.29] {
                    add(.wheel, load * translation(SIMD3(x, 0.18, z)) * rotationX(distance / 0.18))
                }
            }
            gripFrame = load
            grip = SIMD3(0.245, 0.97, -0.55)
        }
        for sign: Float in [-1, 1] {
            let hip = NeolithicPeople.xyz(torso * SIMD4(sign * 0.102, -0.016, 0, 1))
            let step = sign * stride
            let flat = root + (right * (sign * 0.114) + forward * (step * 0.22 + sign * 0.04)) / metres
            let foot = SIMD3(flat.x, ground(SIMD2(flat.x, flat.z)) + max(step, 0) * (0.075 / metres), flat.z)
            let ankle = foot + SIMD3(0, 0.09 / metres, 0)
            let knee = NeolithicPeople.joint(from: hip, to: ankle, upper: 0.373, lower: 0.365, bend: forward)
            add(.leg, NeolithicPeople.segment(hip, knee, side: right))
            add(.leg, NeolithicPeople.segment(knee, ankle, side: right))
            add(.shoe, translation(foot) * face * scale)
            let shoulder = NeolithicPeople.xyz(torso * SIMD4(sign * 0.21, 0.413, 0.023, 1))
            let hand = NeolithicPeople.xyz(gripFrame * SIMD4(sign * grip.x, grip.y, grip.z, 1))
            let elbow = NeolithicPeople.joint(from: shoulder, to: hand, upper: 0.319, lower: 0.297,
                                             bend: right * (sign * 0.57) + SIMD3(0, -0.8, 0))
            add(.sleeve, NeolithicPeople.segment(shoulder, elbow, side: forward))
            add(.forearm, NeolithicPeople.segment(elbow, hand, side: forward))
        }
    }
}
