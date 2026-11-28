import Foundation
import simd

enum BronzeCommunalCheck {
    private static let metres = RiverGraph.metresPerUnit

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ description: String) { errorDescription = description }
    }

    static func run(directory: URL) throws {
        try fixture()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let context = try MetalContext()
        for seed: UInt64 in [8, 1, 10] {
            let terrain = WorldGen.generate(seed: seed)
            var sim = Simulation(seed: seed, terrain: terrain)
            let renderer = try Renderer(context: context, terrain: terrain,
                colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
            let years: [Float] = seed == 8 ? [1699, 1700, 1990, 1999, 2000] : [1990]
            for year in years {
                sim.advance(to: year)
                renderer.updateScene(sim)
                if year < 1700 || year >= 2000 {
                    guard renderer.scene.bronzeCommunal == nil else { throw Failure("Enclosure appeared in year \(year)") }
                    print("PASS seed \(seed) year \(Int(year)): communal enclosure absent")
                    continue
                }
                guard let enclosure = renderer.scene.bronzeCommunal else {
                    throw Failure("No eligible communal court at seed \(seed), year \(year)")
                }
                let first = try inspect(renderer, enclosure: enclosure)
                print("PASS seed \(seed) year \(Int(year)): one enclosure with \(enclosure.banks.vertexCount / 3) bank triangles and \(enclosure.ground.indexCount / 3) court and approach triangles")
                if seed == 8 && year == 1990 {
                    try capture(renderer, plan: enclosure.plan, directory: directory)
                    renderer.updateScene(sim)
                    guard let rebuilt = renderer.scene.bronzeCommunal,
                          try inspect(renderer, enclosure: rebuilt) == first
                    else { throw Failure("Late communal mesh differs after rebuild") }
                    print("PASS exact submitted geometry on rebuild")
                }
            }
        }
    }

    private static func fixture() throws {
        var dry = WorldGen.generate(seed: 8, size: 65)
        dry.height = Array(repeating: 24 / metres, count: dry.height.count)
        dry.lakeWater = []
        var flooded = dry
        flooded.lakeWater = Array(repeating: 26 / metres, count: flooded.height.count)
        let court = BronzeLayout.Court(town: 3, centre: .zero)
        func square(_ radius: Float) -> [SIMD2<Float>] {
            [SIMD2(-radius, -radius), SIMD2(radius, -radius),
             SIMD2(radius, radius), SIMD2(-radius, radius)].map { $0 / metres }
        }
        var paths = FieldSurface.Mask()
        paths.insertFootprint(square(3))
        func plan(_ terrain: Terrain, _ year: Float,
                  ground: @escaping (SIMD2<Float>) -> Float, blocked: Bool = false) -> BronzeCommunal.Plan? {
            var site = BronzeLayout.Site(terrain: terrain, river: nil, renderedGround: ground,
                                        roads: FieldSurface.Mask(), banks: FieldSurface.Mask())
            if blocked { site.solid.insertFootprint(square(100)) }
            return BronzeCommunal.plan(year: year, seed: 8, courts: [court, court], site: site, paths: paths)
        }
        let flat: (SIMD2<Float>) -> Float = { _ in 24 / metres }
        guard plan(dry, 1700, ground: flat) != nil, plan(dry, 1999.99, ground: flat) != nil,
              plan(dry, 1699.99, ground: flat) == nil, plan(dry, 2000, ground: flat) == nil,
              plan(flooded, 1990, ground: flat) == nil,
              plan(dry, 1990, ground: { 24 / metres + $0.x * 0.7 }) == nil,
              plan(dry, 1990, ground: flat, blocked: true) == nil
        else { throw Failure("Eligible, flooded, steep, occupied or date-boundary fixture failed") }
        print("PASS eligible flat upland and suppression on flooded, steep, occupied and out-of-era sites")
    }

    private static func inspect(_ renderer: Renderer,
        enclosure: (plan: BronzeCommunal.Plan, banks: Mesh, ground: Mesh)) throws -> [UInt32] {
        let scene = renderer.scene
        let plan = enclosure.plan
        let paths = scene.activityStreets
        let surface = FieldSurface.Mask(mesh: enclosure.ground)
        var walls = FieldSurface.Mask()
        var obstacles = FieldSurface.Mask()
        for item in renderer.submittedBuildings() {
            obstacles.insertFootprint(RiverPlacement.transformed(
                RiverPlacement.authoredBounds(item.path), by: item.instance.model))
        }
        for pen in scene.bronzePens {
            for area in BronzeEnclosures.footprints(pen) { obstacles.insertFootprint(area) }
        }
        for group in renderer.bronzeHerds {
            obstacles.insertFootprint(group.outline)
            for route in group.routes.compactMap({ $0 }) { obstacles.insertFootprint(route.outline) }
        }
        let masks = [obstacles, scene.activityRoads, scene.activityStreets, scene.riverBankFootprint,
                     FieldSurface.Mask(mesh: scene.fieldMesh), FieldSurface.Mask(mesh: scene.cerealMesh),
                     FieldSurface.Mask(mesh: scene.bronzeAccessMesh)]
        func dryAndClear(_ polygon: [SIMD2<Float>]) -> Bool {
            !scene.riverField.intersectsFootprint(polygon)
                && !masks.contains { $0.intersectsFootprint(polygon) }
                && polygon.allSatisfy { !scene.terrain.isWater(x: $0.x, z: $0.y) }
        }
        func relief(_ p: SIMD3<Float>) -> Float {
            (p.y - scene.renderedTerrainHeight(at: SIMD2(p.x, p.z))) * metres
        }
        let bank = enclosure.banks.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        var fingerprint: [UInt32] = []
        var toe = false
        var crest = false
        for i in stride(from: 0, to: enclosure.banks.vertexCount, by: 3) {
            let vertices = (0..<3).map { bank[i + $0].position }
            let polygon = vertices.map { SIMD2($0.x, $0.z) }
            let heights = vertices.map(relief)
            guard dryAndClear(polygon), heights.allSatisfy({ (-0.27...0.98).contains($0) })
            else { throw Failure("Bank geometry is wet, obstructed or unsupported") }
            toe = toe || heights.contains { $0 < -0.20 }
            crest = crest || heights.contains { $0 > 0.5 }
            walls.insertFootprint(polygon)
            fingerprint += vertices.flatMap { [$0.x.bitPattern, $0.y.bitPattern, $0.z.bitPattern] }
        }
        guard toe, crest, let indexBuffer = enclosure.ground.indexBuffer else {
            throw Failure("Missing anchored stone bank or submitted court")
        }
        let ground = enclosure.ground.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let indices = indexBuffer.contents().assumingMemoryBound(to: UInt32.self)
        for i in stride(from: 0, to: enclosure.ground.indexCount, by: 3) {
            let vertices = (0..<3).map { ground[Int(indices[i + $0])].position }
            let polygon = vertices.map { SIMD2($0.x, $0.z) }
            guard dryAndClear(polygon), !walls.intersectsFootprint(polygon),
                  vertices.allSatisfy({ abs(relief($0) - 0.04) < 0.006 })
            else { throw Failure("Court or approach intersects an obstacle or floats") }
            fingerprint += vertices.flatMap { [$0.x.bitPattern, $0.y.bitPattern, $0.z.bitPattern] }
        }
        let side = SIMD2(-plan.inward.y, plan.inward.x)
        guard [-1.8, -1.0, 0, 1.0, 1.8].allSatisfy({
                  !walls.covers(plan.gate + side * (Float($0) / metres))
              }), zip(plan.boundary, plan.boundary.dropFirst()).allSatisfy({ walls.covers(($0 + $1) * 0.5) }),
              plan.access.flatMap({ $0.samples(step: 0.2 / metres) }).allSatisfy({ surface.covers($0) || paths.covers($0) }),
              plan.court.map({ plan.centre + ($0 - plan.centre) * 0.9 }).allSatisfy(surface.covers),
              surface.covers(plan.gate), surface.covers(plan.centre)
        else { throw Failure("Broken wall, blocked entrance or missing shared court connection") }
        return fingerprint
    }

    private static func capture(_ renderer: Renderer, plan: BronzeCommunal.Plan, directory: URL) throws {
        let side = SIMD2(-plan.inward.y, plan.inward.x)
        let cases: [(String, SIMD2<Float>, SIMD2<Float>, Float, Float)] = [
            ("overhead", plan.centre, plan.centre - plan.inward * (10 / metres), 44, 49),
            ("entrance", plan.gate + plan.inward * (4 / metres),
                plan.gate + (side * 6 - plan.inward * 12) / metres, 9, 52),
        ]
        for (name, p, eye, elevation, fov) in cases {
            let scene = renderer.scene
            let ground = scene.renderedTerrainHeight(at: p)
            let base = max(ground, scene.renderedTerrainHeight(at: eye))
            let view = RiverReviewView(seed: 8, year: 1990, hour: 14.5, season: 0.67,
                precipitation: 0, snow: false, animationTime: 24,
                eye: [eye.x, base + elevation / metres, eye.y], target: [p.x, ground, p.y],
                fov: fov, width: 1440, height: 900, provenance: "BRZ-11 late Bronze communal enclosure \(name)")
            try view.write(to: directory.appendingPathComponent(name + ".json"))
            NeolithicReference.apply(view, to: renderer)
            _ = try Snapshot.write(renderer: renderer, width: view.width, height: view.height,
                time: view.animationTime, to: directory.appendingPathComponent(name + ".png"))
        }
    }
}
