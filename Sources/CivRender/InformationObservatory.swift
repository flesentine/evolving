import simd

extension LandmarkPad {
    /// Survey the source woodland once. Population changes can shift
    /// later tree instances, so a retained pad also reserves its own clearing.
    static func surveyObservatory(_ boundary: Simulation, scene: WorldScene) -> Self? {
        let terrain = scene.terrain
        let trees = CityBuilder.trees(terrain: terrain, settlements: boundary.settlements,
                                      seed: boundary.seed, riverField: scene.riverField)
        let origins = (trees.conifers + trees.broadleaves).map { $0.model.columns.3 }
        var site = BronzeLayout.Site.rendered(in: scene, roads: FieldSurface.Mask(), treeOrigins: origins)
        // Allow for the Near Future railway (4.5 m offset, 1.8 m half-width)
        // and roadside furniture on both sides, including corners.
        let corridor: Float = 14 // metres
        for road in RoadBuilder.segments(for: boundary, terrain: terrain) {
            for (a,b) in zip(road.points,road.points.dropFirst()) {
                let length = simd_distance(a,b)
                guard length > 0 else { continue }
                site.solid.insertFootprint(ModernStreet.rectangle((a+b)/2, along:(b-a)/length,
                    length:length*m + corridor, width:corridor))
            }
        }
        return plan(boundary.settlements.filter { $0.isAlive }, site:site, airport:nil, era:.information)
    }

    /// Split aluminium dome on a blue drum. Local lengths are metres.
    func observatoryParts() -> ([InstanceData],[InstanceData]) {
        let base = translation(V(centre.x,level,centre.y))*scaleMatrix(V(repeating:1/Self.m))
        var panels = [InstanceData](), drums = [InstanceData]()
        let blue = V(0.105,0.105,0.39), ink = V(0.04,0.04,0.075)
        let silver = V(0.90,0.89,0.92), copper = V(0.92,0.37,0.10)
        func box(_ frame: simd_float4x4, _ p: V, _ size: V, _ colour: V) {
            panels.append(.init(model:frame * translation(p) * scaleMatrix(size),color:SIMD4(colour,0)))
        }
        func drum(_ frame: simd_float4x4, _ y: Float, _ h: Float, _ d: Float, _ colour: V) {
            let model = frame * translation(V(0,y,0)) * scaleMatrix(V(d,h,d))
            drums.append(.init(model:model,color:SIMD4(colour,0)))
        }
        drum(base,-depth,depth,12.6,V(0.48,0.48,0.51))
        drum(base,0,5.2,9.8,blue)
        drum(base,0,0.38,10.1,ink)
        drum(base,4.55,0.24,10,copper)
        drum(base,4.96,0.34,10.5,ink)
        for i in 1..<16 {
            let wall = base * rotationY(Float(i) * .pi/8)
            box(wall,V(0,3.5,4.86),V(1.18,0.88,0.14),silver)
            box(wall,V(0,3.5,4.95),V(1,0.69,0.08),ink)
        }
        box(base,V(0,1.35,4.98),V(2.25,2.7,0.36),silver)
        box(base,V(0,1.22,5.18),V(1.86,2.44,0.08),ink)
        box(base,V(0,2.72,5.42),V(2.6,0.16,1.1),copper)

        // Chords around the east-west axis leave a 2 m meridian slot.
        let pivot = base * translation(V(0,5.3,0))
        let step = Float.pi/14
        for side: Float in [-1,1] {
            for i in 0..<7 {
                let x = 1 + (Float(i)+0.5)*0.57
                // Each course reaches the next smaller chord so side views
                // cannot see daylight through the steps of the shell.
                let r = sqrt(25-x*x)
                let inner = max(0,25-(x+0.57)*(x+0.57)).squareRoot()
                let thickness = r-inner+0.12
                for j in 0..<14 {
                    let angle = (Float(j)+0.5)*step - .pi/2
                    let frame = pivot * rotationX(angle)
                    let colour = i == 0 ? V(0.51,0.51,0.67) : silver
                    box(frame,V(side*x,r*cos(step/2)-thickness/2+0.06,0),V(0.58,thickness,2*r*sin(step/2)+0.04),colour)
                }
            }
        }
        let telescope = pivot * rotationX(0.87)
        drum(telescope,0,6.5,1.38,ink)
        drum(telescope,5.3,0.92,1.58,silver)
        drum(telescope,6.22,0.23,1.62,copper)
        drum(telescope,6.5,0.04,1.15,V(0.16,0.16,0.72))
        return (panels,drums)
    }
}
