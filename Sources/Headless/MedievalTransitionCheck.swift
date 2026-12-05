import Foundation
import simd

enum MedievalTransitionCheck {
    private static let metres = RiverGraph.metresPerUnit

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
        earlier.advance(to: 4990)
        var boundary = earlier
        boundary.advance(to: MedievalInheritance.boundaryYear)
        var target = Simulation(seed: seed, terrain: terrain)
        target.advance(to: 5010)

        let direct = try renderer()
        direct.updateScene(target)
        guard let landmark = direct.renaissanceMedievalLandmark,
              let town = target.settlements.first(where: { $0.id == landmark.town && $0.isAlive }) else {
            throw Failure("No eligible retained Medieval landmark for seed \(seed)")
        }
        for state in [earlier, boundary] {
            guard let townBefore = state.settlements.first(where: { $0.id == town.id && $0.isAlive }),
                  townBefore.name == town.name, townBefore.x == town.x, townBefore.z == town.z,
                  townBefore.founded == town.founded else { throw Failure("The retained settlement centre moved") }
        }

        let scrub = try renderer()
        scrub.updateScene(boundary)
        let candidates = MedievalInheritance.candidates(manor: scrub.medievalManor, parishes: scrub.medievalParishes)
        let source = scrub.submittedBuildings().filter {
            $0.path == landmark.path && exact($0.instance, landmark.instance)
        }
        guard source.count == 1 else { throw Failure("Retained transform has no exact submitted witness at year 4999") }

        // Advance through both a pre-boundary scene and the boundary itself.
        scrub.updateScene(earlier)
        scrub.updateScene(target)
        guard let replay = scrub.renaissanceMedievalLandmark, replay.town == landmark.town,
              replay.path == landmark.path, replay.clearance == landmark.clearance,
              exact(replay.instance, landmark.instance),
              exactSubmission(landmark, in: direct), exactSubmission(replay, in: scrub)
        else { throw Failure("Submitted retention differs after opening or scrubbing") }
        let jumped = try renderer()
        jumped.updateScene(earlier)
        jumped.updateScene(target)
        guard exactSubmission(landmark, in: jumped) else {
            throw Failure("Scrubbing directly from 4990 bypassed exact boundary retention")
        }

        let scene = direct.scene
        var exclusions = FieldSurface.Mask()
        exclusions.insertFootprint(landmark.clearance)
        let crop = FieldSurface.Mask(mesh: scene.fieldMesh)
        guard !scene.activityRoads.intersectsFootprint(landmark.clearance),
              !scene.activityStreets.intersectsFootprint(landmark.clearance),
              !scene.riverBankFootprint.intersectsFootprint(landmark.clearance),
              !scene.riverField.intersectsFootprint(landmark.clearance),
              !crop.intersectsFootprint(landmark.clearance),
              !direct.submittedStructureFootprints().contains(where: exclusions.intersectsFootprint)
        else { throw Failure("Retained landmark disagrees with submitted street, crop, structure, or water") }

        let baseline = CityBuilder.build(settlements: target.settlements, era: target.era,
            year: target.year, terrain: scene.terrain, seed: seed, riverField: scene.riverField,
            renderedGround: scene.renderedTerrainHeight(at:), renderedTint: scene.renderedTerrainTint(at:))
        let uploaded = Dictionary(grouping: direct.submittedBuildings(), by: \.path)
        for path in scene.buildingMeshes.map(\.path) where path != landmark.path {
            let bounds = RiverPlacement.authoredBounds(path)
            let expected = baseline.buildings[path, default: []].filter {
                !exclusions.intersectsFootprint(RiverPlacement.transformed(bounds, by: $0.model))
            }
            let actual = uploaded[path, default: []].map(\.instance)
            guard actual.count == expected.count, zip(actual, expected).allSatisfy({ exact($0, $1) })
            else { throw Failure("Renaissance instances of \(path) changed outside the reservation") }
        }

        var blocked = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        for candidate in candidates { blocked.solid.insertFootprint(candidate.clearance) }
        guard MedievalInheritance.select(candidates, towns: target.settlements, site: blocked) == nil
        else { throw Failure("A blocked boundary landmark survived") }

        let p = NeolithicPeople.xz(landmark.instance.model.columns.3)
        let forward = simd_normalize(NeolithicPeople.xz(landmark.instance.model.columns.2))
        let side = SIMD2(forward.y, -forward.x)
        let eye = p + (forward * 30 + side * 18) / metres
        let grade = max(scene.renderedTerrainHeight(at: eye), scene.renderedTerrainHeight(at: p))
        var view = RiverReviewView(seed: seed, year: earlier.year, hour: 13.4, season: 0.61,
            precipitation: 0, snow: false, animationTime: 17.4,
            eye: [eye.x, grade + 16 / metres, eye.y], target: [p.x, grade + 1.1 / metres, p.y],
            fov: 42, width: 1280, height: 800, provenance: "MED-13 retained landmark at \(town.name)")
        for state in [earlier, boundary, target] {
            scrub.updateScene(state)
            view.year = state.year
            let name = "year-\(Int(state.year))"
            try view.write(to: directory.appendingPathComponent(name + ".json"))
            NeolithicReference.apply(view, to: scrub)
            try Snapshot.write(renderer: scrub, width: view.width, height: view.height,
                               time: view.animationTime, to: directory.appendingPathComponent(name + ".png"))
        }
        print("PASS \(town.name), seed \(seed): \(landmark.path) exact from year 4999 into year 5010")
        print("PASS town centre, direct-open and cross-era scrub, submitted clearance, and unaffected buildings")
        print("PASS blocked boundary landmarks are suppressed")
    }

    private static func exact(_ a: InstanceData, _ b: InstanceData) -> Bool {
        a.model == b.model && a.color == b.color && a.material == b.material
    }

    private static func exactSubmission(_ landmark: MedievalInheritance.Landmark, in renderer: Renderer) -> Bool {
        let paths = [MedievalManor.path, MedievalParish.path]
        let submissions = renderer.submittedBuildings().filter { paths.contains($0.path) }
        return submissions.count == 1 && submissions[0].path == landmark.path
            && exact(submissions[0].instance, landmark.instance)
    }
}
