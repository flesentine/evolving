import simd

/// Park reading and a short recreational cycle circuit. Dimensions in metres.
enum ModernLeisure {
    typealias P = SIMD2<Float>
    typealias V = SIMD3<Float>
    static let m = RiverGraph.metresPerUnit
    static let radius: Float = 8
    static let dark = V(0.085,0.09,0.12), denim = V(0.13,0.21,0.33)
    static let skin = V(0.77,0.49,0.31), white = V(0.94,0.89,0.74)
    static let jacket = V(0.08,0.44,0.38), red = V(0.87,0.19,0.07)

    struct Circuit {
        let centre: P
        let outline: [P]
        let paving: ClassicalPaving.MeshData
        let surface: FieldSurface.Mask

        // A full turn every 16 seconds. Fit both wheel contacts to the
        // submitted loop, including the small grade along each chord.
        func frame(_ time: Float) -> simd_float4x4? {
            let t = time.truncatingRemainder(dividingBy:16)*Float.pi/8
            let radial = P(cos(t),sin(t))
            let tangent = P(-radial.y,radial.x)
            let p = centre+radial*(radius/m)
            let offset = tangent*(0.55/m)
            guard let front = surface.height(at:p+offset), let back = surface.height(at:p-offset) else { return nil }
            let slope = atan2((back-front)*m,1.1)
            let base = translation(V(p.x,(front+back)/2,p.y))*rotationY(atan2(tangent.x,tangent.y))
            return base * rotationX(slope) * scaleMatrix(V(repeating:1/m))
        }
    }

    static func plan(layout: ModernNeighbourhood.Layout, towns: [Settlement], site: BronzeLayout.Site,
                     scene: WorldScene) -> Circuit? {
        let parks = layout.parks.map { ($0.outline[0]+$0.outline[2])/2 }
        let candidates = parks + towns.sorted { $0.id < $1.id }.map { P($0.x,$0.z) }
        for distance: Float in [15,26,42,66,85] {
            for point in candidates {
                for j in 0..<12 {
                    let angle = Float(j)*Float.pi/6
                    let centre = point+P(cos(angle),sin(angle))*(distance/m)
                    let area = ModernStreet.rectangle(centre,along:P(1,0),length:19,width:19)
                    guard site.clear(area,margin:0.6/m) else { continue }
                    let heights = BronzeHome.foundationSamples(area).map(site.ground)
                    guard heights.max()! - heights.min()! < 1.1/m else { continue }
                    var patches: [FieldSurface.GroundPatch] = []
                    func radial(_ i: Int) -> P {
                        let t = Float(i%48)*Float.pi/24
                        return P(cos(t),sin(t))
                    }
                    for i in 0..<48 {
                        let a = radial(i), b = radial(i+1)
                        let width: Float = 2.1 // metres
                        let inner = (radius-width/2)/m, outer = (radius+width/2)/m
                        // The road shader expects 0...1 across each trapezoid's parallel edges.
                        let middle = (a+b)/2
                        let vertices = [centre+a*inner,centre+a*outer,centre+b*outer,centre+b*inner]
                        patches.append(.init(outline:vertices,colour:SIMD4(0.48,0.32,0.23,Float(RoadSurface.macadam.rawValue)),
                                             centre:centre+middle*(radius/m),across:simd_normalize(middle),
                                             roadWidthMetres:width*simd_length(middle)))
                    }
                    let mesh = ClassicalPaving.drape(patches,scene:scene,streets:scene.activityStreets)
                    let loop = Circuit(centre:centre,outline:area,paving:mesh,surface:mesh.mask)
                    if (0..<256).allSatisfy({ loop.frame(Float($0)/16) != nil }) { return loop }
                }
            }
        }
        return nil
    }

    struct Figure {
        let root: simd_float4x4
        var parts: [InstanceData] = []
        mutating func box(_ p: V,_ size: V,_ color: V,_ pitch: Float = 0) {
            let model = root * translation(p) * rotationX(pitch) * scaleMatrix(size)
            parts.append(.init(model:model,color:SIMD4(color,0)))
        }
        mutating func bar(_ a: V,_ b: V,_ size: Float,_ color: V) {
            let d = b-a
            let rotation = simd_float4x4(simd_quatf(from:V(0,0,1),to:simd_normalize(d)))
            let model = root * translation((a+b)/2) * rotation * scaleMatrix(V(size,size,simd_length(d)+0.004))
            parts.append(.init(model:model,color:SIMD4(color,0)))
        }
        mutating func face(_ p: V, helmet: Bool) {
            box(p,V(0.22,0.25,0.23),skin)
            box(p+V(0,0.104,0),V(0.25,0.083,0.27),helmet ? white : dark)
            box(p+V(0,-0.025,0.122),V(0.045,0.041,0.04),skin)
            for side: Float in [-1,1] { box(p+V(side*0.052,0.007,0.117),V(0.02,0.021,0.013),dark) }
        }
    }

    static func reader(_ seat: simd_float4x4, time: Float, scene: WorldScene, shoeCentre: Float = 0.51) -> [InstanceData] {
        var f = Figure(root:seat)
        f.box(V(0,0.29,0.04),V(0.4,0.58,0.25),jacket,0.1)
        f.face(V(0,0.68,0.13+0.019*sin(time*1.5)),helmet:false)
        for s: Float in [-1,1] {
            let x = s*0.105
            let foot = seat * SIMD4<Float>(x,0,shoeCentre,1)
            let p = P(foot.x,foot.z)
            let y = ((scene.activityStreets.height(at:p) ?? scene.renderedTerrainHeight(at:p))-seat.columns.3.y)*m
            f.bar(V(x,0.08,0),V(x,0.08,0.44),0.15,denim)
            f.bar(V(x,0.08,0.44),V(x,y+0.085,0.51),0.13,denim)
            f.box(V(x,y+0.05,0.56),V(0.16,0.1,0.26),dark)
            let elbow = V(s*0.26,0.22,0.19), hand = V(s*0.21,0.36,0.46)
            f.bar(V(s*0.215,0.48,0.07),elbow,0.12,jacket)
            f.bar(elbow,hand,0.092,skin)
            f.box(hand,V(0.1,0.1,0.1),skin)
            f.box(V(s*0.108,0.375,0.45),V(0.212,0.028,0.295),white,-0.55)
        }
        // Turn a page across the spine every six seconds.
        let angle = Float.pi*smoothstep(4.5,5.7,time.truncatingRemainder(dividingBy:6))
        let book = seat * translation(V(0,0.394,0.44)) * rotationX(-0.55)
        let leaf = book * rotationZ(angle) * translation(V(0.105,0,0)) * scaleMatrix(V(0.21,0.008,0.28))
        f.parts.append(.init(model:leaf,color:SIMD4(0.99,0.95,0.83,0)))
        return f.parts
    }

    static func cycling(_ loop: Circuit, time: Float) -> [InstanceData] {
        guard let bike = loop.frame(time) else { return [] }
        var f = Figure(root:bike)
        let turn = time.truncatingRemainder(dividingBy:16)*Float.pi/8
        for z: Float in [-0.55,0.55] {
            func rim(_ i: Int) -> V {
                let a = Float(i)*Float.pi/10
                return V(0,0.335-0.32*cos(a),z+0.32*sin(a))
            }
            for i in 0..<20 { f.bar(rim(i),rim(i+1),0.03,dark) }
            // 24 revolutions per lap, with a 1:2 crank-to-wheel ratio.
            for i in 0..<4 {
                let a = turn*24+Float(i)*Float.pi/4
                let spoke = V(0,0.32*sin(a),0.32*cos(a))
                f.bar(V(0,0.335,z)-spoke,V(0,0.335,z)+spoke,0.012,denim)
            }
        }
        let rear = V(0,0.335,-0.55), crank = V(0,0.31,-0.09), seat = V(0,0.9,-0.23)
        let fork = V(0,0.84,0.34), bars = V(0,1.08,0.29)
        for (a,b) in [(rear,crank),(crank,seat),(seat,rear),(seat,fork),(crank,fork),(fork,V(0,0.335,0.55)),(fork,bars)] {
            f.bar(a,b,0.046,red)
        }
        f.box(seat,V(0.18,0.07,0.26),dark)
        f.box(bars,V(0.61,0.043,0.044),dark)
        f.box(V(0,1.21,-0.109),V(0.38,0.55,0.23),red,0.39)
        f.face(V(0,1.58,0.05),helmet:true)
        for s: Float in [-1,1] {
            let hip = V(s*0.11,0.99,-0.22)
            let pedal = crank+V(s*0.155,s*0.162*sin(turn*12),s*0.162*cos(turn*12))
            let ankle = pedal+V(0,0.082,-0.045)
            let delta = ankle-hip
            let bend = sqrt(max(0,0.44*0.44-simd_length_squared(delta)/4))
            let knee = (ankle+hip)/2+simd_normalize(V(0,delta.z,-delta.y))*bend
            f.bar(hip,knee,0.14,denim)
            f.bar(knee,ankle,0.112,denim)
            f.bar(crank,pedal,0.029,dark)
            f.box(pedal+V(0,0.04,0),V(0.13,0.08,0.24),dark)
            let elbow = V(s*0.26,1.19,0.126)
            f.bar(V(s*0.212,1.38,-0.05),elbow,0.116,red)
            f.bar(elbow,bars+V(s*0.24,0,0),0.103,skin)
        }
        return f.parts
    }
}
