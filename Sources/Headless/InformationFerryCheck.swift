import simd

enum InformationFerryCheck {
    static func run(_ renderer: Renderer, time: Float, allowOmission: Bool) throws {
        let actual = renderer.submittedFerry()
        guard let f = renderer.ferry else {
            guard allowOmission, actual.terminals.isEmpty, actual.hull.isEmpty, actual.parts.isEmpty else {
                throw SnapshotError.write("INF-12 missing service or leftover ferry instances")
            }
            print("PASS INF-12 suppressed")
            return
        }
        let scene = renderer.scene
        let m = InformationFerry.m
        let boat = f.sample(time)
        let fixed = f.terminals(scene)
        func match(_ a: [InstanceData], _ b: [InstanceData]) -> Bool {
            a.count == b.count && zip(a,b).allSatisfy { $0.model == $1.model && $0.color == $1.color }
        }
        guard match(actual.terminals, fixed.boxes), match(actual.parts, boat.parts),
              match(actual.hull, [boat.hull]), actual.vertices.count == InformationFerry.hull.count,
              zip(actual.vertices, InformationFerry.hull).allSatisfy({ $0.position == $1.position && $0.normal == $1.normal })
        else { throw SnapshotError.write("INF-12 submitted terminals or boat differ from service") }
        for k in fixed.piles {
            let foot = actual.terminals[k].model * SIMD4<Float>(0,-0.5,0,1)
            guard abs(scene.renderedTerrainHeight(at: SIMD2(foot.x,foot.z))-foot.y)*m < 0.002 else {
                throw SnapshotError.write("INF-12 pile off ground")
            }
        }
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        let paving = FieldSurface.Mask(mesh: scene.classicalPavingMesh)
        var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        if let rail = renderer.modernRail { site.solid.insert(rail.reservation) }
        if let front = renderer.waterfront {
            site.solid.insertFootprint(front.outline)
            site.solid.insertFootprint(front.walk.outline)
        }
        guard f.stops.count == 2, f.clear(site,scene,streets) else {
            throw SnapshotError.write("INF-12 obstructed crossing")
        }
        for stop in f.stops {
            guard site.walkable(stop.walk),
                  InformationGreen.connected(stop.walk, streets: streets, surface: paving),
                  let y = paving.height(at: stop.root), abs(stop.height-y*m) < 0.18 else {
                throw SnapshotError.write("INF-12 broken street access")
            }
        }
        site.solid.insertFootprint(ModernStreet.rectangle(f.point(f.length/2,f.offset), along:f.axis, length:1, width:1))
        guard !f.clear(site,scene,streets) else { throw SnapshotError.write("INF-12 accepted blocked channel") }
        for v in actual.vertices {
            let p = actual.hull[0].model * SIMD4(v.position,1)
            guard v.normal.x.isFinite, abs(v.position.x) <= 6.5, abs(v.position.z) <= 2,
                  v.position.y >= -InformationFerry.draft,
                  (p.y-scene.renderedTerrainHeight(at: SIMD2(p.x,p.z)))*m > 0.25 else {
                throw SnapshotError.write("INF-12 hull outside swept clearance")
            }
        }
        for k in 0...240 {
            let t = f.period*Float(k)/240
            let s = f.sample(t)
            guard s.x >= 0, s.x <= f.length,
                  s.open == 0 || s.x == 0 || s.x == f.length,
                  abs(f.sample(t + f.period).x-s.x) < 0.002 else {
                throw SnapshotError.write("INF-12 unsafe doors or discontinuous travel")
            }
        }
        guard f.sample(0).open == 1, f.sample(0).x == 0,
              f.sample(f.period/2).open == 1, f.sample(f.period/2).x == f.length else {
            throw SnapshotError.write("INF-12 missed berth")
        }
        print("FERRY",f.stops[0].root.x,f.stops[0].root.y,f.out.x,f.out.y,f.length,f.pier)
        print("PASS INF-12",fixed.piles.count,"piles, two connected terminals, period",f.period,"position",boat.x)
    }
}
