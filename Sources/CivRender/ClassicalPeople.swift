import simd

/// Metric character parts and repeatable work anchored to fitted Classical displays.
enum ClassicalPeople {
    private static let metres = RiverGraph.metresPerUnit

    enum Part: Int, CaseIterable {
        case flax, madder, cloak, head, sleeve, forearm, leg, shoe, jar

        var path: String {
            switch self {
            case .head: return NeolithicPeople.Part.head.path
            case .forearm: return NeolithicPeople.Part.forearm.path
            default:
                let names = ["tunic-flax", "tunic-madder", "cloak", "", "sleeve", "", "leg", "shoe", "jar"]
                return "variants/classical-person-" + names[rawValue]
            }
        }
    }

    enum Kind: Int, CaseIterable {
        case weighing, pottery, carrying

        var period: Float {
            switch self {
            case .weighing: return 3.8
            case .pottery: return 4.6
            case .carrying: return 10
            }
        }

        var name: String {
            switch self {
            case .weighing: return "weighing"
            case .pottery: return "pottery"
            case .carrying: return "carrying"
            }
        }
    }

    struct Routine {
        let kind: Kind
        let start: SIMD2<Float>
        let end: SIMD2<Float>
        let rest: SIMD3<Float>?
        let phase: Float
        let clearance: [SIMD2<Float>]

        func fraction(at time: Float) -> Float {
            let progress = time / kind.period + phase
            return progress - floor(progress)
        }

        func motion(_ phase: Float) -> (point: SIMD2<Float>, heading: Float, stride: Float) {
            let delta = end - start
            let heading = atan2(delta.x, delta.y)
            guard kind == .carrying else { return (start, heading, 0) }
            let go = smoothstep(0.015, 0.43, phase)
            let back = smoothstep(0.52, 0.94, phase)
            let turn = smoothstep(0.43, 0.52, phase) + smoothstep(0.94, 1, phase)
            let envelope = smoothstep(0.015, 0.09, phase) - smoothstep(0.36, 0.43, phase)
                + smoothstep(0.52, 0.59, phase) - smoothstep(0.87, 0.94, phase)
            let steps: Float = simd_length(delta) * ClassicalPeople.metres > 2.7 ? 16 : 12
            return (start + delta * (go - back), heading + .pi * turn, sin(phase * steps * .pi) * envelope)
        }
    }

    private static func pad(_ a: SIMD2<Float>, _ b: SIMD2<Float>, forward: SIMD2<Float>,
                            halfWidth: Float, overhang: Float) -> [SIMD2<Float>] {
        let side = SIMD2(forward.y, -forward.x) * (halfWidth / metres)
        let lip = forward * (overhang / metres)
        return [a - lip - side, a - lip + side, b + lip + side, b + lip - side]
    }

    static func plan(displays: [ClassicalMarket.Display], port: ClassicalWaterfront.Port?,
                     entrances: [ClassicalHome.Entrance], baths: [ClassicalBaths.Bath],
                     scene: WorldScene, seed: UInt64, occupied: FieldSurface.Mask) -> [Routine] {
        guard !displays.isEmpty else { return [] }
        var reserved = occupied
        let crops = FieldSurface.Mask(mesh: scene.fieldMesh)
        for entrance in entrances { reserved.insertFootprint(entrance.walk.outline) }
        for bath in baths { reserved.insertFootprint(bath.access.outline) }
        if let port { reserved.insertFootprint(port.doorway.outline) }
        for display in displays {
            for item in display.items { reserved.insertFootprint(item.outline) }
        }
        var result: [Routine] = []

        func fits(_ area: [SIMD2<Float>], maxRelief: Float) -> Bool {
            guard !reserved.intersectsFootprint(area), !scene.activityRoads.intersectsFootprint(area),
                  !scene.riverBankFootprint.intersectsFootprint(area), !crops.intersectsFootprint(area),
                  !scene.riverField.intersectsFootprint(area, margin: 0.35 / metres) else { return false }
            let heights = BronzeHome.foundationSamples(area).map { ground($0, scene: scene) }
            return heights.min()! > 0.35 / metres && heights.max()! - heights.min()! < maxRelief / metres
        }

        func claim(_ kind: Kind, start: SIMD2<Float>, end: SIMD2<Float>, town: Int32,
                   rest: SIMD3<Float>?, area: [SIMD2<Float>]) {
            let key = UInt64(bitPattern: Int64(town)) &* 0x91E1_DA5D
            var rng = SplitMix64(seed: seed ^ key ^ UInt64(kind.rawValue))
            result.append(Routine(kind: kind, start: start, end: end, rest: rest,
                                  phase: rng.nextFloat(), clearance: area))
            reserved.insertFootprint(area)
        }

        for display in displays where display.location == .shop {
            guard let stall = display.items.first(where: { $0.kind == .stall })?.instance.model else { continue }
            let face = display.facing
            for kind in [Kind.weighing, .pottery] {
                let weighing = kind == .weighing
                // The outer pan and an empty board beside the retail pottery.
                let target: SIMD4<Float> = weighing
                    ? SIMD4(0.72, ClassicalMarket.tableHeight + 0.191, 0, 1)
                    : SIMD4(-0.69, ClassicalMarket.tableHeight, 0.24, 1)
                let rest = NeolithicPeople.xyz(stall * target)
                let focus = SIMD2(rest.x, rest.z)
                let side: Float = weighing ? 1 : -1
                let stances: [SIMD2<Float>] = [
                    SIMD2(side * 0.71, 0.81), SIMD2(side * 0.59, 0.82),
                    SIMD2(side * 1.28, 0.44), SIMD2(side * 1.30, 0.20),
                    SIMD2(side * 0.77, 0.89)
                ]
                for stance in stances {
                    let root = NeolithicPeople.xz(stall * SIMD4(stance.x, 0, stance.y, 1))
                    let area = pad(root, root, forward: face, halfWidth: 0.29, overhang: 0.30)
                    guard simd_distance(root, focus) <= 0.88 / metres,
                          abs(ground(root, scene: scene) + 0.96 / metres - rest.y) <= 0.22 / metres,
                          fits(area, maxRelief: 0.16) else { continue }
                    claim(kind, start: root, end: focus, town: display.town, rest: rest, area: area)
                    break
                }
            }
        }

        if let port, displays.contains(where: { $0.location == .landing }) {
            let routes = [port.route, BronzeLayout.Walk(a: port.route.a, b: port.survey.root)]
            for route in routes {
                let delta = route.b - route.a
                let length = simd_length(delta) * metres
                guard length > 1.6 else { continue }
                let along = simd_normalize(delta)
                let offsets = stride(from: Float(0.40), to: min(length - 1.40, 29), by: 0.45)
                for offset in offsets {
                    let start = route.a + along * (offset / metres)
                    for run: Float in [3.1, 2.45, 1.55] where offset + run + 0.25 < length {
                        let end = start + along * (run / metres)
                        let walk = BronzeLayout.Walk(a: start, b: end)
                        let area = pad(start, end, forward: along, halfWidth: 0.39, overhang: 0.36)
                        guard fits(area, maxRelief: 0.42 * (run + 0.72)),
                              ClassicalPaving.connected(walk, on: [scene.activityStreets]),
                              BronzeHome.foundationSamples(area).allSatisfy(scene.activityStreets.covers) else { continue }
                        claim(.carrying, start: start, end: end, town: port.survey.shore.town, rest: nil, area: area)
                        return result
                    }
                }
            }
        }
        return result
    }

    private static func ground(_ point: SIMD2<Float>, scene: WorldScene) -> Float {
        max(scene.renderedTerrainHeight(at: point), scene.activityStreets.height(at: point) ?? 0)
    }

    static func sample(_ routine: Routine, time: Float, scene: WorldScene,
                       append: (Part, simd_float4x4) -> Void) {
        let phase = routine.fraction(at: time)
        let motion = routine.motion(phase)
        let p = motion.point
        let heading = motion.heading
        let face = rotationY(heading)
        let forward = SIMD3<Float>(sin(heading), 0, cos(heading))
        let right = SIMD3<Float>(cos(heading), 0, -sin(heading))
        let root = SIMD3(p.x, ground(p, scene: scene), p.y)
        let scale = scaleMatrix(SIMD3(repeating: 1 / metres))
        let basis = translation(root) * face * scale
        let carrying = routine.kind == .carrying
        let placed = smoothstep(0.10, 0.35, phase) - smoothstep(0.67, 0.92, phase)
        let lean: Float = carrying ? 0.08 : 0.13 + 0.15 * placed
        let height: Float = 0.80 + (carrying ? abs(motion.stride) * 0.02 : -placed * 0.035)
        let shift: Float = carrying ? 0 : 0.15 * placed
        let torso = basis * translation(SIMD3(0, height, shift)) * rotationX(lean)
        append(routine.kind == .pottery ? .madder : .flax, torso)
        if carrying { append(.cloak, torso) }
        append(.head, torso * translation(SIMD3(0, 0.471, 0.014)) * rotationX(carrying ? -0.05 : 0.16))

        let jarScale: Float = carrying ? 1 : routine.kind == .weighing ? 0.30 : 0.49
        let near = NeolithicPeople.xyz(basis * SIMD4(0.02, carrying ? 0.75 : 0.98, carrying ? 0.37 : 0.31, 1))
        let jar: SIMD3<Float>
        if let target = routine.rest {
            let lift = sin(.pi * placed) * (0.12 / metres)
            jar = near + (target - near) * placed + SIMD3(0, lift, 0)
        } else {
            jar = near + (right * (motion.stride * 0.045) + SIMD3(0, abs(motion.stride) * 0.02, 0)) / metres
        }
        let jarModel = translation(jar) * face * scaleMatrix(SIMD3(repeating: jarScale / metres))
        append(.jar, jarModel)

        for sign: Float in [-1, 1] {
            let hip = NeolithicPeople.xyz(torso * SIMD4(sign * 0.103, -0.016, 0, 1))
            let stride = sign * motion.stride
            let flat = root + (right * (sign * 0.112) + forward * (stride * 0.22 + sign * 0.035)) / metres
            let foot = SIMD3(flat.x, ground(SIMD2(flat.x, flat.z), scene: scene) + max(stride, 0) * (0.075 / metres), flat.z)
            let ankle = foot + SIMD3(0, 0.09 / metres, 0)
            let knee = NeolithicPeople.joint(from: hip, to: ankle, upper: 0.373, lower: 0.365, bend: forward)
            append(.leg, NeolithicPeople.segment(hip, knee, side: right))
            append(.leg, NeolithicPeople.segment(knee, ankle, side: right))
            append(.shoe, translation(foot) * face * scale)

            let shoulder = NeolithicPeople.xyz(torso * SIMD4(sign * 0.21, 0.413, 0.023, 1))
            let grip = NeolithicPeople.xyz(jarModel * SIMD4(sign * 0.176, 0.420, -0.01, 1))
            let free = NeolithicPeople.xyz(basis * SIMD4(sign * 0.20, 0.93, 0.29, 1))
            let release = carrying ? 0 : smoothstep(0.35, 0.45, phase) - smoothstep(0.58, 0.67, phase)
            let hand = grip + (free - grip) * release
            let bend = right * sign * 0.57 + SIMD3<Float>(0, -0.80, 0)
            let elbow = NeolithicPeople.joint(from: shoulder, to: hand, upper: 0.319, lower: 0.297, bend: bend)
            append(.sleeve, NeolithicPeople.segment(shoulder, elbow, side: forward))
            append(.forearm, NeolithicPeople.segment(elbow, hand, side: forward))
        }
    }
}
