import Foundation
import simd

enum MedievalGateCheck {
    private static let metres = RiverGraph.metresPerUnit

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    static func run(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var found = false
        var omitted = false
        for seed: UInt64 in [8, 1] {
            let terrain = WorldGen.generate(seed: seed)
            let context = try MetalContext()
            let renderer = try Renderer(context: context, terrain: terrain,
                colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
            let scrub = try Renderer(context: context, terrain: terrain,
                colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
            for year: Float in [3510, 4250, 4990] {
                var direct = Simulation(seed: seed, terrain: terrain)
                direct.advance(to: year)
                renderer.updateScene(direct)
                var prior = Simulation(seed: seed, terrain: terrain)
                prior.advance(to: year - 1)
                scrub.updateScene(prior)
                prior.advance(to: year)
                scrub.updateScene(prior)
                let gates = renderer.medievalGates
                guard scrub.medievalGates.count == gates.count else {
                    throw Failure("The number of gates changed when scrubbing")
                }
                for (i, gate) in gates.enumerated() {
                    guard gates.dropFirst(i + 1).allSatisfy({
                        simd_distance(gate.centre, $0.centre) >= 38 / metres
                    }) else { throw Failure("Neighbouring gates are too close") }
                }
                for (gate, repeated) in zip(gates, scrub.medievalGates) {
                    guard gate.town == repeated.town, gate.arch.model == repeated.arch.model,
                          gate.boxes.map(\.model) == repeated.boxes.map(\.model), gate.route == repeated.route
                    else { throw Failure("Gate transforms changed when scrubbing") }
                    try inspect(gate, renderer: renderer)
                }
                let eligible = direct.settlements.filter { $0.isAlive && $0.population > 350 }
                let suppressed = eligible.filter { town in !gates.contains { $0.town == town.id } }
                print("PASS seed \(seed), year \(Int(year)): \(gates.count) gates, \(suppressed.count) eligible towns omitted, exact direct-open and scrub")
                if !found, let gate = gates.max(by: {
                    $0.wingLengths.reduce(0, +) < $1.wingLengths.reduce(0, +)
                }) {
                    try checkSuppression(gate, renderer: renderer)
                    try capture("approach", centre: gate.centre, direction: gate.outward, seed: seed,
                                year: year, scene: renderer.scene, directory: directory)
                    try capture("overhead", centre: gate.centre, direction: gate.outward, seed: seed,
                                year: year, scene: renderer.scene, directory: directory, overhead: true)
                    found = true
                }
                if !omitted {
                    let scene = renderer.scene
                    let segments = RoadBuilder.segments(for: direct, terrain: scene.terrain)
                    for town in suppressed {
                        let origin = SIMD2(town.x, town.z)
                        guard let segment = segments.first(where: { $0.from == town.id || $0.to == town.id })
                        else { continue }
                        let line = WorldScene.roadPath(segment, field: scene.riverField)
                        let points = segment.from == town.id ? line : Array(line.reversed())
                        guard let index = points.dropLast().firstIndex(where: {
                            simd_distance($0, origin) > CityBuilder.cityRadius(town.population) * 0.65
                        }) else { continue }
                        let delta = points[index + 1] - points[index]
                        guard simd_length(delta) > 0.4 / metres else { continue }
                        try capture("omitted", centre: points[index], direction: simd_normalize(delta), seed: seed,
                                    year: year, scene: scene, directory: directory)
                        print("PASS omitted-town view: \(town.name), seed \(seed), year \(Int(year))")
                        omitted = true
                        break
                    }
                }
            }
        }
        guard found, omitted else { throw Failure("Missing an accepted gate or a naturally omitted town with an approach road") }
    }

    private static func checkSuppression(_ gate: ClassicalFortification.Gate, renderer: Renderer) throws {
        let scene = renderer.scene
        let roads = scene.activityRoads
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        let dry = BronzeLayout.Site(terrain: scene.terrain, river: scene.riverField,
            renderedGround: scene.renderedTerrainHeight(at:), roads: roads, banks: scene.riverBankFootprint)
        _ = try ClassicalFortification.gatehouse(town: gate.town, centre: gate.centre, outward: gate.outward,
            roadWidth: gate.roadWidth, route: gate.route, scene: scene, site: dry, fields: fields,
            reserved: FieldSurface.Mask(), era: .medieval)
        let steep = BronzeLayout.Site(terrain: scene.terrain, river: scene.riverField, renderedGround: { p in
            let rise = abs(simd_dot(p - gate.centre, gate.outward)) * 2
            return scene.renderedTerrainHeight(at: p) + rise
        }, roads: roads, banks: scene.riverBankFootprint)
        do {
            _ = try ClassicalFortification.gatehouse(town: gate.town, centre: gate.centre, outward: gate.outward,
                roadWidth: gate.roadWidth, route: gate.route, scene: scene, site: steep, fields: fields,
                reserved: FieldSurface.Mask(), era: .medieval)
            throw Failure("The same gate was emitted across a steep support fixture")
        } catch ClassicalFortification.Rejection.tower {
            print("PASS same approach accepted on original grade and suppressed with steep tower foundations")
        }
    }

    private static func inspect(_ gate: ClassicalFortification.Gate, renderer: Renderer) throws {
        let scene = renderer.scene
        let roads = scene.activityRoads
        let streets = scene.activityStreets
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        let submitted = renderer.submittedBuildings()
        let masonry = submitted.filter { $0.path == MedievalParish.wallPath }
        let portal = submitted.filter { $0.path == Renderer.medievalGatePath }
        guard gate.wingLengths.allSatisfy({ $0 >= 2 }),
              gate.boxes.map(Renderer.medievalGateMasonry).allSatisfy({ box in
                  masonry.contains { $0.instance.model == box.model }
              }),
              let arch = portal.first(where: { $0.instance.model == gate.arch.model })?.instance,
              let mesh = scene.buildingMeshes.first(where: { $0.path == Renderer.medievalGatePath })?.mesh,
              let indexBuffer = mesh.indexBuffer else { throw Failure("Incomplete gate draw for town \(gate.town)") }
        var obstruction = FieldSurface.Mask()
        for box in gate.boxes {
            let outline = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: box.model)
            guard !roads.intersectsFootprint(outline), !streets.intersectsFootprint(outline),
                  !fields.intersectsFootprint(outline), !scene.riverBankFootprint.intersectsFootprint(outline),
                  !scene.riverField.intersectsFootprint(outline) else { throw Failure("Gate masonry overlaps a path, field, or water") }
            obstruction.insertFootprint(outline)
        }
        for box in gate.foundations {
            let outline = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: box.model)
            let base = box.model.columns.3.y - box.model.columns.1.y * 0.5
            let top = box.model.columns.3.y + box.model.columns.1.y * 0.5
            guard BronzeHome.foundationSamples(outline).allSatisfy({
                let ground = scene.renderedTerrainHeight(at: $0)
                return base <= ground && ground < top && ground > 0.35 / metres
            }) else { throw Failure("Unsupported submitted gate foundation") }
        }
        let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let indices = indexBuffer.contents().assumingMemoryBound(to: UInt32.self)
        func point(_ i: Int) -> SIMD3<Float> {
            let p = arch.model * SIMD4(vertices[Int(indices[i])].position, 1)
            return SIMD3(p.x, p.y, p.z) * metres
        }
        let faces = stride(from: 0, to: mesh.indexCount, by: 3).map {
            ClassicalHouseCheck.Face(a: point($0), b: point($0 + 1), c: point($0 + 2))
        }
        func clearance(_ p: SIMD2<Float>, _ roadHeight: Float) -> Float {
            let eye = SIMD3(p.x, roadHeight, p.y) * metres
            return faces.compactMap { $0.distance(from: eye, along: SIMD3<Float>(0, 1, 0), twoSided: true) }.min() ?? .infinity
        }
        for (a, b) in zip(gate.route, gate.route.dropFirst()) {
            let d = simd_normalize(b - a)
            let side = SIMD2(-d.y, d.x)
            for shift: Float in [-0.28, 0, 0.28] {
                let offset = side * (shift * gate.roadWidth)
                let walk = BronzeLayout.Walk(a: a + offset, b: b + offset)
                guard ClassicalPaving.connected(walk, on: [roads]),
                      walk.samples(step: 0.14 / metres).allSatisfy({ p in
                          guard !obstruction.covers(p), let y = roads.height(at: p) else { return false }
                          return clearance(p, y) >= 3.30
                      }) else { throw Failure("The submitted road through a gate is blocked or too low") }
            }
        }
        guard let height = roads.height(at: gate.centre), clearance(gate.centre, height).isFinite
        else { throw Failure("No submitted overhead vault at the road centre") }
    }

    private static func capture(_ name: String, centre: SIMD2<Float>, direction: SIMD2<Float>,
                                seed: UInt64, year: Float, scene: WorldScene, directory: URL,
                                overhead: Bool = false) throws {
        let side = SIMD2(-direction.y, direction.x)
        let forwardMetres: Float = overhead ? 9 : 24
        let sideMetres: Float = overhead ? 4 : 9
        let position = centre + direction * (forwardMetres / metres) + side * (sideMetres / metres)
        let ground = scene.renderedTerrainHeight(at: centre)
        let eye = max(scene.renderedTerrainHeight(at: position), ground) + (overhead ? 46 : 11) / metres
        let view = RiverReviewView(seed: seed, year: year, hour: 14.1, season: 0.67,
            precipitation: 0, snow: false, animationTime: 25, eye: [position.x, eye, position.y],
            target: [centre.x, ground + 2.2 / metres, centre.y], fov: 50, width: 1440, height: 900,
            provenance: "MED-06 \(name)")
        try view.write(to: directory.appendingPathComponent(name + ".json"))
    }
}
