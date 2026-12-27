import simd

/// Modern pedestrians use local metres, with the origin under the shoes.
enum ModernPeople {
    typealias P = SIMD2<Float>
    typealias V = SIMD3<Float>
    static let m = RiverGraph.metresPerUnit
    struct Route {
        let a, b: P
        let offset: Float
        let style: Int
        let worker: TownActivity?
        let shopper: Bool
        let ramp: ModernServices?

        func carrying(_ time: Float) -> Bool {
            // Walk from the door to the kerb with a purchase and return empty.
            let half = simd_distance(a,b)*m/1.18+0.8
            return shopper && (time+offset*2*half).truncatingRemainder(dividingBy:2*half) < half
        }

        func pose(_ time: Float) -> TownActivity.Pose {
            if let worker { return worker.sample(time:time) }
            let delta = b-a
            let duration = simd_length(delta)*m/1.18
            let half = duration+0.8
            let t = (time+offset*2*half).truncatingRemainder(dividingBy:2*half)
            let returning = t >= half
            let local = returning ? t-half : t
            let progress = min(1,local/duration)
            let turn = smoothstep(duration,half,local)
            let angle = atan2(delta.x,delta.y) + (returning ? 1+turn : turn)*Float.pi
            let stride = sin(local*Float.pi*max(2,round(duration*2))/duration)
            return .init(position:a+delta*(returning ? 1-progress : progress),facing:angle,
                         stride:local < duration ? stride : 0,reach:0)
        }

        func height(_ p: P,_ scene: WorldScene) -> Float {
            if let ramp {
                let c = ramp.frame.columns.3, z = ramp.frame.columns.2
                let d = simd_dot(p-P(c.x,c.z),P(z.x,z.z))*m*m
                return c.y+ramp.rise*min(1,max(0,(d-8)/ramp.length))/m
            }
            return scene.activityStreets.height(at:p) ?? scene.renderedTerrainHeight(at:p)
        }
    }

    static func plan(layout: ModernNeighbourhood.Layout, services: [ModernServices],
                     activities: [TownActivity], seed: UInt64, scene: WorldScene, publicWalks: [BronzeLayout.Walk] = []) -> [Route] {
        var routes: [Route] = []
        func add(_ a: P,_ b: P, ramp: ModernServices? = nil, worker: TownActivity? = nil, shopper: Bool = false) {
            guard simd_distance(a,b)*m > 1.3 else { return }
            if ramp == nil && worker == nil {
                let path = BronzeLayout.Walk(a:a,b:b)
                guard ClassicalPaving.connected(path,on:[scene.activityStreets]),
                      !scene.riverField.intersectsFootprint(path.outline,margin:0.25/m) else { return }
            }
            var rng = SplitMix64(seed:seed ^ (UInt64(a.x.bitPattern)<<32) ^ UInt64(a.y.bitPattern))
            let style = worker == nil ? Int(rng.nextFloat()*100)%6 : 6
            routes.append(Route(a:a,b:b,offset:rng.nextFloat(),style:shopper ? 3 : style,worker:worker,shopper:shopper,ramp:ramp))
        }
        // Leave room for the stride at the kerb and the doorway.
        for walk in publicWalks {
            guard simd_distance(walk.a,walk.b)*m > 2.75 else { continue }
            let inset = simd_normalize(walk.b-walk.a)*(0.70/m)
            add(walk.a+inset,walk.b-inset)
        }
        for plot in services where plot.kind != .fire {
            func point(_ z: Float) -> P {
                let p = plot.frame * SIMD4<Float>(0,0,z,1)
                return P(p.x,p.z)
            }
            add(point(2.3),point(7+plot.length),ramp:plot)
        }
        for park in layout.parks {
            let centre = (park.outline[0]+park.outline[1])/2
            let axis = simd_normalize(park.outline[3]-park.outline[0])
            add(centre+axis*(0.85/m),centre+axis*(4.9/m))
        }
        for link in layout.links {
            let a = link.walk.a, b = link.walk.b
            guard simd_distance(a,b)*m > (link.shop ? 2.5 : 3.2) else { continue }
            let inset = simd_normalize(b-a)*((link.shop ? 0.55 : 0.85)/m)
            add(a+inset,b-inset,shopper:link.shop)
        }
        for job in activities { add(job.start,job.end,worker:job) }
        return routes
    }

    static func sample(_ route: Route, time: Float, scene: WorldScene, information: Bool = false, into parts: inout [InstanceData]) {
        let pose = route.pose(time), p = pose.position, style = route.style
        let routine = information ? InformationRoutine(route) : nil
        let amount = routine?.amount(time: time, offset: route.offset) ?? 0
        let child = style == 5, work = route.worker != nil
        let stature: Float = child ? 1.28 : 1.63+0.03*Float(style)
        let scale = stature/1.76
        let y = route.height(p,scene)
        let root = translation(V(p.x,y,p.y))*rotationY(pose.facing)*scaleMatrix(V(repeating:scale/m))
        let cream = V(0.89,0.84,0.69), navy = V(0.09,0.15,0.22), dark = V(0.08,0.065,0.05)
        let jacket = information
            ? [V(0.10,0.49,0.63),V(0.20,0.25,0.34),V(0.55,0.22,0.39),V(0.16,0.45,0.35),
               V(0.72,0.28,0.16),V(0.96,0.59,0.10),V(0.94,0.42,0.06)][style]
            : [V(0.72,0.19,0.12),navy,V(0.09,0.45,0.42),V(0.53,0.37,0.23),
                      V(0.42,0.18,0.32),V(0.92,0.58,0.08),V(0.89,0.34,0.05)][style]
        let skin = [V(0.88,0.64,0.46),V(0.60,0.36,0.21),V(0.39,0.22,0.13)][style%3]
        let swing = route.pose(time+0.01).stride - pose.stride
        let trousers = style == 1 ? V(0.48,0.43,0.34) : navy
        func box(_ c: V,_ size: V,_ color: V) {
            let model = root * translation(c) * scaleMatrix(size)
            parts.append(.init(model:model,color:SIMD4(color,0)))
        }
        func limb(_ a: V,_ b: V,_ w: Float,_ color: V) {
            let d = b-a
            var frame = root * translation((a+b)/2) * rotationX(atan2(d.z,d.y))
            if routine != nil && d.x != 0 {
                frame = frame * rotationZ(-atan2(d.x,simd_length(V(0,d.y,d.z))))
            }
            let model = frame
                * scaleMatrix(V(w,simd_length(d)+0.018,w))
            parts.append(.init(model:model,color:SIMD4(color,0)))
        }
        // Hair or cap crown defines height. Shoe centres follow the actual
        // support surface, so the whole character never bobs off the ground.
        let head = routine == .watch && amount > 0
            ? root * translation(V(0,1.46,0)) * rotationX(amount*0.42) * translation(V(0,-1.46,0))
            : root
        func headPart(_ centre: V, _ size: V, _ colour: V) {
            let model = head * translation(centre) * scaleMatrix(size)
            parts.append(.init(model:model,color:SIMD4(colour,0)))
        }
        var arm: (elbow: V, hand: V)?
        headPart(V(0,1.72,0),V(0.25,0.08,0.26),work ? cream : dark)
        headPart(V(0,1.59,0),V(0.225,0.23,0.23),skin)
        headPart(V(0,1.615,-0.096),V(0.247,0.16,0.08),dark)
        headPart(V(0,1.565,0.122),V(0.052,0.048,0.04),skin)
        box(V(0,1.448,0),V(0.15,0.12,0.15),skin)
        box(V(0,1.13,0),V(0.405,0.56,0.247),jacket)
        box(V(0,0.85,0),V(0.35,0.15,0.22),trousers)
        box(V(0,1.18,0.13),V(0.032,0.45,0.018),cream)
        for side: Float in [-1,1] {
            headPart(V(side*0.053,1.61,0.117),V(0.024,0.025,0.014),dark)
            let step = pose.stride*side
            let x = side*0.105
            let z = step*0.235
            let foot = root * SIMD4<Float>(x,0,z,1)
            let sole = information ? root * SIMD4<Float>(x,0,z+0.038,1) : foot
            let ground = (route.height(P(sole.x,sole.z),scene)-y)*m/scale
            // Only the foot travelling forward lifts. Keep the support shoe planted.
            let lift: Float = swing*side > 0 ? 0.072*max(0,1-step*step)*min(1,abs(swing)*24) : 0
            let ankle = V(x,ground+0.095+lift,z)
            let knee = V(x,0.47+0.035*abs(step)+lift*0.65,z*0.5+0.045)
            limb(V(x,0.85,0),knee,0.15,trousers)
            limb(knee,ankle,0.128,trousers)
            let soleHeight: Float = information ? 0.022 : 0
            box(V(x,ground+(0.1+soleHeight)/2+lift,z+0.038),V(0.15,0.1-soleHeight,0.262),dark)
            if information {
                for dz: Float in [-0.01,0.07] {
                    box(V(x,ground+0.103+lift,z+dz),V(0.108,0.006,0.021),cream)
                }
                box(V(x,ground+0.011+lift,z+0.038),V(0.156,0.022,0.27),cream)
            }
            var hand = V(side*0.257,work ? 1.02-0.1*pose.reach : 0.84+abs(step)*0.05,work ? 0.35 : -step*0.2)
            var elbow = V(hand.x,1.09,work ? 0.03 : hand.z*0.5-0.04)
            if let routine, side == routine.side {
                (elbow,hand) = routine.arm(step:step,amount:amount)
                arm = (elbow,hand)
            }
            limb(V(side*0.257,1.33,0),elbow,0.132,jacket)
            limb(elbow,hand,0.116,jacket)
            box(hand,V(0.105,0.119,0.105),skin)
        }
        if work {
            box(V(0,1.22,0),V(0.417,0.074,0.282),cream)
            box(V(0,1.03-0.1*pose.reach,0.35),V(0.43,0.32,0.35),V(0.57,0.36,0.18))
        } else if child || style == 2 {
            box(V(0,1.18,-0.18),V(0.335,0.4,0.16),child ? navy : cream)
            for x: Float in [-0.14,0.14] { box(V(x,1.235,0),V(0.043,0.37,0.27),dark) }
        } else if style == 3 {
            box(V(0,0.894,0),V(0.426,0.27,0.27),jacket)
            box(V(0,1.376,0),V(0.43,0.094,0.28),navy)
        }
        if information {
            if work {
                for x: Float in [-0.13,0.13] { box(V(x,1.29,0.13),V(0.05,0.24,0.025),cream) }
            } else if style == 1 || style == 3 {
                // Contrast lapels over a pale shirt.
                box(V(0,1.29,0.135),V(0.125,0.245,0.024),cream)
                for x: Float in [-0.08,0.08] {
                    box(V(x,1.31,0.15),V(0.048,0.205,0.03),navy)
                }
            } else {
                // Folded hood, drawcords and a front pouch.
                box(V(0,1.39,-0.10),V(0.35,0.17,0.21),jacket*0.77)
                for x: Float in [-0.05,0.05] {
                    box(V(x,1.32,0.137),V(0.014,0.18,0.018),cream)
                }
                box(V(0,0.99,0.14),V(0.29,0.13,0.04),jacket*0.75)
            }
        }
        if route.carrying(time) {
            let hand = V(0.257,0.84+abs(pose.stride)*0.05,-pose.stride*0.2)
            let paper = V(0.84,0.56,0.25)
            box(hand+V(0.045,-0.29,0),V(0.18,0.32,0.32),paper)
            for side: Float in [-1,1] {
                limb(hand,hand+V(0.045,-0.14,side*0.11),0.021,dark)
                box(hand+V(0.045,-0.29,side*0.09),V(0.184,0.32,0.034),cream)
            }
        }
        if work || style == 0 { box(V(0,1.69,0.13),V(0.25,0.035,0.16),work ? cream : jacket) }
        if let routine, let arm {
            routine.props(root:root,elbow:arm.elbow,hand:arm.hand,amount:amount,into:&parts)
        }
    }
}
