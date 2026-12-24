import simd

/// Compact municipal sites. Local coordinates in metres, +Z towards the street.
struct ModernServices {
    enum Kind: String, CaseIterable { case school, clinic, fire }
    typealias P = SIMD2<Float>
    typealias V = SIMD3<Float>
    static let m = RiverGraph.metresPerUnit
    let kind: Kind
    let frame: simd_float4x4
    let yard: [P]
    let access: [P]
    let depth: Float
    let rise: Float
    let length: Float
    var width: Float { kind == .fire ? 3.2 : 1.8 }

    func excludes(_ model: simd_float4x4) -> Bool {
        let hull = RiverPlacement.transformed(ModernAirport.animalBounds, by: model)
        return RiverPlacement.rectanglesOverlap(hull,yard) || RiverPlacement.rectanglesOverlap(hull,access)
    }

    static func plan(_ lines: [CityBuilder.StreetLine], scene: WorldScene,
                     site: BronzeLayout.Site, airport: ModernAirport?) -> [Self] {
        guard let mesh = scene.streetMesh else { return [] }
        let surface = ModernTraffic.Surface(mesh,town:true)
        var result: [Self] = []
        var reserved = site
        // Prefer a straight continuation of an existing dead end. Test both
        // ends in planning order, then the long edges of the same streets.
        for kind in Kind.allCases {
            let positions: [Float?] = [nil, 0.5, 0.25, 0.75]
            search: for position in positions {
                let lateral = position != nil
                for line in lines {
                    guard let a = line.points.first, let b = line.points.last,
                          simd_distance(a,b)*m > 8 else { continue }
                    let axis = simd_normalize(b-a)
                    for sign: Float in [-1,1] {
                        let z = (lateral ? P(-axis.y,axis.x) : axis)*sign
                        // Use the same end extension as the draped street mesh.
                        let edge = position.map { a + (b-a)*$0 } ?? (sign > 0 ? a : b)
                        let extensionMetres = lateral ? max(0.55,line.width*m/2) : ClassicalPaving.streetEndOverlapMetres
                        let lip = edge - z*(extensionMetres/m)
                        guard let h = surface.height(at:lip+z*(0.06/m)) else { continue }
                        for run: Float in [5,10,14] {
                            if let plot = fit(kind,lip,z,h,run,reserved,surface,airport) {
                                result.append(plot)
                                reserved.solid.insertFootprint(plot.yard)
                                reserved.solid.insertFootprint(plot.access)
                                break search
                            }
                        }
                    }
                }
            }
        }
        return result
    }

    static func fit(_ kind: Kind,_ lip: P,_ z: P,_ h: Float,_ run: Float,
                    _ site: BronzeLayout.Site,_ surface: ModernTraffic.Surface,
                    _ airport: ModernAirport?) -> Self? {
        let p = lip-z*((run+8)/m), x = P(z.y,-z.x)
        let yard = ModernStreet.rectangle(p,along:z,length:16.4,width:18.4)
        // Leave 2 cm at the shared asphalt boundary for the footprint test.
        let access = ModernStreet.rectangle(lip-z*((run+0.02)*0.5/m),along:z,
            length:run-0.02,width:kind == .fire ? 3.2 : 1.8)
        guard site.clear(yard,margin:0.5/m), site.clear(access,margin:0.5/m) else { return nil }
        var low = site.ground(p), high = low
        for i in -9...9 {
            for j in -8...8 {
                let height = site.ground(p+(x*Float(i)+z*Float(j))/m)
                low = min(low,height)
                high = max(high,height)
                if (high-low)*m > 1.1 || low*m < 0.4 { return nil }
            }
        }
        let top = high+0.09/m, rise = (h-top)*m
        guard abs(rise) <= run*0.16 else { return nil }
        for side: Float in [-1,0,1] {
            let edge = lip+x*(side*(kind == .fire ? 1.5 : 0.8)/m)
            guard let road = surface.height(at:edge+z*(0.06/m)), abs(road-h)*m < 0.16 else { return nil }
            for j in 1...Int(run*2) {
                let d = Float(j)/2
                if site.ground(edge-z*(d/m)) > h-rise*d/(run*m) { return nil }
            }
        }
        if let airport {
            for i in 0...600 {
                let a = airport.flight(time:ModernAirport.period*Float(i)/600).columns.3
                if a.y < top+15/m && simd_distance(P(a.x,a.z),p)*m < 21 { return nil }
            }
        }
        let frame = translation(V(p.x,top,p.y))*rotationY(atan2(z.x,z.y))*scaleMatrix(V(repeating:1/m))
        return Self(kind:kind,frame:frame,yard:yard,access:access,depth:(top-low)*m+0.15,rise:rise,length:run)
    }

    func instances() -> [InstanceData] {
        var parts: [InstanceData] = []
        let stone = V(0.57,0.58,0.55), cream = V(0.91,0.85,0.69), brick = V(0.62,0.27,0.15)
        let slate = V(0.17,0.23,0.28), glass = V(0.12,0.33,0.44), white = V(0.93,0.95,0.93)
        let red = V(0.82,0.08,0.045), teal = V(0.025,0.48,0.44), gold = V(1,0.65,0.08)
        func box(_ x: Float,_ y: Float,_ z: Float,_ w: Float,_ h: Float,_ d: Float,
                 _ color: V,_ pitch: Float = 0) {
            let base = frame * translation(V(x,y,z))
            let model = (pitch == 0 ? base : base * rotationX(pitch)) * scaleMatrix(V(w,h,d))
            parts.append(InstanceData(model:model,color:SIMD4(color,0)))
        }
        box(0,-depth/2,0,18,depth,16,stone)
        let pitch = -atan(rise/length), half = (depth+abs(rise))/2
        box(0,rise/2-half*cos(pitch),8+length/2-half*sin(pitch),width,2*half,hypot(length,rise),stone,pitch)
        func window(_ x: Float,_ y: Float,_ z: Float) {
            box(x,y,z,1.7,1.48,0.14,glass)
            box(x,y,z+0.085,0.09,1.5,0.06,white)
            box(x,y-0.78,z,1.9,0.1,0.35,cream)
        }
        func entrance(_ tint: V) {
            box(0,1.24,1.02,2.5,2.48,0.17,glass)
            box(0,1.24,1.13,0.09,2.48,0.08,white)
            box(0,2.73,1.84,4.2,0.24,2.5,tint)
            for x: Float in [-1.85,1.85] { box(x,1.32,2.88,0.15,2.64,0.15,tint) }
        }
        switch kind {
        case .school:
            box(0,3.3,-2.9,16,6.6,7.8,brick)
            for side: Float in [-1,1] {
                box(0,7.21,-2.9+side*2.05,16.7,0.29,4.39,slate,side*0.31)
                for x: Float in [3.1,5.1,7.1] {
                    for y: Float in [1.8,5] { window(x*side,y,1.04) }
                }
            }
            // Close the gable ends beneath the two pitched roof planes.
            for step in 0..<12 {
                let w = 7.8-Float(step)*0.65
                box(0,6.65+Float(step)*0.1,-2.9,15.98,0.11,w,brick)
            }
            // Project the clock tower in front of the eaves.
            box(0,5.7,0.47,3.65,5.94,2.96,cream)
            box(0,8.81,0.47,4.1,0.32,3.28,slate)
            box(0,6.84,1.98,2.35,2.35,0.12,slate)
            box(0,6.84,2.05,2.06,2.06,0.08,white)
            box(0,7.2,2.12,0.13,0.83,0.08,slate)
            box(0.26,6.84,2.14,0.62,0.14,0.08,slate)
            for side: Float in [-1,1] {
                box(side*0.87,6.84,2.11,0.14,0.09,0.06,brick)
                box(0,6.84+side*0.87,2.11,0.09,0.14,0.06,brick)
                for level: Float in [1.8,5] {
                    for z: Float in [-5,-2] { box(side*8,level,z,0.12,1.45,1.65,glass) }
                }
            }
            window(0,4.33,1.99)
            entrance(gold)
            // Recess yard with a hopscotch grid and two benches.
            for j in 0..<6 {
                let row = 2.3+Float(j)*0.82
                for side: Float in (j%2 == 0 ? [0] : [-0.44,0.44]) {
                    box(-4.9+side,0.012,row,0.74,0.024,0.72,j%2 == 0 ? gold : teal)
                }
            }
            for z: Float in [3.3,6.1] {
                for x: Float in [4.3,6.2] { box(x,0.24,z,0.16,0.48,0.5,slate) }
                box(5.25,0.5,z,2.6,0.12,0.54,brick)
            }
        case .clinic:
            box(0,1.96,-2.9,15,3.92,7.8,white)
            box(0,4,-2.9,15.6,0.34,8.4,teal)
            box(0,4.65,0,4,3.66,3.2,white)
            box(0,5.15,1.66,0.58,1.94,0.2,teal)
            box(0,5.15,1.67,1.94,0.58,0.2,teal)
            entrance(teal)
            for side: Float in [-1,1] {
                for z: Float in [-5,-2] { box(side*7.5,1.85,z,0.13,1.48,1.72,glass) }
                for x: Float in [3.3,5.9] { window(side*x,1.85,1.05) }
                box(side*5.3,0.29,4.7,3.9,0.58,1.42,cream)
                box(side*5.3,0.7,4.7,3.63,0.45,1.16,V(0.23,0.46,0.22))
            }
        case .fire:
            box(0,2.8,-3.55,16,5.6,7.1,brick)
            box(0,5.7,-3.55,16.6,0.32,7.7,slate)
            box(-6,5,-4.6,3.1,10,3.4,brick)
            box(-6,10.12,-4.6,3.38,0.25,3.67,white)
            window(-6,8.2,-2.86)
            box(0,5,0.13,15.95,0.21,0.28,white)
            for z: Float in [-5,-2] {
                for x: Float in [-8,8] { box(x,3.45,z,0.12,1.4,1.8,glass) }
            }
            for x: Float in [-4.5,0,4.5] {
                box(x,2.14,0.04,3.83,4.28,0.18,red)
                for dx: Float in [-1.15,0,1.15] { box(x+dx,2.9,0.15,0.94,0.82,0.09,glass) }
                box(x,1.7,0.16,3.8,0.17,0.08,white)
                for side: Float in [-1,1] { box(x+side*1.8,0.015,4,0.1,0.03,7.6,white) }
            }
            // Park the pump in the outer bay, leaving the middle approach open.
            box(4.5,1.39,4,2.5,1.92,6.6,red)
            box(4.5,2.52,6.26,2.45,0.89,2.05,glass)
            box(4.5,3.03,6.26,2.6,0.16,2.12,white)
            box(4.5,3.21,6.5,1.8,0.22,0.38,V(0.03,0.33,0.94))
            box(4.5,1.26,7.33,1.36,0.56,0.12,slate)
            for side: Float in [-1,1] {
                box(4.5+side*1.25,1.6,3,0.12,1.18,3.72,stone)
                box(4.5+side*0.9,1.3,7.33,0.35,0.31,0.14,cream)
                box(4.5+side*0.49,2.5,3,0.13,0.2,4.44,white)
            }
            for j in 0..<9 { box(4.5,2.5,1+Float(j)*0.5,1,0.11,0.12,white) }
        }
        return parts
    }
}

extension ModernServices {
    func wheels() -> [InstanceData] {
        guard kind == .fire else { return [] }
        var result: [InstanceData] = []
        for x: Float in [3.31,5.69] {
            for z: Float in [1.86,6.04] {
                let base = frame * translation(V(x,0.5,z)) * rotationZ(.pi/2)
                let tyre = base * translation(V(0,-0.19,0)) * scaleMatrix(V(1,0.38,1))
                let hub = base * translation(V(0,-0.21,0)) * scaleMatrix(V(0.5,0.42,0.5))
                result.append(InstanceData(model:tyre,color:SIMD4(0.04,0.05,0.06,0)))
                result.append(InstanceData(model:hub,color:SIMD4(0.55,0.57,0.57,0)))
            }
        }
        return result
    }
}
