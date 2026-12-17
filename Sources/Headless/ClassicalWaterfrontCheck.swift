import Foundation
import simd

enum ClassicalWaterfrontCheck {
    private static let metres = RiverGraph.metresPerUnit

    static func ticket(_ era: Era) -> String {
        era == .industrial ? "IND-08" : era == .renaissance ? "REN-06" : "CLA-07"
    }

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    private static func inspect(_ port: ClassicalWaterfront.Port, renderer: Renderer, town: Settlement,
                                era: Era) throws {
        let scene = renderer.scene
        let submitted = renderer.submittedWaterfront(port)
        guard let landing = scene.classicalLandingMesh,
              submitted.boxes.count == port.boxes.count, submitted.roof != nil, port.piles.count == 6,
              landing.vertexCount == port.deck.vertices.count
        else { throw Failure("An expected landing, pile, or storehouse part was not submitted") }

        let paving = scene.activityStreets
        let roads = scene.activityRoads
        let dock = FieldSurface.Mask(mesh: landing)
        let root = port.survey.root
        let shore = port.survey.shore
        let landwardDeck = root + shore.outward * (1.5 / metres)
        let join = BronzeLayout.Walk(a: port.route.a, b: landwardDeck)
        let centre = SIMD2(town.x, town.z)
        guard ClassicalPaving.connected(port.route, on: [paving, roads]),
              ClassicalPaving.connected(port.doorway, on: [paving, roads]),
              ClassicalPaving.connected(join, on: [dock, paving]),
              simd_distance(centre, port.route.b) <= CityBuilder.cityRadius(town.population) * 1.22
        else { throw Failure("Submitted landing, dry cargo apron, or storehouse does not reach the town street") }

        let field = scene.riverField
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        for footprint in [port.route.outline, port.doorway.outline, port.apron, port.store] {
            guard BronzeHome.foundationSamples(footprint).allSatisfy({
                scene.renderedTerrainHeight(at: $0) > 0.25 / metres
            }), !field.intersectsFootprint(footprint), !scene.riverBankFootprint.intersectsFootprint(footprint),
                !fields.intersectsFootprint(footprint)
            else { throw Failure("The submitted waterfront places land work on wet ground") }
        }
        if era == .renaissance || era == .industrial {
            guard [port.route, port.doorway, join].allSatisfy({
                RenaissanceSquare.isWalkable($0, on: [paving, roads, dock])
            }) else { throw Failure("A strip of the harbour access is disconnected") }
        }
        guard !paving.intersectsFootprint(port.store) else { throw Failure("Waterfront paving cuts through the storehouse") }
        let base = submitted.boxes[port.piles.count + 2]
        let baseFootprint = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: base.model)
        let bottom = base.model.columns.3.y - base.model.columns.1.y / 2
        guard BronzeHome.foundationSamples(baseFootprint).allSatisfy({
            bottom <= scene.renderedTerrainHeight(at: $0)
        }) else { throw Failure("The storehouse foundation floats") }
        for pile in port.piles {
            let outline = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: pile.model)
            let bottom = pile.model.columns.3.y - pile.model.columns.1.y / 2
            guard BronzeHome.foundationSamples(outline).allSatisfy({
                bottom <= scene.renderedTerrainHeight(at: $0)
            }) else { throw Failure("A submitted pile stops above the seabed") }
        }

        if era == .industrial {
            let crane = IndustrialWharf.crane(port.survey)
            let foot = crane[0].model
            let footXZ = NeolithicPeople.xz(foot.columns.3)
            let support = port.piles.last!.model
            let track = FieldSurface.Mask(mesh: scene.railMesh)
            guard crane.allSatisfy({ piece in submitted.boxes.contains { $0.model == piece.model } }),
                  simd_distance(footXZ, NeolithicPeople.xz(support.columns.3)) < 0.002 / metres,
                  dock.covers(footXZ),
                  foot.columns.3.y - foot.columns.1.y / 2 <= support.columns.3.y + support.columns.1.y / 2,
                  FieldSurface.Mask(mesh: scene.streetMesh).covers(port.route.b),
                  [port.apron, port.route.outline, port.doorway.outline, port.store].allSatisfy({
                      !track.intersectsFootprint($0)
                  }) else { throw Failure("Industrial crane support, rail clearance or street connection failed") }
            print("PASS submitted pile-mounted crane, rail clearance and Industrial street connection")
        }
        let sea = scene.waterMesh
        guard let indexBuffer = sea.indexBuffer else { throw Failure("Missing submitted ocean indices") }
        let indices = indexBuffer.contents().assumingMemoryBound(to: UInt32.self)
        let vertices = sea.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        var ocean = FieldSurface.Mask()
        for i in stride(from: 0, to: sea.indexCount, by: 3) {
            let position = vertices[Int(indices[i])].position
            let distance = simd_distance_squared(SIMD2(position.x, position.z), port.berth.a)
            guard distance < (45 / metres) * (45 / metres) else { continue }
            ocean.insert((0...2).map { vertices[Int(indices[i + $0])] })
        }
        let points = port.berth.samples(step: 0.7 / metres)
        let probes = [Float(-1.05), 0, 1.05].flatMap { offset in
            points.map { $0 + shore.side * (offset / metres) }
        }
        guard probes.allSatisfy({ point in
            ocean.covers(point) && scene.renderedTerrainHeight(at: point) < -0.80 / metres
                && field.surface(at: point)?.water == nil
        }) else { throw Failure("The timber landing lacks a navigable approach through submitted ocean water") }
        let lip = port.survey.tip - shore.outward * (0.12 / metres)
        let nearWater = port.survey.tip + shore.outward * (0.55 / metres)
        guard dock.covers(lip), ocean.covers(lip), ocean.covers(nearWater),
              scene.renderedTerrainHeight(at: lip) < -0.45 / metres,
              scene.renderedTerrainHeight(at: nearWater) < -0.80 / metres
        else { throw Failure("The submitted deck stops before the water edge") }
        print("PASS submitted deck, six grounded piles, dry cargo apron and storehouse, and \(probes.count) berth probes")
    }

    private static func view(seed: UInt64, year: Float, shore: ClassicalWaterfront.Shore, scene: WorldScene,
                             target: SIMD2<Float>, height: Float, reach: Float, name: String) -> RiverReviewView {
        let xz = target + (shore.outward * reach + shore.side * (reach * 0.52)) / metres
        let grade = scene.renderedTerrainHeight(at: target)
        let eye = max(0, grade, scene.renderedTerrainHeight(at: xz)) + height / metres
        return RiverReviewView(seed: seed, year: year, hour: 14.2, season: 0.67,
            precipitation: 0, snow: false, animationTime: 25, eye: [xz.x, eye, xz.y],
            target: [target.x, max(0, grade) + 0.65 / metres, target.y], fov: 48,
            width: 1440, height: 900,
            provenance: "\(ticket(Era.at(year))) \(name), town \(shore.town)")
    }

    private static func capture(_ view: RiverReviewView, name: String, renderer: Renderer, directory: URL) throws {
        try view.write(to: directory.appendingPathComponent(name + ".json"))
        NeolithicReference.apply(view, to: renderer)
        try Snapshot.write(renderer: renderer, width: view.width, height: view.height,
                           time: view.animationTime, to: directory.appendingPathComponent(name + ".png"))
    }

    static func run(directory: URL, seed: UInt64, year: Float) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let context = try MetalContext(), terrain = WorldGen.generate(seed: seed)
        let renderer = try Renderer(context: context, terrain: terrain,
            colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        let scrub = try Renderer(context: context, terrain: terrain,
            colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        var sim = Simulation(seed: seed, terrain: terrain)
        sim.advance(to: year)
        renderer.updateScene(sim)
        func selectedPort(in target: Renderer) -> ClassicalWaterfront.Port? {
            if sim.era == .industrial { return target.industrialWharf }
            return sim.era == .renaissance ? target.renaissancePort : target.classicalPort
        }
        guard let port = selectedPort(in: renderer), let town = sim.settlements.first(where: { $0.id == port.survey.shore.town })
        else {
            let shores = sim.settlements.filter { $0.isAlive && $0.population >= 100 }.flatMap {
                ClassicalWaterfront.shores(for: $0, scene: renderer.scene)
            }
            let surveyed = shores.count { (try? ClassicalWaterfront.survey($0, scene: renderer.scene)) != nil }
            throw Failure("No suitable landing at seed \(seed), year \(Int(year)); \(surveyed) of \(shores.count) shores passed the survey")
        }
        try inspect(port, renderer: renderer, town: town, era: sim.era)

        var fromEarlier = Simulation(seed: seed, terrain: terrain)
        fromEarlier.advance(to: year - 1)
        scrub.updateScene(fromEarlier)
        fromEarlier.advance(to: year)
        scrub.updateScene(fromEarlier)
        guard let other = selectedPort(in: scrub)
        else { throw Failure("The working port disappeared on scrub") }
        let sameDeck = port.deck.indices == other.deck.indices
            && port.deck.vertices.map(\.position) == other.deck.vertices.map(\.position)
        let samePaving = port.paving.indices == other.paving.indices
            && port.paving.vertices.map(\.position) == other.paving.vertices.map(\.position)
        guard sameDeck, samePaving,
              port.survey.shore.town == other.survey.shore.town,
              port.boxes.map(\.model) == other.boxes.map(\.model), port.roof.model == other.roof.model
        else { throw Failure("The working port changed between direct-open and scrub") }

        let shore = port.survey.shore
        let scene = renderer.scene
        let candidates = sim.settlements.filter { $0.isAlive && $0.population >= 100 }.flatMap {
            ClassicalWaterfront.shores(for: $0, scene: scene)
        }
        var rejected: (ClassicalWaterfront.Shore, ClassicalWaterfront.Rejection)?
        var reasons: Set<String> = []
        for candidate in candidates {
            do { _ = try ClassicalWaterfront.survey(candidate, scene: scene) }
            catch let reason as ClassicalWaterfront.Rejection {
                reasons.insert(reason.rawValue)
                if reason == .exposed && rejected == nil && simd_distance(candidate.point, shore.point) > 65 / metres {
                    rejected = (candidate, reason)
                }
            }
        }
        let expectedRejections: Set<String> = ["exposed", "steep", "riverMouth"]
        guard let (invalid, reason) = rejected, reasons.isSuperset(of: expectedRejections)
        else { throw Failure("Missing exposed, steep, or river-mouth rejections in the coast fixture") }
        print("PASS \(town.name), seed \(seed), year \(Int(year)): matched direct-open and scrub")
        print("PASS unsuitable shore rejected: \(reason.rawValue); surveyed reasons \(reasons.sorted().joined(separator: ", "))")
        try capture(view(seed: seed, year: year, shore: shore, scene: scene, target: port.route.a,
                         height: 15, reach: 23, name: "landing"), name: "landing", renderer: renderer, directory: directory)
        let middle = (port.route.a + port.route.b) * 0.5
        let length = simd_distance(port.route.a, port.route.b) * metres
        try capture(view(seed: seed, year: year, shore: shore, scene: scene, target: middle,
                         height: max(42, length * 0.95), reach: 13, name: "overhead"), name: "overhead",
                    renderer: renderer, directory: directory)
        try capture(view(seed: seed, year: year, shore: invalid, scene: scene, target: invalid.point,
                         height: 20, reach: 24, name: "rejected \(reason.rawValue)"), name: "rejected",
                    renderer: renderer, directory: directory)
    }
}
