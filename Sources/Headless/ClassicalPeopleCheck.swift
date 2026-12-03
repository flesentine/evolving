import Foundation
import simd

enum ClassicalPeopleCheck {
    private static let metres = RiverGraph.metresPerUnit

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    private static func capture(_ view: RiverReviewView, renderer: Renderer, at url: URL) throws {
        NeolithicReference.apply(view, to: renderer)
        try Snapshot.write(renderer: renderer, width: view.width, height: view.height,
                           time: view.animationTime, to: url)
    }

    static func run(directory: URL, seed: UInt64, year: Float, landing: Bool) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let terrain = WorldGen.generate(seed: seed), context = try MetalContext()
        func makeRenderer() throws -> Renderer {
            try Renderer(context: context, terrain: terrain, colorPixelFormat: .bgra8Unorm_srgb,
                         depthPixelFormat: .depth32Float)
        }
        var simulation = Simulation(seed: seed, terrain: terrain)
        let renderer = try makeRenderer()
        simulation.advance(to: year)
        renderer.updateScene(simulation)
        let scrub = try makeRenderer()
        var earlier = Simulation(seed: seed, terrain: terrain)
        earlier.advance(to: year - 1)
        scrub.updateScene(earlier)
        earlier.advance(to: year)
        scrub.updateScene(earlier)
        let routines = renderer.classicalPeople
        let kinds: [ClassicalPeople.Kind] = landing ? [.carrying] : [.weighing, .pottery]
        guard routines.map(\.kind) == scrub.classicalPeople.map(\.kind),
              routines.map(\.start) == scrub.classicalPeople.map(\.start),
              routines.map(\.end) == scrub.classicalPeople.map(\.end),
              routines.map(\.phase) == scrub.classicalPeople.map(\.phase)
        else { throw Failure("Worker placements or phases changed after scrub") }

        let scene = renderer.scene
        var occupied = FieldSurface.Mask()
        for entry in renderer.classicalEntrances { occupied.insertFootprint(entry.walk.outline) }
        for item in renderer.classicalMarket.flatMap(\.items) { occupied.insertFootprint(item.outline) }
        if let port = renderer.classicalPort { occupied.insertFootprint(port.doorway.outline) }
        for routine in routines {
            guard !occupied.intersectsFootprint(routine.clearance),
                  !scene.riverField.intersectsFootprint(routine.clearance),
                  !scene.riverBankFootprint.intersectsFootprint(routine.clearance),
                  !scene.activityRoads.intersectsFootprint(routine.clearance)
            else { throw Failure("Worker overlaps a doorway, standing prop, road, or wet footprint") }
            occupied.insertFootprint(routine.clearance)
            try inspectMotion(routine, scene: scene)
        }

        for kind in kinds {
            guard let routine = routines.first(where: { $0.kind == kind }) else {
                throw Failure("Missing \(kind.name) in normal placement for seed \(seed), year \(year)")
            }
            let anchor = routine.rest.map { SIMD2($0.x, $0.z) } ?? (routine.start + routine.end) * 0.5
            let shop = renderer.classicalMarket.first { market in
                market.location == .shop && market.items.contains { item in
                    item.kind == .stall && simd_distance(NeolithicPeople.xz(item.instance.model.columns.3), anchor)
                        < 1 / metres
                }
            }
            let forward = shop?.facing ?? renderer.classicalPort?.survey.shore.outward
                ?? simd_normalize(routine.end - routine.start)
            let side = SIMD2(forward.y, -forward.x)
            let lateral: Float = kind == .pottery ? -4.6 : 4.6
            let offset = side * lateral + forward * (landing ? 5.8 : 4.65)
            let eye = anchor + offset / metres
            let grade = max(scene.renderedTerrainHeight(at: anchor), scene.renderedTerrainHeight(at: eye))
            let origin = kind.period * (1 - routine.phase)
            let active: Float = landing ? 0.24 : 0.32
            var view = RiverReviewView(seed: seed, year: year, hour: 14.2, season: 0.67,
                precipitation: 0, snow: false, animationTime: origin + active * kind.period,
                eye: [eye.x, grade + 2.95 / metres, eye.y], target: [anchor.x, grade + 0.83 / metres, anchor.y],
                fov: landing ? 45 : 38, width: 1280, height: 800, provenance: "CLA-10 \(kind.name)")
            try view.write(to: directory.appendingPathComponent(kind.name + ".json"))
            let still = directory.appendingPathComponent(kind.name + ".png")
            let replay = directory.appendingPathComponent(kind.name + "-scrub.png")
            try capture(view, renderer: renderer, at: still)
            try capture(view, renderer: scrub, at: replay)
            for part in ClassicalPeople.Part.allCases {
                let a = renderer.submittedClassicalPeople(part), b = scrub.submittedClassicalPeople(part)
                guard a.map(\.model) == b.map(\.model), a.map(\.material) == b.map(\.material)
                else { throw Failure("\(part) poses differ on scrub") }
            }
            let garment: ClassicalPeople.Part = landing ? .cloak : kind == .weighing ? .flax : .madder
            guard renderer.submittedClassicalPeople(.jar).count == routines.count,
                  renderer.submittedClassicalPeople(.forearm).count == 2 * routines.count,
                  renderer.submittedClassicalPeople(.shoe).count == 2 * routines.count,
                  !renderer.submittedClassicalPeople(garment).isEmpty
            else { throw Failure("Missing submitted body parts, garment, or jar") }

            let clip = directory.appendingPathComponent(kind.name, isDirectory: true)
            try FileManager.default.createDirectory(at: clip, withIntermediateDirectories: true)
            view.width = 560
            view.height = 350
            for i in 0..<Int(kind.period * 10) {
                view.animationTime = origin + Float(i) / 10
                let file = String(format: "%03d.png", i)
                try capture(view, renderer: renderer, at: clip.appendingPathComponent(file))
            }
            print("PASS \(kind.name), seed \(seed), year \(Int(year)): exact submitted pose and prop replay")
        }
        print("PASS \(routines.count) worker clearances and motion loops")
    }

    private static func inspectMotion(_ routine: ClassicalPeople.Routine, scene: WorldScene) throws {
        var jars: [SIMD3<Float>] = []
        for frame in 0...40 {
            let phase = Float(frame) / 40
            let time = routine.kind.period * (1 - routine.phase + phase)
            let motion = routine.motion(phase)
            var jar: SIMD3<Float>?
            var feet: [SIMD3<Float>] = []
            ClassicalPeople.sample(routine, time: time, scene: scene) { part, model in
                if part == .jar { jar = NeolithicPeople.xyz(model.columns.3) }
                if part == .shoe { feet.append(NeolithicPeople.xyz(model.columns.3)) }
            }
            guard let jar, [jar.x, jar.y, jar.z].allSatisfy(\.isFinite), feet.count == 2,
                  scene.riverField.waterLevel(at: motion.point) == nil
            else { throw Failure("Invalid animation sample or wet worker position") }
            for foot in feet {
                let point = SIMD2(foot.x, foot.z)
                let surface = max(scene.renderedTerrainHeight(at: point), scene.activityStreets.height(at: point) ?? 0)
                guard surface > 0, foot.y >= surface - 0.001 / metres, foot.y - surface <= 0.076 / metres,
                      routine.kind != .carrying || scene.activityStreets.covers(point)
                else { throw Failure("Foot left the expected dry support") }
            }
            jars.append(jar)
        }
        guard simd_distance(jars.first!, jars.last!) < 0.004 / metres,
              jars.contains(where: { simd_distance($0, jars[0]) > 0.18 / metres })
        else { throw Failure("Jar loop fails to move and close") }
        if let rest = routine.rest, simd_distance(jars[20], rest) > 0.001 / metres {
            throw Failure("The work prop misses the pan or tabletop at rest")
        }
    }
}
