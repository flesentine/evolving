import simd

/// Compact island strip. Local dimensions are metres, angles radians.
struct ModernAirport {
    static let m = RiverGraph.metresPerUnit
    let frame: simd_float4x4
    let outline: [SIMD2<Float>]
    let apron: [SIMD2<Float>]
    let depth: Float
    static let animalBounds = RiverPlacement.bounds(Geometry.animal())

    func excludes(_ model: simd_float4x4) -> Bool {
        let hull = RiverPlacement.transformed(Self.animalBounds, by: model)
        return RiverPlacement.rectanglesOverlap(hull, outline) || RiverPlacement.rectanglesOverlap(hull, apron)
    }
    static let radius: Float = 56
    static let circuit: Float = 640 + 2 * .pi * radius
    static let period: Float = circuit / 16 + 9

    static func plan(towns: [Settlement], site: BronzeLayout.Site, obstacles: FieldSurface.Mask, towers: FieldSurface.Mask? = nil) -> Self? {
        let ordered = towns.filter { $0.population >= 100 }.sorted { $0.id < $1.id }
        for range: Float in [105,160,215,270,325] {
            for town in ordered {
                for i in 0..<32 {
                    let angle = Float(i) * .pi / 16
                    let radial = SIMD2(cos(angle),sin(angle))
                    let p = SIMD2(town.x,town.z) + radial * (range / m)
                    guard site.dry(p), !site.solid.covers(p), !site.roads.covers(p) else { continue }
                    // A 40 m baseline smooths small surface ripples when choosing a contour.
                    let dx = SIMD2<Float>(20 / m,0), dz = SIMD2<Float>(0,20 / m)
                    let contour = SIMD2(site.ground(p+dz)-site.ground(p-dz),site.ground(p-dx)-site.ground(p+dx))
                    let tangent = simd_length_squared(contour) > 0 ? simd_normalize(contour) : radial
                    for axis in [tangent, SIMD2(-radial.y,radial.x),radial] {
                        if let field = fit(p, axis: axis, site: site, obstacles: obstacles, towers: towers) { return field }
                    }
                }
            }
        }
        return nil
    }

    static func fit(_ p: SIMD2<Float>, axis: SIMD2<Float>, site: BronzeLayout.Site,
                    obstacles: FieldSurface.Mask, towers: FieldSurface.Mask? = nil) -> Self? {
        let side = SIMD2(axis.y,-axis.x)
        let area = ModernStreet.rectangle(p,along:axis,length:110,width:15)
        let heights = area.map(site.ground)
        guard heights.max()! - heights.min()! < 2.4 / m, site.clear(area,margin:1 / m) else { return nil }
        for sign: Float in [1,-1] {
            let apron = ModernStreet.rectangle(p - side * (sign * 10 / m),along:axis,length:25,width:9)
            guard site.clear(apron,margin:1 / m) else { continue }
            var low = site.ground(p), high = low
            var viable = true
            scan: for z in -53...53 {
                let centre = p + axis * (Float(z) / m)
                for x in (abs(z) <= 12 ? -14 : -6)...6 {
                    let h = site.ground(centre + side * (Float(x) * sign / m))
                    low = min(low,h)
                    high = max(high,h)
                    if (high-low)*m >= 2.4 || low*m < 0.5 { viable = false; break scan }
                }
            }
            guard viable else { continue }
            let base = translation(SIMD3(p.x,high + 0.12 / m,p.y)) * rotationY(atan2(axis.x*sign,axis.y*sign))
                * scaleMatrix(SIMD3(repeating: 1 / m))
            let field = Self(frame:base,outline:area,apron:apron,depth:(high-low)*m + 0.27)
            if field.safe(site, obstacles: obstacles, towers: towers) { return field }
        }
        return nil
    }

    func safe(_ site: BronzeLayout.Site, obstacles: FieldSurface.Mask, towers: FieldSurface.Mask? = nil) -> Bool {
        for i in 0...600 {
            let pose = flight(time:Self.period * Float(i) / 600)
            let p = pose.columns.3
            let centre = SIMD2(p.x,p.z)
            let height = (p.y - site.ground(centre)) * Self.m
            if height < 0 { return false }
            let area = ModernStreet.rectangle(centre,along:SIMD2(1,0),length:14,width:14)
            // High-rise footprints stay off limits even at cruise altitude.
            if towers?.intersectsFootprint(area) == true { return false }
            if height < 35 && obstacles.intersectsFootprint(area) { return false }
            if height < 6 && (site.solid.intersectsFootprint(area) || site.roads.intersectsFootprint(area)) {
                return false
            }
            for x: Float in [-5.4,5.4] {
                let wing = pose * SIMD4(x,2,0,1)
                if wing.y <= site.ground(SIMD2(wing.x,wing.z)) { return false }
            }
        }
        return true
    }

    // Join the eight sides of the paved T to the submitted terrain. Both
    // rings stay inside the reserved strip and terminal apron, including
    // the two re-entrant corners. Coordinates below are local metres.
    func shoulders(_ scene: WorldScene) -> [Vertex] {
        typealias P = SIMD2<Float>
        let inner: [P] = [P(-6,-53),P(6,-53),P(6,53),P(-6,53),
                          P(-6,12),P(-14,12),P(-14,-12),P(-6,-12)]
        let outer: [P] = [P(-7.5,-55),P(7.5,-55),P(7.5,55),P(-7.5,55),
                          P(-7.5,12.5),P(-14.5,12.5),P(-14.5,-12.5),P(-7.5,-12.5)]
        func world(_ p: P, ground: Bool) -> SIMD3<Float> {
            let w = frame * SIMD4(p.x,0,p.y,1)
            let y = ground ? scene.renderedTerrainHeight(at: P(w.x,w.z)) : w.y
            return SIMD3(w.x,y,w.z)
        }
        var result: [Vertex] = []
        func face(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>) {
            let n = simd_normalize(simd_cross(b-a,c-a))
            for p in [a,b,c] {
                result.append(Vertex(position:p,normal:n,rgb:SIMD3(0.39,0.39,0.26)))
            }
        }
        for i in inner.indices {
            let j = (i+1) % inner.count
            let steps = Int(ceil(simd_distance(outer[i],outer[j]) * 2))
            var a = world(inner[i],ground:false), b = world(outer[i],ground:true)
            for k in 1...steps {
                let t = Float(k)/Float(steps)
                let c = world(inner[i] + (inner[j]-inner[i])*t,ground:false)
                let d = world(outer[i] + (outer[j]-outer[i])*t,ground:true)
                face(a,c,b)
                face(b,c,d)
                a = c
                b = d
            }
        }
        return result
    }

    // Constant acceleration to 16 m/s over 40 m, then a closed racetrack
    // and symmetric braking. No history is needed when seeking in Timeline.
    func flight(time: Float) -> simd_float4x4 {
        let phase = time - floor(time / Self.period) * Self.period
        let t = max(0,min(phase,Self.period-phase) - 2)
        let distance = t < 5 ? 1.6*t*t : 40 + 16*(t-5)
        let sign: Float = phase < Self.period/2 ? 1 : -1
        let r = Self.radius
        let angle = min(Float.pi,max(0,(distance-160)/r))
        let x = r * (1-cos(angle))
        let z = min(distance,160) + r*sin(angle) - max(0,distance-160-r*Float.pi)
        let f = min(1,max(0,(distance-40)/120))
        let altitude = 38*f*f*(3-2*f)
        let pitch = atan(1.9*f*(1-f))
        return frame * translation(SIMD3(x,altitude + 2.25 * sin(pitch),sign*z))
            * rotationY(sign*angle) * rotationX(-sign*pitch) * rotationZ(-0.38*sin(angle))
    }

    func instances(time: Float) -> [InstanceData] {
        var result: [InstanceData] = []
        let dark = SIMD3<Float>(0.095,0.12,0.15), white = SIMD3<Float>(0.93,0.91,0.8)
        let red = SIMD3<Float>(0.8,0.12,0.04), blue = SIMD3<Float>(0.08,0.29,0.42)
        func box(_ base: simd_float4x4,_ x: Float,_ y: Float,_ z: Float,
                 _ w: Float,_ h: Float,_ l: Float,_ c: SIMD3<Float>) {
            let model = base * translation(SIMD3(x,y,z)) * scaleMatrix(SIMD3(w,h,l))
            result.append(InstanceData(model:model,color:SIMD4(c,0)))
        }
        let plane = flight(time:time)
        box(plane,0,1.12,0,1.32,0.95,5.4,white)
        box(plane,0,1.83,0.64,1.29,0.53,2.55,dark)
        box(plane,0,2.18,0.4,10.8,0.19,1.54,white)
        box(plane,0,1.15,2.94,1.2,0.91,0.5,red)
        box(plane,0,1.29,-3.1,0.55,0.5,3,white)
        box(plane,0,1.98,-4.06,0.18,1.26,1.1,red)
        box(plane,0,1.55,-4.06,3.65,0.12,0.9,white)
        for s: Float in [-1,1] {
            box(plane,s*5.15,2.18,0.4,0.54,0.21,1.56,red)
            box(plane,s*0.66,1.09,0,0.04,0.21,5.35,red)
            box(plane,s*0.65,1.84,0.48,0.05,0.55,0.08,white)
            box(plane,s*0.64,0.59,-0.36,0.13,0.78,0.15,dark)
            box(plane,s*0.7,0.21,-0.36,0.2,0.42,0.45,dark)
        }
        box(plane,0,0.43,2.1,0.13,0.78,0.14,dark)
        box(plane,0,0.18,2.1,0.19,0.36,0.38,dark)
        box(plane * translation(SIMD3(0,1.18,3.3)) * rotationZ(time * (224 * .pi / Self.period)),0,0,0,0.12,2.1,0.08,dark)
        box(frame,0,-depth/2,0,12,depth,106,dark)
        box(frame,-10,-depth/2,0,8,depth,24,SIMD3(0.43,0.44,0.43))
        box(frame,-11,1.64,0,5.8,3.28,12,white)
        box(frame,-11,3.47,0,6,0.38,12.6,blue)
        box(frame,-8.05,1.37,0,0.17,2.74,7.6,blue)
        for i in -6...6 { box(frame,0,0.001,Float(i)*7,0.27,0.002,3,white) }
        for s: Float in [-1,1] {
            box(frame,s*5.64,0.01,0,0.16,0.02,105,white)
            for i in [-4,-2,2,4] { box(frame,Float(i),0.01,s*48,0.94,0.02,5.4,white) }
            box(frame,-8,1.92,s*4.96,0.24,1.1,1.68,dark)
        }
        // Glazed observation room, roof cap and a marker mast.
        box(frame,-11,4.27,-3,3.6,1.25,3.9,white)
        box(frame,-11,5.51,-3,3.85,1.23,4.1,dark)
        box(frame,-11,6.25,-3,4.1,0.26,4.3,red)
        box(frame,-11,7.2,-3,0.11,1.8,0.11,white)
        box(frame,-11,8.14,-3,0.24,0.22,0.24,red)
        for i in -4...4 {
            for x: Float in [-5.93,5.93] { box(frame,x,0.08,Float(i)*12,0.12,0.16,0.18,white) }
        }
        for z: Float in [-4.8,-3.6,-2.4,-1.2] {
            box(frame,-9.06,5.52,z,0.08,1.26,0.09,white)
        }
        for z: Float in [-2.5,0,2.5] {
            box(frame,-7.94,1.42,z,0.08,2.6,0.06,dark)
        }
        box(frame,-7.71,2.81,0,0.8,0.11,7.9,red)
        box(plane,0,1.18,3.35,0.28,0.28,0.24,white)
        for side: Float in [-1,1] {
            let support = plane * translation(SIMD3(side*1.82,1.49,0.25)) * rotationZ(side*0.48)
            box(support,0,0,0,2.74,0.08,0.11,white)
        }
        return result
    }
}
