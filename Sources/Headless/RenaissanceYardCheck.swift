import Foundation
import simd

enum RenaissanceYardCheck {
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
        let layout = direct.renaissanceYards
        print("REN-10 seed \(seed), year \(Int(year)): \(layout.yards.count) yards, \(direct.renaissanceHerds.count) pasture routes")
        guard let sample = layout.yards.first, let mesh = direct.scene.yardMesh,
              !direct.renaissanceHerds.isEmpty else { throw Failure("Fixture needs an inhabited yard and pasture") }
        let replay = try open(scrub: true)
        let other = replay.renaissanceYards
        guard layout.yards.map(\.house) == other.yards.map(\.house),
              layout.yards.map(\.outline) == other.yards.map(\.outline),
              layout.yards.map(\.chicken) == other.yards.map(\.chicken),
              layout.yards.map(\.worker) == other.yards.map(\.worker),
              layout.boxes.map(\.model) == other.boxes.map(\.model),
              direct.renaissanceHerds.map(\.outline) == replay.renaissanceHerds.map(\.outline)
        else { throw Failure("Yard or animal placement changed on scrub") }
        let scene = direct.scene, submitted = FieldSurface.Mask(mesh: mesh)
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        var buildings = FieldSurface.Mask()
        for item in direct.submittedBuildings() {
            buildings.insertFootprint(RiverPlacement.transformed(RiverPlacement.authoredBounds(item.path),
                                                                  by: item.instance.model))
        }
        func dry(_ area: [SIMD2<Float>]) -> Bool {
            !scene.riverField.intersectsFootprint(area) && !scene.riverBankFootprint.intersectsFootprint(area)
                && !scene.activityRoads.intersectsFootprint(area) && !fields.intersectsFootprint(area)
                && BronzeHome.foundationSamples(area).allSatisfy { scene.renderedTerrainHeight(at: $0) > 0 }
        }
        var staticGeometry = CityBuilder.Geometry()
        _ = direct.readSubmittedStaticInstances(into: &staticGeometry)
        let props = Set(staticGeometry.boxes.map { BoxPosition($0.model) })
        guard layout.boxes.allSatisfy({ props.contains(BoxPosition($0.model)) }) else {
            throw Failure("Missing submitted fence or plant instances")
        }
        let henVertices = (0..<3).map { Geometry.hen(frame: $0).map(\.position) }
        let shoes = RiverPlacement.authoredVertices(ClassicalPeople.Part.shoe.path)
            .map(\.position).filter { abs($0.y) <= 0.008 }
        guard !shoes.isEmpty else { throw Failure("Missing yard worker shoe soles") }
        for yard in layout.yards {
            guard submitted.coversFootprint(yard.outline), dry(yard.outline),
                  !buildings.intersectsFootprint(yard.outline),
                  yard.access.allSatisfy({
                      ClassicalPaving.connected($0, on: [scene.activityStreets])
                          && dry($0.outline) && !buildings.intersectsFootprint($0.outline)
                  })
            else { throw Failure("Yard or entrance leaves the dry submitted surface") }
            let hen = yard.chicken
            for area in [hen.outline, yard.worker.clearance] {
                guard submitted.coversFootprint(area), yard.beds.allSatisfy({ !RiverPlacement.rectanglesOverlap($0, area) }),
                      yard.access.allSatisfy({ !RiverPlacement.rectanglesOverlap($0.outline, area) })
                else { throw Failure("A yard actor can enter crops or the entrance") }
            }
            for i in 0...48 {
                let pose = hen.sample(at: Float(i) * 7 / 48, in: scene)
                for vertex in henVertices[pose.frame] {
                    let point = pose.instance.model * SIMD4(vertex, 1)
                    guard contains(SIMD2(point.x, point.z), in: hen.outline) else {
                        throw Failure("A submitted hen leaves its reserved corridor")
                    }
                    if vertex.y < 0.002 {
                        guard let grade = submitted.height(at: SIMD2(point.x, point.z)),
                              abs(point.y - grade) <= 0.08 / RiverGraph.metresPerUnit else {
                            throw Failure("Hen feet are unsupported")
                        }
                    }
                }
                var feetClear = true
                RenaissancePeople.sample(yard.worker, time: Float(i) * yard.worker.kind.period / 48, scene: scene) {
                    part, instance in
                    guard part == .shoe else { return }
                    for shoe in shoes {
                        let p = instance.model * SIMD4(shoe, 1)
                        let xz = SIMD2(p.x, p.z)
                        guard contains(xz, in: yard.worker.clearance), let y = submitted.height(at: xz),
                              abs(y - p.y) <= 0.11 / RiverGraph.metresPerUnit else {
                            feetClear = false
                            break
                        }
                    }
                }
                guard feetClear else { throw Failure("Yard worker's shoes leave the dry work lane") }
            }
        }
        var activityExclusion = submitted
        for route in direct.renaissanceHerds { activityExclusion.insertFootprint(route.outline) }
        guard direct.townActivities.allSatisfy({ !activityExclusion.intersectsFootprint($0.footprint) }) else {
            throw Failure("An ambient town routine crosses a yard or pasture")
        }
        for route in direct.renaissanceHerds {
            guard dry(route.outline), !buildings.intersectsFootprint(route.outline),
                  !scene.activityStreets.intersectsFootprint(route.outline) else { throw Failure("Pasture overlaps town or water") }
            for i in 0...32 {
                let pose = route.placement(at: route.period * Float(i) / 32, in: scene)
                guard NeolithicLivestock.hoovesSupported(pose.pose, by: pose.instance.model, in: scene) else {
                    throw Failure("Pasture hooves are unsupported")
                }
            }
        }
        print("PASS submitted garden ground, dry connected access, protected beds, hen and pasture support")
        try capture("yard", focus: sample.chicken.start, forward: sample.worker.forward, reach: 7.8,
                    lift: 4.5, seed: seed, year: year, time: 2, direct: direct, replay: replay, directory: directory)
        let route = direct.renaissanceHerds[0]
        try capture("pasture", focus: (route.start + route.end) / 2, forward: route.direction, reach: 7,
                    lift: 3.2, seed: seed, year: year, time: 3, direct: direct, replay: replay, directory: directory)
        print("PASS exact submitted hen, worker and livestock draw data at both saved times")
    }

    private struct BoxPosition: Hashable {
        let x: SIMD4<Float>, y: SIMD4<Float>, z: SIMD4<Float>, origin: SIMD4<Float>
        init(_ model: simd_float4x4) {
            (x, y, z, origin) = model.columns
        }
    }

    private static func contains(_ p: SIMD2<Float>, in rect: [SIMD2<Float>]) -> Bool {
        [rect[1] - rect[0], rect[3] - rect[0]].allSatisfy { edge in
            let distance = simd_dot(p - rect[0], edge)
            return distance >= 0 && distance <= simd_length_squared(edge)
        }
    }

    private static func capture(_ label: String, focus: SIMD2<Float>, forward: SIMD2<Float>, reach: Float, lift: Float,
                                seed: UInt64, year: Float, time: Float, direct: Renderer, replay: Renderer,
                                directory: URL) throws {
        let metres = RiverGraph.metresPerUnit
        let side = SIMD2(forward.y, -forward.x)
        let eye = focus + (forward * reach + side * 4.3) / metres
        let ground = direct.scene.renderedTerrainHeight(at: focus)
        let altitude = max(ground, direct.scene.renderedTerrainHeight(at: eye)) + lift / metres
        let view = RiverReviewView(seed: seed, year: year, hour: 13.7, season: 0.64, precipitation: 0,
            snow: false, animationTime: time, eye: [eye.x, altitude, eye.y],
            target: [focus.x, ground + 0.65 / metres, focus.y], fov: 48, width: 1440, height: 900,
            provenance: "REN-10 \(label)")
        try view.write(to: directory.appendingPathComponent(label + ".json"))
        for (renderer, name) in [(direct, label), (replay, label + "-scrub")] {
            NeolithicReference.apply(view, to: renderer)
            try Snapshot.write(renderer: renderer, width: view.width, height: view.height, time: time,
                               to: directory.appendingPathComponent(name + ".png"))
        }
        let hens = direct.renaissanceYards.yards.map { $0.chicken.sample(at: time, in: direct.scene) }
        for frame in 0..<3 {
            let expected = hens.filter { $0.frame == frame }.map(\.instance.model)
            guard direct.submittedRenaissanceHens(frame).map(\.model) == expected,
                  replay.submittedRenaissanceHens(frame).map(\.model) == expected else {
                throw Failure("Hen poses differ from the submitted buffers")
            }
        }
        for part in RenaissancePeople.Part.allCases {
            guard direct.submittedRenaissancePeople(part).map(\.model)
                == replay.submittedRenaissancePeople(part).map(\.model) else {
                throw Failure("Worker poses differ on scrub")
            }
        }
        for pose in NeolithicLivestock.poses {
            let expected = direct.renaissanceHerds.map { $0.placement(at: time, in: direct.scene) }
                + (direct.renaissanceTraffic.cart?.ox(at: time).map { [$0] } ?? [])
            let models = expected.filter { $0.pose == pose }.map(\.instance.model)
            guard direct.submittedLivestock(pose).map(\.model) == models,
                  replay.submittedLivestock(pose).map(\.model) == models else {
                throw Failure("Livestock poses differ from the submitted buffers")
            }
        }
    }
}
