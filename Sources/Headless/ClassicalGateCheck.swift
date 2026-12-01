import Foundation
import simd

enum ClassicalGateCheck {
    private static let metres = RiverGraph.metresPerUnit

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    private static func inspect(_ gate: ClassicalFortification.Gate, renderer: Renderer) throws {
        let scene = renderer.scene
        let roads = scene.activityRoads
        let streets = scene.activityStreets
        let actual = renderer.submittedGate(gate)
        guard actual.boxes.count == gate.boxes.count, let arch = actual.arch,
              gate.wingLengths.count == 2, gate.wingLengths.allSatisfy({ $0 >= 2 })
        else { throw Failure("Incomplete submitted gate or curtain walls for town \(gate.town)") }

        var obstruction = FieldSurface.Mask()
        for box in actual.boxes {
            let outline = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: box.model)
            guard !roads.intersectsFootprint(outline), !streets.intersectsFootprint(outline),
                  !scene.riverBankFootprint.intersectsFootprint(outline),
                  !scene.riverField.intersectsFootprint(outline)
            else { throw Failure("Gate \(gate.town) obstructs paving or water") }
            obstruction.insertFootprint(outline)
        }
        for box in gate.foundations {
            let outline = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: box.model)
            let bottom = box.model.columns.3.y - box.model.columns.1.y / 2
            let top = box.model.columns.3.y + box.model.columns.1.y / 2
            let grade = BronzeHome.foundationSamples(outline).map(scene.renderedTerrainHeight(at:))
            guard grade.allSatisfy({ bottom <= $0 && top > $0 && $0 > 0.35 / metres })
            else { throw Failure("Unsupported foundation at gate \(gate.town)") }
        }

        let vertices = scene.archMesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let underside = (0..<scene.archMesh.vertexCount).map {
            (arch.model * SIMD4(vertices[$0].position, 1)).y
        }.min() ?? -.infinity
        for (a, b) in zip(gate.route, gate.route.dropFirst()) {
            let direction = simd_normalize(b - a)
            let across = SIMD2(-direction.y, direction.x)
            for offset: Float in [-0.28, 0, 0.28] {
                let lateral = across * offset * gate.roadWidth
                let path = BronzeLayout.Walk(a: a + lateral, b: b + lateral)
                guard ClassicalPaving.connected(path, on: [roads]), path.samples(step: 0.10 / metres).allSatisfy({ p in
                    guard !obstruction.covers(p), let y = roads.height(at: p) else { return false }
                    return underside - y >= 3.3 / metres
                }) else { throw Failure("Gate \(gate.town) has a road gap, obstruction, or low headroom") }
            }
        }
    }

    private static func capture(_ gate: ClassicalFortification.Gate, renderer: Renderer, name: String,
                                year: Float, directory: URL, overhead: Bool) throws {
        let scene = renderer.scene
        let across = SIMD2(-gate.outward.y, gate.outward.x)
        let xz = gate.centre + (gate.outward * (overhead ? 12 : 25) + across * (overhead ? 5 : 11)) / metres
        let ground = scene.renderedTerrainHeight(at: gate.centre)
        let eye = max(scene.renderedTerrainHeight(at: xz), ground) + (overhead ? 53 : 14) / metres
        let view = RiverReviewView(seed: 8, year: year, hour: 14.2, season: 0.67, precipitation: 0,
            snow: false, animationTime: 25, eye: [xz.x, eye, xz.y],
            target: [gate.centre.x, ground + 2.2 / metres, gate.centre.y], fov: 48,
            width: 1440, height: 900, provenance: "CLA-05 \(name) for settlement \(gate.town)")
        try view.write(to: directory.appendingPathComponent(name + ".json"))
        NeolithicReference.apply(view, to: renderer)
        try Snapshot.write(renderer: renderer, width: view.width, height: view.height,
                           time: view.animationTime, to: directory.appendingPathComponent(name + ".png"))
    }

    static func run(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let terrain = WorldGen.generate(seed: 8)
        let context = try MetalContext()
        let renderer = try Renderer(context: context, terrain: terrain,
            colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        let scrub = try Renderer(context: context, terrain: terrain,
            colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        var captured = false
        for year: Float in [2010, 2750, 3490] {
            var direct = Simulation(seed: 8, terrain: terrain)
            direct.advance(to: year)
            renderer.updateScene(direct)
            var earlier = Simulation(seed: 8, terrain: terrain)
            earlier.advance(to: year - 1)
            scrub.updateScene(earlier)
            earlier.advance(to: year)
            scrub.updateScene(earlier)
            let gates = renderer.classicalGates
            guard gates.count == scrub.classicalGates.count, zip(gates, scrub.classicalGates).allSatisfy({
                $0.town == $1.town && $0.arch.model == $1.arch.model && $0.boxes.map(\.model) == $1.boxes.map(\.model)
            }) else { throw Failure("Gate placement differs between direct-open and scrub at \(year)") }
            for gate in gates { try inspect(gate, renderer: renderer) }
            let eligible = direct.settlements.filter { $0.isAlive && $0.population > 300 }
            let omitted = eligible.filter { town in !gates.contains { $0.town == town.id } }
            print("PASS year \(Int(year)): \(gates.count) gates, \(omitted.count) eligible towns with no fitting gate, exact direct-open and scrub")
            if !captured, let gate = gates.max(by: {
                $0.wingLengths.reduce(0, +) < $1.wingLengths.reduce(0, +)
            }) {
                let scene = renderer.scene
                let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
                let roads = scene.activityRoads
                let cliff = BronzeLayout.Site(terrain: terrain, river: scene.riverField, renderedGround: {
                    scene.renderedTerrainHeight(at: $0) + abs(simd_dot($0 - gate.centre, gate.outward)) * 2
                }, roads: roads, banks: scene.riverBankFootprint)
                let dry = BronzeLayout.Site(terrain: terrain, river: scene.riverField,
                    renderedGround: scene.renderedTerrainHeight(at:), roads: roads, banks: scene.riverBankFootprint)
                _ = try ClassicalFortification.gatehouse(town: gate.town, centre: gate.centre,
                    outward: gate.outward, roadWidth: gate.roadWidth, route: gate.route,
                    scene: scene, site: dry, fields: fields, reserved: FieldSurface.Mask())
                do {
                    _ = try ClassicalFortification.gatehouse(town: gate.town, centre: gate.centre,
                        outward: gate.outward, roadWidth: gate.roadWidth, route: gate.route,
                        scene: scene, site: cliff, fields: fields, reserved: FieldSurface.Mask())
                    throw Failure("An approach with a steep cross-section still emits a gate")
                } catch ClassicalFortification.Rejection.tower {
                    // The same road fits on the real terrain. Only the cliff changes.
                }
                let name = direct.settlements.first { $0.id == gate.town }?.name ?? String(gate.town)
                try capture(gate, renderer: renderer, name: "approach", year: year, directory: directory, overhead: false)
                try capture(gate, renderer: renderer, name: "overhead", year: year, directory: directory, overhead: true)
                print("PASS \(name) at year \(Int(year)): dry walls, clear road and headroom; controlled steep approach suppressed")
                captured = true
            }
        }
        guard captured else { throw Failure("No gate was placed in the review set") }
    }
}
