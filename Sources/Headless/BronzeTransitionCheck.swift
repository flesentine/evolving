import Foundation
import simd

enum BronzeTransitionCheck {
    private static let metres = RiverGraph.metresPerUnit
    private typealias Submitted = (path: String, instance: InstanceData)
    private static let paths = Set(BronzeHome.allCases.map(\.path))

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ description: String) { errorDescription = description }
    }

    private static func exact(_ a: Submitted, _ b: Submitted) -> Bool {
        a.path == b.path && a.instance.model == b.instance.model
            && a.instance.color == b.instance.color && a.instance.material == b.instance.material
    }

    private static func bronze(_ renderer: Renderer) -> [Submitted] {
        renderer.submittedBuildings().filter { paths.contains($0.path) }
    }

    static func run(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let context = try MetalContext()
        var saved = false
        for seed: UInt64 in [8, 1, 10] {
            let terrain = WorldGen.generate(seed: seed)
            var late = Simulation(seed: seed, terrain: terrain)
            late.advance(to: 1990)
            var boundary = late
            boundary.advance(to: 1999)
            var classical = Simulation(seed: seed, terrain: terrain)
            classical.advance(to: 2010)
            let renderer = try Renderer(context: context, terrain: terrain,
                colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
            // Direct open before any Bronze scene is submitted.
            renderer.updateScene(classical)
            let direct = bronze(renderer)
            let retained = renderer.classicalBronzeHomes
            let owners = Dictionary(grouping: retained, by: \.settlement)
            guard !direct.isEmpty, direct.count == retained.count,
                  owners.values.allSatisfy({ $0.count <= 2 }),
                  retained.allSatisfy({ home in direct.filter { exact(($0.path, $0.instance), (home.path, home.instance)) }.count == 1 })
            else { throw Failure("Wrong retained house count or submitted transform in seed \(seed)") }
            for id in owners.keys {
                guard let a = boundary.settlements.first(where: { $0.id == id && $0.isAlive }),
                      let b = classical.settlements.first(where: { $0.id == id && $0.isAlive }),
                      a.name == b.name, a.founded == b.founded, a.x == b.x, a.z == b.z
                else { throw Failure("An inherited settlement moved or is extinct") }
            }
            try clearance(renderer, retained: retained, simulation: classical)
            try pedestrianClearance(renderer, retained: retained, seed: seed, directory: directory)
            renderer.updateScene(boundary, refreshRoads: true)
            let original = bronze(renderer)
            guard direct.allSatisfy({ home in original.filter { exact(home, $0) }.count == 1 }) else {
                throw Failure("A retained home is absent from the submitted year-1999 boundary")
            }
            renderer.updateScene(late)
            let year1990 = bronze(renderer)
            var scrub = late
            scrub.advance(to: 2010)
            renderer.updateScene(scrub)
            let forward = bronze(renderer)
            guard direct.count == forward.count, zip(direct, forward).allSatisfy({ exact($0, $1) })
            else { throw Failure("Direct open and forward scrub differ in seed \(seed)") }
            print("PASS seed \(seed): \(direct.count) exact year-1999 homes across \(owners.count) living settlements, dry clearances and identical forward scrub")
            try roadHistory(seed: seed, terrain: terrain, context: context)

            if !saved {
                for town in late.settlements where town.isAlive {
                    guard classical.settlements.contains(where: {
                        $0.id == town.id && $0.isAlive && $0.x == town.x && $0.z == town.z
                    }) else { continue }
                    let matches = owners[town.id, default: []].filter { home in
                        year1990.contains { exact($0, (home.path, home.instance)) }
                    }
                    guard matches.count == 2 else { continue }
                    try capture(renderer, late: late, classical: classical, town: town, homes: matches, directory: directory)
                    print("PASS \(town.name), seed \(seed): two exact homes and the same settlement centre at 1990 and 2010")
                    saved = true
                    break
                }
            }
            var medieval = classical
            medieval.advance(to: Era.medieval.startYear)
            renderer.updateScene(medieval)
            guard bronze(renderer).isEmpty, renderer.classicalBronzeHomes.isEmpty else {
                throw Failure("Classical retention leaked into Medieval")
            }
        }
        guard saved else { throw Failure("No settlement has two matching 1990/2010 homes in the review matrix") }
    }

    /// Bronze houses must not depend on how old the cached road mesh is.
    /// Find two Bronze years with the same living-settlement count, submit the
    /// later year through a stale cache and then force a fresh road rebuild.
    private static func roadHistory(seed: UInt64, terrain: Terrain, context: MetalContext) throws {
        var scan = Simulation(seed: seed, terrain: terrain)
        var counts: [Int] = []
        for year in 810...1990 {
            scan.advance(to: Float(year))
            counts.append(scan.settlements.reduce(0) { $1.isAlive ? $0 + 1 : $0 })
        }
        var pair: (start: Int, target: Int)?
        for start in counts.indices {
            for target in (start + 1)..<counts.count where counts[target] == counts[start] {
                if pair == nil || target - start > pair!.target - pair!.start {
                    pair = (810 + start, 810 + target)
                }
            }
        }
        guard let pair else {
            throw Failure("Seed \(seed): no two Bronze years share a living-settlement count")
        }

        var start = Simulation(seed: seed, terrain: terrain)
        start.advance(to: Float(pair.start))
        var target = start
        target.advance(to: Float(pair.target))
        let renderer = try Renderer(context: context, terrain: terrain,
            colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        renderer.updateScene(start)
        renderer.updateScene(target)
        let cached = bronze(renderer)
        renderer.updateScene(target, refreshRoads: true)
        let refreshed = bronze(renderer)
        guard cached.count == refreshed.count, zip(cached, refreshed).allSatisfy({ exact($0, $1) }) else {
            throw Failure("Seed \(seed): year-\(pair.target) Bronze layout depends on cached "
                + "year-\(pair.start) roads despite an unchanged living-settlement count")
        }
        print("PASS seed \(seed): year-\(pair.target) Bronze layout matches with stale and fresh "
            + "year-\(pair.start) road caches")
    }

    private static func pedestrianClearance(_ renderer: Renderer, retained: [BronzeInheritance.Home],
                                            seed: UInt64, directory: URL) throws {
        var mask = FieldSurface.Mask()
        for home in retained { mask.insertFootprint(home.footprint) }
        let output = directory.appendingPathComponent("pedestrian-probe.png")
        let radius = 0.20 / metres
        var pedestrians = 0
        for tick in 0..<80 {
            let time = Float(tick) * 0.137
            try Snapshot.write(renderer: renderer, width: 64, height: 40, time: time, to: output)
            let origins = renderer.submittedPersonOrigins()
            pedestrians += origins.count
            for point in origins {
                let footprint = [point - SIMD2(radius, radius), point + SIMD2(radius, -radius),
                                 point + SIMD2(radius, radius), point + SIMD2(-radius, radius)]
                guard !mask.intersectsFootprint(footprint) else {
                    throw Failure("Seed \(seed), t=\(time) s: a Classical pedestrian crosses a retained home")
                }
            }
        }
        try FileManager.default.removeItem(at: output)
        guard pedestrians > 0 else { throw Failure("Seed \(seed): no Classical pedestrians submitted") }
        print("PASS seed \(seed): \(pedestrians) pedestrian placements over 80 frames clear of all retained homes")
    }

    private static func clearance(_ renderer: Renderer, retained: [BronzeInheritance.Home],
                                  simulation: Simulation) throws {
        let scene = renderer.scene
        let masks = [scene.activityRoads, scene.activityStreets, scene.riverBankFootprint,
                     FieldSurface.Mask(mesh: scene.fieldMesh)]
        let buildings = renderer.submittedBuildings().filter { !paths.contains($0.path) }
        let staticFootprints = buildings.map {
            RiverPlacement.transformed(RiverPlacement.authoredBounds($0.path), by: $0.instance.model)
        } + renderer.submittedStructureFootprints()
        var reserve = FieldSurface.Mask()
        for home in retained {
            let grade = home.instance.model.columns.3.y
            let samples = BronzeHome.foundationSamples(home.footprint)
            let supported = samples.allSatisfy { point in
                    let height = scene.renderedTerrainHeight(at: point)
                    return !scene.terrain.isWater(x: point.x, z: point.y)
                        && height <= grade + 0.005 / metres && height >= grade - BronzeHome.skirtDepth / metres
            }
            let wet = scene.riverField.intersectsFootprint(home.footprint, margin: 2 / metres)
            let surface = masks.firstIndex { $0.intersectsFootprint(home.footprint) }
            let structure = staticFootprints.contains { RiverPlacement.rectanglesOverlap(home.footprint, $0) }
            let neighbour = reserve.intersectsFootprint(home.footprint)
            guard supported, !wet, surface == nil, !structure, !neighbour else {
                throw Failure("Seed \(simulation.seed), town \(home.settlement), \(home.path): "
                    + "unsupported=\(!supported), wet=\(wet), road/street/bank/field slot=\(String(describing: surface)), "
                    + "structure=\(structure), inherited neighbour=\(neighbour)")
            }
            reserve.insertFootprint(home.clearance)
        }
        // Unconstrained Classical buildings must retain their exact
        // transforms and materials. Run the normal builder independently.
        let baseline = CityBuilder.build(settlements: simulation.settlements, era: simulation.era,
            year: simulation.year, terrain: scene.terrain, seed: simulation.seed, riverField: scene.riverField,
            renderedGround: scene.renderedTerrainHeight(at:), renderedTint: scene.renderedTerrainTint(at:))
        let civic = baseline.buildings.keys.sorted().filter { $0.hasPrefix("__") }.flatMap { path in
            baseline.buildings[path, default: []].map { (path, $0) }
        }
        let aqueduct = baseline.aqueductBoxes.map {
            RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: $0.model)
        } + baseline.arches.map {
            RiverPlacement.transformed(RiverPlacement.bounds(Geometry.arch()), by: $0.model)
        }
        guard civic.allSatisfy({ item in buildings.contains { exact(item, $0) } }),
              aqueduct.allSatisfy({ staticFootprints.contains($0) })
        else { throw Failure("A Classical civic landmark or part of an aqueduct was displaced") }
        print("PASS exact Classical civic landmarks and aqueducts")
        let currentHousing = Set(ClassicalHome.allCases.map(\.path) + [ClassicalForum.basilica])
        let expected = baseline.buildings.keys.sorted().flatMap { path in
            baseline.buildings[path, default: []].compactMap { item -> Submitted? in
                let footprint = RiverPlacement.transformed(RiverPlacement.authoredBounds(path), by: item.model)
                return reserve.intersectsFootprint(footprint) ? nil : (path, item)
            }
        }
        let retainedCatalog = buildings.filter { !currentHousing.contains($0.path) }
        guard expected.count == retainedCatalog.count,
              expected.allSatisfy({ item in retainedCatalog.contains { exact(item, $0) } })
        else { throw Failure("A Classical building outside the reserved footprints changed") }
    }

    private static func capture(_ renderer: Renderer, late: Simulation, classical: Simulation, town: Settlement,
                                homes: [BronzeInheritance.Home], directory: URL) throws {
        let centre = SIMD2(town.x, town.z)
        let middle = homes.map { NeolithicPeople.xz($0.instance.model.columns.3) }.reduce(.zero, +) / 2
        let focus = middle * 0.59 + centre * 0.41
        let outward = simd_normalize(middle - centre)
        let side = SIMD2(-outward.y, outward.x)
        let eyeXZ = focus + (outward * 31 + side * 14) / metres
        let scene = renderer.scene
        let base = max(scene.renderedTerrainHeight(at: eyeXZ), scene.renderedTerrainHeight(at: focus))
        var view = RiverReviewView(seed: late.seed, year: 1990, hour: 14.2, season: 0.67,
            precipitation: 0, snow: false, animationTime: 25,
            eye: [eyeXZ.x, base + 44 / metres, eyeXZ.y],
            target: [focus.x, scene.renderedTerrainHeight(at: focus), focus.y],
            fov: 49, width: 1440, height: 900, provenance: "BRZ-12 exact continuity at \(town.name)")
        for sim in [late, classical] {
            renderer.updateScene(sim)
            view.year = sim.year
            let name = "year-\(Int(sim.year))"
            try view.write(to: directory.appendingPathComponent(name + ".json"))
            NeolithicReference.apply(view, to: renderer)
            _ = try Snapshot.write(renderer: renderer, width: view.width, height: view.height,
                time: view.animationTime, to: directory.appendingPathComponent(name + ".png"))
        }
    }
}
