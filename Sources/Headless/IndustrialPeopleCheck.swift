import Foundation
import simd

enum IndustrialPeopleCheck {
    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }
    typealias Part = IndustrialPeople.Part
    static let metres = IndustrialPeople.metres

    static func run(directory: URL, seed: UInt64, year: Float) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let terrain = WorldGen.generate(seed: seed)
        let context = try MetalContext()
        func open(scrub: Bool) throws -> Renderer {
            let renderer = try Renderer(context: context, terrain: terrain,
                colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
            var sim = Simulation(seed: seed, terrain: terrain)
            if scrub {
                sim.advance(to: year - 1)
                renderer.updateScene(sim)
            }
            sim.advance(to: year)
            renderer.updateScene(sim)
            return renderer
        }
        let direct = try open(scrub: false)
        let replay = try open(scrub: true)
        let workers = direct.industrialPeople
        print("IND-09 routes: \(workers.map { $0.kind.load.rawValue })")
        guard workers == replay.industrialPeople else { throw Failure("IND-09 routes changed on scrub: \(replay.industrialPeople.map { $0.kind.load.rawValue })") }
        let scene = direct.scene
        var occupied = FieldSurface.Mask(mesh: scene.railMesh)
        occupied.insert(FieldSurface.Mask(mesh: scene.fieldMesh))
        for area in direct.submittedStructureFootprints() { occupied.insertFootprint(area) }
        for building in direct.submittedBuildings() {
            occupied.insertFootprint(RiverPlacement.transformed(RiverPlacement.authoredBounds(building.path),
                                                                by: building.instance.model))
        }
        for worker in workers {
            guard scene.activityStreets.coversFootprint(worker.clearance),
                  !occupied.intersectsFootprint(worker.clearance),
                  !scene.riverField.intersectsFootprint(worker.clearance),
                  !scene.riverBankFootprint.intersectsFootprint(worker.clearance) else {
                throw Failure("IND-09 \(worker.kind) lane: paved=\(scene.activityStreets.coversFootprint(worker.clearance)), occupied=\(occupied.intersectsFootprint(worker.clearance)), wet=\(scene.riverField.intersectsFootprint(worker.clearance)), bank=\(scene.riverBankFootprint.intersectsFootprint(worker.clearance))")
            }
            occupied.insertFootprint(worker.clearance)
            try sweep(worker, scene: scene)
            print("PASS \(worker.kind) full cycle from \(worker.start) along \(worker.forward)")
        }
        for kind in IndustrialPeople.Kind.allCases {
            guard let worker = workers.first(where: { $0.kind == kind }) else {
                throw Failure("IND-09 missing \(kind) fixture")
            }
            let side = SIMD2(worker.forward.y, -worker.forward.x)
            let target = worker.start + worker.forward * ((worker.run + kind.offset) * 0.5 / metres)
            let eye = target + (side * 7.4 + worker.forward * 2.4) / metres
            let y = MedievalPeople.ground(target, scene: scene)
            let altitude = max(y, scene.renderedTerrainHeight(at: eye)) + 3.75 / metres
            var first: simd_float4x4?
            for phase: Float in [0.14, 0.29] {
                let time = (1 + phase - worker.phase) * kind.period
                let name = kind.load.rawValue + (first == nil ? "" : "-motion")
                let view = RiverReviewView(seed: seed, year: year, hour: 14.2, season: 0.67,
                    precipitation: 0, snow: false, animationTime: time, eye: [eye.x, altitude, eye.y],
                    target: [target.x, y + 0.77 / metres, target.y], fov: 24, width: 1440, height: 900,
                    provenance: "IND-09 \(name)")
                try view.write(to: directory.appendingPathComponent(name + ".json"))
                for (renderer, label) in [(direct, name), (replay, name + "-scrub")] {
                    NeolithicReference.apply(view, to: renderer)
                    try Snapshot.write(renderer: renderer, width: view.width, height: view.height, time: time,
                                       to: directory.appendingPathComponent(label + ".png"))
                }
                var expected: [Part: [InstanceData]] = [:]
                for routine in workers {
                    IndustrialPeople.sample(routine, time: time, scene: scene) { part, instance in
                        expected[part, default: []].append(instance)
                    }
                }
                for part in Part.allCases {
                    let poses = expected[part, default: []].map(\.model)
                    guard !poses.isEmpty, direct.submittedIndustrialPeople(part).map(\.model) == poses,
                          replay.submittedIndustrialPeople(part).map(\.model) == poses else {
                        throw Failure("IND-09 submitted \(part) mismatch")
                    }
                }
                let pose = direct.submittedIndustrialPeople(kind.load)[0].model
                guard first != pose else { throw Failure("IND-09 static \(kind)") }
                first = pose
            }
            print("PASS IND-09 \(kind) motion, submitted direct/scrub parity and dry route")
        }
    }

    static func sweep(_ worker: IndustrialPeople.Routine, scene: WorldScene) throws {
        // The clearance is a rectangle. Mask.height expects submitted triangles.
        let origin = worker.clearance[0]
        let along = worker.clearance[1] - origin
        let across = worker.clearance[3] - origin
        let vertices = Dictionary(uniqueKeysWithValues: Part.allCases.map { part in
            (part, RiverPlacement.authoredVertices(part.path).map(\.position))
        })
        for step in 0...100 {
            let time = (1 + Float(step) / 100 - worker.phase) * worker.kind.period
            var poses: [(Part, simd_float4x4)] = []
            IndustrialPeople.sample(worker, time: time, scene: scene) { poses.append(($0, $1.model)) }
            for (part, model) in poses {
                let p = NeolithicPeople.xz(model.columns.3)
                guard let floor = scene.activityStreets.height(at: p), let mesh = vertices[part],
                      !mesh.isEmpty else { throw Failure("IND-09 missing paving or mesh for \(part)") }
                for vertex in mesh {
                    let delta = NeolithicPeople.xz(model * SIMD4(vertex, 1)) - origin
                    let u = simd_dot(delta, along) / simd_length_squared(along)
                    let v = simd_dot(delta, across) / simd_length_squared(across)
                    guard (0...1).contains(u), (0...1).contains(v) else {
                        throw Failure("IND-09 \(part) outside \(worker.kind) lane at step \(step), u=\(u), v=\(v)")
                    }
                }
                if part == .barrel || part == .wheel {
                    let radius: Float = part == .wheel ? 0.18 : 0.38
                    let gap = (model.columns.3.y - floor) * metres - radius
                    guard abs(gap) <= 0.025 else {
                        throw Failure("IND-09 \(part) contact error \(gap) m")
                    }
                }
            }
        }
    }
}
