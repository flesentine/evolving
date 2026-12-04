import Foundation
import simd

enum MedievalPeopleCheck {
    private static let metres = RiverGraph.metresPerUnit

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    static func run(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let seed: UInt64 = 1
        let year: Float = 4250
        let terrain = WorldGen.generate(seed: seed)
        let context = try MetalContext()
        func open(scrub: Bool) throws -> Renderer {
            let renderer = try Renderer(context: context, terrain: terrain, colorPixelFormat: .bgra8Unorm_srgb,
                                        depthPixelFormat: .depth32Float)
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
        let scrub = try open(scrub: true)
        let routines = direct.medievalPeople
        print("MED-10 work placements:", routines.map { $0.kind.name })
        guard routines == scrub.medievalPeople else { throw Failure("Placements or phases differ after scrubbing") }
        let scene = direct.scene
        var occupied = FieldSurface.Mask()
        for item in direct.medievalProps { occupied.insertFootprint(item.outline) }
        for worker in routines {
            guard !occupied.intersectsFootprint(worker.clearance),
                  !scene.riverField.intersectsFootprint(worker.clearance),
                  !scene.riverBankFootprint.intersectsFootprint(worker.clearance),
                  !scene.activityRoads.intersectsFootprint(worker.clearance),
                  !scene.activityFields.intersectsFootprint(worker.clearance)
            else { throw Failure("Worker footprint overlaps props, other workers, roads, crops, or water") }
            occupied.insertFootprint(worker.clearance)
            try inspectLoop(worker, scene: scene)
        }

        for kind in MedievalPeople.Kind.allCases {
            guard let worker = routines.first(where: { $0.kind == kind }) else {
                throw Failure("Missing \(kind.name) in seed \(seed), year \(Int(year))")
            }
            let anchor = kind == .carrying ? (worker.start + worker.end) * 0.5
                : worker.start + (worker.end - worker.start) * 0.34
            let forward = simd_normalize(worker.end - worker.start)
            let side = SIMD2(forward.y, -forward.x)
            let eye = anchor + (side * 4.4 + forward * 3.2) / metres
            let grade = max(MedievalPeople.ground(anchor, scene: scene), scene.renderedTerrainHeight(at: eye))
            let origin = kind.period * (1 - worker.phase)
            let active: Float = kind == .sorting ? 0.30 : kind == .sweeping ? 0.24 : 0.21
            var view = RiverReviewView(seed: seed, year: year, hour: 13.6, season: 0.63,
                precipitation: 0, snow: false, animationTime: origin + active * kind.period,
                eye: [eye.x, grade + 2.55 / metres, eye.y], target: [anchor.x, grade + 0.75 / metres, anchor.y],
                fov: 38, width: 1280, height: 800, provenance: "MED-10 \(kind.name)")
            try view.write(to: directory.appendingPathComponent(kind.name + ".json"))
            func capture(_ renderer: Renderer, name: String) throws {
                NeolithicReference.apply(view, to: renderer)
                try Snapshot.write(renderer: renderer, width: view.width, height: view.height,
                                   time: view.animationTime, to: directory.appendingPathComponent(name + ".png"))
            }
            try capture(direct, name: kind.name)
            try capture(scrub, name: kind.name + "-scrub")
            for part in MedievalPeople.Part.allCases {
                let a = direct.submittedMedievalPeople(part), b = scrub.submittedMedievalPeople(part)
                guard !a.isEmpty, a.map(\.model) == b.map(\.model), a.map(\.material) == b.map(\.material)
                else { throw Failure("Missing \(part) or differing submitted poses after scrub") }
            }
            guard direct.submittedMedievalPeople(.shoe).count == 2 * routines.count,
                  direct.submittedMedievalPeople(kind.prop).count == routines.filter({ $0.kind == kind }).count
            else { throw Failure("Submitted foot or prop counts disagree") }
            view.animationTime += kind.period * (kind == .sorting ? 0.36 : 0.49)
            try capture(direct, name: kind.name + "-second")
            print("PASS \(kind.name): matched placement and submitted poses, moving prop and supported feet")
        }
        print("PASS \(routines.count) Medieval work loop clearances")
    }

    private static func inspectLoop(_ worker: MedievalPeople.Routine, scene: WorldScene) throws {
        var positions: [SIMD3<Float>] = []
        for frame in 0...80 {
            let time = worker.kind.period * (1 - worker.phase + Float(frame) / 80)
            var prop: SIMD3<Float>?
            var shoecount = 0
            var supported = true
            MedievalPeople.sample(worker, time: time, scene: scene) { part, model in
                let p = NeolithicPeople.xyz(model.columns.3)
                if part == worker.kind.prop { prop = p }
                if part == .shoe {
                    shoecount += 1
                    let flat = SIMD2(p.x, p.z)
                    let ground = MedievalPeople.ground(flat, scene: scene)
                    supported = supported && ground > 0.35 / metres
                        && p.y >= ground - 0.001 / metres && p.y - ground <= 0.076 / metres
                        && (worker.kind != .carrying || scene.activityStreets.covers(flat))
                }
            }
            guard supported, shoecount == 2, let prop, [prop.x, prop.y, prop.z].allSatisfy(\.isFinite)
            else { throw Failure("Invalid \(worker.kind.name) sample or unsupported foot") }
            positions.append(prop)
        }
        guard simd_distance(positions[0], positions[80]) < 0.004 / metres,
              positions.contains(where: { simd_distance($0, positions[0]) > 0.18 / metres })
        else { throw Failure("\(worker.kind.name) prop fails to move and close its cycle") }
    }
}
