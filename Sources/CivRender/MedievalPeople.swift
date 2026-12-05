import simd

/// Work poses use metres locally and anchor every foot to the submitted ground.
enum MedievalPeople {
    private static let metres = RiverGraph.metresPerUnit

    enum Part: Int, CaseIterable {
        case apron, wool, cowl, head, sleeve, forearm, leg, shoe, pitcher, broom, crate

        var path: String {
            switch self {
            case .apron: return "variants/medieval-person-apron"
            case .wool: return "variants/medieval-person-wool"
            case .cowl: return "variants/medieval-person-cowl"
            case .head: return NeolithicPeople.Part.head.path
            case .sleeve: return ClassicalPeople.Part.sleeve.path
            case .forearm: return NeolithicPeople.Part.forearm.path
            case .leg: return ClassicalPeople.Part.leg.path
            case .shoe: return ClassicalPeople.Part.shoe.path
            case .pitcher: return MedievalProps.Kind.pitcher.path
            case .broom: return "variants/medieval-person-broom"
            case .crate: return MedievalProps.Kind.crate.path
            }
        }
    }

    enum Kind: Int, CaseIterable {
        case sorting, sweeping, carrying

        var name: String {
            switch self {
            case .sorting: return "sorting"
            case .sweeping: return "sweeping"
            case .carrying: return "carrying"
            }
        }

        var period: Float {
            switch self {
            case .sorting: return 4.4
            case .sweeping: return 3.2
            case .carrying: return 9
            }
        }

        var prop: Part {
            switch self {
            case .sorting: return .pitcher
            case .sweeping: return .broom
            case .carrying: return .crate
            }
        }
    }

    struct Routine: Equatable {
        let kind: Kind
        let start: SIMD2<Float>
        let end: SIMD2<Float>
        let rest: SIMD3<Float>?
        let phase: Float
        let clearance: [SIMD2<Float>]
    }

    static func plan(props: [MedievalProps.Item], farms: [MedievalFarm.Holding],
                     quay: MedievalQuay.Landing?, scene: WorldScene, site: BronzeLayout.Site,
                     seed: UInt64, occupied: FieldSurface.Mask) -> [Routine] {
        var reserved = occupied
        reserved.insert(site.communal)
        var result: [Routine] = []
        let fields = scene.activityFields
        let streets = scene.activityStreets

        func claim(_ kind: Kind, start: SIMD2<Float>, end: SIMD2<Float>, town: UInt64,
                   rest: SIMD3<Float>? = nil, onPath: Bool = false) -> Bool {
            let direction = simd_normalize(end - start)
            let across = SIMD2(direction.y, -direction.x)
            let carrying = kind == .carrying
            let width: Float = kind == .sweeping ? 0.64 : carrying ? 0.61 : 0.31
            let front: Float = kind == .sweeping ? 0.83 : carrying ? 0.61 : 0.31
            let side = across * (width / metres)
            let a = start - direction * (0.59 / metres)
            let b = (carrying ? end : start) + direction * (front / metres)
            let outline = [a - side, a + side, b + side, b - side]
            let probes = BronzeHome.foundationSamples(outline)
            guard site.clear(outline, margin: 0.30 / metres), probes.allSatisfy(site.dry),
                  !reserved.intersectsFootprint(outline), !fields.intersectsFootprint(outline),
                  onPath ? probes.allSatisfy(streets.covers) : !streets.intersectsFootprint(outline)
            else { return false }
            let heights = probes.map { ground($0, scene: scene) }
            guard let low = heights.min(), let high = heights.max(),
                  high - low <= (carrying ? 0.65 : 0.20) / metres else { return false }
            if carrying {
                let lane = BronzeLayout.Walk(a: start, b: end)
                guard ClassicalPaving.connected(lane, on: [streets]) else { return false }
            }
            var rng = SplitMix64(seed: seed ^ (town &* 0x89FE_12C7) ^ UInt64(kind.rawValue))
            result.append(Routine(kind: kind, start: start, end: end, rest: rest,
                                  phase: rng.nextFloat(), clearance: outline))
            reserved.insertFootprint(outline)
            return true
        }

        let market = props.filter { $0.location == .market && $0.kind == .hamper }
        for (index, item) in market.enumerated() {
            let model = item.instance.model
            let centre = NeolithicPeople.xz(model.columns.3)
            let along = simd_normalize(NeolithicPeople.xz(model.columns.2))
            let across = SIMD2(along.y, -along.x)
            for outward in [across, -across, along, -along] {
                let start = centre + outward * (0.63 / metres)
                let near = centre + outward * (0.20 / metres)
                let rest = SIMD3(near.x, model.columns.3.y + 0.39 / metres, near.y)
                if claim(.sorting, start: start, end: centre, town: UInt64(index), rest: rest) { break }
            }
        }

        for farm in farms {
            let direction = simd_normalize(farm.entry.a - farm.entry.b)
            let across = SIMD2(direction.y, -direction.x)
            let centre = NeolithicPeople.xz(farm.barn.model.columns.3)
            let town = UInt64(bitPattern: Int64(farm.town))
            let rear = centre + direction * (4.6 / metres)
            for offset: Float in [0, 0.85, -0.85, 2.5, -2.5, 3.35, -3.35] {
                let start = rear + across * (offset / metres)
                if claim(.sweeping, start: start, end: start + direction / metres, town: town) { break }
            }
        }

        func carrier(along route: BronzeLayout.Walk, town: Int32) -> Bool {
            let delta = route.b - route.a
            let length = simd_length(delta) * metres
            guard length > 2.85 else { return false }
            let direction = simd_normalize(delta)
            for offset in stride(from: Float(0.69), to: min(length - 2.16, 32), by: 0.4) {
                let start = route.a + direction * (offset / metres)
                for run: Float in [2.65, 2.1, 1.55] where offset + run + 0.61 < length {
                    if claim(.carrying, start: start, end: start + direction * (run / metres),
                             town: UInt64(bitPattern: Int64(town)), onPath: true) { return true }
                }
            }
            return false
        }

        if let quay, carrier(along: quay.port.route, town: quay.port.survey.shore.town) { return result }
        for farm in farms where carrier(along: farm.headland, town: farm.town) { break }
        return result
    }

    static func ground(_ point: SIMD2<Float>, scene: WorldScene) -> Float {
        max(scene.renderedTerrainHeight(at: point), scene.activityStreets.height(at: point) ?? 0)
    }

    static func sample(_ routine: Routine, time: Float, scene: WorldScene,
                       append: (Part, simd_float4x4) -> Void) {
        let progress = time / routine.kind.period + routine.phase
        let phase = progress - floor(progress)
        let carrying = routine.kind == .carrying
        let sorting = routine.kind == .sorting
        let delta = routine.end - routine.start
        var point = routine.start
        var heading = atan2(delta.x, delta.y)
        var stride: Float = 0
        if carrying {
            point += delta * (smoothstep(0.02, 0.42, phase) - smoothstep(0.52, 0.92, phase))
            heading += .pi * (smoothstep(0.42, 0.52, phase) + smoothstep(0.92, 1, phase))
            let envelope = smoothstep(0.02, 0.09, phase) - smoothstep(0.36, 0.42, phase)
                + smoothstep(0.52, 0.59, phase) - smoothstep(0.86, 0.92, phase)
            stride = sin(phase * 12 * .pi) * envelope
        }
        let face = rotationY(heading)
        let forward = SIMD3<Float>(sin(heading), 0, cos(heading))
        let right = SIMD3<Float>(cos(heading), 0, -sin(heading))
        let root = SIMD3(point.x, ground(point, scene: scene), point.y)
        let scale = scaleMatrix(SIMD3(repeating: 1 / metres))
        let basis = translation(root) * face * scale
        let work = smoothstep(0.09, 0.36, phase) - smoothstep(0.64, 0.91, phase)
        let sweep = sin(phase * 2 * .pi)
        let lean: Float = carrying ? 0.08 : sorting ? 0.30 + 0.46 * work : 0.29
        let rise: Float = carrying ? 0.80 + abs(stride) * 0.018 : sorting ? 0.74 - 0.24 * work : 0.76
        let shift: Float = sorting ? 0.15 * work : 0
        let torso = basis * translation(SIMD3(0, rise, shift)) * rotationX(lean)
        append(sorting ? .apron : .wool, torso)
        if carrying { append(.cowl, torso) }
        append(.head, torso * translation(SIMD3(0, 0.471, 0.014)) * rotationX(-0.10))

        let tool: simd_float4x4
        switch routine.kind {
        case .sorting:
            let held = NeolithicPeople.xyz(basis * SIMD4(0.015, 0.78, 0.35, 1))
            let anchor = routine.rest ?? held
            let centre = held + (anchor - held) * work
            tool = translation(centre) * face * rotationZ(0.30 * sin(.pi * work)) * scale
        case .sweeping:
            let brush = NeolithicPeople.xyz(basis * SIMD4(0.42 * sweep, 0, 0.64 - 0.10 * abs(sweep), 1))
            let lift = 0.018 + 0.062 * max(0, -cos(phase * 2 * .pi))
            let y = ground(SIMD2(brush.x, brush.z), scene: scene) + lift / metres
            tool = translation(SIMD3(brush.x, y, brush.z)) * face * rotationZ(0.39 * sweep)
                * rotationX(-0.31) * scale
        case .carrying:
            let centre = NeolithicPeople.xyz(basis * SIMD4(0.04 * stride, 0.71 + abs(stride) * 0.025, 0.37, 1))
            tool = translation(centre) * face * scaleMatrix(SIMD3(repeating: 0.79 / metres))
        }
        append(routine.kind.prop, tool)

        for sign: Float in [-1, 1] {
            let hip = NeolithicPeople.xyz(torso * SIMD4(sign * 0.102, -0.016, 0, 1))
            let step = sign * stride
            let flat = root + (right * (sign * 0.114) + forward * (step * 0.24 + sign * 0.04)) / metres
            let foot = SIMD3(flat.x, ground(SIMD2(flat.x, flat.z), scene: scene) + max(step, 0) * (0.075 / metres), flat.z)
            let ankle = foot + SIMD3(0, 0.09 / metres, 0)
            let knee = NeolithicPeople.joint(from: hip, to: ankle, upper: 0.373, lower: 0.365, bend: forward)
            append(.leg, NeolithicPeople.segment(hip, knee, side: right))
            append(.leg, NeolithicPeople.segment(knee, ankle, side: right))
            append(.shoe, translation(foot) * face * scale)

            let shoulder = NeolithicPeople.xyz(torso * SIMD4(sign * 0.21, 0.413, 0.023, 1))
            let grip: SIMD4<Float>
            switch routine.kind {
            case .sorting: grip = SIMD4(sign * 0.137, 0.13, 0, 1)
            case .sweeping: grip = SIMD4(0, sign < 0 ? 0.99 : 0.69, 0, 1)
            case .carrying: grip = SIMD4(sign * 0.335, 0.16, -0.01, 1)
            }
            let hand = NeolithicPeople.xyz(tool * grip)
            let bend = right * (sign * 0.57) + SIMD3<Float>(0, -0.8, 0)
            let elbow = NeolithicPeople.joint(from: shoulder, to: hand, upper: 0.319, lower: 0.297, bend: bend)
            append(.sleeve, NeolithicPeople.segment(shoulder, elbow, side: forward))
            append(.forearm, NeolithicPeople.segment(elbow, hand, side: forward))
        }
    }
}
