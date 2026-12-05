import Foundation
import simd

enum MedievalManorCheck {
    private static let metres = RiverGraph.metresPerUnit

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    static func run(directory: URL, seed: UInt64) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let terrain = WorldGen.generate(seed: seed)
        let context = try MetalContext()
        func makeRenderer() throws -> Renderer {
            try Renderer(context: context, terrain: terrain, colorPixelFormat: .bgra8Unorm_srgb,
                         depthPixelFormat: .depth32Float)
        }

        let year: Float = 4900
        var simulation = Simulation(seed: seed, terrain: terrain)
        let scrub = try makeRenderer()
        simulation.advance(to: MedievalManor.firstYear - 1)
        scrub.updateScene(simulation)
        guard scrub.medievalManor == nil,
              !scrub.submittedBuildings().contains(where: { $0.path == MedievalManor.path })
        else { throw Failure("The manor appears before the late Medieval window") }
        simulation.advance(to: year)
        scrub.updateScene(simulation)
        let direct = try makeRenderer()
        var fresh = Simulation(seed: seed, terrain: terrain)
        fresh.advance(to: year)
        direct.updateScene(fresh)
        guard let manor = direct.medievalManor else { throw Failure("No eligible fortified manor for seed \(seed) at \(Int(year))") }
        let assets = direct.submittedBuildings()
        let submitted = assets.filter { $0.path == MedievalManor.path }.map(\.instance.model)
        guard submitted == [manor.manor.model] else {
            throw Failure("Expected exactly one GPU-submitted manor, found \(submitted.count)")
        }
        guard scrub.submittedBuildings().filter({ $0.path == MedievalManor.path }).map(\.instance.model) == submitted,
              scrub.medievalManor?.approach.a == manor.approach.a,
              scrub.medievalManor?.approach.b == manor.approach.b,
              scrub.medievalManor?.town == manor.town
        else { throw Failure("Expected one submitted manor with an identical direct-open and scrub placement") }
        let scene = direct.scene
        guard !scene.activityFields.intersectsFootprint(manor.precinct),
              !scene.activityRoads.intersectsFootprint(manor.precinct),
              !scene.riverBankFootprint.intersectsFootprint(manor.precinct),
              !scene.riverField.intersectsFootprint(manor.precinct, margin: 1.2 / metres)
        else { throw Failure("The fortified precinct intersects a crop, road, bank, or wet footprint") }

        var solids = FieldSurface.Mask()
        for item in assets where item.path != MedievalManor.path {
            let bounds = RiverPlacement.authoredBounds(item.path)
            if bounds.count == 4 { solids.insertFootprint(RiverPlacement.transformed(bounds, by: item.instance.model)) }
        }
        for outline in direct.submittedStructureFootprints() { solids.insertFootprint(outline) }
        guard !solids.intersectsFootprint(manor.precinct), !solids.intersectsFootprint(manor.approach.outline)
        else { throw Failure("The manor or approach intersects other submitted structures") }

        let axis = simd_normalize(manor.approach.b - manor.approach.a)
        let side = SIMD2(axis.y, -axis.x)
        for distance: Float in [-0.40, 0, 0.40] {
            let shift = side * (distance / metres)
            let walk = BronzeLayout.Walk(a: manor.approach.a + shift, b: manor.approach.b + shift)
            guard ClassicalPaving.connected(walk, on: [scene.activityStreets]),
                  !scene.riverField.intersectsFootprint(walk.outline) else {
                throw Failure("The submitted lane does not connect street, gate and court")
            }
        }
        try checkMesh(manor, scene: scene, axis: axis, side: side)

        let towns = fresh.settlements.filter(\.isAlive)
        let site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        let anchor = manor.approach.a
        let shoulder = side * (17 / metres)
        let line = CityBuilder.StreetLine(points: [anchor - shoulder, anchor + shoulder], width: 1.24 / metres)
        var blocked = FieldSurface.Mask()
        let reach: Float = 60 / metres
        blocked.insertFootprint([anchor + SIMD2(-reach, -reach), anchor + SIMD2(reach, -reach),
                                 anchor + SIMD2(reach, reach), anchor + SIMD2(-reach, reach)])
        guard MedievalManor.place(year: year, seed: seed, towns: towns, lines: [line],
                  scene: scene, site: site, streets: scene.activityStreets, occupied: blocked) == nil,
              MedievalManor.place(year: year, seed: seed, towns: towns, lines: [line],
                  scene: scene, site: site, streets: FieldSurface.Mask(), occupied: FieldSurface.Mask()) == nil
        else { throw Failure("A blocked or disconnected site still produced a manor") }

        let p = NeolithicPeople.xz(manor.manor.model.columns.3)
        let grade = manor.manor.model.columns.3.y
        for name in ["approach", "overhead"] {
            let high = name == "overhead"
            let eye = high ? p - axis * (8 / metres) + side * (6 / metres)
                : manor.entrance - axis * (25 / metres) + side * (18 / metres)
            let elevation = max(grade, scene.renderedTerrainHeight(at: eye)) + (high ? 52 : 12) / metres
            let view = RiverReviewView(seed: seed, year: year, hour: 13.4, season: 0.61,
                precipitation: 0, snow: false, animationTime: 17.4,
                eye: [eye.x, elevation, eye.y], target: [p.x, grade + 1.1 / metres, p.y],
                fov: high ? 38 : 40, width: 1280, height: 800, provenance: "MED-12 \(name)")
            try view.write(to: directory.appendingPathComponent(name + ".json"))
            NeolithicReference.apply(view, to: direct)
            try Snapshot.write(renderer: direct, width: view.width, height: view.height,
                               time: view.animationTime, to: directory.appendingPathComponent(name + ".png"))
        }
        let town = towns.first { $0.id == manor.town }?.name ?? String(manor.town)
        print("PASS one fortified manor at \(town), seed \(seed), year \(Int(year)); grounded entrance and exact replay")
        print("PASS blocked and disconnected sites reject the manor")
        simulation.advance(to: Era.renaissance.startYear)
        scrub.updateScene(simulation)
        let expected: [simd_float4x4]
        if let retained = scrub.renaissanceMedievalLandmark, retained.path == MedievalManor.path {
            expected = [retained.instance.model]
        } else {
            expected = []
        }
        let submittedManors = scrub.submittedBuildings().filter { $0.path == MedievalManor.path }.map(\.instance.model)
        guard scrub.medievalManor == nil, submittedManors == expected else {
            throw Failure("A manor was generated outside Medieval or differs from the retained landmark")
        }
        print("PASS new manors start at year \(Int(MedievalManor.firstYear)); Renaissance only submits exact inheritance")
    }

    private static func checkMesh(_ manor: MedievalManor.Placement, scene: WorldScene,
                                  axis: SIMD2<Float>, side: SIMD2<Float>) throws {
        let asset = try CivMesh.load(named: MedievalManor.path + ".civmesh")
        let model = manor.manor.model
        let vertices = asset.vertices.map { NeolithicPeople.xyz(model * SIMD4($0.position, 1)) }
        let lowest = model.columns.3.y - MedievalManor.foundationDepth
        let base = vertices.filter { abs($0.y - lowest) < 0.002 / metres }
        guard !base.isEmpty, base.allSatisfy({ vertex in
            scene.renderedTerrainHeight(at: SIMD2(vertex.x, vertex.z)) >= vertex.y - 0.002 / metres
        }) else { throw Failure("An authored foundation skirt floats above submitted terrain") }

        func hitsMesh(_ p: SIMD2<Float>, height: Float) -> Bool {
            let origin = SIMD3(p.x, height, p.y)
            let ray = SIMD3(axis.x, 0, axis.y)
            for i in stride(from: 0, to: asset.indices.count, by: 3) {
                let a = vertices[Int(asset.indices[i])]
                let u = (vertices[Int(asset.indices[i + 1])] - a) * metres
                let v = (vertices[Int(asset.indices[i + 2])] - a) * metres
                let h = simd_cross(ray, v)
                let det = simd_dot(u, h)
                guard abs(det) > 0.000001 else { continue }
                let delta = (origin - a) * metres
                let s = simd_dot(delta, h) / det
                let cross = simd_cross(delta, u)
                let t = simd_dot(ray, cross) / det
                let distance = simd_dot(v, cross) / det
                if s >= 0, t >= 0, s + t <= 1, distance >= 0, distance <= 5 { return true }
            }
            return false
        }

        let grade = scene.renderedTerrainHeight(at: manor.entrance)
        for x in stride(from: Float(-1.25), through: 1.25, by: 0.25) {
            let origin = manor.entrance + (side * x - axis * 2.5) / metres
            for y: Float in [0.3, 1.1, 2.0] {
                guard !hitsMesh(origin, height: grade + y / metres) else {
                    throw Failure("An authored stone face closes the usable entrance")
                }
            }
        }
        let flank = manor.entrance - (side * 3.1 + axis * 2.5) / metres
        guard hitsMesh(flank, height: grade + 1.1 / metres) else {
            throw Failure("The entrance test did not detect the flanking gate tower")
        }
    }
}
