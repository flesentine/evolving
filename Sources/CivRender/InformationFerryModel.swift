import simd

extension InformationFerry {
    typealias P = SIMD3<Float>
    static let navy = P(0.024,0.09,0.15)
    static let teal = P(0.015,0.44,0.49)
    static let cream = P(0.95,0.93,0.82)
    static let gold = P(1,0.48,0.045)
    static let glass = P(0.075,0.21,0.30)

    var frame: simd_float4x4 {
        let a = stops[0].root
        return translation(P(a.x,RiverGraph.seaLevel,a.y)) * rotationY(atan2(out.x,out.y))
            * scaleMatrix(P(repeating: 1 / Self.m))
    }

    /// Symmetrical bows allow the boat to reverse without swinging into the landing.
    static let hull: [Vertex] = {
        func ring(_ length: Float, _ width: Float, _ y: Float) -> [P] {
            [P(-length,y,-0.35),P(-4.1,y,-width),P(4.1,y,-width),P(length,y,-0.35),
             P(length,y,0.35),P(4.1,y,width),P(-4.1,y,width),P(-length,y,0.35)]
        }
        let rows = [ring(5.1,1.24,-draft),ring(5.7,1.65,0.15),
                    ring(6,1.8,0.82),ring(6,1.8,0.98),ring(6,1.8,deck)]
        let paint = [P(0.62,0.12,0.05),teal,navy,cream]
        var vertices = [Vertex]()
        func tri(_ a: P, _ b: P, _ c: P, _ colour: P) {
            let n = simd_normalize(simd_cross(b-a,c-a))
            for v in [a,b,c] { vertices.append(Vertex(position:v, normal:n, rgb:colour)) }
        }
        for i in rows[0].indices {
            let j = (i+1)%8
            for k in paint.indices {
                let a = rows[k], b = rows[k+1]
                tri(a[i],b[i],b[j],paint[k])
                tri(a[i],b[j],a[j],paint[k])
            }
            tri(P(0,-draft,0),rows[0][i],rows[0][j],navy)
            tri(P(0,deck,0),rows[4][j],rows[4][i],P(0.44,0.51,0.50))
        }
        return vertices
    }()

    struct Sample {
        let hull: InstanceData
        let parts: [InstanceData]
        let x: Float
        let open: Float
    }

    var crossing: Float { length / 5 + 4 } // seconds, including acceleration and braking
    var period: Float { 2 * (crossing + 6) }

    func sample(_ time: Float) -> Sample {
        let phase = time - floor(time/period)*period
        let t = min(phase, period-phase)
        func ease(_ u: Float) -> Float {
            let f = min(1,max(0,u))
            return f*f*(3-2*f)
        }
        let x = length * ease((t-3)/crossing)
        let dwell = min(t,period/2-t)
        let open = ease((2.75-dwell)/0.6)
        let ramp = ease((2.05-dwell)/0.65)
        let base = frame * translation(P(x,0,offset))
        var parts = [InstanceData]()
        func box(_ p: P, _ size: P, _ colour: P, light: Float = 0) {
            let model = base * translation(p) * scaleMatrix(size)
            parts.append(InstanceData(model:model,color:SIMD4(colour,light)))
        }
        let navy = Self.navy, cream = Self.cream, teal = Self.teal, gold = Self.gold
        let deck = Self.deck
        // An open cross aisle, sliding doors on the shore side and twin glazed cabins.
        for sign: Float in [-1,1] {
            let c = sign*2.4
            box(P(c,deck+0.42,0),P(3.1,0.84,3.02),cream)
            box(P(c,deck+1.43,0),P(3.08,1.18,2.99),Self.glass)
            box(P(c,deck+0.7,0),P(3.12,0.13,3.04),teal)
            for k in -2...2 {
                for side: Float in [-1,1] {
                    box(P(c+Float(k)*0.76,deck+1.43,side*1.495),P(0.085,1.19,0.07),cream)
                }
            }
            box(P(sign*3.94,deck+1.43,0),P(0.08,1.2,0.09),cream)
            let door = sign*(0.425 + open*0.84)
            box(P(door,deck+1,-1.57),P(0.85,2,0.09),gold)
            box(P(door,deck+1.38,-1.63),P(0.64,0.91,0.04),navy)
            box(P(sign*4.83,deck+0.18,0),P(0.67,0.36,0.94),navy)
            box(P(sign*4.83,deck+0.39,0),P(0.69,0.06,0.97),cream)
            box(P(c,deck+2.31,0),P(2.7,0.08,2.43),navy)
            for k in -1...1 {
                box(P(c+Float(k)*0.85,deck+2.36,0),P(0.78,0.03,2.34),Self.glass)
            }
        }
        box(P(0,deck+2.09,0),P(8.23,0.16,3.31),cream)
        box(P(0,deck+2.21,0),P(8.29,0.09,3.37),teal)
        box(P(0,deck+2.72,0),P(0.095,0.94,0.095),navy)
        box(P(0,deck+3.2,0),P(0.8,0.12,0.16),cream,light:2)
        box(P(0,deck+0.53,1.5),P(1.7,1.06,0.09),cream)
        for k in 0..<12 {
            let a = Float(k) * .pi/6
            let p = P(0.32*sin(a), deck+0.57+0.32*cos(a), 1.63)
            let model = base * translation(p) * rotationZ(-a) * scaleMatrix(P(0.18,0.12,0.13))
            let paint = k%3 == 0 ? cream : P(1,0.19,0.04)
            parts.append(InstanceData(model:model,color:SIMD4(paint,0)))
        }
        // Slide the boarding plate out only after the doors open.
        box(P(0,deck+0.024,-1.15-ramp*0.78),P(1.41,0.048,0.95),gold)
        return Sample(hull: InstanceData(model:base,color:SIMD4(1,1,1,0)), parts:parts, x:x, open:open)
    }
}

extension InformationFerry {
    struct Terminals {
        var boxes = [InstanceData]()
        var piles = [Int]()
    }

    func terminals(_ scene: WorldScene) -> Terminals {
        let navy = Self.navy, cream = Self.cream, gold = Self.gold
        let deck = Self.deck
        var result = Terminals()
        for i in stops.indices {
            let x: Float = i == 0 ? 0 : length
            let base = frame * translation(P(x,0,0))
            let paint = i == 0 ? Self.teal : P(0.83,0.24,0.11)
            func box(_ p: P, _ size: P, _ colour: P, angle: Float = 0, light: Float = 0) {
                let matrix = base * translation(p) * rotationX(angle) * scaleMatrix(size)
                result.boxes.append(InstanceData(model:matrix,color:SIMD4(colour,light)))
            }
            let run = pier-4
            let drop = stops[i].height-deck
            let tilt = atan2(drop,run)
            let span = sqrt(run*run + drop*drop)
            let mid = deck + drop/2
            box(P(0,mid-0.07,run/2),P(2,0.14,span),cream,angle:tilt)
            box(P(0,deck-0.12,pier-2),P(6,0.24,4),cream)
            box(P(0,deck-0.17,pier),P(6.04,0.14,0.13),navy)
            for side: Float in [-1,1] {
                let count = Int(ceil(run/3))
                for k in 0...count {
                    let z = 0.28 + (run-0.56)*Float(k)/Float(count)
                    let h = height(i,z)
                    box(P(side*0.94,h+0.51,z),P(0.085,1.02,0.085),navy)
                }
                for level: Float in [0.48,1.02] {
                    box(P(side*0.94,mid+level,run/2),P(0.085,0.085,span),navy,angle:tilt)
                }
                func pile(_ dx: Float, _ z: Float) {
                    let ground = scene.renderedTerrainHeight(at: point(x+dx,z))*Self.m
                    let top = height(i,z)-0.11
                    result.piles.append(result.boxes.count)
                    box(P(dx,(ground+top)/2,z),P(0.29,top-ground,0.29),navy)
                }
                for k in stride(from: Float(2), to: run-1, by: 4) { pile(side*0.76,k) }
                for z in [pier-3.6,pier-0.4] {
                    pile(side*2.63,z)
                    box(P(side*2.72,deck+1.43,z),P(0.14,2.86,0.14),navy)
                }
                box(P(side*2.8,deck+0.48,pier-2),P(0.08,0.96,3.17),paint)
                box(P(side*2.39,deck+0.24,pier-2),P(0.56,0.48,2.38),navy)
                box(P(side*2.39,deck+0.5,pier-2),P(0.62,0.08,2.4),gold)
                box(P(side*1.88,deck+0.016,pier-0.19),P(2.08,0.032,0.19),gold)
                box(P(side*1.09,deck+0.51,pier-0.37),P(0.14,1.02,0.14),navy)
                box(P(side*1.09,deck+1.08,pier-0.37),P(0.16,0.14,0.16),cream,light:2)
            }
            box(P(0,deck+2.92,pier-2),P(6,0.16,3.9),paint)
            box(P(0,deck+3.04,pier-2),P(5.73,0.08,3.63),cream)
            box(P(0,deck+2.8,pier-2),P(2,0.09,0.3),cream,light:2)
            // Ticket validator stands beside the through lane.
            box(P(-1.44,deck+0.6,pier-3.22),P(0.43,1.2,0.38),paint)
            box(P(-1.44,deck+1.12,pier-3.43),P(0.34,0.28,0.06),navy)
        }
        return result
    }
}
