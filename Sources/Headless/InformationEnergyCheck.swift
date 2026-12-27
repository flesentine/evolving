import simd

enum InformationEnergyCheck {
    static let m = InformationEnergy.m
    typealias P = SIMD3<Float>

    static func run(_ renderer: Renderer, time: Float, allowOmission: Bool) throws {
        let actual = renderer.submittedPower()
        guard let farm = renderer.energy else {
            guard allowOmission, actual.isEmpty else { throw SnapshotError.write("INF-15 missing site or stale power batch") }
            print("PASS INF-15 omitted")
            return
        }
        let scene = renderer.scene
        var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        for mesh in [scene.streetMesh, scene.fieldMesh, scene.classicalPavingMesh, scene.railMesh] {
            site.solid.insert(FieldSurface.Mask(mesh:mesh))
        }
        if let relay = renderer.relay { site.solid.insertFootprint(relay.outline) }
        for (path, building) in renderer.submittedBuildings() {
            site.solid.insertFootprint(RiverPlacement.transformed(RiverPlacement.authoredBounds(path), by:building.model))
        }
        let expected = farm.instances(time)
        guard actual.count == expected.count,
              zip(actual,expected).allSatisfy({ $0.model == $1.model && $0.color == $1.color }),
              InformationEnergy.fit(farm.centre, site:site, airport:renderer.airport) != nil,
              !renderer.submittedAirfieldAnimals().contains(where: {
                  RiverPlacement.rectanglesOverlap(farm.outline, RiverPlacement.transformed(ModernAirport.animalBounds,by:$0.model))
              }) else { throw SnapshotError.write("INF-15 obstructed site or submitted batch mismatch") }

        func size(_ part: InstanceData) -> P {
            let b = part.model.columns
            return P(simd_length(b.0),simd_length(b.1),simd_length(b.2))*m
        }
        func matching(_ dimensions: P) -> [InstanceData] {
            actual.filter { simd_distance(size($0),dimensions) < 0.002 }
        }
        let pads = actual.filter { abs(size($0).z-3) < 0.002 }
        let posts = matching(P(0.14,1.3,0.14))
        let panels = matching(P(1.04,0.06,1.21))
        let racks = matching(P(10,0.12,2.6))
        guard pads.count == 3, posts.count == 6, racks.count == 2, panels.count == 36,
              let tower = matching(P(0.65,18,0.65)).first else {
            throw SnapshotError.write("INF-15 incomplete foundations, tower or solar racks")
        }
        for pad in pads {
            let top = (pad.model * SIMD4(0,0.5,0,1)).y
            let bottom = (pad.model * SIMD4(0,-0.5,0,1)).y
            for i in -20...20 {
                for j in -6...6 {
                    let q = pad.model * SIMD4(Float(i)/40,0,Float(j)/12,1)
                    let ground = site.ground(SIMD2(q.x,q.z))
                    guard bottom < ground, ground < top else { throw SnapshotError.write("INF-15 exposed or buried pad") }
                }
            }
        }
        for leg in posts + [tower] {
            let foot = leg.model * SIMD4(0,-0.5,0,1)
            guard pads.contains(where: { pad in
                let q = simd_inverse(pad.model) * foot
                return abs(q.x) < 0.5 && abs(q.z) < 0.5 && abs(q.y-0.5)*size(pad).y < 0.002
            }) else { throw SnapshotError.write("INF-15 unsupported post") }
        }
        for rack in racks {
            let inverse = simd_inverse(rack.model)
            let seated = panels.filter { panel in
                let q = inverse * (panel.model * SIMD4(0,-0.5,0,1))
                return abs(q.x) < 0.5 && abs(q.z) < 0.5 && abs(q.y-0.5)*size(rack).y < 0.002
            }
            guard seated.count == 18 else { throw SnapshotError.write("INF-15 unseated solar modules") }
        }
        if let airport = renderer.airport {
            for k in 0...1200 {
                let plane = airport.flight(time:ModernAirport.period*Float(k)/1200).columns.3
                guard simd_distance(farm.centre,SIMD2(plane.x,plane.z))*m > 18 else {
                    throw SnapshotError.write("INF-15 flight corridor intrusion")
                }
            }
        }
        site.solid.insertFootprint(farm.outline)
        guard InformationEnergy.fit(farm.centre,site:site,airport:renderer.airport) == nil else {
            throw SnapshotError.write("INF-15 occupied ground accepted")
        }
        try checkRotation(farm, scene:scene)
        print("ENERGY",farm.centre.x,farm.rotor.columns.3.y,farm.centre.y)
        print("PASS INF-15",actual.count,"parts, 36 panels, 3 pads, 121 rotor poses")
    }

    static func checkRotation(_ farm: InformationEnergy, scene: WorldScene) throws {
        let start = farm.instances(0)
        let end = farm.instances(InformationEnergy.period)
        let segments = InformationEnergy.segments
        guard start.count == farm.fixed.count+3*segments, zip(start,end).allSatisfy({ $0.model == $1.model }) else {
            throw SnapshotError.write("INF-15 rotation loop mismatch")
        }
        let hub = farm.rotor.columns.3
        let stepLength = 2 * Float(6.6) * sin(Float.pi/120)
        var previous: SIMD4<Float>?
        for step in 0...120 {
            let parts = farm.instances(InformationEnergy.period * Float(step)/120)
            var tips = [SIMD4<Float>]()
            for i in 0..<3 {
                let tip = parts[farm.fixed.count+(i+1)*segments-1].model * SIMD4(0,0.5,0,1)
                guard abs(simd_distance(tip,hub)*m-6.6) < 0.002,
                      abs(tip.z-hub.z)*m < 0.002,
                      (tip.y-scene.renderedTerrainHeight(at:SIMD2(tip.x,tip.z)))*m > 2,
                      tips.allSatisfy({ abs(simd_distance(tip,$0)*m-6.6*sqrt(Float(3))) < 0.002 }) else {
                    throw SnapshotError.write("INF-15 blade span, separation or terrain clearance")
                }
                tips.append(tip)
            }
            if let previous, abs(simd_distance(previous,tips[0])*m-stepLength) > 0.002 {
                throw SnapshotError.write("INF-15 stalled or discontinuous rotor")
            }
            previous = tips[0]
        }
    }
}
