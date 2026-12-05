import Foundation
import simd

enum MedievalFarmCheck {
    private static let metres = RiverGraph.metresPerUnit

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    static func run(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let seed: UInt64 = 1
        let terrain = WorldGen.generate(seed: seed)
        let renderer = try Renderer(context: MetalContext(), terrain: terrain,
            colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        let scene = renderer.scene
        var simulation = Simulation(seed: seed, terrain: terrain)
        var framed = false
        for year: Float in [3510, 4250, 4990] {
            simulation.advance(to: year)
            renderer.updateScene(simulation)
            let farms = renderer.medievalFarms
            guard !farms.isEmpty, let fields = scene.fieldMesh else { throw Failure("No Medieval holding at \(year)") }
            let barns = renderer.submittedBuildings().filter { $0.path == MedievalFarm.path }
            guard barns.count == farms.count else { throw Failure("Not all accepted barns were submitted") }
            try inspectFields(fields, in: scene)
            for farm in farms {
                guard barns.contains(where: { $0.instance.model == farm.barn.model }) else {
                    throw Failure("Barn transform differs from the submitted instance")
                }
                try inspect(farm, in: scene)
            }
            let geometry = indexedPositions(fields)
            renderer.updateScene(simulation)
            let repeated = renderer.medievalFarms
            guard repeated.count == farms.count, let replayedMesh = scene.fieldMesh,
                  geometry == indexedPositions(replayedMesh) else {
                throw Failure("Submitted Medieval fields changed on replay")
            }
            for (a, b) in zip(farms, repeated) {
                guard a.town == b.town, a.barn.model == b.barn.model,
                      a.croft == b.croft, a.strips == b.strips,
                      a.entry.a == b.entry.a, a.entry.b == b.entry.b,
                      a.headland.a == b.headland.a, a.headland.b == b.headland.b
                else { throw Failure("Medieval holding or access changed on replay") }
            }
            let stripCount = farms.reduce(0) { $0 + $1.strips.count }
            print("PASS seed 1, year \(Int(year)): \(farms.count) barns and crofts, \(stripCount) strips, \(geometry.count / 3) dry faces; supported access and exact replay")

            if !framed, let farm = farms.max(by: { $0.strips.count < $1.strips.count }) {
                try capture(farm, year: year, seed: seed, scene: scene, directory: directory)
                let towns = simulation.settlements.filter(\.isAlive)
                let alternate = CityBuilder.build(settlements: simulation.settlements, era: .medieval,
                    year: year, terrain: scene.terrain, seed: seed, riverField: scene.riverField)
                let roadless = BronzeLayout.Site(terrain: scene.terrain, river: scene.riverField,
                    renderedGround: scene.renderedTerrainHeight(at:), roads: FieldSurface.Mask(), banks: scene.riverBankFootprint)
                let rejected = MedievalFarm.place(towns: towns, streetLines: alternate.streetLines, seed: seed,
                    year: year, scene: scene, site: roadless, streets: FieldSurface.Mask(), civic: FieldSurface.Mask())
                guard rejected.holdings.isEmpty, rejected.fields.indices.isEmpty else {
                    throw Failure("A holding was submitted without access to a rendered road")
                }
                print("PASS same world with no submitted approaches emits no holdings")
                framed = true
            }
        }
    }

    private static func inspect(_ farm: MedievalFarm.Holding, in scene: WorldScene) throws {
        let soil = scene.activityFields
        let floor = farm.barn.model.columns.3.y
        let bottom = floor - 1.30 / metres
        let base = BronzeHome.foundationSamples(farm.foundation).map(scene.renderedTerrainHeight(at:))
        let epsilon: Float = 0.002 / metres
        guard base.allSatisfy({ $0 >= bottom - epsilon && $0 <= floor + epsilon }),
              !soil.intersectsFootprint(farm.foundation),
              !scene.activityRoads.intersectsFootprint(farm.foundation),
              !scene.activityStreets.intersectsFootprint(farm.foundation),
              !scene.riverBankFootprint.intersectsFootprint(farm.foundation),
              !scene.riverField.intersectsFootprint(farm.foundation) else {
            throw Failure("Unsupported barn or foundation overlaps the working surfaces")
        }
        guard farm.strips.count >= 3 else { throw Failure("Incomplete strip field") }
        let tracks = [scene.activityStreets, scene.activityRoads]
        guard FieldSurface.Mask(mesh: scene.streetMesh).covers(farm.entry.b),
              abs(scene.renderedTerrainHeight(at: farm.entry.a) - floor) <= 0.32 / metres else {
            throw Failure("Barn entrance fails to meet the lane or road")
        }
        for walk in [farm.entry, farm.headland] {
            let direction = simd_normalize(walk.b - walk.a)
            let cross = SIMD2(direction.y, -direction.x)
            for shift: Float in [-0.29, 0, 0.29] {
                let offset = cross * (shift / metres)
                guard ClassicalPaving.connected(.init(a: walk.a + offset, b: walk.b + offset), on: tracks)
                else { throw Failure("A barn or headland approach has a gap") }
            }
        }
        for outline in [farm.croft] + farm.strips {
            let middle = outline.reduce(SIMD2<Float>.zero, +) * 0.25
            let inside = outline.map { middle + ($0 - middle) * 0.86 }
            guard (inside + [middle]).allSatisfy(soil.covers),
                  !scene.riverField.intersectsFootprint(outline), !scene.activityRoads.intersectsFootprint(outline),
                  !scene.activityStreets.intersectsFootprint(outline) else {
                throw Failure("A submitted parcel is incomplete or conflicts with a route")
            }
            let mouth = (outline[0] + outline[1]) * 0.5
            let routePoint = farm.headland.a
            let along = simd_normalize(farm.headland.b - routePoint)
            let landing = routePoint + along * simd_dot(mouth - routePoint, along)
            let inFromEdge = simd_normalize(middle - mouth)
            guard scene.activityStreets.covers(landing), soil.covers(mouth + inFromEdge * (0.20 / metres)),
                  simd_distance(mouth, landing) < 1 / metres else {
                throw Failure("A strip or croft does not open onto its shared headland")
            }
        }
    }

    private static func indexedPositions(_ mesh: Mesh) -> [SIMD3<Float>] {
        guard let indexBuffer = mesh.indexBuffer else { return [] }
        let indices = indexBuffer.contents().assumingMemoryBound(to: UInt32.self)
        let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        return (0..<mesh.indexCount).map { vertices[Int(indices[$0])].position }
    }

    private static func inspectFields(_ mesh: Mesh, in scene: WorldScene) throws {
        let positions = indexedPositions(mesh)
        guard !positions.isEmpty else { throw Failure("No uploaded field indices") }
        for i in stride(from: 0, to: positions.count, by: 3) {
            let face = positions[i..<(i + 3)]
            let outline = face.map { SIMD2($0.x, $0.z) }
            guard !scene.riverField.intersectsFootprint(outline),
                  !scene.riverBankFootprint.intersectsFootprint(outline),
                  !scene.activityRoads.intersectsFootprint(outline),
                  !scene.activityStreets.intersectsFootprint(outline) else {
                throw Failure("A field triangle overlaps water, banks or paving")
            }
            for v in face {
                let ground = scene.renderedTerrainHeight(at: SIMD2(v.x, v.z))
                guard abs(v.y - ground - FieldSurface.cropLift) <= 0.008 / metres else {
                    throw Failure("A field triangle floats or cuts into the submitted terrain")
                }
            }
        }
    }

    private static func capture(_ farm: MedievalFarm.Holding, year: Float, seed: UInt64,
                                scene: WorldScene, directory: URL) throws {
        let front = simd_normalize(farm.entry.b - farm.entry.a)
        let side = simd_normalize(farm.headland.b - farm.headland.a)
        let centre = (farm.headland.a + farm.headland.b) * 0.5
        let barn = SIMD2(farm.barn.model.columns.3.x, farm.barn.model.columns.3.z)
        let townside = barn + front * (23 / metres) - side * (10 / metres)
        let fieldside = centre - front * (17 / metres) + side * (15 / metres)
        let cameras: [(String, SIMD2<Float>, Float, SIMD2<Float>)] = [
            ("approach", townside, 12, barn),
            ("strips", fieldside, 15, centre - front * (6 / metres)),
            ("overhead", centre - front * (9 / metres), 54, centre - front * (6 / metres))
        ]
        for (name, eye, up, target) in cameras {
            let ground = scene.renderedTerrainHeight(at: target)
            let elevation = max(ground, scene.renderedTerrainHeight(at: eye)) + up / metres
            let view = RiverReviewView(seed: seed, year: year, hour: 14.1, season: 0.67,
                precipitation: 0, snow: false, animationTime: 25, eye: [eye.x, elevation, eye.y],
                target: [target.x, ground + 0.8 / metres, target.y], fov: 48, width: 1440, height: 900,
                provenance: "MED-07 \(name)")
            try view.write(to: directory.appendingPathComponent(name + ".json"))
        }
    }
}
