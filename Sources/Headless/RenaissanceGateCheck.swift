import Foundation
import simd

enum RenaissanceGateCheck {
    private static let metres = RiverGraph.metresPerUnit

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    static func run(directory: URL, seed: UInt64, year: Float) throws {
        guard Era.at(year) == .renaissance else { throw Failure("Select a Renaissance year") }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let terrain = WorldGen.generate(seed: seed)
        let context = try MetalContext()
        func renderer() throws -> Renderer {
            try Renderer(context: context, terrain: terrain,
                         colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        }
        var simulation = Simulation(seed: seed, terrain: terrain)
        simulation.advance(to: year)
        let direct = try renderer()
        direct.updateScene(simulation)
        let gates = direct.renaissanceGates
        let links = direct.renaissanceApproaches
        let omitted = simulation.settlements.filter { town in
            town.isAlive && town.population > 260 && !gates.contains { $0.town == town.id }
        }
        print("REN-05 seed \(seed), year \(Int(year)): \(gates.count) gates, \(links.count) paved links, \(omitted.count) omitted towns")
        guard let gate = gates.max(by: {
            $0.wingLengths.reduce(0, +) < $1.wingLengths.reduce(0, +)
        }) else { throw Failure("No Renaissance road accepts a gate in this fixture") }
        let scene = direct.scene
        let civic = FieldSurface.Mask(mesh: scene.classicalPavingMesh)
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        for item in gates {
            try ClassicalGateCheck.inspect(item, renderer: direct)
            let solids = item.boxes.map {
                RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: $0.model)
            }
            guard solids.allSatisfy({ !civic.intersectsFootprint($0) && !fields.intersectsFootprint($0) })
            else { throw Failure("Gate masonry overlaps public paving or fields") }
        }
        print("PASS submitted gates: dry foundations, clear wings, three continuous lanes and 3.3 m headroom")

        let approach = FieldSurface.Mask(mesh: scene.classicalApproachMesh)
        for link in links {
            let roads = scene.activityRoads
            guard let linkedGate = gates.first(where: { $0.town == link.town }),
                  let first = linkedGate.townRoad.dropFirst().first,
                  ClassicalPaving.connected(.init(a: link.walk.a, b: first), on: [roads]),
                  zip(linkedGate.townRoad.dropFirst(), linkedGate.townRoad.dropFirst(2)).allSatisfy({
                      ClassicalPaving.connected(.init(a: $0, b: $1), on: [roads])
                  }) else { throw Failure("Town link \(link.town) does not reach its submitted gate road") }
            let heading = simd_normalize(link.walk.b - link.walk.a)
            let across = SIMD2(-heading.y, heading.x)
            let streets = scene.activityStreets
            for offset: Float in [-0.4, 0, 0.4] {
                let shift = across * (offset / metres)
                let walk = BronzeLayout.Walk(a: link.walk.a + shift, b: link.walk.b + shift)
                guard roads.covers(walk.a), streets.covers(walk.b) || civic.covers(walk.b),
                      ClassicalPaving.connected(walk, on: [roads, streets, civic, approach])
                else { throw Failure("Submitted approach \(link.town) has a step or a paving gap") }
            }
        }
        try suppression(gate, scene: scene)
        print("PASS accepted approach suppressed on steep foundations")

        let scrub = try renderer()
        var earlier = Simulation(seed: seed, terrain: terrain)
        earlier.advance(to: year - 1)
        scrub.updateScene(earlier)
        earlier.advance(to: year)
        scrub.updateScene(earlier)
        guard gates.count == scrub.renaissanceGates.count, zip(gates, scrub.renaissanceGates).allSatisfy({
            $0.town == $1.town && $0.route == $1.route && $0.arch.model == $1.arch.model
                && $0.boxes.map(\.model) == $1.boxes.map(\.model)
        }), links.map(\.outline) == scrub.renaissanceApproaches.map(\.outline) else {
            throw Failure("Gates or approaches changed when scrubbing")
        }
        print("PASS exact gate transforms and approach outlines on direct-open and scrub")

        let displayGate = links.first.flatMap { link in gates.first(where: { $0.town == link.town }) } ?? gate
        let name = simulation.settlements.first { $0.id == displayGate.town }?.name ?? "town"
        print("REVIEW \(name) at \(displayGate.centre)")
        try save("gate", at: displayGate.centre, outward: displayGate.outward, lifted: false,
                 simulation: simulation, scene: scene, directory: directory)
        try save("overhead", at: displayGate.centre, outward: displayGate.outward, lifted: true,
                 simulation: simulation, scene: scene, directory: directory)
        if let link = links.first {
            let towardRoad = simd_normalize(link.walk.a - link.walk.b)
            try save("approach", at: (link.walk.a + link.walk.b) * 0.5, outward: towardRoad,
                     lifted: true, simulation: simulation, scene: scene, directory: directory)
        }
        let segments = RoadBuilder.segments(for: simulation, terrain: scene.terrain)
        for town in omitted {
            guard let segment = segments.first(where: { $0.from == town.id || $0.to == town.id }) else { continue }
            let line = WorldScene.roadPath(segment, field: scene.riverField)
            let ordered = segment.from == town.id ? line : Array(line.reversed())
            let centre = SIMD2(town.x, town.z)
            guard let index = ordered.indices.dropLast().first(where: {
                simd_distance(ordered[$0], centre) > CityBuilder.cityRadius(town.population) * 0.65
            }) else { continue }
            let tangent = ordered[index + 1] - ordered[index]
            guard simd_length(tangent) > 0.4 / metres else { continue }
            try save("omitted", at: ordered[index], outward: simd_normalize(tangent), lifted: true,
                     simulation: simulation, scene: scene, directory: directory)
            print("PASS naturally omitted approach at \(town.name)")
            return
        }
        throw Failure("No naturally omitted gate with an existing approach road for review")
    }

    private static func suppression(_ gate: ClassicalFortification.Gate, scene: WorldScene) throws {
        let ground = scene.renderedTerrainHeight(at:)
        let dry = BronzeLayout.Site(terrain: scene.terrain, river: scene.riverField,
            renderedGround: ground, roads: scene.activityRoads, banks: scene.riverBankFootprint)
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        _ = try ClassicalFortification.gatehouse(town: gate.town, centre: gate.centre, outward: gate.outward,
            roadWidth: gate.roadWidth, route: gate.route, scene: scene, site: dry, fields: fields,
            reserved: FieldSurface.Mask(), era: .renaissance)
        let steep = BronzeLayout.Site(terrain: scene.terrain, river: scene.riverField, renderedGround: {
            ground($0) + abs(simd_dot($0 - gate.centre, gate.outward)) * 2
        }, roads: scene.activityRoads, banks: scene.riverBankFootprint)
        do {
            _ = try ClassicalFortification.gatehouse(town: gate.town, centre: gate.centre, outward: gate.outward,
                roadWidth: gate.roadWidth, route: gate.route, scene: scene, site: steep, fields: fields,
                reserved: FieldSurface.Mask(), era: .renaissance)
            throw Failure("Gate accepted unsupported walls on a steep foundation")
        } catch ClassicalFortification.Rejection.tower { }
    }

    private static func save(_ name: String, at centre: SIMD2<Float>, outward: SIMD2<Float>, lifted: Bool,
                             simulation: Simulation, scene: WorldScene, directory: URL) throws {
        let across = SIMD2(-outward.y, outward.x)
        let eye = centre + (outward * (lifted ? 9 : 24) + across * (lifted ? 7 : 10)) / metres
        let ground = scene.renderedTerrainHeight(at: centre)
        let y = max(ground, scene.renderedTerrainHeight(at: eye)) + (lifted ? 44 : 11) / metres
        let view = RiverReviewView(seed: simulation.seed, year: simulation.year, hour: 13.4, season: 0.61,
            precipitation: 0, snow: false, animationTime: 17.4, eye: [eye.x, y, eye.y],
            target: [centre.x, ground + 2.2 / metres, centre.y], fov: 49, width: 1440, height: 900,
            provenance: "REN-05 \(name)")
        try view.write(to: directory.appendingPathComponent(name + ".json"))
    }
}
