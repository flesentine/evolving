import Foundation
import simd

enum ModernTransitionCheck {
    static func run(directory: URL, seed: UInt64) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let terrain = WorldGen.generate(seed: seed)
        let context = try MetalContext()
        let m = ModernTower.m
        func make() throws -> Renderer {
            try Renderer(context:context,terrain:terrain,colorPixelFormat:.bgra8Unorm_srgb,depthPixelFormat:.depth32Float)
        }
        let direct = try make()
        var target = Simulation(seed:seed,terrain:terrain)
        target.advance(to:8610)
        direct.updateScene(target)
        let scrub = try make()
        var sim = Simulation(seed:seed,terrain:terrain)
        sim.advance(to:8590)
        scrub.updateScene(sim)
        let early = scrub.submittedTower()
        sim.advance(to:ModernTower.boundary)
        scrub.updateScene(sim)
        guard let tower = scrub.waterTower,
              let town = sim.settlements.first(where: { $0.id == tower.town && $0.isAlive }),
              target.settlements.contains(where: { $0.isAlive && $0.id == town.id && $0.x == town.x && $0.z == town.z }) else {
            throw SnapshotError.write("MOD-21 missing tower or changed settlement")
        }
        let p = tower.centre
        let parts = tower.parts()
        let expected = parts.0 + parts.1
        func same(_ actual: [InstanceData]) -> Bool {
            actual.count == expected.count && zip(actual,expected).allSatisfy {
                $0.model == $1.model && $0.color == $1.color && $0.material == $1.material
            }
        }
        guard same(early) else { throw SnapshotError.write("MOD-21 tower changed since 8590") }
        func check(_ renderer: Renderer, _ label: String) throws {
            let scene = renderer.scene
            guard same(renderer.submittedTower()), renderer.waterTower?.town == town.id,
                  !scene.activityRoads.intersectsFootprint(tower.outline),
                  !scene.activityStreets.intersectsFootprint(tower.outline),
                  !scene.riverBankFootprint.intersectsFootprint(tower.outline),
                  !scene.riverField.intersectsFootprint(tower.outline,margin:1/m),
                  !FieldSurface.Mask(mesh:scene.fieldMesh).intersectsFootprint(tower.outline) else {
                throw SnapshotError.write("MOD-21 missing, changed or obstructed tower at "+label)
            }
            for i in 0..<48 {
                let angle = Float(i)*Float.pi/24
                let h = scene.renderedTerrainHeight(at:p+SIMD2(cos(angle),sin(angle))*(6.3/m))
                guard h >= tower.level-tower.depth/m && h <= tower.level else {
                    throw SnapshotError.write("MOD-21 unsupported footing")
                }
            }
        }
        try check(scrub,"8599")
        var blocked = BronzeLayout.Site.rendered(in:scrub.scene,roads:scrub.scene.activityRoads,treeOrigins:[])
        blocked.solid.insertFootprint(tower.outline)
        guard !tower.eligible(target.settlements,site:blocked) else { throw SnapshotError.write("MOD-21 blocked plot accepted") }
        try check(direct,"direct")
        scrub.updateScene(target)
        try check(scrub,"scrub")
        for (name,year,range,height) in [("late",8590,48,24),("boundary",8599,48,24),
                                        ("inherited",8610,48,24),("detail",8599,29,13),("overhead",8599,6,87)] {
            let outward = simd_normalize(p-SIMD2(town.x,town.z))
            let direction = name == "detail" ? SIMD2<Float>(0.55,0.835) : outward
            let eye = p+direction*Float(range)/m
            let view = RiverReviewView(seed:seed, year:Float(year),hour:14,season:0.67,precipitation:0,
                snow:false,animationTime:4,eye:[eye.x,tower.level+Float(height)/m,eye.y],
                target:[p.x,tower.level+10/m,p.y],fov:52,width:1440,height:900,
                provenance:"MOD-21 "+town.name+" "+name)
            try view.write(to:directory.appendingPathComponent(name+".json"))
        }
        print("PASS MOD-21",town.name,expected.count,"submitted parts, 8590/8599/8610, direct and scrub, blocked suppression")
    }
}
