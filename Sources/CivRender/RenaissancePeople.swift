import simd

/// Workers use the existing articulated rig with Renaissance clothing and tools.
enum RenaissancePeople {
    private static let metres = RiverGraph.metresPerUnit

    enum Part: Int, CaseIterable {
        case printer, dockhand, head, sleeve, forearm, leg, shoe, sheet, cloth, ruler, bale

        var path: String? {
            switch self {
            case .printer: return "variants/renaissance-person-printer-apron"
            case .dockhand: return "variants/renaissance-person-dockhand-doublet"
            case .head: return NeolithicPeople.Part.head.path
            case .sleeve: return ClassicalPeople.Part.sleeve.path
            case .forearm: return NeolithicPeople.Part.forearm.path
            case .leg: return ClassicalPeople.Part.leg.path
            case .shoe: return ClassicalPeople.Part.shoe.path
            case .sheet, .cloth, .ruler: return nil
            case .bale: return RenaissanceProps.Kind.bale.path
            }
        }
    }

    enum Kind: String, CaseIterable {
        case measuring, printing, carrying, gardening
        var period: Float {
            switch self {
            case .measuring: return 4.6
            case .printing: return 5.8
            case .carrying, .gardening: return 10
            }
        }
    }

    struct Routine: Equatable {
        let kind: Kind
        let start: SIMD2<Float>
        let forward: SIMD2<Float>
        let run: Float
        let floor: Float?
        let phase: Float
        let clearance: [SIMD2<Float>]
    }

    private static func corridor(from a: SIMD2<Float>, to b: SIMD2<Float>, forward: SIMD2<Float>,
                                 halfWidth: Float, padding: Float) -> [SIMD2<Float>] {
        let cross = SIMD2(forward.y, -forward.x) * (halfWidth / metres)
        let left = a - forward * (padding / metres), right = b + forward * (padding / metres)
        return [left - cross, right - cross, right + cross, left + cross]
    }

    static func plan(props: [RenaissanceProps.Item], port: ClassicalWaterfront.Port?,
                     cart: ClassicalTraffic.Cart?, scene: WorldScene, site: BronzeLayout.Site,
                     seed: UInt64) -> [Routine] {
        var result: [Routine] = []
        for (index, prop) in props.filter({ $0.kind == .typeCase }).enumerated() {
            guard let shop = prop.workshop else { continue }
            let printing = !index.isMultiple(of: 2)
            let p = shop * SIMD4<Float>(printing ? 0.70 : 1.29, 0.08, printing ? 2.37 : 2.03, 1)
            let start = NeolithicPeople.xz(p)
            // Set the measuring counter behind the worker so the cloth faces the street.
            let axis = printing ? -shop.columns.0 : shop.columns.2
            let facing = simd_normalize(NeolithicPeople.xz(axis))
            var rng = SplitMix64(seed: seed ^ (UInt64(index) &* 0x6F51_F3F5))
            result.append(.init(kind: printing ? .printing : .measuring, start: start, forward: facing,
                run: 0, floor: p.y, phase: rng.nextFloat(),
                clearance: corridor(from: start, to: start, forward: facing, halfWidth: 0.29, padding: 0.25)))
        }
        guard let port else { return result }
        var occupied = site.solid
        for area in (cart?.swept ?? []) + props.filter({ $0.location == .quay }).map(\.outline) {
            occupied.insertFootprint(area)
        }
        let lane = port.route
        let forward = simd_normalize(lane.b - lane.a)
        let span = simd_distance(lane.a, lane.b) * metres
        let streets = scene.activityStreets
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        for offset in stride(from: Float(2), to: span - 3.8, by: 0.48) {
            let start = lane.a + forward * (offset / metres)
            let run = 2.70 / metres
            let end = start + forward * run
            let outline = corridor(from: start, to: end, forward: forward, halfWidth: 0.56, padding: 0.61)
            guard site.clear(outline, margin: 0.25 / metres), !occupied.intersectsFootprint(outline),
                  !fields.intersectsFootprint(outline), streets.coversFootprint(outline),
                  ClassicalPaving.connected(.init(a: start, b: end), on: [streets]) else { continue }
            var rng = SplitMix64(seed: seed ^ UInt64(bitPattern: Int64(port.survey.shore.town)))
            result.append(.init(kind: .carrying, start: start, forward: forward,
                                run: run, floor: nil, phase: rng.nextFloat(), clearance: outline))
            break
        }
        return result
    }

    static func sample(_ routine: Routine, time: Float, scene: WorldScene,
                       append: (Part, InstanceData) -> Void) {
        let cycle = time / routine.kind.period + routine.phase
        let phase = cycle - floor(cycle)
        let carrying = routine.kind == .carrying
        let printing = routine.kind == .printing
        let gardening = routine.kind == .gardening
        let walking = carrying || gardening
        let motion = smoothstep(0.02, 0.42, phase) - smoothstep(0.53, 0.93, phase)
        let point = routine.start + routine.forward * routine.run * motion
        let turn: Float = walking ? .pi * (smoothstep(0.42, 0.53, phase) + smoothstep(0.93, 1, phase)) : 0
        let heading = atan2(routine.forward.x, routine.forward.y) + turn
        let active = smoothstep(0.02, 0.09, phase) - smoothstep(0.36, 0.42, phase)
            + smoothstep(0.53, 0.60, phase) - smoothstep(0.87, 0.93, phase)
        let stride: Float = walking ? sin(phase * 12 * .pi) * active : 0
        let reach = smoothstep(0.10, 0.38, phase) - smoothstep(0.65, 0.91, phase)
        let face = rotationY(heading)
        let forward = SIMD3(sin(heading), 0, cos(heading))
        let right = SIMD3(forward.z, 0, -forward.x)
        func ground(_ x: SIMD2<Float>) -> Float { routine.floor ?? MedievalPeople.ground(x, scene: scene) }
        let root = SIMD3(point.x, ground(point), point.y)
        let scale = scaleMatrix(SIMD3(repeating: 1 / metres))
        let basis = translation(root) * face * scale
        let hips = SIMD3<Float>(0, walking ? 0.78 + abs(stride) * 0.018 : 0.77 - 0.045 * reach, 0)
        let torso = basis * translation(hips) * rotationX(walking ? 0.08 : 0.13 + 0.16 * reach)
        func emit(_ part: Part, _ model: simd_float4x4) {
            let tint: SIMD4<Float>
            switch part {
            case .sheet: tint = SIMD4(0.91, 0.86, 0.73, 0)
            case .cloth: tint = SIMD4(0.54, 0.17, 0.12, 0)
            case .ruler: tint = SIMD4(0.48, 0.30, 0.15, 0)
            default: tint = SIMD4(1, 1, 1, 0)
            }
            append(part, InstanceData(model: model, color: tint, material: part.path == nil ? .zero : SIMD4(9, 0, 0, 0)))
        }
        emit(walking ? .dockhand : .printer, torso)
        emit(.head, torso * translation(SIMD3(0, 0.471, 0.014)) * rotationX(printing ? 0.16 : 0.04))

        let held: simd_float4x4
        if carrying {
            held = basis * translation(SIMD3(0, 0.78 + abs(stride) * 0.025, 0.43))
            emit(.bale, held * scaleMatrix(SIMD3(repeating: 0.80)))
        } else if gardening {
            held = basis
        } else if printing {
            // Pull the sheet off the press bed, then lift it to check the impression.
            held = basis * translation(SIMD3(0.04, 0.87 + 0.37 * reach, 0.58 - 0.28 * reach))
                * rotationX(0.72 * reach)
            emit(.sheet, held * scaleMatrix(SIMD3(0.32, 0.012, 0.25)))
        } else {
            let halfSpan = 0.12 + 0.25 * reach
            held = basis * translation(SIMD3(0, 1.08, 0.32))
            // One hand holds a fixed yardstick while the other draws cloth along it.
            let centre = -0.37 + halfSpan
            emit(.cloth, held * translation(SIMD3(centre, -0.10, 0.012))
                * scaleMatrix(SIMD3(2 * halfSpan, 0.20, 0.017)))
            emit(.ruler, held * scaleMatrix(SIMD3(0.78, 0.035, 0.035)))
        }

        for sign: Float in [-1, 1] {
            let hip = NeolithicPeople.xyz(torso * SIMD4(sign * 0.102, -0.016, 0, 1))
            let step = sign * stride
            let flat = root + (right * (sign * 0.114) + forward * (step * 0.24 + sign * 0.04)) / metres
            let foot = SIMD3(flat.x, ground(SIMD2(flat.x, flat.z)) + max(step, 0) * (0.075 / metres), flat.z)
            let ankle = foot + SIMD3(0, 0.09 / metres, 0)
            let knee = NeolithicPeople.joint(from: hip, to: ankle, upper: 0.373, lower: 0.365, bend: forward)
            emit(.leg, NeolithicPeople.segment(hip, knee, side: right))
            emit(.leg, NeolithicPeople.segment(knee, ankle, side: right))
            emit(.shoe, translation(foot) * face * scale)

            let shoulder = NeolithicPeople.xyz(torso * SIMD4(sign * 0.21, 0.413, 0.023, 1))
            let x: Float = carrying ? sign * 0.255 : printing ? sign * 0.15
                : sign < 0 ? -0.37 : -0.13 + 0.50 * reach
            let grip = SIMD4<Float>(x, carrying ? 0.12 : 0, carrying ? -0.04 : printing ? -0.07 : 0, 1)
            let hand = gardening
                ? NeolithicPeople.xyz(basis * SIMD4(sign * 0.23, 0.68, 0.07 - step * 0.22, 1))
                : NeolithicPeople.xyz(held * grip)
            let bend = right * (sign * 0.57) + SIMD3<Float>(0, -0.8, 0)
            let elbow = NeolithicPeople.joint(from: shoulder, to: hand, upper: 0.319, lower: 0.297, bend: bend)
            emit(.sleeve, NeolithicPeople.segment(shoulder, elbow, side: forward))
            emit(.forearm, NeolithicPeople.segment(elbow, hand, side: forward))
        }
    }
}
