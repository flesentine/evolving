import Foundation
import simd

enum RenaissanceTransitionCheck {
    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ reason: String) { errorDescription = reason }
    }

    static func run(directory: URL, seed: UInt64) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let terrain = WorldGen.generate(seed: seed)
        let context = try MetalContext()
        func renderer() throws -> Renderer {
            try Renderer(context: context, terrain: terrain, colorPixelFormat: .bgra8Unorm_srgb,
                         depthPixelFormat: .depth32Float)
        }
        var earlier = Simulation(seed: seed, terrain: terrain)
        earlier.advance(to: 6190)
        var boundary = earlier
        boundary.advance(to: RenaissanceInheritance.boundaryYear)
        var target = Simulation(seed: seed, terrain: terrain)
        target.advance(to: 6210)

        let direct = try renderer()
        direct.updateScene(target)
        guard let retained = direct.industrialRenaissanceLandmark,
              let town = target.settlements.first(where: { $0.id == retained.town && $0.isAlive }) else {
            let rejected = direct.industrialInheritanceRejections.sorted { $0.key.rawValue < $1.key.rawValue }
                .map { "\($0.key.rawValue): \($0.value)" }.joined(separator: ", ")
            throw Failure("No eligible Renaissance landmark survived into year 6210 for seed \(seed) [\(rejected)]")
        }
        for simulation in [earlier, boundary] {
            guard let before = simulation.settlements.first(where: { $0.id == town.id && $0.isAlive }),
                  before.x == town.x, before.z == town.z, before.name == town.name,
                  before.founded == town.founded else { throw Failure("The retained settlement centre changed") }
        }

        let scrub = try renderer()
        scrub.updateScene(earlier)
        scrub.updateScene(boundary)
        try checkSubmission(retained, in: scrub)
        let candidates = RenaissanceInheritance.candidates(mill: scrub.renaissanceMill, port: scrub.renaissancePort,
            workshops: scrub.submittedRenaissanceWorkshops(), towns: boundary.settlements.filter(\.isAlive))
        guard let original = candidates.first(where: {
            $0.name == retained.name && $0.town == retained.town && $0.footprint == retained.footprint
        }),
              original.clearance == retained.clearance, same(original.roof, retained.roof),
              same(original.boxes, retained.boxes), same(original.workshop, retained.workshop) else { throw Failure("The year-6199 static transforms changed") }
        scrub.updateScene(target)
        let jumped = try renderer()
        jumped.updateScene(earlier)
        jumped.updateScene(target)
        for replay in [direct, scrub, jumped] {
            guard let landmark = replay.industrialRenaissanceLandmark,
                  landmark.clearance == retained.clearance, landmark.name == retained.name,
                  landmark.town == retained.town, same(landmark.boxes, retained.boxes),
                  same(landmark.roof, retained.roof), same(landmark.workshop, retained.workshop) else { throw Failure("Landmark changed across access paths") }
            try checkSubmission(retained, in: replay)
        }

        let scene = direct.scene
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        let rail = FieldSurface.Mask(mesh: scene.railMesh)
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        for area in retained.clearance {
            guard !streetConflicts(area, in: [streets, scene.activityRoads, fields, rail]) else {
                throw Failure("Retained landmark overlaps an Industrial street, road, field, or rail")
            }
        }
        if let mill = retained.mill {
            guard original.mill?.wheelBase == mill.wheelBase,
                  FieldSurface.Mask(mesh: scene.yardMesh).coversFootprint(mill.yard),
                  !scene.riverField.intersectsFootprint(mill.yard),
                  !scene.riverBankFootprint.intersectsFootprint(mill.yard) else {
                throw Failure("Retained mill wheel or dry yard changed")
            }
        }

        var blocked = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        for area in candidates.flatMap(\.clearance) { blocked.solid.insertFootprint(area) }
        var blockedReasons: [RenaissanceInheritance.Rejection: Int] = [:]
        guard RenaissanceInheritance.select(candidates, towns: target.settlements, site: blocked,
                                              rejections: &blockedReasons) == nil else {
            throw Failure("A blocked landmark survived")
        }
        var clearance = FieldSurface.Mask()
        for area in retained.clearance { clearance.insertFootprint(area) }
        let baseline = CityBuilder.build(settlements: target.settlements, era: target.era, year: target.year,
            terrain: scene.terrain, seed: seed, riverField: scene.riverField,
            renderedGround: scene.renderedTerrainHeight(at:), renderedTint: scene.renderedTerrainTint(at:))
        let uploaded = Dictionary(grouping: direct.submittedBuildings(), by: \.path)
        for replay in [scrub, jumped] {
            let other = Dictionary(grouping: replay.submittedBuildings(), by: \.path)
            guard uploaded.keys == other.keys, uploaded.keys.allSatisfy({ path in
                same(uploaded[path, default: []].map(\.instance), other[path, default: []].map(\.instance))
            }) else { throw Failure("Industrial building transforms changed across access paths") }
            let directWalks = direct.industrialAccess + [direct.industrialMillAccess].compactMap { $0 }
            let otherWalks = replay.industrialAccess + [replay.industrialMillAccess].compactMap { $0 }
            guard directWalks.count == otherWalks.count,
                  zip(directWalks, otherWalks).allSatisfy({ $0.walk.a == $1.walk.a && $0.walk.b == $1.walk.b }) else {
                throw Failure("Industrial approaches changed across access paths")
            }
        }
        for path in scene.buildingMeshes.map(\.path) {
            if IndustrialHome.allCases.contains(where: { $0.path == path })
                || IndustrialWorks.allCases.contains(where: { $0.path == path }) { continue }
            let bounds = RiverPlacement.authoredBounds(path)
            var expected = baseline.buildings[path, default: []].filter {
                !clearance.intersectsFootprint(RiverPlacement.transformed(bounds, by: $0.model))
            }
            if path == RenaissanceHome.workshop.path, let workshop = retained.workshop { expected.append(workshop) }
            let actual = uploaded[path, default: []].map(\.instance)
            let lots = baseline.industrialPlots[path, default: [:]]
            let required = expected.filter { lots[$0.model.columns.3] == nil }
            let unchanged = actual.filter { lots[$0.model.columns.3] == nil }
            guard same(required, unchanged), actual.allSatisfy({ item in expected.contains { same(item, $0) } })
            else { throw Failure("Industrial \(path) changed outside the reservation or housing plots") }
        }

        let metres = RiverGraph.metresPerUnit
        let centre = (retained.footprint[0] + retained.footprint[2]) * 0.5
        let origin = retained.mill.map { NeolithicPeople.xz($0.wheelBase.columns.3) } ?? centre
        guard let axis = retained.roof?.model.columns.0 ?? retained.workshop?.model.columns.0 else {
            throw Failure("The landmark has no camera-facing axis")
        }
        let bank = simd_normalize(NeolithicPeople.xz(axis))
        let along = SIMD2(-bank.y, bank.x)
        let eye = origin + (along * 14 - bank * 12) / metres
        let level = max(scene.renderedTerrainHeight(at: centre), scene.renderedTerrainHeight(at: eye))
        let focus = (origin + centre) * 0.5
        var view = RiverReviewView(seed: seed, year: earlier.year, hour: 13.1, season: 0.67, precipitation: 0,
            snow: false, animationTime: 4, eye: [eye.x, level + 11 / metres, eye.y],
            target: [focus.x, level + 1.4 / metres, focus.y], fov: 49, width: 1440, height: 900,
            provenance: "REN-12 retained \(retained.name) at \(town.name)")
        for simulation in [earlier, boundary, target] {
            scrub.updateScene(simulation)
            view.year = simulation.year
            try capture(view, in: scrub, name: "year-\(Int(view.year))", directory: directory)
            if let mill = original.mill, simulation.year >= RenaissanceInheritance.boundaryYear {
                guard same(scrub.submittedRenaissanceWheel(), [mill.wheel(at: view.animationTime)]) else {
                    throw Failure("The submitted wheel changed across the transition")
                }
            }
        }
        try capture(view, in: direct, name: "year-6210-direct", directory: directory)
        try capture(view, in: jumped, name: "year-6210-jump", directory: directory)
        if let mill = retained.mill {
            let expected = [mill.wheel(at: view.animationTime)]
            guard same(direct.submittedRenaissanceWheel(), expected),
                  same(jumped.submittedRenaissanceWheel(), expected) else {
                throw Failure("The retained wheel changed on a direct open or scrub")
            }
        }
        print("PASS \(town.name), seed \(seed): centre stable from 6190, exact submitted \(retained.name) from 6199 to 6210")
        print("PASS town centre, direct-open and scrub parity, submitted clearance, and unaffected buildings")
        print("PASS blocked landmarks are suppressed")
    }

    private static func streetConflicts(_ area: [SIMD2<Float>], in masks: [FieldSurface.Mask]) -> Bool {
        masks.contains { $0.intersectsFootprint(area) }
    }

    private static func same(_ a: InstanceData, _ b: InstanceData) -> Bool {
        a.model == b.model && a.color == b.color && a.material == b.material
    }

    private static func same(_ a: InstanceData?, _ b: InstanceData?) -> Bool {
        switch (a, b) {
        case let (a?, b?): return same(a, b)
        case (nil, nil): return true
        default: return false
        }
    }

    private static func same(_ a: [InstanceData], _ b: [InstanceData]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { same($0, $1) }
    }

    private static func checkSubmission(_ landmark: RenaissanceInheritance.Landmark, in renderer: Renderer) throws {
        var geometry = CityBuilder.Geometry()
        _ = renderer.readSubmittedStaticInstances(into: &geometry)
        guard landmark.boxes.allSatisfy({ expected in geometry.boxes.filter { same($0, expected) }.count == 1 }),
              landmark.roof.map({ roof in geometry.gables.filter { same($0, roof) }.count == 1 }) ?? true,
              landmark.workshop.map({ workshop in
                  renderer.submittedRenaissanceWorkshops().filter { same($0, workshop) }.count == 1
              }) ?? true else {
            throw Failure("The landmark did not reach the draw buffers exactly once")
        }
    }

    private static func capture(_ view: RiverReviewView, in renderer: Renderer, name: String,
                                directory: URL) throws {
        try view.write(to: directory.appendingPathComponent(name + ".json"))
        NeolithicReference.apply(view, to: renderer)
        try Snapshot.write(renderer: renderer, width: view.width, height: view.height, time: view.animationTime,
                           to: directory.appendingPathComponent(name + ".png"))
    }
}
