import simd

/// One harvested parcel with straight passes and semicircular headland turns.
/// All local dimensions are metres. World XZ is in kilometres.
struct ModernFarm {
    typealias P = SIMD2<Float>
    typealias V = SIMD3<Float>
    static let m = RiverChannel.metresPerUnit
    static let lap: Float = 24 + 12 * .pi
    static let period: Float = 32
    let centre: P
    let outline: [P]
    let soil: ClassicalPaving.MeshData
    let surface: FieldSurface.Mask
    let bales: [P]

    static func plan(_ towns: [Settlement], site: BronzeLayout.Site, scene: WorldScene, airport: ModernAirport?) -> Self? {
        let ordered = towns.sorted { $0.id < $1.id }
        // Prefer flat plots near town. Search more bearings on gentle slopes
        // only when the first pass finds no suitable land.
        for (distance, bearings, relief) in [72,105,145,185].map({ (Float($0),16,Float(0.40)) })
            + [85,120,160,205,250,300,350].map({ (Float($0),48,Float(1.45)) }) {
            for town in ordered {
                for i in 0..<bearings {
                    let a = Float(i)*2*Float.pi/Float(bearings)
                    let c = P(town.x,town.z) + P(cos(a),sin(a))*(distance/m)
                    let plot = ModernStreet.rectangle(c,along:P(0,1),length:32,width:24)
                    guard site.clear(plot,margin:1/m) else { continue }
                    let base = site.ground(c)
                    var level = true
                    for x in stride(from:-12,through:12,by:2) {
                        for z in stride(from:-16,through:16,by:2) {
                            let p = c+P(Float(x),Float(z))/m
                            if !site.dry(p) || abs(site.ground(p)-base)*m > relief { level = false; break }
                        }
                        if !level { break }
                    }
                    guard level else { continue }
                    if let airport, (0...600).contains(where: { i in
                        let a = airport.flight(time:ModernAirport.period*Float(i)/600).columns.3
                        return a.y < base+18/m && simd_distance(P(a.x,a.z),c)*m < 28
                    }) { continue }
                    let strips: [FieldSurface.GroundPatch] = (0..<12).map { row in
                        let p = c+P(Float(2*row-11)/m,0)
                        let colour = row.isMultiple(of:2) ? V(0.74,0.59,0.31) : V(0.66,0.50,0.24)
                        return .init(outline:ModernStreet.rectangle(p,along:P(0,1),length:32,width:2),
                                     colour:SIMD4(colour,0),centre:p,across:P(1,0))
                    }
                    let soil = ClassicalPaving.drape(strips,scene:scene,streets:scene.activityStreets)
                    let mask = soil.mask
                    let bales = [P(-2,-4),P(1,0),P(-2,4),P(10,7),P(10,-6)].map { c+$0/m }
                    guard bales.allSatisfy({ mask.height(at:$0) != nil }) else { continue }
                    let farm = Self(centre:c,outline:plot,soil:soil,surface:mask,bales:bales)
                    if (0..<256).allSatisfy({ farm.pose(Float($0)*period/256) != nil }) { return farm }
                }
            }
        }
        return nil
    }

    func pose(_ time: Float) -> (point:P, heading:Float, height:Float)? {
        let d = time.truncatingRemainder(dividingBy:Self.period)*Self.lap/Self.period
        let half = Self.lap/2
        let s = d.truncatingRemainder(dividingBy:half)
        let side: Float = d < half ? 1 : -1
        let turn = max(0,s-12)/6
        let local = P(6*cos(turn),min(s,12)-6+6*sin(turn))*side
        let point = centre+local/Self.m
        guard let height = surface.height(at:point) else { return nil }
        return (point,(side < 0 ? Float.pi : 0)-turn,height)
    }

    func instances(_ time: Float) -> ([InstanceData],[InstanceData]) {
        guard let pose = pose(time) else { return ([],[]) }
        let m = Self.m
        let frame = translation(V(pose.point.x,pose.height,pose.point.y))*rotationY(pose.heading)
            * scaleMatrix(V(repeating:1/m))
        var tractor = ModernLeisure.Figure(root:frame)
        let red = V(0.75,0.09,0.04), black = V(0.065,0.07,0.08), ivory = V(0.92,0.88,0.74)
        let blue = V(0.12,0.31,0.47)
        tractor.box(V(0,0.77,0),V(1.15,0.51,3.55),black)
        tractor.box(V(0,1.27,0.91),V(1.14,0.82,1.95),red)
        tractor.box(V(0,1.25,1.90),V(0.84,0.57,0.05),black)
        tractor.box(V(0.42,2.02,0.62),V(0.10,1.12,0.10),black)
        for x: Float in [-1,1] {
            tractor.box(V(x*0.48,1.50,1.92),V(0.16,0.17,0.08),ivory)
            tractor.box(V(x*0.88,1.67,-1.05),V(0.66,0.10,1.58),red)
            for z: Float in [-1.53,-0.03] {
                tractor.box(V(x*0.68,1.95,z),V(0.085,1.67,0.085),black)
            }
            tractor.bar(V(x*0.23,1.91,-0.83),V(x*0.21,1.67,-0.26),0.14,blue)
        }
        tractor.box(V(0,2.77,-0.78),V(1.64,0.15,1.91),ivory)
        tractor.box(V(-0.54,2.94,-1.32),V(0.19,0.20,0.19),V(1,0.5,0.04))
        tractor.box(V(0,1.28,-0.94),V(0.64,0.42,0.64),black)
        tractor.box(V(0,1.76,-0.88),V(0.48,0.59,0.32),blue)
        tractor.face(V(0,2.21,-0.85),helmet:false)
        tractor.box(V(0,1.63,-0.23),V(0.53,0.07,0.10),black)

        var rounds: [InstanceData] = []
        func drum(_ base: simd_float4x4,_ width: Float,_ diameter: Float,_ colour: V) {
            // Cylinder mesh starts at Y=0. Rotate its axis onto the axle.
            let model = base*rotationZ(.pi/2)*translation(V(0,-width/2,0))*scaleMatrix(V(diameter,width,diameter))
            rounds.append(.init(model:model,color:SIMD4(colour,0)))
        }
        for axle: Float in [-1.04,1.24] {
            let radius: Float = axle < 0 ? 0.78 : 0.49
            let width: Float = axle < 0 ? 0.48 : 0.34
            for side: Float in [-1,1] {
                let wheel = frame*translation(V(0.89*side,0,axle))
                let p = wheel.columns.3
                guard let h = surface.height(at:P(p.x,p.z)) else { return ([],[]) }
                let centre = wheel*translation(V(0,radius+(h-p.y)*m,0))
                drum(centre,width,2*radius,black)
                drum(centre,width+0.04,radius,ivory)
                drum(centre,width+0.09,0.56*radius,red)
                let spin = time*Self.lap/(Self.period*radius)
                let stud = centre*rotationX(spin)*translation(V(side*(width/2+0.04),radius*0.38,0))
                tractor.parts.append(.init(model:stud*scaleMatrix(V(repeating:0.06)),color:SIMD4(black,0)))
            }
        }
        for p in bales {
            guard let y = surface.height(at:p) else { continue }
            let roll = translation(V(p.x,y,p.y))*scaleMatrix(V(repeating:1/m))*translation(V(0,0.68,0))
            drum(roll,1.45,1.36,V(0.91,0.68,0.26))
            drum(roll,1.47,0.91,V(0.77,0.49,0.17))
            drum(roll,1.49,0.65,V(0.94,0.71,0.31))
            for x: Float in [-0.38,0.38] {
                drum(roll*translation(V(x,0,0)),0.05,1.38,V(0.46,0.34,0.16))
            }
        }
        return (tractor.parts,rounds)
    }
}
