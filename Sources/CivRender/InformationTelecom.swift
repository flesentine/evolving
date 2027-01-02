import simd

/// One island relay. Map points are world units, all local dimensions metres.
struct InformationTelecom {
    typealias Point = SIMD2<Float>
    static let m = RiverGraph.metresPerUnit
    let centre: Point
    let outline: [Point]
    let boxes: [InstanceData]

    static func plan(_ towns: [Settlement], site: BronzeLayout.Site, airport: ModernAirport?) -> Self? {
        let ordered = towns.sorted { $0.id < $1.id }
        for range: Float in [86,125,170,215] {
            for town in ordered {
                for i in 0..<24 {
                    let angle = Float(i) * .pi / 12
                    let p = Point(town.x,town.z) + Point(cos(angle),sin(angle)) * (range/m)
                    if let relay = fit(p, site:site, airport:airport) { return relay }
                }
            }
        }
        return nil
    }

    static func fit(_ p: Point, site: BronzeLayout.Site, airport: ModernAirport?) -> Self? {
        let area = ModernStreet.rectangle(p,along:Point(1,0),length:8,width:8)
        guard site.clear(area, margin:1/m) else { return nil }
        if let airport {
            guard !RiverPlacement.rectanglesOverlap(area,airport.outline),
                  !RiverPlacement.rectanglesOverlap(area,airport.apron) else { return nil }
            // Exclude the full flight corridor even at cruise. Samples are
            // less than 2 m apart. Allow 4 m for the site and 6 m for wings.
            for k in 0...600 {
                let q = airport.flight(time:ModernAirport.period*Float(k)/600).columns.3
                if simd_distance(p,Point(q.x,q.z))*m < 14 { return nil }
            }
        }
        var high = site.ground(p), low = high
        for x in -8...8 {
            for z in -8...8 {
                let q = p + Point(Float(x),Float(z))/(2*m)
                guard site.dry(q) else { return nil }
                let h = site.ground(q)
                high = max(h,high)
                low = min(h,low)
                if (high-low)*m > 0.65 { return nil }
            }
        }
        typealias P = SIMD3<Float>
        let frame = translation(P(p.x,high+0.09/m,p.y)) * scaleMatrix(P(repeating:1/m))
        let steel = P(0.22,0.27,0.34), white = P(0.94,0.91,0.83)
        let red = P(0.84,0.11,0.035), dark = P(0.04,0.07,0.11)
        var parts = [InstanceData]()
        func box(_ base: simd_float4x4, _ offset: P, _ size: P, _ c: P,
                 tilt: Float = 0, light: Float = 0) {
            let model = base * translation(offset) * rotationZ(tilt) * scaleMatrix(size)
            parts.append(InstanceData(model:model,color:SIMD4(c,light)))
        }
        let depth = (high-low)*m + 0.19
        box(frame,P(0,-depth/2,0),P(7.6,depth,7.6),P(0.49,0.48,0.45))
        // Four lattice faces, alternating diagonal bracing and a gate facing +z.
        for i in 0..<4 {
            let face = frame * rotationY(Float(i)*(.pi/2))
            box(face,P(1,10,1),P(0.15,20,0.15),steel)
            box(face,P(1,0.23,1),P(0.56,0.46,0.56),white)
            for j in 0..<10 {
                let h = Float(j)*2
                let paint = j < 6 ? steel : (j%2 == 0 ? white : red)
                box(face,P(0,h+1,1),P(2.83,0.098,0.098),paint,tilt:j%2 == 0 ? .pi/4 : -.pi/4)
                box(face,P(0,h+1.94,1),P(2,0.12,0.12),paint)
            }
            for j in -7...7 where i != 0 || abs(j) >= 2 {
                box(face,P(Float(j)/2,0.72,3.55),P(0.055,1.44,0.055),dark)
            }
            for y: Float in [0.24,1.37] {
                if i == 0 {
                    for x: Float in [-2.27,2.27] { box(face,P(x,y,3.55),P(2.54,0.08,0.08),steel) }
                } else { box(face,P(0,y,3.55),P(7.1,0.08,0.08),steel) }
            }
        }
        box(frame,P(0,20.1,0),P(2.48,0.20,2.48),dark)
        box(frame,P(0,22.6,0),P(0.21,4.8,0.21),steel)
        box(frame,P(0,25.15,0),P(0.28,0.3,0.28),red,light:2)
        for i in 0..<3 {
            let sector = frame * rotationY(Float(i)*2 * .pi/3)
            for y: Float in [21,23] {
                box(sector,P(0,y,0.77),P(0.12,0.12,1.54),steel)
                box(sector,P(0,y,1.48),P(1.6,0.12,0.12),steel)
            }
            for x: Float in [-0.65,0,0.65] {
                box(sector,P(x,22,1.62),P(0.42,2.72,0.22),white)
            }
        }
        for z: Float in [-0.85,0.85] {
            box(frame,P(-2.46,0.93,z),P(1.06,1.86,1.55),white)
            box(frame,P(-2.46,1.91,z),P(1.18,0.10,1.66),steel)
            for j in 0..<6 { box(frame,P(-1.92,1+Float(j)*0.1,z),P(0.05,0.05,1.1),dark) }
        }
        return Self(centre:p,outline:area,boxes:parts)
    }
}
