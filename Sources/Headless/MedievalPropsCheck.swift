import Foundation
import simd

enum MedievalPropsCheck {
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
        var sim = Simulation(seed: seed, terrain: terrain)
        var kinds: Set<MedievalProps.Kind> = []
        var locations: Set<MedievalProps.Location> = []
        for year: Float in [3510, 4250, 4990] {
            sim.advance(to: year)
            renderer.updateScene(sim)
            let items = renderer.medievalProps
            guard !items.isEmpty else { throw Failure("No ordinary Medieval props at \(year)") }
            let buildings = Dictionary(grouping: renderer.submittedBuildings(), by: \.path)
            let surface = scene.activityStreets
            let quay = renderer.medievalQuay?.port.paving.mask
            let deck = FieldSurface.Mask(mesh: scene.classicalLandingMesh)
            var reserved = FieldSurface.Mask()
            for item in items {
                let candidates = buildings[item.kind.path] ?? []
                guard candidates.contains(where: { $0.instance.model == item.instance.model }),
                      !reserved.intersectsFootprint(item.outline),
                      !scene.activityRoads.intersectsFootprint(item.outline),
                      !scene.activityFields.intersectsFootprint(item.outline),
                      !scene.riverField.intersectsFootprint(item.outline),
                      !scene.riverBankFootprint.intersectsFootprint(item.outline)
                else { throw Failure("A submitted \(item.kind.rawValue) is missing or blocks a route, another prop, or water") }
                let model = item.instance.model.columns
                let base = model.3.y - 0.12 * model.1.y
                let top = item.location == .quay ? model.3.y + 0.42 * model.1.y : model.3.y
                let probes = BronzeHome.foundationSamples(item.outline)
                if item.location != .quay && surface.intersectsFootprint(item.outline) {
                    throw Failure("An inland prop overlaps the submitted walking surface")
                }
                for p in probes {
                    let y = item.location == .quay ? quay?.height(at: p) ?? deck.height(at: p)
                        : scene.renderedTerrainHeight(at: p)
                    guard let y, y >= base - 0.002 / metres, y <= top + 0.002 / metres
                    else { throw Failure("A submitted prop floats or is buried") }
                }
                if let port = renderer.medievalQuay?.port, item.location == .quay {
                    let toDeck = BronzeLayout.Walk(a: port.route.a, b: port.survey.root)
                    let deckLane = BronzeLayout.Walk(a: port.survey.root, b: port.survey.tip)
                    guard [port.route, port.doorway, toDeck, deckLane].allSatisfy({
                        !RiverPlacement.rectanglesOverlap($0.outline, item.outline)
                    }) else { throw Failure("A prop obstructs the dry waterfront lane") }
                }
                reserved.insertFootprint(item.outline)
                kinds.insert(item.kind)
            }
            renderer.updateScene(sim)
            let replay = renderer.medievalProps
            guard replay.count == items.count, zip(replay, items).allSatisfy({ a, b in
                a.kind == b.kind && a.location == b.location && a.instance.model == b.instance.model
            }) else { throw Failure("Medieval props changed on replay at \(year)") }
            let counts = MedievalProps.Location.allCases.map { location in
                "\(location.rawValue) \(items.count { $0.location == location })"
            }
            print("PASS seed 1, year \(Int(year)): \(counts.joined(separator: ", ")); supported submitted meshes, clear lanes, exact replay")
            for location in MedievalProps.Location.allCases where !locations.contains(location) {
                let candidates = items.filter { $0.location == location }
                guard let item = candidates.max(by: {
                    neighbours($0, in: candidates) < neighbours($1, in: candidates)
                }) else { continue }
                try capture(item, seed: seed, year: year, scene: scene, directory: directory)
                locations.insert(location)
            }
        }
        let required: Set<MedievalProps.Location> = [.market, .household, .barn, .quay]
        guard kinds.count == MedievalProps.Kind.allCases.count, locations.isSuperset(of: required) else {
            throw Failure("Missing a prop form or a market, barn, household, or quay fixture")
        }
    }

    private static func neighbours(_ item: MedievalProps.Item, in candidates: [MedievalProps.Item]) -> Int {
        let centre = item.instance.model.columns.3
        return candidates.count { simd_distance(centre, $0.instance.model.columns.3) < 3.2 / metres }
    }

    private static func capture(_ item: MedievalProps.Item, seed: UInt64, year: Float,
                                scene: WorldScene, directory: URL) throws {
        let origin = item.instance.model.columns.3
        let axis = simd_normalize(SIMD2(item.instance.model.columns.2.x, item.instance.model.columns.2.z))
        let side = SIMD2(axis.y, -axis.x)
        let point = SIMD2(origin.x, origin.z)
        let eye = point + axis * (4 / metres) + side * (6 / metres)
        let ground = scene.renderedTerrainHeight(at: eye)
        let view = RiverReviewView(seed: seed, year: year, hour: 9.5, season: 0.67,
            precipitation: 0, snow: false, animationTime: 25,
            eye: [eye.x, max(ground, origin.y) + 3 / metres, eye.y],
            target: [origin.x, origin.y + 0.26 / metres, origin.z], fov: 51,
            width: 1440, height: 900, provenance: "MED-09 \(item.location.rawValue)")
        try view.write(to: directory.appendingPathComponent(item.location.rawValue + ".json"))
    }
}
