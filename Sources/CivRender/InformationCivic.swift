import simd

/// Street-facing public buildings. Local coordinates in metres, map positions in world units.
struct InformationCivic {
    typealias Point = SIMD2<Float>
    typealias P = SIMD3<Float>
    static let m = RiverGraph.metresPerUnit
    enum Kind: CaseIterable { case clinic, library }
    let kind: Kind
    let plot: [Point]
    let walk: BronzeLayout.Walk
    let paving: ClassicalPaving.MeshData
    let boxes: [InstanceData]

    static func plan(_ lines: [CityBuilder.StreetLine], scene: WorldScene,
                     site: inout BronzeLayout.Site, airport: ModernAirport?) -> [Self] {
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        var result = [Self]()
        for line in lines {
            guard let a = line.points.first, let b = line.points.last else { continue }
            guard simd_distance(a,b)*m > 3 else { continue }
            // A public building terminates a street without displacing the shops,
            // planted squares and continuous pavement on its long edges.
            for (start,end) in [(a,b),(b,a)] {
                let out = simd_normalize(end-start)
                let edge = end + out*(ClassicalPaving.streetEndOverlapMetres/m)
                guard !result.contains(where: { simd_distance($0.walk.a,edge)*m < 40 }),
                      let building = fit(Kind.allCases[result.count], edge: edge, out: out,
                                         scene: scene, streets: streets, site: site, airport: airport)
                else { continue }
                site.solid.insertFootprint(building.plot)
                result.append(building)
                if result.count == Kind.allCases.count { return result }
            }
        }
        return result
    }

    static func fit(_ kind: Kind, edge: Point, out: Point, scene: WorldScene,
                    streets: FieldSurface.Mask, site: BronzeLayout.Site, airport: ModernAirport?) -> Self? {
        let side = Point(-out.y,out.x)
        func point(_ x: Float, _ z: Float) -> Point { edge + (side*x + out*z)/m }
        let plot = [point(-6,0.04),point(6,0.04),point(6,12),point(-6,12)]
        let walk = BronzeLayout.Walk(a:point(0,-0.25),b:point(0,3))
        guard streets.covers(walk.a), site.clear(plot,margin:0.6/m) else { return nil }
        if let airport {
            guard !RiverPlacement.rectanglesOverlap(plot,airport.outline),
                  !RiverPlacement.rectanglesOverlap(plot,airport.apron) else { return nil }
            for i in 0...600 {
                let q = airport.flight(time:ModernAirport.period*Float(i)/600).columns.3
                if simd_distance(point(0,6),Point(q.x,q.z))*m < 17 { return nil }
            }
        }
        let patch = ModernNeighbourhood.strip(walk.a,point(0,3.05),side:side,width:2.4,
                                               colour:SIMD3(0.68,0.68,0.62))
        let paving = ClassicalPaving.drape([patch],scene:scene,streets:streets)
        let surface = paving.mask
        guard InformationGreen.connected(walk,streets:streets,surface:surface),
              let floor = surface.height(at:walk.b) else { return nil }
        for x: Float in [-0.8,0,0.8] {
            var previous: Float?
            for i in 0...12 {
                let p = point(x,max(0.02,Float(i)/4))
                guard let h = surface.height(at:p),
                      abs((previous ?? h)-h)*m <= 0.020,
                      i < 12 || abs(h-floor)*m < 0.02 else { return nil }
                previous = h
            }
        }
        for i in -10...10 {
            for j in 0...16 {
                let q = point(Float(i)/2,3+Float(j)/2)
                guard site.dry(q), abs(site.ground(q)-floor)*m < 0.42 else { return nil }
            }
        }
        let centre = point(0,7)
        let frame = translation(P(centre.x,floor,centre.y)) * rotationY(atan2(-out.x,-out.y))
            * scaleMatrix(P(repeating:1/m))
        return Self(kind:kind,plot:plot,walk:walk,paving:paving,boxes:model(kind,frame))
    }

    private static func model(_ kind: Kind, _ frame: simd_float4x4) -> [InstanceData] {
        let clinic = kind == .clinic
        let ivory = P(0.94,0.91,0.81), steel = P(0.09,0.15,0.18), glass = P(0.12,0.34,0.44)
        let accent = clinic ? P(0.015,0.49,0.42) : P(0.73,0.25,0.095)
        let wall = clinic ? ivory : P(0.54,0.20,0.11)
        var parts = [InstanceData]()
        func box(_ x: Float, _ y: Float, _ z: Float, _ w: Float, _ h: Float, _ d: Float,
                 _ colour: P, angle: Float = 0, light: Float = 0) {
            let model = frame * translation(P(x,y,z)) * rotationZ(angle) * scaleMatrix(P(w,h,d))
            parts.append(InstanceData(model:model,color:SIMD4(colour,light)))
        }
        box(0,-0.25,0,10,0.5,8,steel)
        box(0,1.9,0,10,3.8,8,wall)
        box(0,3.9,0,10.5,0.2,8.5,steel)
        box(0,3.68,0,10.15,0.22,8.15,accent)
        // Double doors, cantilevered canopy and sheltered threshold.
        box(0,1.25,4.04,2.3,2.5,0.09,steel)
        for s: Float in [-1,1] {
            box(s*0.51,1.2,4.10,0.96,2.36,0.05,glass)
            box(s*0.13,1,4.15,0.055,0.62,0.07,ivory)
            for j in -2...2 {
                box(s*5.02,1.72,Float(j)*1.42,0.07,1.65,1.18,glass)
            }
            box(s*3.12,1.55,4.03,3.16,2.1,0.09,steel)
            for j in -1...1 {
                box(s*3.12+Float(j),1.55,4.10,0.93,1.94,0.07,glass)
            }
            box(s*3.12,0.51,4.13,3.30,0.14,0.3,ivory)
        }
        box(0,2.62,4.85,4.2,0.2,1.85,accent)
        box(0,2.50,5.4,3,0.045,0.09,ivory,light:0.35)
        if clinic {
            box(0,4.44,-1,4,0.88,3,ivory)
            box(0,4.92,-1,4.2,0.14,3.2,steel)
            box(0,3.55,4.24,1.64,1.64,0.22,ivory)
            box(0,3.55,4.38,1.27,0.40,0.08,accent)
            box(0,3.55,4.39,0.40,1.27,0.09,accent)
        } else {
            // Raised reading room with timber sun fins and an open-book emblem.
            box(0,5.32,-0.5,8.8,2.64,6.6,wall)
            box(0,5.39,2.83,8.4,1.98,0.08,glass)
            for i in -6...6 { box(Float(i)*0.66,5.32,3,0.13,2.64,0.44,P(0.87,0.54,0.23)) }
            box(0,6.76,-0.5,9.5,0.24,7.5,steel)
            box(0,3.38,4.22,2.4,1.26,0.18,steel)
            for s: Float in [-1,1] {
                box(s*0.46,3.44,4.35,0.84,0.62,0.06,ivory,angle:s*0.22)
                box(s*0.48,3.01,4.35,0.96,0.075,0.06,accent,angle:s*0.22)
            }
        }
        return parts
    }
}
