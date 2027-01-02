import simd

/// Small community turbine and two tilted racks. Local sizes in metres.
struct InformationEnergy {
    typealias P = SIMD3<Float>
    typealias Point = SIMD2<Float>
    static let m = RiverGraph.metresPerUnit
    static let segments = 4 // three tapered blade sections and one painted tip
    static let period: Float = 5 // seconds
    let centre: Point
    let outline: [Point]
    let rotor: simd_float4x4
    let fixed: [InstanceData]

    static func plan(_ towns: [Settlement], site: BronzeLayout.Site, airport: ModernAirport?) -> Self? {
        let ordered = towns.sorted { $0.id < $1.id }
        for distance: Float in [135,190,245] {
            for town in ordered {
                for k in 0..<24 {
                    let a = Float(k) * .pi/12
                    let p = Point(town.x,town.z) + Point(cos(a),sin(a)) * (distance/m)
                    if let result = fit(p, site: site, airport: airport) { return result }
                }
            }
        }
        return nil
    }

    static func fit(_ p: Point, site: BronzeLayout.Site, airport: ModernAirport?) -> Self? {
        let area = ModernStreet.rectangle(p, along: Point(1,0), length: 16, width: 14)
        guard site.clear(area, margin: 1/m) else { return nil }
        if let airport {
            // Bound the entire site (11 m radius), aircraft (7 m radius)
            // and displacement between samples (under 2 m).
            guard !RiverPlacement.rectanglesOverlap(area,airport.outline),
                  !RiverPlacement.rectanglesOverlap(area,airport.apron) else { return nil }
            for i in 0...600 {
                let q = airport.flight(time:ModernAirport.period*Float(i)/600).columns.3
                if simd_distance(p,Point(q.x,q.z))*m <= 20 { return nil }
            }
        }
        var parts = [InstanceData]()
        let white = P(0.94,0.93,0.87), steel = P(0.22,0.23,0.29)
        func box(_ frame: simd_float4x4, _ size: P, _ c: P) {
            parts.append(InstanceData(model:frame * scaleMatrix(size),color:SIMD4(c,0)))
        }
        func pad(_ z: Float, _ width: Float) -> simd_float4x4? {
            var low = Float.greatestFiniteMagnitude, high = -low
            for x in stride(from: -width/2,through:width/2,by:0.5) {
                for dz in -3...3 {
                    let q = p + Point(x,z+Float(dz)/2)/m
                    guard site.dry(q) else { return nil }
                    low = min(low,site.ground(q))
                    high = max(high,site.ground(q))
                }
            }
            let depth = (high-low)*m+0.2
            guard depth < 1 else { return nil }
            let frame = translation(P(p.x,high+0.1/m,p.y+z/m)) * scaleMatrix(P(repeating:1/m))
            box(frame * translation(P(0,-depth/2,0)),P(width,depth,3),P(0.48,0.49,0.48))
            return frame
        }
        guard let tower = pad(-4,3) else { return nil }
        box(tower * translation(P(0,9,0)),P(0.65,18,0.65),white)
        box(tower * translation(P(0,18,0)),P(1.24,1.24,2.8),white)
        let rotor = tower * translation(P(0,18,1.7))
        box(rotor,P(0.83,0.83,0.86),steel)
        box(rotor * translation(P(0,0,0.54)),P(0.7,0.7,0.22),white)
        box(rotor * translation(P(0,0,0.74)),P(0.42,0.42,0.18),white)
        for side: Float in [-1,1] {
            for j in 0..<4 {
                box(tower * translation(P(side*0.63,18,Float(j)*0.17-1)),
                    P(0.04,0.55,0.08),steel)
            }
        }
        for z: Float in [0,4] {
            guard let base = pad(z,10) else { return nil }
            for x: Float in [-4,0,4] {
                box(base * translation(P(x,0.65,0)),P(0.14,1.3,0.14),steel)
            }
            let rack = base * translation(P(0,1.31,0)) * rotationX(0.42)
            box(rack,P(10,0.12,2.6),steel)
            // Aluminium edge channels and fine dividers share the rack tilt.
            let trim = P(0.63,0.66,0.7)
            for side: Float in [-1,1] {
                box(rack * translation(P(side*4.96,0.06,0)),P(0.08,0.15,2.6),trim)
                box(rack * translation(P(0,0.06,side*1.27)),P(9.84,0.15,0.06),trim)
                for j in -1...1 {
                    let z = side*0.64 + Float(j)*0.30
                    box(rack * translation(P(0,0.122,z)),P(9.84,0.004,0.014),P(0.17,0.24,0.39))
                }
            }
            for i in -4...4 {
                box(rack * translation(P(Float(i)*1.1,0.124,0)),P(0.016,0.008,2.48),P(0.24,0.29,0.43))
                for side: Float in [-1,1] {
                    box(rack * translation(P(Float(i)*1.1,0.09,side*0.64)),P(1.04,0.06,1.21),P(0.032,0.054,0.14))
                }
            }
        }
        return Self(centre:p,outline:area,rotor:rotor,fixed:parts)
    }

    func instances(_ time: Float) -> [InstanceData] {
        var result = fixed
        let phase = time.truncatingRemainder(dividingBy:Self.period)/Self.period
        for i in 0..<3 {
            let arm = rotor * rotationZ((phase + Float(i)/3)*2 * .pi)
            func blade(_ y: Float, _ length: Float, _ width: Float, _ colour: P) {
                let model = arm * translation(P(0,y,0)) * scaleMatrix(P(width,length,0.16))
                result.append(InstanceData(model:model,color:SIMD4(colour,0)))
            }
            let white = P(0.96,0.95,0.88)
            blade(1.1,2.2,0.56,white)
            blade(3.3,2.2,0.42,white)
            blade(5.25,1.7,0.28,white)
            blade(6.35,0.5,0.28,P(0.94,0.23,0.055))
        }
        return result
    }
}
