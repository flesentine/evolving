import simd

/// One roadside works. Local coordinates and dimensions in metres, +Z toward the road.
struct ModernFactory {
    typealias P = SIMD2<Float>
    static let m = RiverGraph.metresPerUnit
    let frame: simd_float4x4
    let yard: [P]
    let drive: [P]
    let depth: Float
    let drop: Float

    static func plan(scene: WorldScene, site: BronzeLayout.Site, airport: ModernAirport?) -> Self? {
        guard let mesh = scene.roadMesh else { return nil }
        let asphalt = ModernTraffic.Surface(mesh)
        for road in scene.motorRoads.sorted(by: { $0.key < $1.key }) {
            var next: Float = 16
            for row in road.rows {
                let at = row.distance * m
                guard at >= next, !road.decks.contains(where: { $0.overlaps((at-16)...(at+16)) }) else { continue }
                next = at + 7
                for sign: Float in [1,-1] {
                    let z = simd_normalize(row.side) * sign, x = P(z.y,-z.x)
                    let edge = row.centre - z * (road.halfWidth / m)
                    let p = edge - z * (24 / m)
                    let yard = ModernStreet.rectangle(p,along:z,length:25,width:27)
                    let drive = ModernStreet.rectangle(edge-z*(6/m),along:z,length:12,width:5)
                    guard site.clear(yard,margin:1/m), drive.allSatisfy(site.dry),
                          !site.solid.intersectsFootprint(drive), !site.banks.intersectsFootprint(drive),
                          site.river?.intersectsFootprint(drive,margin:1/m) != true,
                          let roadHeight = asphalt.height(at: edge + z * (0.1/m)) else { continue }
                    var low = site.ground(p), high = low
                    scan: for i in -13...13 {
                        for j in -12...12 {
                            let h = site.ground(p + (x * Float(i) + z * Float(j)) / m)
                            low = min(low,h)
                            high = max(high,h)
                            if high-low > 0.75/m { break scan }
                        }
                    }
                    let top = high + 0.08/m
                    let drop = (top-roadHeight)*m
                    guard high-low <= 0.75/m, low > 0.35/m, abs(drop) < 2.25 else { continue }
                    // Reject ridges in the driveway and curved road edges that
                    // would strand a wheel at the mouth of the approach.
                    let supported = [-2,0,2].allSatisfy { offset in
                        let lip = edge + x*(Float(offset)/m)
                        guard let h = asphalt.height(at:lip + z*(0.2/m)), abs(h-roadHeight) < 0.12/m else { return false }
                        for j in 1...12 {
                            let point = lip - z*(Float(j)/m)
                            if site.ground(point) > roadHeight + (top-roadHeight)*Float(j)/12 { return false }
                        }
                        return true
                    }
                    guard supported else { continue }
                    if let airport {
                        var blocked = false
                        for i in 0...600 {
                            let a = airport.flight(time: ModernAirport.period * Float(i)/600).columns.3
                            if a.y < top + 16/m && simd_distance(P(a.x,a.z),p) < 27/m {
                                blocked = true
                                break
                            }
                        }
                        if blocked { continue }
                    }
                    let frame = translation(SIMD3(p.x,top,p.y)) * rotationY(atan2(z.x,z.y))
                        * scaleMatrix(SIMD3(repeating:1/m))
                    return Self(frame:frame,yard:yard,drive:drive,depth:(top-low)*m+0.12,drop:drop)
                }
            }
        }
        return nil
    }

    func excludes(_ model: simd_float4x4) -> Bool {
        let hull = RiverPlacement.transformed(ModernAirport.animalBounds,by:model)
        return RiverPlacement.rectanglesOverlap(hull,yard) || RiverPlacement.rectanglesOverlap(hull,drive)
    }

    // The pallet rests on two skids on the bed while the empty forks withdraw.
    // Reverse the handoff for the return trip so cargo never teleports.
    static func shuttle(_ time: Float) -> (z: Float, lift: Float, loadZ: Float, loadY: Float) {
        let phase = time - floor(time/16)*16
        let t = min(phase,16-phase)
        func ease(_ a: Float) -> Float {
            let u = min(1,max(0,a))
            return u*u*(3-2*u)
        }
        let forward = 1.35 + 4.75*ease((t-0.5)/4.5)
        let lift = 0.16 + 1.18*ease((t-1)/2) - 0.155*ease(t-5)
        return (forward - 1.72*ease((t-6)/2), lift, forward+1.83, max(lift, t >= 5 ? 1.245 : 0.16))
    }

    // Y-axis unit cylinders pivoted at their base. Both axles rest on the slab.
    func wheels(time: Float) -> [InstanceData] {
        var result: [InstanceData] = []
        let dark = SIMD4<Float>(0.04,0.05,0.055,0), hub = SIMD4<Float>(0.46,0.5,0.5,0)
        func pair(_ base: simd_float4x4, diameter: Float, width: Float) {
            func wheel(_ d: Float, _ w: Float, _ tint: SIMD4<Float>) {
                let model = base * translation(SIMD3(0,-w/2,0)) * scaleMatrix(SIMD3(d,w,d))
                result.append(InstanceData(model:model,color:tint))
            }
            wheel(diameter,width,dark)
            wheel(diameter*0.48,width+0.04,hub)
        }
        for x: Float in [-2.6,-1.45,4.5] {
            for z: Float in [7.6,9.6] {
                pair(frame * translation(SIMD3(x,0.46,z)) * rotationX(.pi/2),diameter:0.92,width:0.46)
            }
        }
        let z = Self.shuttle(time).z
        for x: Float in [-0.62,0.62] {
            for dz: Float in [-0.59,0.59] {
                pair(frame * translation(SIMD3(x,0.31,z+dz)) * rotationZ(.pi/2),diameter:0.62,width:0.32)
            }
        }
        return result
    }

    func instances(time: Float) -> [InstanceData] {
        typealias V = SIMD3<Float>
        let dark = V(0.065,0.085,0.10), steel = V(0.24,0.34,0.39), glass = V(0.11,0.29,0.38)
        let brick = V(0.56,0.22,0.12), cream = V(0.84,0.80,0.65), yellow = V(0.98,0.54,0.04)
        let pale = V(0.55,0.62,0.63), wood = V(0.65,0.41,0.18)
        var result: [InstanceData] = []
        func box(_ x: Float,_ y: Float,_ z: Float,_ w: Float,_ h: Float,_ l: Float,_ c: V,
                 _ pitch: Float = 0) {
            let base = frame * translation(V(x,y,z))
            let model = (pitch == 0 ? base : base * rotationX(pitch)) * scaleMatrix(V(w,h,l))
            result.append(InstanceData(model:model,color:SIMD4(c,0)))
        }
        box(0,-depth/2,0,26,depth,24,V(0.38,0.39,0.38))
        // The road crown can stand almost two metres above the terrain.
        // Sink the ramp base into the ground while keeping its top flush.
        let pitch = atan(drop/12)
        let half = depth/2 + abs(drop)/2
        box(0,-drop/2-half*cos(pitch),18-half*sin(pitch),4.8,2*half,hypot(12,drop),steel,pitch)
        // Clerestory bays, brick end walls and a banded exhaust stack.
        box(0,2.7,-5.9,23,5.4,10.8,brick)
        for row: Float in [-9.5,-5.9,-2.3] {
            for i in 0..<6 {
                let h = Float(i)*0.2 + 0.12
                for x: Float in [-11.4,11.4] {
                    box(x,5.4+h/2,row-1.5+Float(i)*0.6,0.18,h,0.60,brick)
                }
            }
            box(0,5.99,row+1.64,22.96,1.21,0.19,glass)
            box(0,6.05,row,23.6,0.22,3.93,steel,-0.32)
            for i in -5...5 { box(Float(i)*2,5.99,row+1.75,0.09,1.2,0.08,pale) }
        }
        box(-10,8.6,-9,1.46,6,1.46,brick)
        for y: Float in [10,11.35] { box(-10,y,-9,1.5,0.4,1.5,cream) }
        for x: Float in [-8,-4,4,8] {
            box(x,3.2,-0.43,3.2,1.65,0.16,glass)
            box(x,3.2,-0.32,0.09,1.65,0.08,cream)
            box(x,2.36,-0.32,3.3,0.12,0.28,cream)
        }
        box(0,1.95,-0.43,3.8,3.9,0.17,dark)
        for i in 0..<8 { box(0,2.45+Float(i)*0.19,-0.3,3.6,0.16,0.12,pale) }
        box(0,4.2,0.45,5.3,0.18,2,steel)
        for x: Float in [-2,2] { box(x,0.56,-0.05,0.19,1.12,0.19,yellow) }
        for x: Float in [-10,-8,-6,7,9] {
            box(x,0.12,1.2,1.7,0.24,1.45,wood)
            box(x,0.85,1.2,1.54,1.22,1.36,cream)
            for dx: Float in [-0.53,0.53] { box(x+dx,0.85,1.2,0.08,1.24,1.39,steel) }
        }
        // Lorry along the loading line, clear of the driveway.
        for z: Float in [6.8,10.4] { box(1,0.012,z,10,0.024,0.11,cream) }
        box(0,1,8.6,6.8,0.24,2.5,steel)
        box(4.5,1.3,8.6,2.2,1.65,2.45,brick)
        box(4.5,2.43,8.6,2,0.77,2.28,glass)
        box(4.5,2.9,8.6,2.23,0.17,2.46,cream)
        for x: Float in [-2.35,2.35] { box(x,1.74,8.6,1.45,1.24,1.8,wood) }
        for x: Float in [-2.35,2.35] {
            for dx: Float in [-0.42,0.42] { box(x+dx,1.75,8.6,0.09,1.25,1.83,dark) }
        }
        box(5.63,1.35,8.6,0.08,0.62,1.32,dark)
        box(5.64,0.81,8.6,0.16,0.21,2.48,steel)
        for side: Float in [-1,1] {
            box(5.63,1.27,8.6+side*0.92,0.09,0.3,0.36,cream)
            box(4.48,1.86,8.6+side*1.23,1.84,0.13,0.04,cream)
            for x: Float in [3.58,5.42] { box(x,2.44,8.6+side*1.13,0.1,0.79,0.1,brick) }
            for i in 0..<6 { box(side*1.32,0.012,0.8+Float(i),0.09,0.024,0.56,yellow) }
        }
        let (z,lift,loadZ,loadY) = Self.shuttle(time)
        box(0,0.76,z,1.34,0.92,1.82,yellow)
        box(0,1.65,z-0.15,1.13,0.93,1.24,glass)
        box(0,2.18,z-0.15,1.4,0.16,1.54,yellow)
        for side: Float in [-1,1] {
            box(side*0.48,1.35,z+0.98,0.12,2.55,0.13,dark)
            box(side*0.43,lift,z+1.76,0.15,0.09,1.54,steel)
        }
        box(0,0.81,z-0.93,1,0.34,0.06,dark)
        box(0.5,2.35,z-0.47,0.16,0.2,0.16,brick)
        for side: Float in [-1,1] {
            box(side*0.56,1.65,z-0.7,0.1,1,0.1,dark)
            box(side*0.615,loadY-0.04,loadZ,0.13,0.17,1.38,wood)
        }
        box(0,loadY+0.13,loadZ,1.38,0.17,1.38,wood)
        box(0,loadY+0.71,loadZ,1.25,1,1.31,cream)
        for x: Float in [-0.4,0.4] { box(x,loadY+0.71,loadZ,0.07,1.03,1.34,steel) }
        return result
    }
}
