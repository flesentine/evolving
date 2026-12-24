import simd

/// Small stern-loading coastal lighter. Local dimensions are metres, with
/// z pointing out to sea and y measured from the ocean surface.
struct ModernPort {
    static let m = RiverGraph.metresPerUnit
    static let period: Float = 48
    static let run: Float = 26
    static let cargoFloor: Float = 1.10
    static let draft: Float = 0.45
    // Corresponding stations around the keel, waterline, gunwale and deck.
    // Keep every edge shared, including the narrow stem and stern transom.
    static let hull: [Vertex] = {
        typealias P = SIMD3<Float>
        func ring(_ half: Float, _ height: Float, _ inset: Float) -> [P] {
            [P(-half,height,inset), P(half,height,inset), P(half,height,7.4),
             P(half * 0.78,height,9.8-inset), P(0.25,height,12.2-inset),
             P(-0.25,height,12.2-inset), P(-half * 0.78,height,9.8-inset), P(-half,height,7.4)]
        }
        let rings = [ring(1.35,-draft,0.34), ring(1.76,0.18,0.1),
                     ring(1.86,0.95,0), ring(1.86,cargoFloor,0)]
        let paint: [P] = [P(0.53,0.085,0.04),P(0.035,0.15,0.23),P(0.82,0.75,0.56)]
        var vertices: [Vertex] = []
        func triangle(_ a: P, _ b: P, _ c: P, _ colour: P) {
            let normal = simd_normalize(simd_cross(b - a,c - a))
            for p in [a,b,c] { vertices.append(Vertex(position:p, normal:normal, rgb:colour)) }
        }
        for i in rings[0].indices {
            let j = (i + 1) % rings[0].count
            for k in paint.indices {
                let a = rings[k], b = rings[k+1]
                triangle(a[i],b[i],b[j],paint[k])
                triangle(a[i],b[j],a[j],paint[k])
            }
            triangle(P(0,-draft,6),rings[0][i],rings[0][j],paint[0])
            triangle(P(0,cargoFloor,6),rings[3][j],rings[3][i],P(0.27,0.33,0.35))
        }
        return vertices
    }()
    let port: ClassicalWaterfront.Port
    let frame: simd_float4x4
    let deck: Float

    init(_ port: ClassicalWaterfront.Port) {
        self.port = port
        let s = port.survey, n = s.shore.outward
        frame = translation(SIMD3(s.tip.x,RiverGraph.seaLevel,s.tip.y))
            * rotationY(atan2(n.x,n.y)) * scaleMatrix(SIMD3(repeating: 1 / Self.m))
        deck = (s.deck - RiverGraph.seaLevel) * Self.m
    }

    static func navigable(_ s: ClassicalWaterfront.Survey, scene: WorldScene) -> Bool {
        // Cover the entire moving hull, including the projecting gunwales.
        let dir = s.shore.outward
        let length = run + 12.2
        let swept = ModernStreet.rectangle(s.tip + dir * ((1.4 + length / 2) / m),
                                            along: dir, length: length, width: 4)
        guard !scene.riverField.intersectsFootprint(swept, margin: 1 / m),
              !scene.riverBankFootprint.intersectsFootprint(swept) else { return false }
        for i in 0...Int(ceil(length * 2)) {
            let centre = s.tip + dir * ((1.4 + Float(i) * 0.5) / m)
            for j in -4...4 {
                let p = centre + s.shore.side * (Float(j) * 0.5 / m)
                guard scene.renderedTerrainHeight(at: p) < RiverGraph.seaLevel - (draft + 0.25) / m,
                      scene.riverField.originalTerrain.originalTriangleHeight(at: p) < RiverGraph.seaLevel
                else { return false }
            }
        }
        return true
    }

    struct Sample {
        let hull: InstanceData
        let parts: [InstanceData]
        let cargo: SIMD3<Float>
        let hook: SIMD3<Float>
        let travel: Float
    }

    func sample(_ time: Float) -> Sample {
        let phase = time - floor(time / Self.period) * Self.period
        // Load, sail out, reverse stern-first to the berth and unload.
        // Mirroring the second half keeps the cargo attached across the wrap.
        let t = min(phase,Self.period - phase)
        func ease(_ start: Float, _ span: Float) -> Float {
            let f = min(1,max(0,(t - start) / span))
            return f * f * (3 - 2 * f)
        }
        let travel = Self.run * ease(11,12)
        let ship = frame * translation(SIMD3(0,0,travel))
        let hull = ship * translation(SIMD3(0,0,1.4))
        var parts: [InstanceData] = []
        let navy = SIMD3<Float>(0.045,0.10,0.16), ivory = SIMD3<Float>(0.88,0.86,0.74)
        let yellow = SIMD3<Float>(0.96,0.54,0.05), red = SIMD3<Float>(0.71,0.13,0.055)
        func box(_ base: simd_float4x4, _ p: SIMD3<Float>, _ size: SIMD3<Float>, _ colour: SIMD3<Float>) {
            parts.append(InstanceData(model: base * translation(p) * scaleMatrix(size), color: SIMD4(colour,0)))
        }
        // Wheelhouse, rubbing strakes, exhaust and forward bulwark.
        box(ship,SIMD3(0,1.26,10.35),SIMD3(1.94,0.32,1.42),navy)
        box(ship,SIMD3(0,1.46,10.35),SIMD3(1.99,0.1,1.47),ivory)
        box(ship,SIMD3(0,1.68,7.12),SIMD3(2.94,1.16,2.73),ivory)
        box(ship,SIMD3(0,2.66,7.12),SIMD3(2.85,0.8,2.65),navy)
        box(ship,SIMD3(0,3.14,7.12),SIMD3(3.18,0.16,2.99),ivory)
        box(ship,SIMD3(0,3.94,7.12),SIMD3(0.09,1.45,0.09),navy)
        box(ship,SIMD3(0,4.34,7.12),SIMD3(1.1,0.09,0.09),ivory)
        box(ship,SIMD3(-1.12,2.34,5.43),SIMD3(0.45,2.48,0.45),red)
        box(ship,SIMD3(-1.12,3.64,5.43),SIMD3(0.48,0.16,0.48),navy)
        for sign: Float in [-1,1] {
            box(ship,SIMD3(sign * 1.84,0.74,5.1),SIMD3(0.19,0.17,7.5),navy)
            box(ship,SIMD3(sign * 1.75,1.34,5.1),SIMD3(0.12,0.48,7.4),navy)
            box(ship,SIMD3(sign * 1.75,1.61,5.1),SIMD3(0.16,0.06,7.4),ivory)
            for z: Float in [5.8,7.12,8.44] {
                box(ship,SIMD3(sign * 1.41,2.66,z),SIMD3(0.1,0.82,0.1),ivory)
            }
            for z: Float in [5.8,8.44] {
                box(ship,SIMD3(sign * 0.48,2.66,z),SIMD3(0.09,0.82,0.1),ivory)
            }
            // Portal legs bear directly on the last pair of piles.
            let x = sign * 1.45 * 0.78
            box(frame,SIMD3(x,deck+3,-0.5),SIMD3(0.31,6,0.31),yellow)
            box(frame,SIMD3(x,deck+0.54,-0.5),SIMD3(0.39,1.08,0.39),navy)
            for z: Float in [-1.4,0.54] {
                let brace = frame * translation(SIMD3(x,deck+5.08,z)) * rotationX(z < 0 ? -0.83 : 0.83)
                box(brace,.zero,SIMD3(0.15,2.68,0.15),yellow)
            }
            box(frame,SIMD3(x,deck+6,0.9),SIMD3(0.24,0.36,6.48),yellow)
        }
        for z: Float in [-2.2,-0.5,1.8,4] {
            box(frame,SIMD3(0,deck+6,z),SIMD3(2.26,0.32,0.22),yellow)
        }
        box(frame,SIMD3(0,deck+5.82,0.9),SIMD3(0.24,0.28,6.48),navy)
        box(frame,SIMD3(0,deck+6.54,-1.74),SIMD3(2.1,0.77,1.1),navy)
        let z = -0.92 + 4.22 * ease(3,3)
        let raised = deck + 3.05
        let bottom = deck + (raised - deck) * ease(1,2) + (Self.cargoFloor - raised) * ease(6,2)
        let hookY = bottom + 1.47 + (raised - Self.cargoFloor) * ease(8.5,2)
        let hook = SIMD3<Float>(0,hookY,z)
        let cargo = SIMD3<Float>(0,bottom,z+travel)
        box(frame,SIMD3(0,deck+5.51,z),SIMD3(0.79,0.36,0.68),red)
        let cable = deck + 5.34 - hookY
        for x: Float in [-0.28,0.28] {
            box(frame,SIMD3(x,hookY+cable/2,z),SIMD3(0.055,cable,0.055),navy)
        }
        box(frame,hook,SIMD3(1.34,0.14,1.51),yellow)
        box(frame,cargo + SIMD3(0,0.7,0),SIMD3(1.48,1.4,1.76),red)
        for x: Float in [-0.75,0.75] {
            for j in -3...3 {
                box(frame,cargo + SIMD3(x,0.7,Float(j)*0.25),SIMD3(0.055,1.36,0.045),SIMD3(0.48,0.075,0.035))
            }
        }
        return Sample(hull: InstanceData(model: hull,color: SIMD4(1,1,1,0)),
                      parts: parts, cargo: cargo, hook: hook, travel: travel)
    }
}
