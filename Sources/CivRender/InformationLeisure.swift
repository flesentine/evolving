import simd

/// Bench and cross-path activity. Local dimensions are metres, map positions world units.
struct InformationLeisure {
    typealias P = SIMD2<Float>
    typealias V = SIMD3<Float>
    static let m = RiverGraph.metresPerUnit
    let seat: simd_float4x4
    let centre: P
    let axis: P
    let phase: Float
    let reading: Bool
    let foraging: Bool

    static func plan(_ layout: ModernNeighbourhood.Layout, seed: UInt64, scene: WorldScene) -> [Self] {
        var result = [Self]()
        let paving = scene.activityStreets
        for (garden,seat) in zip(layout.gardens,layout.benches) {
            let q = seat.columns.3
            var rng = SplitMix64(seed:seed ^ (UInt64(q.x.bitPattern)<<32) ^ UInt64(q.z.bitPattern))
            let choice = rng.nextFloat()
            guard choice < 0.3 else { continue }
            let out = simd_normalize(garden.walk.b-garden.walk.a)
            let side = P(-out.y,out.x)
            // Reflect the bench across the pedestrian lane onto the other
            // half of the paved cross path, away from trees and flower beds.
            let offset = simd_dot(garden.walk.b-P(q.x,q.z),side)
            let axis = offset > 0 ? side : -side
            let centre = garden.walk.b + side*offset
            let area = ModernStreet.rectangle(centre,along:axis,length:1.6,width:0.6)
            guard abs(offset)*m > 1.65, paving.coversFootprint(area),
                  !scene.riverField.intersectsFootprint(area,margin:0.25/m) else { continue }
            var supported = true
            for x: Float in [-0.105,0.105] {
                let foot = seat * SIMD4(x,0,0.56,1)
                guard let h = paving.height(at:P(foot.x,foot.z)),
                      (0.43...0.60).contains((q.y-h)*m) else { supported = false; break }
            }
            let reading = supported && choice < 0.21
            let foraging = choice >= 0.09
            guard reading || foraging else { continue }
            result.append(Self(seat:seat,centre:centre,axis:axis,phase:12*rng.nextFloat(),
                               reading:reading,foraging:foraging))
            if result.count == 16 { break }
        }
        return result
    }

    func instances(_ time: Float, scene: WorldScene) -> [InstanceData] {
        let t = time+phase
        var parts = reading ? ModernLeisure.reader(seat,time:t,scene:scene,shoeCentre:0.56) : []
        if foraging { parts += pigeon(t,scene:scene) }
        return parts
    }

    /// Ten alternating steps cover one metre, followed by two pecks and a turn.
    func pigeon(_ time: Float, scene: WorldScene) -> [InstanceData] {
        let m = Self.m
        let t = time.truncatingRemainder(dividingBy:12)
        let local = t.truncatingRemainder(dividingBy:6)
        let travel = min(local/2.5,1)
        let step = travel*10
        let p = centre + axis*((travel-0.5)*(t < 6 ? 1 : -1)/m)
        let angle = atan2(axis.x,axis.y) + Float.pi*((t < 6 ? 0 : 1)+smoothstep(5,6,local))
        guard let ground = scene.activityStreets.height(at:p) else { return [] }
        let root = translation(V(p.x,ground,p.y))*rotationY(angle)*scaleMatrix(V(repeating:1/m))
        var f = ModernLeisure.Figure(root:root)
        let slate = V(0.18,0.22,0.30), feather = V(0.44,0.50,0.59)
        let ink = V(0.05,0.07,0.11), rose = V(0.75,0.25,0.20)
        let peck = max(0,1-min(abs(local-3.25),abs(local-4.45))/0.42)
        let dip = smoothstep(0,1,peck)
        let bob = 0.012*sin(step*2*Float.pi)
        f.box(V(0,0.119,0),V(0.116,0.107,0.196),feather,-0.14+dip*0.38)
        f.box(V(0,0.114+0.036*dip,-0.134),V(0.091,0.029,0.136),slate,0.14+dip*0.34)
        for s: Float in [-1,1] {
            f.box(V(s*0.058,0.132,-0.032),V(0.023,0.071,0.158),slate,-0.12)
            for z: Float in [-0.073,-0.041] {
                f.box(V(s*0.07,0.13,z),V(0.006,0.063,0.013),ink,0.33)
            }
            // A planted foot stays in place while its partner swings past.
            let cycle = (step+(s < 0 ? 1 : 0)).truncatingRemainder(dividingBy:2)
            let z = (cycle < 1 ? 0.05-0.1*cycle : -0.05+0.1*(cycle-1))
            let lift: Float = cycle > 1 ? 0.026*sin((cycle-1)*Float.pi) : 0
            let foot = root * SIMD4(s*0.028,0,z,1)
            guard let h = scene.activityStreets.height(at:P(foot.x,foot.z)) else { return [] }
            let ankle = V(s*0.028,(h-ground)*m+lift+0.006,z)
            f.bar(V(s*0.028,0.09,0),ankle,0.013,rose)
            f.box(ankle,V(0.024,0.012,0.046),rose)
        }
        let tip = root * SIMD4(0,0,0.214,1)
        guard let surface = scene.activityStreets.height(at:P(tip.x,tip.z)) else { return [] }
        let head = V(0,0.218+(0.065+(surface-ground)*m-0.218)*dip,0.088+bob+0.075*dip)
        f.bar(V(0,0.136,0.062),head,0.068,V(0.08,0.38,0.34))
        f.box(head,V(0.079,0.072,0.082),slate,0.42*dip)
        for s: Float in [-1,1] {
            f.box(head+V(s*0.04,0.009,0.013),V(0.007,0.015,0.015),V(1,0.62,0.08))
            f.box(head+V(s*0.044,0.009,0.013),V(0.004,0.008,0.008),ink)
        }
        f.bar(head+V(0,0,0.025),head+V(0,-0.014-0.04*dip,0.051),0.015,ink)
        return f.parts
    }
}
