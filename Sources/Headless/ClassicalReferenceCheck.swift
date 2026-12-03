import Foundation
import simd

enum ClassicalReferenceCheck {
    private typealias Submitted = (path: String, instance: InstanceData)

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    private static func equal(_ a: Submitted, _ b: Submitted) -> Bool {
        a.path == b.path && a.instance.model == b.instance.model
            && a.instance.color == b.instance.color && a.instance.material == b.instance.material
    }

    static func run(continuity: RiverReviewView, directory: URL) throws {
        guard continuity.seed == ClassicalReference.seed, continuity.year == ClassicalReference.year else {
            throw Failure("Expected the Beladale seed 8, year 2010 continuity record")
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let terrain = WorldGen.generate(seed: continuity.seed)
        var simulation = Simulation(seed: continuity.seed, terrain: terrain)
        simulation.advance(to: continuity.year)
        let renderer = try Renderer(context: MetalContext(), terrain: terrain,
            colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        renderer.updateScene(simulation)
        let baseline = renderer.submittedBuildings()
        guard !baseline.contains(where: { ClassicalReference.paths.contains($0.path) }) else {
            throw Failure("Classical review assets leaked into the ordinary scene")
        }
        renderer.showsClassicalReference = true
        renderer.updateScene(simulation)
        guard let stage = renderer.classicalReferenceStage else {
            throw Failure("Beladale has no supported, unobstructed roadside plot for the prototype")
        }
        let prototype = renderer.submittedBuildings()
        let remaining = prototype.filter { !ClassicalReference.paths.contains($0.path) }
        guard baseline.count == remaining.count, zip(baseline, remaining).allSatisfy({ equal($0.0, $0.1) }),
              ClassicalReference.paths.allSatisfy({ path in prototype.count(where: { $0.path == path }) == 1 })
        else { throw Failure("The submitted prototype changed an existing building or is missing assets") }

        guard let shop = prototype.first(where: { $0.path == ClassicalReference.shop }) else {
            throw Failure("Submitted shop mesh is missing")
        }
        let model = shop.instance.model
        let footprint = RiverPlacement.transformed(RiverPlacement.authoredBounds(shop.path), by: model)
        let metres = RiverGraph.metresPerUnit
        let scene = renderer.scene
        guard BronzeHome.foundationSamples(footprint).allSatisfy({ point in
                    let height = scene.renderedTerrainHeight(at: point)
                    return !scene.terrain.isWater(x: point.x, z: point.y)
                        && height <= model.columns.3.y + 0.005 / metres
                        && height >= model.columns.3.y - 1 / metres
              }),
              !scene.riverField.intersectsFootprint(footprint, margin: 1 / metres),
              !scene.activityStreets.intersectsFootprint(footprint),
              !scene.activityRoads.intersectsFootprint(footprint),
              !scene.riverBankFootprint.intersectsFootprint(footprint) else {
            throw Failure("The submitted shop lacks ground contact or intersects a street, bank or wet footprint")
        }

        let views = stage.views(matching: continuity)
        for (name, record) in views {
            try record.write(to: directory.appendingPathComponent(name + ".json"))
        }
        for (pass, staged) in [("before", false), ("after", true)] {
            renderer.showsClassicalReference = staged
            renderer.updateScene(simulation)
            let replay = renderer.submittedBuildings()
            let expectedReplay = staged ? prototype : baseline
            guard replay.count == expectedReplay.count, zip(replay, expectedReplay).allSatisfy({ equal($0.0, $0.1) }) else {
                throw Failure("Classical scene changed on deterministic replay")
            }
            for (name, record) in views {
                NeolithicReference.apply(record, to: renderer)
                try Snapshot.write(renderer: renderer, width: record.width, height: record.height,
                                   time: record.animationTime,
                                   to: directory.appendingPathComponent(name + "-" + pass + ".png"))
                var actual = renderer.lastReviewView
                actual?.provenance = record.provenance
                guard actual == record else { throw Failure("Rendered \(name) camera does not match the saved record") }
            }
        }
        print("PASS Beladale: dry street-front shop and worker, all existing buildings preserved")
        print("PASS five matched views and identical submitted geometry on replay")
    }
}
