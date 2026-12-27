import simd

/// Shared high-ground pad for the water tower and observatory. All local coordinates and sizes are in metres.
struct LandmarkPad {
    typealias P = SIMD2<Float>
    typealias V = SIMD3<Float>
    static let m = RiverChannel.metresPerUnit
    static let towerYear: Float = 8599
    static let observatoryYear: Float = 9999
    let town: Int32
    let centre: P
    let level: Float
    let depth: Float
    let outline: [P]

    static func plan(_ towns: [Settlement], site: BronzeLayout.Site, airport: ModernAirport?, era: Era) -> Self? {
        // Stable bearings and town order, independent of the population ranking.
        // Reserve beyond the maximum late-era town envelope, not today's
        // built edge. A growing block must not displace the tower on replay.
        let towerRadii: [Float] = [105,125,145,165]
        let observatory = era == .information
        let radii = observatory ? Array(stride(from: Float(90), through: 245, by: 5)) : towerRadii
        let setback = CityBuilder.plannedRadius(100_000, era: era) + 22/m
        // Reserve the possible water-tower pads without reconstructing five
        // earlier eras. Stagger observatory bearings to fit between them.
        var legacyPads = FieldSurface.Mask()
        if observatory {
            for town in towns {
                for i in 0..<24 {
                    let angle = Float(i) * .pi / 12
                    for radius in towerRadii {
                        let p = P(town.x,town.z) + P(cos(angle),sin(angle)) * (radius/m)
                        // A slope outside the tower's own elevation range
                        // cannot contain a tower. Reject it before reserving.
                        let edge: Float = 6/m
                        let h = site.ground(p)
                        guard h*m > 1, abs(site.ground(p+P(edge,edge))-h)*m < 0.95,
                              abs(site.ground(p-P(edge,edge))-h)*m < 0.95 else { continue }
                        legacyPads.insertFootprint(ModernStreet.rectangle(p,along:P(1,0),length:14,width:14))
                    }
                }
            }
        }
        for town in towns.sorted(by: { $0.id < $1.id }) {
            // Prefer high ground for gravity supply on eligible pads. Preserve
            // radius and bearing order on ties rather than ranking by city size.
            var best: Self?
            var bestLow = -Float.infinity // sampled ground elevation in world units
            for radius in radii {
                let bearings = observatory ? 72 : 24
                for i in 0..<bearings {
                    let angle = (Float(i) + (observatory ? 0.5 : 0)) * .pi / Float(bearings/2)
                    let p = P(town.x,town.z) + P(cos(angle),sin(angle)) * (radius/m)
                    guard towns.allSatisfy({ simd_distance(P($0.x,$0.z),p) >= setback }) else { continue }
                    let area = ModernStreet.rectangle(p,along:P(1,0),length:14,width:14)
                    guard !observatory || !legacyPads.intersectsFootprint(area),
                          site.clear(area,margin:1/m) else { continue }
                    var low = site.ground(p), high = low
                    for x in -6...6 {
                        for z in -6...6 {
                            let h = site.ground(p + P(Float(x),Float(z))/m)
                            low = min(low,h)
                            high = max(high,h)
                        }
                    }
                    guard low*m > 1, (high-low)*m < 0.95 else { continue }
                    if let airport, (0...600).contains(where: { j in
                        let a = airport.flight(time:ModernAirport.period*Float(j)/600).columns.3
                        return a.y < high+38/m && simd_distance(P(a.x,a.z),p)*m < 22
                    }) { continue }
                    let depth = (high-low)*m+0.40
                    if low > bestLow {
                        bestLow = low
                        best = Self(town:town.id,centre:p,level:high+0.18/m,depth:depth,outline:area)
                    }
                }
            }
            if let best { return best }
        }
        return nil
    }

    func eligible(_ towns: [Settlement], site: BronzeLayout.Site) -> Bool {
        towns.contains { $0.id == town && $0.isAlive } && site.clear(outline,margin:1/Self.m)
    }

    func towerParts() -> ([InstanceData],[InstanceData]) {
        let root = translation(V(centre.x,level,centre.y))*scaleMatrix(V(repeating:1/Self.m))
        var frame = ModernLeisure.Figure(root:root)
        var cylinders: [InstanceData] = []
        let steel = V(0.17,0.24,0.27), cream = V(0.91,0.85,0.68)
        let blue = V(0.095,0.13,0.46), concrete = V(0.55,0.53,0.47)
        func drum(_ bottom: Float,_ height: Float,_ diameter: Float,_ colour: V) {
            let matrix = root*translation(V(0,bottom,0))*scaleMatrix(V(diameter,height,diameter))
            cylinders.append(.init(model:matrix,color:SIMD4(colour,0)))
        }
        drum(-depth,depth,12.6,concrete)
        drum(0,13,0.95,steel)
        // Four braced steel legs and an access ladder to the inspection deck.
        for s: Float in [-1,1] {
            for t: Float in [-1,1] {
                let x = s*2.9, z = t*2.9
                frame.box(V(x,0.32,z),V(1.06,0.64,1.06),concrete)
                frame.box(V(x,6.65,z),V(0.4,12.3,0.4),steel)
                frame.bar(V(x,0.64,z),V(-x,6.5,z),0.17,steel)
                frame.bar(V(x,6.5,z),V(x,12.7,-z),0.17,steel)
                frame.box(V(x,6.5,0),V(0.24,0.24,5.8),steel)
            }
            frame.box(V(0,6.5,s*2.9),V(5.8,0.24,0.24),steel)
            for y: Float in [6.5,12.8] {
                frame.bar(V(s*0.39,y,5.85),V(s*2.9,y,2.9),0.13,steel)
            }
            frame.box(V(s*0.39,7.05,5.85),V(0.085,14.1,0.09),cream)
        }
        for i in 1...35 {
            frame.box(V(0,Float(i)*0.37,5.85),V(0.78,0.065,0.09),steel)
        }
        drum(12.7,0.36,11.4,steel)
        drum(13.06,0.72,9.5,blue)
        drum(13.78,1.12,10.4,cream)
        drum(14.9,2.55,10.4,blue)
        drum(17.45,1.2,10.4,cream)
        drum(18.65,0.33,10.9,steel)
        drum(18.98,0.42,8.5,blue)
        drum(19.40,0.32,5.3,blue)
        drum(19.72,0.45,1.35,steel)
        for i in 0..<12 {
            let a = Float(i)*Float.pi/6
            let b = Float((i+1)%12)*Float.pi/6
            let post = V(cos(a)*5.57,14.1,sin(a)*5.57)
            if i != 3 { frame.bar(post,post-V(0,1.04,0),0.08,steel) }
            let end = V(cos(b)*5.57,14.1,sin(b)*5.57)
            if i == 2 || i == 3 {
                // Leave the rail open at the ladder.
                let edge = V(i == 2 ? 0.39 : -0.39,14.1,5.85)
                frame.bar(i == 2 ? post : end,edge,0.08,steel)
            } else {
                frame.bar(post,end,0.08,steel)
            }
        }
        return (frame.parts,cylinders)
    }
}
