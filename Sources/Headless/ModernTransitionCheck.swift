import Foundation
import simd

enum ModernTransitionCheck {
    static func run(directory: URL, seed: UInt64, information: Bool) throws {
        let ticket = information ? "INF-21" : "MOD-21"
        let boundary = information ? LandmarkPad.observatoryYear : LandmarkPad.towerYear
        let late = boundary - 9, inherited = boundary + 11
        func submitted(_ renderer: Renderer) -> [InstanceData] {
            information ? renderer.submittedObservatory() : renderer.submittedTower()
        }
        func landmark(_ renderer: Renderer) -> LandmarkPad? {
            information ? renderer.observatory : renderer.waterTower
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let terrain = WorldGen.generate(seed: seed)
        let context = try MetalContext()
        let m = LandmarkPad.m
        func make() throws -> Renderer {
            try Renderer(context:context,terrain:terrain,colorPixelFormat:.bgra8Unorm_srgb,depthPixelFormat:.depth32Float)
        }
        let direct = try make()
        var target = Simulation(seed:seed,terrain:terrain)
        target.advance(to:inherited)
        direct.updateScene(target)
        let scrub = try make()
        var sim = Simulation(seed:seed,terrain:terrain)
        sim.advance(to:late)
        scrub.updateScene(sim)
        let early = submitted(scrub)
        sim.advance(to:boundary)
        scrub.updateScene(sim)
        guard let tower = landmark(scrub),
              let town = sim.settlements.first(where: { $0.id == tower.town && $0.isAlive }),
              target.settlements.contains(where: { $0.isAlive && $0.id == town.id && $0.x == town.x && $0.z == town.z }) else {
            throw SnapshotError.write(ticket+" missing landmark or changed settlement")
        }
        let p = tower.centre
        let parts = information ? tower.observatoryParts() : tower.towerParts()
        let expected = parts.0 + parts.1
        func same(_ actual: [InstanceData]) -> Bool {
            actual.count == expected.count && zip(actual,expected).allSatisfy {
                $0.model == $1.model && $0.color == $1.color && $0.material == $1.material
            }
        }
        guard same(early) else { throw SnapshotError.write(ticket+" landmark changed since late view") }
        func check(_ renderer: Renderer, _ label: String) throws {
            let scene = renderer.scene
            guard same(submitted(renderer)), landmark(renderer)?.town == town.id,
                  !scene.activityRoads.intersectsFootprint(tower.outline),
                  !scene.activityStreets.intersectsFootprint(tower.outline),
                  !scene.riverBankFootprint.intersectsFootprint(tower.outline),
                  !scene.riverField.intersectsFootprint(tower.outline,margin:1/m),
                  !FieldSurface.Mask(mesh:scene.fieldMesh).intersectsFootprint(tower.outline) else {
                throw SnapshotError.write(ticket+" missing, changed or obstructed landmark at "+label)
            }
            if information {
                var reserved = [renderer.waterTower?.outline, renderer.relay?.outline,
                                renderer.energy?.outline, renderer.airport?.outline,
                                renderer.airport?.apron].compactMap { $0 }
                reserved += renderer.facilities.map(\.plot)
                let trees = renderer.renderedTreeOrigins()
                let half: Float = 7.55/m // pad plus trunk half-width, metres
                guard !(trees.conifers + trees.broadleaves).contains(where: {
                          abs($0.x-p.x) <= half && abs($0.z-p.y) <= half
                      }), !reserved.contains(where: { RiverPlacement.rectanglesOverlap($0, tower.outline) }),
                      !FieldSurface.Mask(mesh: scene.railMesh).intersectsFootprint(tower.outline) else {
                    throw SnapshotError.write("INF-22 observatory overlaps infrastructure at " + label)
                }
            }
            for i in 0..<48 {
                let angle = Float(i)*Float.pi/24
                let h = scene.renderedTerrainHeight(at:p+SIMD2(cos(angle),sin(angle))*(6.3/m))
                guard h >= tower.level-tower.depth/m && h <= tower.level else {
                    throw SnapshotError.write(ticket+" unsupported footing")
                }
            }
        }
        try check(scrub,"boundary")
        var blocked = BronzeLayout.Site.rendered(in:scrub.scene,roads:scrub.scene.activityRoads,treeOrigins:[])
        blocked.solid.insertFootprint(tower.outline)
        guard !tower.eligible(target.settlements,site:blocked) else { throw SnapshotError.write(ticket+" blocked plot accepted") }
        try check(direct,"direct")
        scrub.updateScene(target)
        try check(scrub,"scrub")
        for (name,year,range,height) in [("late",late,48,24),("boundary",boundary,48,24),
                                        ("inherited",inherited,48,24),("detail",boundary,29,13),("overhead",boundary,6,87)] {
            let outward = simd_normalize(p-SIMD2(town.x,town.z))
            let direction = name == "detail" ? SIMD2<Float>(0.55,0.835) : outward
            let eye = p+direction*Float(range)/m
            let view = RiverReviewView(seed:seed, year:year,hour:14,season:0.67,precipitation:0,
                snow:false,animationTime:4,eye:[eye.x,tower.level+Float(height)/m,eye.y],
                target:[p.x,tower.level+(information ? 5 : 10)/m,p.y],fov:52,width:1440,height:900,
                provenance:ticket+" "+town.name+" "+name)
            try view.write(to:directory.appendingPathComponent(name+".json"))
        }
        print("PASS",ticket,town.name,expected.count,"submitted parts",late,boundary,inherited,"direct and scrub, blocked suppression")
    }
}
