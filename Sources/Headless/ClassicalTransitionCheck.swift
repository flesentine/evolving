import Foundation
import simd

enum ClassicalTransitionCheck {
    private static let metres = RiverGraph.metresPerUnit

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ reason: String) { errorDescription = reason }
    }

    private static func exact(_ a: InstanceData, _ b: InstanceData) -> Bool {
        a.model == b.model && a.material == b.material && a.color == b.color
    }

    static func run(directory: URL, seed: UInt64) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let context = try MetalContext(), terrain = WorldGen.generate(seed: seed)
        func renderer() throws -> Renderer {
            try Renderer(context: context, terrain: terrain,
                colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        }
        var late = Simulation(seed: seed, terrain: terrain)
        late.advance(to: 3490)
        var boundary = late
        boundary.advance(to: ClassicalInheritance.boundaryYear)
        var medieval = Simulation(seed: seed, terrain: terrain)
        medieval.advance(to: 3510)
        let direct = try renderer()
        direct.updateScene(medieval)
        guard let fragment = direct.medievalClassicalFragment,
              let town = medieval.settlements.first(where: { $0.id == fragment.town && $0.isAlive }) else {
            print("SUPPRESSED Classical fragment, seed \(seed), year 3510")
            return
        }
        let submitted = direct.submittedClassicalFragment(fragment)
        guard submitted.count == fragment.pieces.count,
              zip(submitted, fragment.pieces).allSatisfy({ exact($0, $1) }) else {
            throw Failure("Medieval masonry was not submitted with its recorded transforms")
        }
        for time in [late, boundary] {
            guard let source = time.settlements.first(where: { $0.id == town.id && $0.isAlive }),
                  source.name == town.name, source.x == town.x, source.z == town.z,
                  source.founded == town.founded else { throw Failure("The transition moved the settlement") }
        }
        try checkClearance(direct, fragment: fragment, simulation: medieval)

        let scrub = try renderer()
        scrub.updateScene(boundary)
        guard let sourceGate = scrub.classicalGates.first(where: { $0.town == town.id && $0.centre == fragment.gateCentre }),
              fragment.pieces.allSatisfy({ retained in
                  scrub.submittedGate(sourceGate).boxes.filter { original in exact(original, retained) }.count == 1
              })
        else { throw Failure("Submitted source wall pieces differ at year 3499") }
        scrub.updateScene(late)
        let oldGate = scrub.classicalGates.first { gate in
            gate.town == town.id && fragment.pieces.allSatisfy { retained in
                scrub.submittedGate(gate).boxes.contains { exact($0, retained) }
            }
        }
        var forward = late
        forward.advance(to: 3510)
        scrub.updateScene(forward)
        guard let replay = scrub.medievalClassicalFragment, fragment.town == replay.town,
              fragment.gateCentre == replay.gateCentre,
              replay.pieces.count == fragment.pieces.count,
              zip(replay.pieces, fragment.pieces).allSatisfy({ exact($0, $1) }),
              zip(submitted, scrub.submittedClassicalFragment(replay)).allSatisfy({ exact($0, $1) }),
              scrub.submittedClassicalFragment(replay).count == submitted.count else {
            throw Failure("Medieval inheritance differs on direct-open and cross-era scrub")
        }

        let point = fragment.foundations.map { NeolithicPeople.xz($0.model.columns.3) }.reduce(.zero, +)
            / Float(fragment.foundations.count)
        let side = simd_normalize(point - sourceGate.centre)
        let forwardFromGate = sourceGate.outward
        let scene = direct.scene
        let target = point * 0.76 + sourceGate.centre * 0.24
        let eye = target + (forwardFromGate * 14 + side * 8) / metres
        let height = max(scene.renderedTerrainHeight(at: eye), scene.renderedTerrainHeight(at: target))
        var view = RiverReviewView(seed: seed, year: 3490, hour: 14.1, season: 0.67, precipitation: 0,
            snow: false, animationTime: 25, eye: [eye.x, height + 8.5 / metres, eye.y],
            target: [target.x, scene.renderedTerrainHeight(at: target) + 1.28 / metres, target.y],
            fov: 48, width: 1440, height: 900, provenance: "CLA-13 wall at \(town.name)")
        for state in [late, boundary, medieval] {
            direct.updateScene(state)
            view.year = state.year
            let name = "year-\(Int(state.year))"
            try view.write(to: directory.appendingPathComponent(name + ".json"))
            NeolithicReference.apply(view, to: direct)
            try Snapshot.write(renderer: direct, width: view.width, height: view.height, time: view.animationTime,
                               to: directory.appendingPathComponent(name + ".png"))
        }
        print("PASS \(town.name), seed \(seed): \(submitted.count) exact wall and coping pieces from year 3499; town centre and scrub agree")
        if oldGate != nil { print("PASS the same pieces are present in the matched year-3490 view") }
        else { print("The exact wall witness is year 3499; the year-3490 view shows the earlier setting") }
    }

    private static func checkClearance(_ renderer: Renderer, fragment: ClassicalInheritance.Fragment,
                                       simulation: Simulation) throws {
        let scene = renderer.scene
        var reserved = FieldSurface.Mask()
        for outline in fragment.clearance { reserved.insertFootprint(outline) }
        let crops = FieldSurface.Mask(mesh: scene.fieldMesh)
        guard fragment.clearance.allSatisfy({ outline in
            !scene.riverField.intersectsFootprint(outline) && !scene.riverBankFootprint.intersectsFootprint(outline)
                && !scene.activityRoads.intersectsFootprint(outline)
                && !scene.activityStreets.intersectsFootprint(outline) && !crops.intersectsFootprint(outline)
        }) else { throw Failure("An inherited wall overlaps a submitted road, street, crop, or wet footprint") }
        let baseline = CityBuilder.build(settlements: simulation.settlements, era: simulation.era,
            year: simulation.year, terrain: scene.terrain, seed: simulation.seed,
            riverField: scene.riverField, renderedGround: scene.renderedTerrainHeight(at:),
            renderedTint: scene.renderedTerrainTint(at:))
        let uploaded = Dictionary(grouping: renderer.submittedBuildings(), by: \.path)
        let landmarks = MedievalParish.paths + [Renderer.medievalGatePath, MedievalFarm.path, MedievalManor.path] + MedievalQuay.paths
        let medievalPaths = Set(MedievalHome.allCases.map(\.path) + landmarks + MedievalProps.Kind.allCases.map(\.path))
        for path in scene.buildingMeshes.map(\.path) {
            if medievalPaths.contains(path) {
                let bounds = RiverPlacement.authoredBounds(path)
                guard (uploaded[path] ?? []).allSatisfy({
                    !reserved.intersectsFootprint(RiverPlacement.transformed(bounds, by: $0.instance.model))
                }) else { throw Failure("A Medieval landmark or house overlaps the retained wall") }
                continue
            }
            let bounds = RiverPlacement.authoredBounds(path)
            let expected = (baseline.buildings[path] ?? []).filter { instance in
                !reserved.intersectsFootprint(RiverPlacement.transformed(bounds, by: instance.model))
            }
            let actual = (uploaded[path] ?? []).map(\.instance)
            guard expected.count == actual.count, zip(expected, actual).allSatisfy({ exact($0, $1) })
            else { throw Failure("Medieval building transforms changed beyond the inherited wall reservation") }
        }
        for (piece, footprint) in zip(fragment.foundations, fragment.footprints) {
            let bottom = piece.model.columns.3.y - piece.model.columns.1.y * 0.5
            guard BronzeHome.foundationSamples(footprint).allSatisfy({ scene.renderedTerrainHeight(at: $0) > bottom })
            else { throw Failure("Retained wall foundation floats") }
        }
        print("PASS wall foundation, dry clearance, and exact unaffected Medieval building transforms")
    }
}
