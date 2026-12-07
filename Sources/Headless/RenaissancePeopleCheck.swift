import Foundation
import simd

enum RenaissancePeopleCheck {
    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    static func run(directory: URL, seed: UInt64, year: Float) throws {
        guard Era.at(year) == .renaissance else { throw Failure("Select a Renaissance year") }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let terrain = WorldGen.generate(seed: seed)
        let context = try MetalContext()
        func open(scrub: Bool) throws -> Renderer {
            let renderer = try Renderer(context: context, terrain: terrain,
                colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
            var simulation = Simulation(seed: seed, terrain: terrain)
            if scrub {
                simulation.advance(to: year - 1)
                renderer.updateScene(simulation)
            }
            simulation.advance(to: year)
            renderer.updateScene(simulation)
            return renderer
        }

        let direct = try open(scrub: false)
        let replay = try open(scrub: true)
        let routines = direct.renaissancePeople
        guard routines == replay.renaissancePeople else { throw Failure("Workers changed on scrub") }
        var obstacles = FieldSurface.Mask()
        for area in (direct.renaissanceTraffic.cart?.swept ?? [])
            + direct.renaissanceProps.filter({ $0.location == .quay }).map(\.outline) {
            obstacles.insertFootprint(area)
        }
        for worker in routines where worker.kind == .carrying {
            let scene = direct.scene
            guard scene.activityStreets.coversFootprint(worker.clearance),
                  !obstacles.intersectsFootprint(worker.clearance),
                  !scene.riverField.intersectsFootprint(worker.clearance),
                  !scene.riverBankFootprint.intersectsFootprint(worker.clearance)
            else { throw Failure("Carrier corridor leaves dry paving or enters the cart or cargo footprint") }
        }
        for kind in [RenaissancePeople.Kind.measuring, .printing, .carrying] {
            guard let worker = routines.first(where: { $0.kind == kind }) else {
                throw Failure("Fixture is missing \(kind.rawValue)")
            }
            let first = try capture(worker, phase: 0.05, suffix: "", seed: seed, year: year,
                                    direct: direct, replay: replay, directory: directory)
            let second = try capture(worker, phase: 0.37, suffix: "-motion", seed: seed, year: year,
                                     direct: direct, replay: replay, directory: directory)
            guard first != second else { throw Failure("\(kind.rawValue) has no animated limb or prop") }
            print("PASS \(kind.rawValue): changed limb or prop transforms, exact submitted direct/scrub parity")
        }
        print("PASS dry paved carrier corridor clear of carts, cargo and river banks")
    }

    private static func capture(_ worker: RenaissancePeople.Routine, phase: Float, suffix: String,
                                seed: UInt64, year: Float, direct: Renderer, replay: Renderer,
                                directory: URL) throws -> [simd_float4x4] {
        let metres = RiverGraph.metresPerUnit
        let carrying = worker.kind == .carrying
        let front = worker.kind == .measuring ? worker.forward : SIMD2(worker.forward.y, -worker.forward.x)
        let across = SIMD2(front.y, -front.x)
        let point = worker.start + worker.forward * (worker.run * 0.5)
        let eye = point + (front * (carrying ? 6 : 6.6) - across * (carrying ? 3 : 1.8)) / metres
        let floor = worker.floor ?? direct.scene.renderedTerrainHeight(at: point)
        let altitude = max(floor, direct.scene.renderedTerrainHeight(at: eye)) + (carrying ? 3 : 2.3) / metres
        let time = (1 + phase - worker.phase) * worker.kind.period
        let label = worker.kind.rawValue + suffix
        let view = RiverReviewView(seed: seed, year: year, hour: 16.2, season: 0.64, precipitation: 0,
            snow: false, animationTime: time, eye: [eye.x, altitude, eye.y],
            target: [point.x, floor + 0.9 / metres, point.y], fov: 37, width: 1440, height: 900,
            provenance: "REN-09 \(label)")
        try view.write(to: directory.appendingPathComponent(label + ".json"))
        for (renderer, name) in [(direct, label), (replay, label + "-scrub")] {
            NeolithicReference.apply(view, to: renderer)
            try Snapshot.write(renderer: renderer, width: view.width, height: view.height, time: time,
                               to: directory.appendingPathComponent(name + ".png"))
        }

        for part in RenaissancePeople.Part.allCases {
            var expected: [InstanceData] = []
            for routine in direct.renaissancePeople {
                RenaissancePeople.sample(routine, time: time, scene: direct.scene) {
                    if $0 == part { expected.append($1) }
                }
            }
            let uploaded = direct.submittedRenaissancePeople(part)
            let scrubbed = replay.submittedRenaissancePeople(part)
            for actual in [uploaded, scrubbed] {
                guard actual.map(\.model) == expected.map(\.model),
                      actual.map(\.color) == expected.map(\.color),
                      actual.map(\.material) == expected.map(\.material)
                else { throw Failure("Submitted \(part) instances differ from the saved pose") }
            }
        }

        let moving: RenaissancePeople.Part
        switch worker.kind {
        case .measuring: moving = .cloth
        case .printing: moving = .sheet
        case .carrying: moving = .bale
        case .gardening: moving = .shoe
        }
        var result: [simd_float4x4] = []
        RenaissancePeople.sample(worker, time: time, scene: direct.scene) { part, instance in
            if part == moving { result.append(instance.model) }
        }
        guard !result.isEmpty else { throw Failure("Missing animated part \(moving)") }
        return result
    }
}
