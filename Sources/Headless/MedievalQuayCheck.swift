import Foundation
import simd

enum MedievalQuayCheck {
    private static let metres = RiverGraph.metresPerUnit

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    static func run(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var framed = false
        for seed: UInt64 in [1, 8, 10] {
            let terrain = WorldGen.generate(seed: seed)
            let context = try MetalContext()
            let renderer = try Renderer(context: context, terrain: terrain,
                colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
            for year: Float in [4250, 4990, 3510] {
                var simulation = Simulation(seed: seed, terrain: terrain)
                simulation.advance(to: year)
                renderer.updateScene(simulation)
                guard let quay = renderer.medievalQuay else {
                    let surveys = simulation.settlements.filter { $0.isAlive && $0.population >= 100 }.flatMap {
                        ClassicalWaterfront.shores(for: $0, scene: renderer.scene)
                    }
                    let accepted = surveys.count { (try? ClassicalWaterfront.survey($0, scene: renderer.scene)) != nil }
                    print("Seed \(seed), year \(Int(year)): no quay; \(accepted) of \(surveys.count) shore proposals passed survey")
                    continue
                }
                try inspect(quay, renderer: renderer)
                let scrub = try Renderer(context: context, terrain: terrain,
                    colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
                var earlier = Simulation(seed: seed, terrain: terrain)
                earlier.advance(to: year - 1)
                scrub.updateScene(earlier)
                earlier.advance(to: year)
                scrub.updateScene(earlier)
                guard let replay = scrub.medievalQuay else { throw Failure("Quay disappeared on scrub") }
                let first = quay.port
                let second = replay.port
                guard first.survey.shore.town == second.survey.shore.town,
                      first.route.a == second.route.a, first.route.b == second.route.b,
                      first.deck.indices == second.deck.indices, first.paving.indices == second.paving.indices,
                      first.deck.vertices.map(\.position) == second.deck.vertices.map(\.position),
                      first.paving.vertices.map(\.position) == second.paving.vertices.map(\.position),
                      quay.coaster.model == replay.coaster.model, quay.storehouse.model == replay.storehouse.model,
                      quay.cargo.map(\.model) == replay.cargo.map(\.model)
                else { throw Failure("Quay layout changed on scrub") }
                let town = simulation.settlements.first { $0.id == first.survey.shore.town }
                print("PASS \(town?.name ?? "quay"), seed \(seed), year \(Int(year)): supported deck and storehouse, three dry lanes, navigable berth, exact replay")
                if !framed {
                    try capture(quay, simulation: simulation, scene: renderer.scene, directory: directory)
                    framed = true
                }
            }
            if framed { break }
        }
        guard framed else { throw Failure("No suitable Medieval town submitted a working quay in the review set") }
    }

    private static func inspect(_ quay: MedievalQuay.Landing, renderer: Renderer) throws {
        let scene = renderer.scene
        let port = quay.port
        guard let mesh = scene.classicalLandingMesh,
              mesh.vertexCount == port.deck.vertices.count, mesh.indexCount == port.deck.indices.count,
              port.piles.count == 6, !quay.cargo.isEmpty else {
            throw Failure("Missing deck, support piles, or staged cargo (deck facets \(port.deck.indices.count / 3), piles \(port.piles.count), cargo \(quay.cargo.count))")
        }
        let buildings = renderer.submittedBuildings()
        guard buildings.contains(where: { $0.path == MedievalQuay.storePath && $0.instance.model == quay.storehouse.model }),
              buildings.contains(where: { $0.path == MedievalQuay.coasterPath && $0.instance.model == quay.coaster.model })
        else { throw Failure("The coaster or storehouse was not submitted") }
        var submitted = CityBuilder.Geometry()
        guard renderer.readSubmittedStaticInstances(into: &submitted) == port.piles.count,
              quay.cargo.allSatisfy({ item in
                  let crate = MedievalProps.quayCrate(item)
                  return buildings.contains { $0.path == MedievalProps.Kind.crate.path && $0.instance.model == crate.model }
              }),
              submitted.boxes.contains(where: { $0.model == quay.mooring.model })
        else { throw Failure("Cargo, mooring, or pile instances did not reach the draw buffers") }

        let dock = FieldSurface.Mask(mesh: mesh)
        let paving = scene.activityStreets
        let dryRoutes = [port.route, port.doorway]
        let join = BronzeLayout.Walk(a: port.route.a, b: port.survey.root + port.survey.shore.outward * (1.5 / metres))
        for walk in dryRoutes + [join] {
            let heading = simd_normalize(walk.b - walk.a)
            let cross = SIMD2(heading.y, -heading.x)
            for shift: Float in [-0.28, 0, 0.28] {
                let offset = cross * (shift / metres)
                guard ClassicalPaving.connected(.init(a: walk.a + offset, b: walk.b + offset),
                    on: [paving, scene.activityRoads, dock]) else {
                    throw Failure("A strip of the dry cargo route is disconnected")
                }
            }
        }
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        for outline in dryRoutes.map(\.outline) + [port.apron, port.store] {
            guard !fields.intersectsFootprint(outline), !scene.riverField.intersectsFootprint(outline),
                  !scene.riverBankFootprint.intersectsFootprint(outline),
                  BronzeHome.foundationSamples(outline).allSatisfy({
                      scene.renderedTerrainHeight(at: $0) > 0.24 / metres
                  }) else { throw Failure("Cargo route or storehouse intersects water, banks, or fields") }
        }
        let foundation = RiverPlacement.transformed(RiverPlacement.unitBoxBounds.map { $0 * SIMD2<Float>(3.96, 3.38) },
                                                    by: quay.storehouse.model)
        let base = quay.storehouse.model.columns.3.y - 2.38 / metres
        guard !paving.intersectsFootprint(port.store),
              BronzeHome.foundationSamples(foundation).allSatisfy({ scene.renderedTerrainHeight(at: $0) >= base })
        else { throw Failure("The dry store foundation floats or obstructs paving") }
        for pile in port.piles {
            let outline = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: pile.model)
            let bottom = pile.model.columns.3.y - pile.model.columns.1.y * 0.5
            guard BronzeHome.foundationSamples(outline).allSatisfy({ scene.renderedTerrainHeight(at: $0) >= bottom })
            else { throw Failure("A pile bottom floats above the seabed") }
        }
        for cargo in quay.cargo {
            let outline = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: cargo.model)
            let bottom = cargo.model.columns.3.y - cargo.model.columns.1.y * 0.5
            guard !dryRoutes.contains(where: { RiverPlacement.rectanglesOverlap($0.outline, outline) }),
                  BronzeHome.foundationSamples(outline).allSatisfy({
                      ClassicalPaving.height($0, in: [paving, dock]).map { $0 + 0.001 / metres >= bottom } == true
                  }) else { throw Failure("A cargo stack floats or blocks access") }
        }

        let ocean = scene.waterMesh
        guard let indexBuffer = ocean.indexBuffer else { throw Failure("No submitted ocean mesh") }
        let indices = indexBuffer.contents().assumingMemoryBound(to: UInt32.self)
        let vertices = ocean.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        var water = FieldSurface.Mask()
        for i in stride(from: 0, to: ocean.indexCount, by: 3) {
            let triangle = (i..<(i + 3)).map { vertices[Int(indices[$0])] }
            if triangle.contains(where: { simd_distance(SIMD2($0.position.x, $0.position.z), port.berth.a) < 48 / metres }) {
                water.insert(triangle)
            }
        }
        let shore = port.survey.shore
        let berth = port.berth.samples(step: 0.65 / metres)
        let hull = RiverPlacement.transformed(RiverPlacement.authoredBounds(MedievalQuay.coasterPath), by: quay.coaster.model)
        for point in berth.flatMap({ p in [Float(-1.05), 0, 1.05].map { p + shore.side * ($0 / metres) } })
            + BronzeHome.foundationSamples(hull) {
            guard water.covers(point), scene.renderedTerrainHeight(at: point) <= RiverGraph.seaLevel - 0.80 / metres,
                  scene.riverField.surface(at: point)?.water == nil else {
                throw Failure("The hull or navigation lane lacks submitted ocean water or depth")
            }
        }
        let lip = port.survey.tip - shore.outward * (0.12 / metres)
        guard dock.covers(lip), water.covers(lip) else { throw Failure("Quay deck does not reach the ocean") }
    }

    private static func capture(_ quay: MedievalQuay.Landing, simulation: Simulation, scene: WorldScene,
                                directory: URL) throws {
        let port = quay.port
        let shore = port.survey.shore
        let midpoint = (port.route.a + port.route.b) * 0.5
        let routeLength = simd_distance(port.route.a, port.route.b) * metres
        try view("landing", shore: shore, target: shore.point, lift: 13, reach: 19,
                 simulation: simulation, scene: scene, directory: directory)
        try view("overhead", shore: shore, target: midpoint, lift: max(38, routeLength * 0.94), reach: 12,
                 simulation: simulation, scene: scene, directory: directory)
        for town in simulation.settlements where town.isAlive && town.population >= 100 {
            for candidate in ClassicalWaterfront.shores(for: town, scene: scene)
                where simd_distance(shore.point, candidate.point) > 65 / metres {
                do { _ = try ClassicalWaterfront.survey(candidate, scene: scene) }
                catch let reason as ClassicalWaterfront.Rejection {
                    guard reason == .exposed else { continue }
                    try view("exposed", shore: candidate, target: candidate.point, lift: 15, reach: 21,
                             simulation: simulation, scene: scene, directory: directory)
                    print("PASS exposed shore rejects the landing in the same world")
                    return
                }
            }
        }
        throw Failure("No exposed rejected site for the comparison")
    }

    private static func view(_ name: String, shore: ClassicalWaterfront.Shore, target: SIMD2<Float>,
                             lift: Float, reach: Float, simulation: Simulation, scene: WorldScene,
                             directory: URL) throws {
        let eye = target + (shore.outward * reach + shore.side * (reach * 0.58)) / metres
        let height = max(0, scene.renderedTerrainHeight(at: eye), scene.renderedTerrainHeight(at: target))
        let view = RiverReviewView(seed: simulation.seed, year: simulation.year, hour: 14.1, season: 0.67,
            precipitation: 0, snow: false, animationTime: 25, eye: [eye.x, height + lift / metres, eye.y],
            target: [target.x, max(0, scene.renderedTerrainHeight(at: target)) + 0.6 / metres, target.y],
            fov: 47, width: 1440, height: 900, provenance: "MED-08 \(name), town \(shore.town)")
        try view.write(to: directory.appendingPathComponent(name + ".json"))
    }
}
