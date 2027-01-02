import simd

/// Hand targets and props in local metres before the figure's stature scale.
enum InformationRoutine: Int, CaseIterable {
    typealias V = SIMD3<Float>
    case call, coffee, watch

    init?(_ route: ModernPeople.Route) {
        guard !route.shopper, route.worker == nil else { return nil }
        self.init(rawValue: route.style)
    }

    var side: Float { self == .watch ? -1 : 1 }
    var period: Float { self == .call ? 12 : 9 }
    var hold: Float { self == .call ? 3.5 : 1.2 }

    func amount(time: Float, offset: Float) -> Float {
        let t = (time + period*offset).truncatingRemainder(dividingBy: period)
        return smoothstep(0,0.85,t) * (1-smoothstep(0.85+hold,1.7+hold,t))
    }

    func arm(step: Float, amount: Float) -> (elbow: V, hand: V) {
        let shoulder = V(side*0.257,1.33,0)
        let rest = self == .coffee ? V(0.27,1.02,0.31) : V(side*0.27,0.84,-step*0.14)
        let target: V
        switch self {
        case .call: target = V(0.192,1.535,0.02)
        case .coffee: target = V(0.10,1.405,0.218)
        case .watch: target = V(0.035,1.285,0.355)
        }
        let hand = rest + (target-rest)*amount
        // Equal 29 cm upper/lower segments. Bias the elbow outward so that
        // the forearm clears the torso on the way up to the ear.
        let axis = simd_normalize(hand-shoulder)
        let pole = V(side*(0.34+0.5*amount),-1,-0.28+amount*0.72)
        let bend = simd_normalize(pole-axis*simd_dot(axis,pole))
        let radius = sqrt(max(0,0.29*0.29-simd_length_squared(hand-shoulder)*0.25))
        return ((shoulder+hand)*0.5+bend*radius,hand)
    }

    func props(root: simd_float4x4, elbow: V, hand: V, amount: Float, into parts: inout [InstanceData]) {
        let ink = V(0.025,0.04,0.06), white = V(0.96,0.93,0.81)
        func add(_ frame: simd_float4x4, _ centre: V, _ size: V, _ colour: V) {
            let model = frame * translation(centre) * scaleMatrix(size)
            parts.append(.init(model:model,color:SIMD4(colour,0)))
        }
        switch self {
        case .call:
            let frame = root * translation(hand+V(-0.052,0.038,0))
            add(frame,.zero,V(0.021,0.17,0.087),ink)
            add(frame,V(0.012,0.059,0.02),V(0.006,0.024,0.024),white)
        case .coffee:
            let frame = root * translation(hand+V(-0.084,0.032,0)) * rotationX(-0.3*amount)
            add(frame,.zero,V(0.101,0.15,0.101),white)
            add(frame,V(0,-0.006,0),V(0.106,0.079,0.106),V(0.79,0.27,0.07))
            add(frame,V(0,0.081,0),V(0.117,0.023,0.117),ink)
        case .watch:
            let axis = simd_normalize(hand-elbow)
            // Turn the dial towards the wearer's eyes as the wrist comes up.
            let wrist = hand-axis*0.091
            let eye = V(0,1.56,0.14)
            let across = simd_normalize(simd_cross(axis,eye-wrist))
            let normal = simd_cross(across,axis)
            let frame = root * simd_float4x4(columns: (SIMD4(across,0),SIMD4(axis,0),
                                                        SIMD4(normal,0),SIMD4(wrist,1)))
            add(frame,.zero,V(0.13,0.05,0.13),ink)
            add(frame,V(0,0,0.069),V(0.054,0.044,0.012),V(0.17,0.86,0.91))
        }
    }
}
