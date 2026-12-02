import Foundation
import simd

enum ClassicalBathCheck {
    private static let metres = RiverGraph.metresPerUnit

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    private static func inspectMesh(_ mesh: Mesh) throws -> Float {
        guard let buffer = mesh.indexBuffer else { throw Failure("Missing indexed bathhouse mesh") }
        let indices = buffer.contents().assumingMemoryBound(to: UInt32.self)
        let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        typealias Face = ClassicalHouseCheck.Face
        var faces: [Face] = []
        var tiles: [Face] = []
        for i in stride(from: 0, to: mesh.indexCount, by: 3) {
            let v = (i..<(i + 3)).map { vertices[Int(indices[$0])] }
            let face = Face(a: v[0].position, b: v[1].position, c: v[2].position)
            faces.append(face)
            if v.allSatisfy({ $0.uv.x > 0.75 && (0.25..<0.5).contains($0.uv.y) }) { tiles.append(face) }
        }
        let slopes: [(ClosedRange<Float>, ClosedRange<Float>)] = [
            (-4.35 ... -0.92, -4.40 ... -0.45), (-0.52 ... 4.36, -4.52 ... -0.44),
            (-4.57 ... 2.37, 0.08 ... 0.95)
        ]
        for (across, along) in slopes {
            for row in 0..<11 {
                for column in 0..<11 {
                    let x = across.lowerBound + (across.upperBound - across.lowerBound) * (Float(column) + 0.5) / 11
                    let z = along.lowerBound + (along.upperBound - along.lowerBound) * (Float(row) + 0.5) / 11
                    let origin = SIMD3<Float>(x, 7, z)
                    guard tiles.contains(where: { $0.distance(from: origin, along: SIMD3(0, -1, 0)) != nil })
                    else { throw Failure("Missing tiled roof at local (\(x), \(z)) m") }
                }
            }
        }
        for x: Float in [-1.20, -0.69, -0.18] {
            for y: Float in [0.43, 1.0, 1.80] {
                let origin = SIMD3(x, y, 5.39)
                guard !faces.contains(where: {
                    ($0.distance(from: origin, along: SIMD3(0, 0, -1), twoSided: true) ?? .infinity) < 5.21
                }) else { throw Failure("The bath courtyard entrance or central walk is blocked") }
            }
        }
        let pool = SIMD3<Float>(2.23, 7, 2.55), down = SIMD3<Float>(0, -1, 0)
        guard !tiles.contains(where: { $0.distance(from: pool, along: down) != nil }),
              let poolBed = faces.compactMap({ $0.distance(from: pool, along: down) }).min(),
              poolBed > 6.76 else { throw Failure("The courtyard is roofed over or the pool is filled by masonry") }
        let base = (0..<mesh.vertexCount).map { vertices[$0].position.y }.min()!
        print("PASS 363 submitted tiled-roof probes, open courtyard, and clear entrance")
        return base
    }

    private static func inspectPlacement(_ bath: ClassicalBaths.Bath, renderer: Renderer, foundation: Float) throws {
        let scene = renderer.scene
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        let streets = scene.activityStreets
        let structures = renderer.submittedBathStoneAndWater(bath)
        let models = renderer.submittedBuildings()
        guard models.contains(where: { $0.path == ClassicalBaths.path && $0.instance.model == bath.model.model }),
              structures.count == 1 + bath.steps.count,
              let water = structures.first,
              water.material.x == ClassicalBaths.poolMaterial,
              let source = renderer.classicalWaterSupplies.first(where: { $0.town == bath.town })
        else { throw Failure("Bathhouse, pool, steps, or town supply missing from the rendered plan") }
        let top = bath.model.model.columns.3.y, base = top + foundation / metres
        let waterTop = water.model.columns.3.y + water.model.columns.1.y / 2
        guard abs(source.basinGround + 0.63 / metres - bath.waterHead) < 0.001 / metres,
              bath.waterHead - waterTop >= 0.119 / metres,
              BronzeHome.foundationSamples(bath.outline).allSatisfy({
                  let terrain = scene.renderedTerrainHeight(at: $0)
                  return base < terrain && terrain <= top + 0.002 / metres && terrain > 0.35 / metres
              }),
              !fields.intersectsFootprint(bath.outline), !scene.activityRoads.intersectsFootprint(bath.outline),
              !scene.riverField.intersectsFootprint(bath.outline), !scene.riverBankFootprint.intersectsFootprint(bath.outline),
              !streets.intersectsFootprint(bath.outline),
              !scene.riverField.intersectsFootprint(bath.access.outline),
              ClassicalPaving.connected(bath.access, on: [streets, scene.activityRoads]),
              let foot = ClassicalPaving.height(bath.access.a, in: [streets, scene.activityRoads])
        else { throw Failure("Bath lacks support, supply head, a dry route, or clear surroundings") }
        let steps = structures.dropFirst().map { $0.model.columns.3.y + $0.model.columns.1.y / 2 }
        let levels = [foot] + steps + [bath.threshold]
        guard zip(levels, levels.dropFirst()).allSatisfy({ abs($0 - $1) <= 0.331 / metres })
        else { throw Failure("The submitted entrance has an excessive step") }
        print(String(format: "PASS dry submitted entrance, grounded foundation and %.2f m supply head",
                     (bath.waterHead - waterTop) * metres))
    }

    private static func capture(_ review: RiverReviewView, named name: String,
                                renderer: Renderer, directory: URL) throws -> URL {
        let out = directory.appendingPathComponent(name + ".png")
        try review.write(to: directory.appendingPathComponent(name + ".json"))
        NeolithicReference.apply(review, to: renderer)
        try Snapshot.write(renderer: renderer, width: review.width, height: review.height,
                           time: review.animationTime, to: out)
        guard renderer.lastReviewView?.precipitation == review.precipitation else {
            throw Failure("Submitted weather did not match the saved review view")
        }
        return out
    }

    static func run(directory: URL, seed: UInt64, year: Float) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let context = try MetalContext()
        let terrain = WorldGen.generate(seed: seed)
        let renderer = try Renderer(context: context, terrain: terrain,
            colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        guard let mesh = renderer.scene.buildingMeshes.first(where: { $0.path == ClassicalBaths.path })?.mesh
        else { throw Failure("Bathhouse asset not uploaded") }
        let foundation = try inspectMesh(mesh)
        var simulation = Simulation(seed: seed, terrain: terrain)
        simulation.advance(to: year)
        renderer.updateScene(simulation)
        guard let bath = renderer.classicalBaths.first,
              let town = simulation.settlements.first(where: { $0.id == bath.town }), town.population >= 300
        else { throw Failure("The eligible-town fixture placed no bathhouse") }
        try inspectPlacement(bath, renderer: renderer, foundation: foundation)

        let scrub = try Renderer(context: context, terrain: terrain,
            colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        var earlier = Simulation(seed: seed, terrain: terrain)
        earlier.advance(to: year - 1)
        scrub.updateScene(earlier)
        earlier.advance(to: year)
        scrub.updateScene(earlier)
        guard renderer.classicalBaths.map(\.town) == scrub.classicalBaths.map(\.town),
              renderer.classicalBaths.map({ $0.model.model }) == scrub.classicalBaths.map({ $0.model.model }),
              renderer.classicalBaths.map({ $0.pool.model }) == scrub.classicalBaths.map({ $0.pool.model })
        else { throw Failure("Bathhouse placement differs between direct-open and scrub") }

        let origin = bath.model.model.columns.3
        let up = bath.model.model.columns.2
        let forward = simd_normalize(SIMD2(up.x, up.z))
        let side = SIMD2(forward.y, -forward.x)
        let focus = SIMD2(origin.x, origin.z)
        let camera = focus + (forward * 22 + side * 10) / metres
        let eye = max(origin.y, renderer.scene.renderedTerrainHeight(at: camera)) + 15 / metres
        let view = RiverReviewView(seed: seed, year: year, hour: 14.2, season: 0.67,
            precipitation: 0, snow: false, animationTime: 25, eye: [camera.x, eye, camera.y],
            target: [origin.x, origin.y + 1.1 / metres, origin.z], fov: 46, width: 1440, height: 900,
            provenance: "CLA-08 bathhouse at \(town.name)")
        _ = try capture(view, named: "daylight", renderer: renderer, directory: directory)
        guard renderer.submittedBathSteam().isEmpty else { throw Failure("Bath steam was submitted in full sun") }
        var rain = view
        rain.precipitation = 0.69
        _ = try capture(rain, named: "rain", renderer: renderer, directory: directory)
        try inspectPlacement(bath, renderer: renderer, foundation: foundation)
        var dusk = view
        dusk.hour = 17.76
        _ = try capture(dusk, named: "dusk", renderer: renderer, directory: directory)
        let steam = renderer.submittedBathSteam()
        let pool = bath.pool.model.columns.3
        guard steam.count == 12, steam.filter({ $0.color.w > 0.06 }).count >= 6,
              steam.allSatisfy({ item in
                  let point = item.model.columns.3
                  return point.y > pool.y && point.y - pool.y < 2.05 / metres
                      && simd_distance(SIMD2(point.x, point.z), SIMD2(pool.x, pool.z)) < 1.40 / metres
              }) else { throw Failure("The dusk steam is missing or detached from the submitted pool") }
        _ = try capture(dusk, named: "replay", renderer: scrub, directory: directory)
        let repeatSteam = scrub.submittedBathSteam()
        guard steam.map(\.model) == repeatSteam.map(\.model), steam.map(\.color) == repeatSteam.map(\.color)
        else { throw Failure("Dusk steam changes on an identical replay") }
        print("PASS \(town.name), seed \(seed), year \(Int(year)): daylight and rain access, 12 dusk steam puffs, exact scrub replay")
    }
}
