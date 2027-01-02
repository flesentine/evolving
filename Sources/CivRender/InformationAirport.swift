import simd

/// A small regional terminal and twin-prop shuttle using the shared island
/// runway, terrain shoulders and flight circuit. Local dimensions in metres.
extension ModernAirport {
    func informationInstances(time: Float) -> [InstanceData] {
        typealias P = SIMD3<Float>
        let navy = P(0.04,0.065,0.13), glass = P(0.12,0.185,0.36)
        let blue = P(0.055,0.125,0.65), ivory = P(0.96,0.94,0.84)
        let amber = P(1,0.48,0.04), rubber = P(0.028,0.035,0.045)
        let asphalt = P(0.108,0.132,0.16)
        var parts = [InstanceData]()
        parts.reserveCapacity(220)
        func box(_ base: simd_float4x4, _ p: P, _ size: P, _ colour: P, light: Float = 0) {
            let model = base * translation(p) * scaleMatrix(size)
            parts.append(InstanceData(model:model,color:SIMD4(colour,light)))
        }
        // Markings and low-profile edge lights leave the centre unobstructed.
        box(frame,P(0,-depth/2,0),P(12,depth,106),asphalt)
        box(frame,P(-10,-depth/2,0),P(8,depth,24),P(0.38,0.41,0.43))
        for k in -6...6 {
            box(frame,P(0,0.001,Float(k)*7),P(0.25,0.002,3),ivory)
        }
        for sign: Float in [-1,1] {
            box(frame,P(sign*5.57,0.003,0),P(0.16,0.006,105),ivory)
            for k: Float in [-4,-2,2,4] {
                box(frame,P(k,0.004,sign*48),P(0.92,0.008,5.4),ivory)
                box(frame,P(k,0.055,sign*52.6),P(0.21,0.11,0.17),ivory,light:2)
            }
            for k in -6...6 {
                box(frame,P(sign*5.9,0.065,Float(k)*8),P(0.14,0.13,0.22),ivory,light:2)
            }
        }

        // Airside glazing faces +x. A projecting roof shelters the central doors.
        box(frame,P(-11,0.4,0),P(5.5,0.8,17.8),ivory)
        box(frame,P(-11,2.12,0),P(5.47,2.64,17.76),glass)
        for sign: Float in [-1,1] {
            for bay: Float in [-4,-2,2,4] {
                box(frame,P(-11+sign*2.75,3.16,bay*1.72+0.85),P(0.04,0.09,1.38),ivory,light:2)
            }
            for k in -5...5 {
                box(frame,P(-11+sign*2.74,2.12,Float(k)*1.72),P(0.11,2.66,0.1),navy)
            }
            box(frame,P(-11,2.12,sign*8.88),P(0.14,2.64,0.1),navy)
            box(frame,P(-8.17,1.3,sign*0.64),P(0.1,2.6,1.25),blue)
            box(frame,P(-8.1,1.55,sign*0.64),P(0.06,1.73,1.05),navy)
            box(frame,P(-8.04,1.13,sign*0.21),P(0.06,0.58,0.04),ivory)
            box(frame,P(-7.28,1.44,sign*2.94),P(0.12,2.88,0.12),navy)
            box(frame,P(-7.87,2.74,sign*1.5),P(0.24,0.09,2.53),ivory,light:2)
        }
        box(frame,P(-7.63,2.98,0),P(1.55,0.22,6.33),amber)
        box(frame,P(-10.78,3.57,0),P(6.35,0.29,18.56),blue)
        box(frame,P(-10.78,3.79,0),P(6.47,0.16,18.66),ivory)
        for k in 0..<6 {
            let z = -2.45 + Float(k)*1.93
            for x: Float in [-12.24,-9.38] {
                box(frame,P(x,3.94,z),P(2.69,0.14,1.78),navy)
                box(frame,P(x,4.02,z),P(2.54,0.04,1.64),glass)
            }
        }
        // Raised operations room on the south end of the roof.
        let tower = frame * translation(P(-11,3.87,-6.22))
        box(tower,P(0,1,0),P(2.88,2,3.33),ivory)
        box(tower,P(0,2.09,0),P(4.52,0.18,4.56),blue)
        box(tower,P(0,3,0),P(4.2,1.64,4.23),navy)
        for sign: Float in [-1,1] {
            for k in -1...1 {
                let a = Float(k)*2
                box(tower,P(sign*2.11,3,a),P(0.09,1.65,0.1),ivory)
                box(tower,P(a,3,sign*2.12),P(0.1,1.65,0.09),ivory)
            }
        }
        box(tower,P(0,3.95,0),P(4.74,0.26,4.79),ivory)
        box(tower,P(0,4.94,0),P(0.12,1.72,0.12),navy)
        box(tower,P(0,5.9,0),P(0.24,0.2,0.24),amber,light:2)

        let plane = flight(time:time)
        box(plane,P(0,1.21,0),P(1.56,1.16,5.6),ivory)
        box(plane,P(0,1.96,0),P(1.49,0.34,5.42),ivory)
        box(plane,P(0,1.86,2.44),P(1.51,0.51,0.83),navy)
        box(plane,P(0,1.86,2.86),P(0.07,0.53,0.05),ivory)
        box(plane,P(0,1.17,2.99),P(1.39,0.86,0.5),blue)
        box(plane,P(0,1.14,3.37),P(1,0.59,0.26),ivory)
        box(plane,P(0,2.23,0.2),P(10.8,0.2,1.62),ivory)
        box(plane,P(0,1.4,-3.59),P(0.71,0.68,1.65),blue)
        box(plane,P(0,2.32,-4),P(0.19,1.87,1.25),blue)
        box(plane,P(0,3.27,-4),P(3.42,0.13,0.86),ivory)
        box(plane,P(0,0.43,2.1),P(0.13,0.78,0.14),navy)
        box(plane,P(0,0.18,2.1),P(0.19,0.36,0.38),rubber)
        let phase = time - floor(time/Self.period)*Self.period
        for sign: Float in [-1,1] {
            box(plane,P(sign*0.78,1.04,0),P(0.03,0.18,5.59),blue)
            box(plane,P(sign*0.78,1.17,0),P(0.03,0.08,5.59),amber)
            box(plane,P(sign*4.92,2.23,0.2),P(0.64,0.21,1.63),blue)
            for k in -2...2 {
                box(plane,P(sign*0.78,1.58,Float(k)*0.77-0.26),P(0.055,0.46,0.54),navy)
            }
            box(plane,P(sign*0.7,0.59,-0.36),P(0.13,0.78,0.14),navy)
            box(plane,P(sign*0.7,0.21,-0.36),P(0.2,0.42,0.45),rubber)
            box(plane,P(sign*5.31,2.48,0.2),P(0.18,0.49,1.62),blue)
            box(plane,P(sign*5.31,2.76,0.8),P(0.15,0.08,0.2),
                sign > 0 ? P(1,0.05,0.02) : P(0.02,0.95,0.34),light:2)
            let engine = plane * translation(P(sign*2.26,1.82,0.58))
            box(engine,.zero,P(0.74,0.74,1.76),blue)
            box(engine,P(0,0,0.91),P(0.62,0.62,0.09),navy)
            box(engine,P(0,0,1.09),P(0.25,0.25,0.37),ivory)
            let rotor = engine * translation(P(0,0,1.07)) * rotationZ(sign*phase*(320 * .pi/Self.period))
            for k in 0..<3 {
                let blade = rotor * rotationZ(Float(k)*2 * .pi/3)
                box(blade,P(0,0.53,0),P(0.105,1.06,0.07),rubber)
                box(blade,P(0,1.10,0),P(0.105,0.08,0.07),amber)
            }
        }
        return parts
    }
}
