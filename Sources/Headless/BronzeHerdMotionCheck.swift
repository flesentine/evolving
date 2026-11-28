import Foundation
import simd

enum BronzeHerdMotionCheck {
    private static let metres = RiverGraph.metresPerUnit
    private typealias Route = BronzeHerdMotion.Route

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
                let routes = renderer.bronzeHerds.flatMap { $0.routes.compactMap { $0 } }
                let gateRoutes = routes.filter { $0.gateTown != nil }
                guard Set(routes.map(\.species)) == Set(NeolithicLivestock.Species.allCases)
                else { throw Failure("Missing a walking species at seed \(seed) year \(year)") }
                let probes = try inspect(routes, renderer: renderer)
                if seed == 8 && year == 1450 {
                    guard let route = gateRoutes.first,
                          let pen = renderer.scene.bronzePens.first(where: { $0.town == route.gateTown })
                    else { throw Failure("Reference site has no safe gate crossing") }
                    try capture(route, pen: pen, renderer: renderer, simulation: sim, directory: directory)
                }
                print("PASS seed \(seed) year \(Int(year)): \(routes.count) walking routes, \(gateRoutes.count) gate routes, \(probes) support and motion probes")
            }
            if seed == 8 {
                sim.advance(to: 2010)
                renderer.updateScene(sim)
                guard renderer.bronzeHerds.isEmpty else { throw Failure("Bronze herd routes leaked into Classical") }
            }
        }
        print("PASS exact native renderer replay and Classical route isolation")
    }

    private static func inspect(_ routes: [Route], renderer: Renderer) throws -> Int {
        let scene = renderer.scene
        let surfaces = [scene.activityRoads, scene.activityStreets, scene.riverBankFootprint,
                        FieldSurface.Mask(mesh: scene.fieldMesh), FieldSurface.Mask(mesh: scene.cerealMesh)]
        let access = FieldSurface.Mask(mesh: scene.bronzeAccessMesh)
        var obstacles = FieldSurface.Mask()
        for item in renderer.submittedBuildings() {
            obstacles.insertFootprint(RiverPlacement.transformed(
                RiverPlacement.authoredBounds(item.path), by: item.instance.model))
        }
        for routine in renderer.bronzePeople { obstacles.insertFootprint(routine.clearance) }
        if let banks = scene.bronzeEnclosureMesh {
            let vertices = banks.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
            for i in stride(from: 0, to: banks.vertexCount, by: 3) {
                obstacles.insertFootprint((0..<3).map {
                    let point = vertices[i + $0].position
                    return SIMD2(point.x, point.z)
                })
            }
        }
        var reserved = FieldSurface.Mask()
        var probes = 0
        for route in routes {
            let pen = scene.bronzePens.first { $0.town == route.gateTown }
            guard !reserved.intersectsFootprint(route.outline),
                  !obstacles.intersectsFootprint(route.outline),
                  !scene.riverField.intersectsFootprint(route.outline),
                  !surfaces.contains(where: { $0.intersectsFootprint(route.outline) }),
                  BronzeHome.foundationSamples(route.outline).allSatisfy({
                      scene.renderedTerrainHeight(at: $0) > 0.35 / metres
                          && !scene.terrain.isWater(x: $0.x, z: $0.y)
                  }),
                  pen != nil || !access.intersectsFootprint(route.outline)
            else { throw Failure("\(route.species.name) corridor touches an obstruction or wet footprint") }
            reserved.insertFootprint(route.outline)
            let dt: Float = 0.125
            let count = Int(ceil(route.period / dt)) + 1
            var grazed = false
            var walked = false
            var entered = false
            var left = false
            for index in 0...count {
                let time = Float(index) * dt
                let pose = route.placement(at: time, in: scene)
                let point = NeolithicPeople.xz(pose.instance.model.columns.3)
                let next = route.motion(at: time + dt)
                let distance = simd_distance(point, next.point) * metres
                guard distance <= route.species.speedMetres * dt + 0.001,
                      NeolithicLivestock.hoovesSupported(pose.pose, by: pose.instance.model, in: scene)
                else { throw Failure("Unsupported or discontinuous \(route.species.name) pose at \(time)s") }
                if pose.pose.isFeeding && next.frame == 4 {
                    guard distance < 0.001 else { throw Failure("A feeding animal slides") }
                    grazed = true
                }
                if distance > 0.02 { walked = true }
                if let pen {
                    let d = simd_dot(point - pen.gate, pen.inward)
                    let n = simd_dot(next.point - pen.gate, pen.inward)
                    if d * n <= 0 && d != n {
                        let gatePoint = point + (next.point - point) * (d / (d - n))
                        let radius = NeolithicLivestock.sweptRadii[route.species.rawValue] * route.scale
                        guard access.covers(gatePoint),
                              simd_distance(gatePoint, pen.gate) + radius < BronzeEnclosures.clearGateWidth / 2
                        else { throw Failure("The crossing misses the submitted gate opening") }
                        entered = entered || n > d
                        left = left || n < d
                    }
                }
                probes += 1
            }
            guard grazed, walked, pen == nil || (entered && left)
            else { throw Failure("Missing a feeding or walking phase, or one direction of gate travel") }
        }
        return probes
    }

    private static func capture(_ route: Route, pen: BronzeEnclosures.Pen, renderer: Renderer,
                                simulation: Simulation, directory: URL) throws {
        let crossing = simd_distance(route.start, pen.gate) * metres / route.species.speedMetres
        let gateTime = route.period + crossing - route.phase
        let gate = pen.gate
        let side = SIMD2(-pen.inward.y, pen.inward.x)
        let eye = gate + (-pen.inward * 5.8 + side * 3.2) / metres
        let target = gate + pen.inward * (0.55 / metres)
        let scene = renderer.scene
        let base = max(scene.renderedTerrainHeight(at: eye), scene.renderedTerrainHeight(at: target))
        let height = scene.renderedTerrainHeight(at: target)
        var view = RiverReviewView(seed: 8, year: 1450, hour: 14.1, season: 0.67,
            precipitation: 0, snow: false, animationTime: gateTime,
            eye: [eye.x, base + 5.2 / metres, eye.y],
            target: [target.x, height + 0.25 / metres, target.y], fov: 49, width: 1280, height: 800,
            provenance: "BRZ-10 sheep using the submitted paddock gate")
        func frame(_ name: String, view: RiverReviewView) throws -> Data {
            let url = directory.appendingPathComponent(name + ".png")
            NeolithicReference.apply(view, to: renderer)
            try view.write(to: directory.appendingPathComponent(name + ".json"))
            _ = try Snapshot.write(renderer: renderer, width: view.width, height: view.height,
                                   time: view.animationTime, to: url)
            let visible = renderer.bronzeHerds.flatMap { $0.placements(at: view.animationTime, in: scene) }
            guard NeolithicLivestock.poses.allSatisfy({ pose in
                renderer.submittedLivestock(pose).map(\.model)
                    == visible.filter { $0.pose == pose }.map(\.instance.model)
            }) else { throw Failure("Rendered herd batches disagree with saved animation time") }
            return try Data(contentsOf: url)
        }
        view.animationTime = gateTime - 2.7
        let before = try frame("inside", view: view)
        view.animationTime = gateTime
        let middle = try frame("gate", view: view)
        view.animationTime = gateTime + 2.7
        let after = try frame("outside", view: view)
        guard before != middle, middle != after else { throw Failure("Gate frames show no movement") }
        renderer.updateScene(simulation)
        view.animationTime = gateTime
        guard try frame("gate-replay", view: view) == middle
        else { throw Failure("Saved gate frame changed on rebuild") }
    }
}
