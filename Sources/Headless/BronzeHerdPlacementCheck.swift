import Foundation
import simd

enum BronzeHerdPlacementCheck {
    private static let metres = RiverGraph.metresPerUnit

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ description: String) { errorDescription = description }
    }

    static func run(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let context = try MetalContext()
        let matrix: [(UInt64, [Float])] = [(8, [810, 1450, 1990]), (1, [1450]), (10, [1450])]
        for (seed, years) in matrix {
            let terrain = WorldGen.generate(seed: seed)
            var sim = Simulation(seed: seed, terrain: terrain)
            let renderer = try Renderer(context: context, terrain: terrain,
                colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
            for year in years {
                sim.advance(to: year)
                renderer.updateScene(sim)
                let mainView = seed == 8 && year == 1450
                if mainView {
                    try captureViews(renderer, directory: directory)
                } else {
                    _ = try Snapshot.write(renderer: renderer, width: 640, height: 400, time: 19,
                        to: directory.appendingPathComponent("seed-\(seed)-year-\(Int(year)).png"))
                }
                let first = try inspect(renderer, seed: seed, year: year)
                if mainView {
                    let gate = try RiverReviewView.read(directory.appendingPathComponent("paddock.json"))
                    renderer.updateScene(sim)
                    let replay = directory.appendingPathComponent("replay.png")
                    NeolithicReference.apply(gate, to: renderer)
                    _ = try Snapshot.write(renderer: renderer, width: gate.width, height: gate.height,
                                           time: gate.animationTime, to: replay)
                    guard try inspect(renderer, seed: seed, year: year, report: false) == first,
                          try Data(contentsOf: replay) == Data(contentsOf: directory.appendingPathComponent("paddock.png"))
                    else { throw Failure("Herd transforms or the saved paddock frame changed on replay") }
                }
            }
            if seed == 8 {
                sim.advance(to: 2010)
                renderer.updateScene(sim)
                _ = try Snapshot.write(renderer: renderer, width: 640, height: 400, time: 19,
                    to: directory.appendingPathComponent("classical.png"))
                guard renderer.bronzeHerds.isEmpty,
                      NeolithicLivestock.poses.allSatisfy({ renderer.submittedLivestock($0).isEmpty })
                else { throw Failure("Bronze herds persist into the Classical era") }
            }
        }
        print("PASS exact saved frame and placement replay, and Classical transition")
    }

    private static func inspect(_ renderer: Renderer, seed: UInt64, year: Float, report: Bool = true) throws
        -> [[simd_float4x4]] {
        let scene = renderer.scene
        let groups = renderer.bronzeHerds
        guard Set(groups.map(\.species)) == Set(NeolithicLivestock.Species.allCases)
        else { throw Failure("Missing livestock species at seed \(seed) year \(year)") }
        let paths = [scene.activityRoads, scene.activityStreets, scene.riverBankFootprint,
                     FieldSurface.Mask(mesh: scene.bronzeAccessMesh), FieldSurface.Mask(mesh: scene.fieldMesh),
                     FieldSurface.Mask(mesh: scene.cerealMesh)]
        var obstacles = FieldSurface.Mask()
        for entry in renderer.submittedBuildings() {
            obstacles.insertFootprint(RiverPlacement.transformed(
                RiverPlacement.authoredBounds(entry.path), by: entry.instance.model))
        }
        let trees = renderer.renderedTreeOrigins()
        for tree in [trees.conifers, trees.broadleaves].joined() {
            let p = NeolithicPeople.xz(tree)
            let r = 0.55 / metres
            obstacles.insertFootprint([p + SIMD2(-r, -r), p + SIMD2(r, -r), p + SIMD2(r, r), p + SIMD2(-r, r)])
        }
        for routine in renderer.bronzePeople { obstacles.insertFootprint(routine.clearance) }
        for bundle in renderer.submittedHarvest(.sheaves) {
            obstacles.insertFootprint(RiverPlacement.transformed(
                RiverPlacement.authoredBounds(NeolithicHarvest.Part.sheaves.path), by: bundle.model))
        }
        for pen in scene.bronzePens { obstacles.insertFootprint(BronzeHerds.gateAisle(pen)) }
        if let banks = scene.bronzeEnclosureMesh {
            let vertices = banks.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
            for i in stride(from: 0, to: banks.vertexCount, by: 3) {
                obstacles.insertFootprint((0..<3).map {
                    let p = vertices[i + $0].position
                    return SIMD2(p.x, p.z)
                })
            }
        }
        let members = groups.flatMap(\.members)
        guard let time = renderer.lastReviewView?.animationTime else { throw Failure("Missing rendered herd frame") }
        let visible = groups.flatMap { $0.placements(at: time, in: scene) }
        let poses = NeolithicLivestock.poses
        let submitted = poses.map { renderer.submittedLivestock($0).map(\.model) }
        guard submitted == poses.map({ pose in visible.filter { $0.pose == pose }.map(\.instance.model) })
        else { throw Failure("Herd plans and submitted draws disagree") }
        let assets = poses.map { pose in
            members.contains(where: { $0.pose == pose }) ? RiverPlacement.authoredVertices(pose.path) : []
        }
        var submittedAnimals = FieldSurface.Mask()
        for group in groups {
            switch group.habitat {
            case .paddock:
                guard group.species == .sheep, scene.bronzePens.contains(where: { pen in
                    pen.town == group.town && group.outline.allSatisfy { BronzeHerds.contains($0, in: pen) }
                }) else { throw Failure("Paddock stock has no submitted pen") }
            case .pasture:
                let width = simd_distance(group.outline[0], group.outline[1]) * metres
                guard group.species != .pig, width >= (group.species == .cattle ? 8 : 6)
                else { throw Failure("Pasture is too narrow for its herd") }
            case .yardEdge:
                guard group.species == .pig, renderer.bronzeCourts.contains(where: {
                    simd_distance($0, group.centre) * metres <= 15
                }) else { throw Failure("Pigs are away from a court edge") }
            }
            for placement in group.members {
                let pose = placement.pose
                let model = placement.instance.model
                let origin = NeolithicPeople.xz(model.columns.3)
                let side = simd_normalize(NeolithicPeople.xz(model.columns.0))
                let forward = SIMD2(-side.y, side.x)
                let points = assets[pose.index].map { vertex in
                    let p = NeolithicPeople.xz(model * SIMD4(vertex.position, 1)) - origin
                    return SIMD2(simd_dot(p, side), simd_dot(p, forward))
                }
                guard let lo = points.first.map({ points.reduce($0) { simd_min($0, $1) } }),
                      let hi = points.first.map({ points.reduce($0) { simd_max($0, $1) } })
                else { throw Failure("Missing submitted \(pose.species.name) mesh") }
                let area = [lo, SIMD2(hi.x, lo.y), hi, SIMD2(lo.x, hi.y)].map {
                    origin + side * $0.x + forward * $0.y
                }
                guard NeolithicLivestock.hoovesSupported(pose, by: model, in: scene),
                      !scene.riverField.intersectsFootprint(area), !obstacles.intersectsFootprint(area),
                      !submittedAnimals.intersectsFootprint(area),
                      !paths.contains(where: { $0.intersectsFootprint(area) }),
                      area.allSatisfy({ !scene.terrain.isWater(x: $0.x, z: $0.y) })
                else { throw Failure("Submitted \(pose.species.name) touches water, a bank, path, or another occupied footprint") }
                submittedAnimals.insertFootprint(area)
            }
        }
        if report {
            let penCount = groups.filter { $0.habitat == .paddock }.count
            let pastureCount = groups.filter { $0.habitat == .pasture }.count
            let yardCount = groups.count - penCount - pastureCount
            print("PASS seed \(seed) year \(Int(year)): \(members.count) animals, \(penCount) stocked paddocks, \(pastureCount) pasture groups, \(yardCount) yard-edge groups")
        }
        return poses.map { pose in members.filter { $0.pose == pose }.map(\.instance.model) }
    }

    private static func captureViews(_ renderer: Renderer, directory: URL) throws {
        let groups = renderer.bronzeHerds
        guard let sheep = groups.first(where: { $0.habitat == .paddock }),
              let pen = renderer.scene.bronzePens.first(where: { $0.town == sheep.town }),
              let cattle = groups.first(where: { $0.species == .cattle }),
              let pigs = groups.first(where: { $0.species == .pig })
        else { throw Failure("Missing a stocked reference paddock, pasture, or yard edge") }
        let sheepTarget = (sheep.centre + pen.gate) * 0.5
        let side = SIMD2(-pen.inward.y, pen.inward.x)
        let cases: [(String, SIMD2<Float>, SIMD2<Float>, Float, Float)] = [
            ("paddock", sheepTarget, sheepTarget + (-pen.inward * 9 + side * 2.4) / metres, 5.7, 47),
            ("paddock-overhead", sheepTarget, sheepTarget - pen.inward * (3.0 / metres), 15.5, 43),
            ("pasture", cattle.centre, cattle.centre + SIMD2(7, -7) / metres, 5.0, 36),
            ("yard-edge", pigs.centre, pigs.centre + SIMD2(-5, 5) / metres, 4.0, 35)
        ]
        for (name, target, eye, elevation, fov) in cases {
            let ground = renderer.scene.renderedTerrainHeight(at: target)
            let eyeGround = renderer.scene.renderedTerrainHeight(at: eye)
            let view = RiverReviewView(seed: 8, year: 1450, hour: 14.1, season: 0.67,
                precipitation: 0, snow: false, animationTime: 24,
                eye: [eye.x, max(ground, eyeGround) + elevation / metres, eye.y],
                target: [target.x, ground + 0.45 / metres, target.y],
                fov: fov, width: 1280, height: 800, provenance: "BRZ-09 seed 8 \(name)")
            NeolithicReference.apply(view, to: renderer)
            try view.write(to: directory.appendingPathComponent(name + ".json"))
            _ = try Snapshot.write(renderer: renderer, width: view.width, height: view.height,
                                   time: view.animationTime, to: directory.appendingPathComponent(name + ".png"))
        }
    }
}
