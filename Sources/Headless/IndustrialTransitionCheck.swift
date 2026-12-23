import Foundation
import simd

enum IndustrialTransitionCheck {
    private static func same(_ a: InstanceData, _ b: InstanceData) -> Bool {
        a.model == b.model && a.color == b.color && a.material == b.material
    }

    static func run(directory: URL, seed: UInt64) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let terrain = WorldGen.generate(seed: seed)
        let context = try MetalContext()
        func renderer() throws -> Renderer {
            try Renderer(context: context, terrain: terrain, colorPixelFormat: .bgra8Unorm_srgb,
                         depthPixelFormat: .depth32Float)
        }
        var early = Simulation(seed: seed, terrain: terrain)
        early.advance(to: 7390)
        var boundary = early
        boundary.advance(to: IndustrialInheritance.boundaryYear)
        var target = Simulation(seed: seed, terrain: terrain)
        target.advance(to: 7410)
        let direct = try renderer()
        direct.updateScene(target)
        guard let retained = direct.modernIndustrial else { throw SnapshotError.write("IND-13 no eligible structure") }
        let building = retained.building
        let scene = direct.scene
        guard let town = target.settlements.first(where: { $0.id == building.town && $0.isAlive }) else {
            throw SnapshotError.write("IND-13 missing Modern town")
        }
        for simulation in [early, boundary] {
            guard let original = simulation.settlements.first(where: { $0.id == town.id && $0.isAlive }),
                  original.name == town.name, original.founded == town.founded,
                  original.x == town.x, original.z == town.z else {
                throw SnapshotError.write("IND-13 town identity or centre changed")
            }
        }
        let metres = RiverGraph.metresPerUnit
        let centre = NeolithicPeople.xz(building.instance.model.columns.3)
        let right = SIMD2(building.front.y, -building.front.x)
        let eye = centre + (building.front * 16 + right * 9) / metres
        let level = building.instance.model.columns.3.y
        let view = RiverReviewView(seed: seed, year: target.year, hour: 14, season: 0.67, precipitation: 0,
            snow: false, animationTime: 4, eye: [eye.x, max(scene.renderedTerrainHeight(at: eye), level) + 10 / metres, eye.y],
            target: [centre.x, level + 1.5 / metres, centre.y], fov: 51, width: 1440, height: 900,
            provenance: "IND-13 retained \(building.path) at \(town.name)")
        func capture(_ renderer: Renderer, _ year: Float, _ suffix: String = "") throws {
            var record = view
            record.year = year
            let name = "year-\(Int(year))" + suffix
            try record.write(to: directory.appendingPathComponent(name + ".json"))
            NeolithicReference.apply(record, to: renderer)
            try Snapshot.write(renderer: renderer, width: record.width, height: record.height,
                               time: record.animationTime, to: directory.appendingPathComponent(name + ".png"))
        }
        func submitted(_ renderer: Renderer) -> Bool {
            renderer.submittedBuildings().filter { $0.path == building.path && same($0.instance, building.instance) }.count == 1
        }
        let scrub = try renderer()
        scrub.updateScene(early)
        try capture(scrub, early.year)
        let visibleEarlier = submitted(scrub)
        print("IND-13 \(town.name) \(building.path), present at 7390: \(visibleEarlier)")
        scrub.updateScene(boundary)
        guard submitted(scrub) else { throw SnapshotError.write("IND-13 missing submitted 7399 original") }
        try capture(scrub, boundary.year)
        var source = CityBuilder.Geometry()
        _ = scrub.readSubmittedStaticInstances(into: &source)
        let candidates = IndustrialInheritance.candidates(source, towns: boundary.settlements.filter(\.isAlive))
        var blocked = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        for candidate in candidates { blocked.solid.insertFootprint(candidate.footprint) }
        guard IndustrialInheritance.select(candidates, towns: target.settlements.filter(\.isAlive),
                                          site: blocked, scene: scene) == nil else {
            throw SnapshotError.write("IND-13 blocked site retained a building")
        }
        scrub.updateScene(target)
        let jumped = try renderer()
        jumped.updateScene(early)
        jumped.updateScene(target)
        // Match the renderer’s carved placement heights, including the supported bank slopes.
        let baseline = CityBuilder.build(settlements: target.settlements, era: target.era, year: target.year,
            terrain: scene.terrain, seed: seed, riverField: scene.riverField, renderedGround: scene.renderedTerrainHeight(at:),
            renderedTint: scene.renderedTerrainTint(at:))
        // Only eligible ground-level residential and commercial entries may be replaced.
        let submittedDirect = direct.submittedBuildings()
        let expected = Dictionary(grouping: submittedDirect, by: \.path)
        // MOD-08 parks vehicles in the same imported mesh batches. Count
        // structures separately, but compare every batch on replay below.
        let vehicles = Set(ModernVehicle.allCases.map(\.path))
        let structures = submittedDirect.filter { !vehicles.contains($0.path) }
        guard structures.count == baseline.buildings.values.reduce(1, { $0 + $1.count }) else {
            throw SnapshotError.write("IND-13 building count changed beyond the retained landmark")
        }
        for (path, originals) in baseline.buildings {
            let eligible = baseline.modernPlots[path, default: [:]]
            let fixed = originals.filter { eligible[$0.model.columns.3] == nil }
            let uploaded = expected[path, default: []].map(\.instance)
            guard uploaded.count >= fixed.count, zip(fixed, uploaded).allSatisfy({ same($0, $1) }) else {
                throw SnapshotError.write("IND-13 changed protected building \(path)")
            }
        }
        for (renderer, suffix) in [(direct, ""), (scrub, "-scrub"), (jumped, "-jump")] {
            guard submitted(renderer), let result = renderer.modernIndustrial,
                  result.building.town == town.id, result.building.footprint == building.footprint,
                  result.walk.a == retained.walk.a, result.walk.b == retained.walk.b,
                  result.landing == retained.landing, result.apron == retained.apron else {
                throw SnapshotError.write("IND-13 retained structure or approach changed on replay \(suffix)")
            }
            try capture(renderer, target.year, suffix)
            let uploaded = Dictionary(grouping: renderer.submittedBuildings(), by: \.path)
            for mesh in scene.buildingMeshes {
                let actual = uploaded[mesh.path, default: []].map(\.instance)
                let wanted = expected[mesh.path, default: []].map(\.instance)
                guard actual.count == wanted.count, zip(actual, wanted).allSatisfy({ same($0, $1) }) else {
                    throw SnapshotError.write("IND-13 unexpected change to \(mesh.path)")
                }
            }
            let world = renderer.scene
            let pavement = FieldSurface.Mask(mesh: world.classicalPavingMesh)
            let streets = FieldSurface.Mask(mesh: world.streetMesh)
            let roads = world.activityRoads
            let masks = [streets, roads, pavement]
            guard let mesh = world.buildingMeshes.first(where: { $0.path == building.path })?.mesh else {
                throw SnapshotError.write("IND-13 missing submitted heritage mesh")
            }
            let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
            let lowFaces = UnsafeBufferPointer(start: vertices, count: mesh.vertexCount).map(\.position)
                .filter { $0.y > 0 && $0.y <= 0.20 }
            guard let lip = lowFaces.map(\.z).max() else { throw SnapshotError.write("IND-13 missing step") }
            let edge = lowFaces.filter { $0.z == lip }
            let step = (edge.reduce(edge[0], simd_min) + edge.reduce(edge[0], simd_max)) * 0.5
            for offset: Float in [-0.35, 0, 0.35] {
                let lipPoint = building.instance.model * SIMD4(step.x + offset, step.y, step.z, 1)
                guard let level = pavement.height(at: NeolithicPeople.xz(lipPoint)),
                      (0...0.20 / metres).contains(lipPoint.y - level) else {
                    throw SnapshotError.write("IND-13 exposed or buried door threshold")
                }
            }
            guard !streets.intersectsFootprint(building.footprint), !roads.intersectsFootprint(building.footprint),
                  pavement.coversFootprint(result.landing),
                  roads.covers(result.walk.b) || streets.covers(result.walk.b),
                  ClassicalPaving.connected(.init(a: building.door, b: result.walk.a), on: masks),
                  ClassicalPaving.connected(result.walk, on: masks) else {
                throw SnapshotError.write("IND-13 lost the submitted entrance connection")
            }
            let fields = FieldSurface.Mask(mesh: world.fieldMesh)
            let rail = FieldSurface.Mask(mesh: world.railMesh)
            for area in [building.footprint, result.landing, result.apron] {
                guard !fields.intersectsFootprint(area), !rail.intersectsFootprint(area),
                      !world.riverField.intersectsFootprint(area), !world.riverBankFootprint.intersectsFootprint(area) else {
                    throw SnapshotError.write("IND-13 wet or obstructed reservation")
                }
            }
        }
        print("PASS IND-13 \(town.name) centre 7390–7410, exact 7399 \(building.path), connected access, blocked rejection, stable Modern frontages and three access paths")
    }
}
