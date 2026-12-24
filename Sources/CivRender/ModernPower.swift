import simd

/// Short three-phase distribution line. Local coordinates and dimensions in metres.
struct ModernPower {
    typealias P = SIMD2<Float>
    typealias V = SIMD3<Float>
    static let m = RiverGraph.metresPerUnit
    let corridor: [P]
    let boxes: [InstanceData]

    func excludes(_ model: simd_float4x4) -> Bool {
        let hull = RiverPlacement.transformed(ModernAirport.animalBounds, by: model)
        return RiverPlacement.rectanglesOverlap(hull, corridor)
    }

    static func plan(towns: [Settlement], site: BronzeLayout.Site, airport: ModernAirport?) -> Self? {
        for town in towns.sorted(by: { $0.id < $1.id }) where town.population >= 100 {
            for radius: Float in [75,110,145] {
                for i in 0..<24 {
                    let angle = Float(i) * .pi / 12
                    let z = P(sin(angle),cos(angle))
                    let origin = P(town.x,town.z) + z * (radius/m)
                    let area = ModernStreet.rectangle(origin,along:z,length:80,width:6)
                    guard site.clear(area,margin:1/m) else { continue }
                    if let airport {
                        var unsafe = false
                        for j in 0...600 {
                            let a = airport.flight(time: ModernAirport.period*Float(j)/600).columns.3
                            let delta = P(a.x,a.z)-origin
                            if abs(simd_dot(delta,z))*m < 48 && abs(simd_dot(delta,P(z.y,-z.x)))*m < 11
                                && a.y < site.ground(origin)+24/m { unsafe = true; break }
                        }
                        if unsafe { continue }
                    }
                    if let line = fit(origin,z,area,site) { return line }
                }
            }
        }
        return nil
    }

    static func fit(_ p: P,_ z: P,_ area: [P],_ site: BronzeLayout.Site) -> Self? {
        let x = P(z.y,-z.x)
        let y = site.ground(p)
        let frame = translation(V(p.x,y,p.y)) * rotationY(atan2(z.x,z.y)) * scaleMatrix(V(repeating:1/m))
        func ground(_ a: Float,_ b: Float) -> Float {
            (site.ground(p+(x*a+z*b)/m)-y)*m
        }
        var parts: [InstanceData] = []
        let steel = V(0.26,0.30,0.32), wire = V(0.06,0.07,0.08)
        func beam(_ a: V,_ b: V,_ width: Float,_ color: V) {
            let d = b-a
            let yaw = atan2(d.x,d.z)
            let pitch = atan2(-d.y,hypot(d.x,d.z))
            let base = frame * translation((a+b)/2) * rotationY(yaw) * rotationX(pitch)
            let model = base * scaleMatrix(V(width,width,simd_length(d)))
            parts.append(InstanceData(model:model,color:SIMD4(color,0)))
        }
        let poles: [Float] = [-36,-12,12,36]
        let levels = poles.map { ground(0,$0) }
        guard levels.max()! - levels.min()! < 6 else { return nil }
        for (i,b) in poles.enumerated() {
            guard site.dry(p + z*(b/m)) else { return nil }
            let h = levels[i]
            for side: Float in [-1,1] {
                let foot = ground(side,b)
                guard abs(foot-h) < 0.45 else { return nil }
                beam(V(side,foot-0.15,b),V(side,foot+0.5,b),0.46,V(0.56,0.55,0.52))
                beam(V(side,foot,b),V(side*0.35,h+11,b),0.23,steel)
                for k in 0..<5 {
                    let t = Float(k)
                    beam(V(side*(1-0.13*t),h+0.6+2*t,b),V(-side*(0.87-0.13*t),h+2.6+2*t,b),0.095,steel)
                }
            }
            beam(V(-2.4,h+10.9,b),V(2.4,h+10.9,b),0.23,steel)
            // End-mounted transformer banks with three insulated drops.
            let endSide: Float = i == 0 ? -1 : 1
            let terminal = i == 0 || i == poles.count-1
            if terminal {
                for side: Float in [-1,1] {
                    beam(V(side*0.6,h+5.8,b),V(side*0.6,h+5.8,b+endSide*1.5),0.22,steel)
                    beam(V(side*0.6,h+4.5,b),V(side*0.6,h+5.8,b+endSide*1.3),0.14,steel)
                }
                let offset = b+endSide*0.86
                beam(V(-1.14,h+6.47,offset),V(1.14,h+6.47,offset),1.12,V(0.34,0.43,0.41))
                for j in -4...4 {
                    let u = Float(j)*0.23
                    let face = offset+endSide*0.59
                    beam(V(u,h+6.06,face),V(u,h+6.88,face),0.09,steel)
                }
            }
            for a: Float in [-2,0,2] {
                let end = V(a,h+11.5,b)
                beam(V(a,h+11,b),end,0.22,V(0.24,0.54,0.51))
                if terminal {
                    let lug = V(a*0.38,h+7.44,b+endSide*0.86)
                    beam(lug-V(0,0.42,0),lug,0.19,V(0.24,0.54,0.51))
                    let bend = end+V(0,0,endSide*0.86)
                    beam(end,bend,0.07,wire)
                    beam(bend,lug,0.07,wire)
                }
                guard i > 0 else { continue }
                var previous = V(a,levels[i-1]+11.5,b-24)
                for k in 1...8 {
                    let t = Float(k)/8
                    let height = levels[i-1]*(1-t)+h*t+11.5-4.8*t*(1-t)
                    let point = V(a,height,b-24+24*t)
                    guard height-ground(a,point.z) > 6 else { return nil }
                    beam(previous,point,0.075,wire)
                    previous = point
                }
            }
        }
        return Self(corridor:area,boxes:parts)
    }
}
