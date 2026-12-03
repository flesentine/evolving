import Foundation
import simd

enum ClassicalArenaCheck {
    private static let metres = RiverGraph.metresPerUnit
    private struct Failure: LocalizedError {
        var errorDescription: String?
        init(_ text: String) { errorDescription = text }
    }

    static func run(directory: URL, seed: UInt64, year: Float) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let context = try MetalContext(), terrain = WorldGen.generate(seed: seed)
        func renderer() throws -> Renderer {
            try Renderer(context: context, terrain: terrain,
                colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        }
        let direct = try renderer()
        var sim = Simulation(seed: seed, terrain: terrain)
        sim.advance(to: year)
        direct.updateScene(sim)
        guard let arena = direct.scene.classicalArena,
              let town = sim.settlements.first(where: { $0.id == arena.plan.town }) else {
            print("SUPPRESSED arena, seed \(seed), year \(Int(year))")
            return
        }
        let plan = arena.plan
        let scene = direct.scene
        let banks = arena.banks.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let bankPositions = (0..<arena.banks.vertexCount).map { banks[$0].position }
        let ground = FieldSurface.Mask(mesh: arena.ground)
        let streets = scene.activityStreets
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        guard plan.entrances.count == 2, arena.banks.vertexCount > 2000,
              bankPositions == plan.banks.map(\.position), ground.covers(plan.centre),
              !scene.riverField.intersectsFootprint(plan.outline),
              !scene.riverBankFootprint.intersectsFootprint(plan.outline), !fields.intersectsFootprint(plan.outline)
        else { throw Failure("Arena mesh is incomplete or overlaps a water, bank, or crop footprint") }

        var bankFootprint = FieldSurface.Mask()
        let side = SIMD2(plan.forward.y, -plan.forward.x)
        var maxRise: Float = 0
        var toes = 0
        for i in stride(from: 0, to: bankPositions.count, by: 3) {
            let vertices = (i..<i+3).map { banks[$0] }
            let points = vertices.map { p in SIMD2(p.position.x, p.position.z) }
            if abs(RiverPolygon.area(vertices)) > RiverPolygon.areaEpsilon {
                bankFootprint.insertFootprint(points)
            }
            for p in vertices {
                let terrain = scene.renderedTerrainHeight(at: SIMD2(p.position.x, p.position.z))
                let rise = (p.position.y - terrain) * metres
                guard rise >= -0.051, rise < 1.56, terrain > 0.75 / metres else {
                    throw Failure("Excess bank height or ground support error at submitted vertex")
                }
                if abs(rise + 0.035) < 0.010 { toes += 1 }
                maxRise = max(rise, maxRise)
            }
        }
        guard toes > 180, maxRise > 1.18,
              let front = plan.entrances.first, let rear = plan.entrances.last,
              FieldSurface.Mask(mesh: scene.streetMesh).covers(front.a) else {
            throw Failure("Low bank toes, raised seat banks, or existing street tie are missing")
        }
        for walk in [front, rear] {
            let x = side * (0.65 / metres)
            let lane = [walk.a - x, walk.b - x, walk.b + x, walk.a + x]
            guard !bankFootprint.intersectsFootprint(lane),
                  !fields.intersectsFootprint(lane), !scene.riverField.intersectsFootprint(lane),
                  [Float(-0.60), 0, 0.60].allSatisfy({ width in
                      let offset = side * width / metres
                      return ClassicalPaving.connected(.init(a: walk.a + offset, b: walk.b + offset),
                                                       on: [streets, scene.activityRoads])
                  })
            else { throw Failure("A submitted entrance is blocked, wet or lacks continuous walking support") }
        }
        guard plan.floor.allSatisfy({ ground.covers(plan.centre + ($0 - plan.centre) * 0.95) }),
              !bankFootprint.covers(plan.centre) else { throw Failure("The open arena floor is incomplete") }

        // Use real submitted paving and terrain at the accepted street, but
        // occupy the buildable ground all around that approach.
        let request = ClassicalForum.Request(town: town.id, centre: SIMD2(town.x, town.z),
                                             axis: 0, population: town.population)
        let line = CityBuilder.StreetLine(points: [front.a - side / metres, front.a + side / metres],
                                          width: 1.5 / metres)
        let site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        let c = plan.centre
        let radius: Float = 110 / metres
        var blocked = FieldSurface.Mask()
        blocked.insertFootprint([c + SIMD2(-radius, -radius), c + SIMD2(radius, -radius),
                                 c + SIMD2(radius, radius), c + SIMD2(-radius, radius)])
        guard ClassicalAmphitheatre.place(year: year, seed: seed, towns: [request], lines: [line],
                  scene: scene, site: site, occupied: blocked) == nil,
              [Float(3199), 3500].allSatisfy({ y in
                  ClassicalAmphitheatre.place(year: y, seed: seed, towns: [request], lines: [line],
                    scene: scene, site: site, occupied: FieldSurface.Mask()) == nil
              })
        else { throw Failure("Blocked site or era boundary still receives an arena") }

        let scrub = try renderer()
        var previous = Simulation(seed: seed, terrain: terrain)
        previous.advance(to: year - 1)
        scrub.updateScene(previous)
        previous.advance(to: year)
        scrub.updateScene(previous)
        guard let repeatArena = scrub.scene.classicalArena,
              repeatArena.plan.town == plan.town,
              repeatArena.plan.banks.map(\.position) == bankPositions,
              repeatArena.plan.ground.indices == plan.ground.indices,
              repeatArena.plan.ground.vertices.map(\.position) == plan.ground.vertices.map(\.position)
        else { throw Failure("Arena placement or geometry changed on scrub") }

        let focus = plan.centre
        let street = front.a - plan.forward * (2.5 / metres)
        let shots: [(String, SIMD2<Float>, SIMD2<Float>, Float, Float, Float)] = [
            ("overhead", focus - plan.forward * (4 / metres), focus, 61, 44, 0),
            ("approach", street + side * (4.4 / metres), focus - plan.forward * (8 / metres), 7.4, 52, 0),
            ("rain", street + side * (4.4 / metres), focus - plan.forward * (8 / metres), 7.4, 52, 0.67)
        ]
        for (name, eye, look, rise, fov, rain) in shots {
            let view = RiverReviewView(seed: seed, year: year, hour: 14, season: 0.64, precipitation: rain,
                snow: false, animationTime: 25, eye: [eye.x, scene.renderedTerrainHeight(at: eye) + rise / metres, eye.y],
                target: [look.x, scene.renderedTerrainHeight(at: look) + 0.55 / metres, look.y],
                fov: fov, width: 1440, height: 900, provenance: "CLA-12 \(town.name) \(name)")
            try view.write(to: directory.appendingPathComponent(name + ".json"))
            NeolithicReference.apply(view, to: direct)
            try Snapshot.write(renderer: direct, width: view.width, height: view.height, time: 25,
                to: directory.appendingPathComponent(name + ".png"))
        }
        print(String(format: "PASS %@, seed %llu, year %.0f: %d submitted bank vertices, %.2f m banks, two clear entrances, exact scrub geometry",
                     town.name, seed, year, bankPositions.count, maxRise))
        print("PASS blocked site and era boundaries 3199 and 3500")
    }

}
