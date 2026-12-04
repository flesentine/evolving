import Foundation
import simd

enum MedievalParishCheck {
    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    static func run(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let seed: UInt64 = 1
        let terrain = WorldGen.generate(seed: seed)
        var simulation = Simulation(seed: seed, terrain: terrain)
        let renderer = try Renderer(context: MetalContext(), terrain: terrain,
            colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        let scene = renderer.scene
        let metres = RiverGraph.metresPerUnit
        var framed = false
        for year: Float in [3510, 4250, 4990] {
            simulation.advance(to: year)
            renderer.updateScene(simulation)
            let parishes = renderer.medievalParishes
            guard !parishes.isEmpty else { throw Failure("No eligible parish church at \(year)") }
            guard Set(parishes.map(\.town)).count == parishes.count,
                  let paving = scene.classicalPavingMesh else { throw Failure("Duplicate parish or missing church access") }
            let uploaded = Dictionary(grouping: renderer.submittedBuildings(), by: \.path)
            let surface = FieldSurface.Mask(mesh: paving)
            let streets = FieldSurface.Mask(mesh: scene.streetMesh)
            let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
            for parish in parishes {
                let model = parish.church.model
                let placements = [(MedievalParish.path, [parish.church]),
                                  (MedievalParish.markerPath, parish.stones), (MedievalParish.wallPath, parish.walls)]
                for (path, items) in placements {
                    let instances = uploaded[path] ?? []
                    guard items.allSatisfy({ item in instances.contains { $0.instance.model == item.model } }) else {
                        throw Failure("An accepted parish asset was not submitted")
                    }
                }
                let floor = model.columns.3.y
                let bottom = floor - 1.5 * model.columns.1.y
                let tolerance: Float = 0.002 / metres
                let stoneBounds = (parish.stones + parish.walls).map {
                    RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: $0.model)
                }
                for outline in parish.foundations + stoneBounds {
                    guard !fields.intersectsFootprint(outline), !streets.intersectsFootprint(outline),
                          !scene.activityRoads.intersectsFootprint(outline),
                          !scene.riverBankFootprint.intersectsFootprint(outline),
                          !scene.riverField.intersectsFootprint(outline) else {
                        throw Failure("Parish structure intersects crops, road, bank, or water")
                    }
                }
                let grade = parish.foundations.flatMap(BronzeHome.foundationSamples).map(scene.renderedTerrainHeight(at:))
                guard grade.allSatisfy({ $0 >= bottom - tolerance && $0 <= floor + tolerance }),
                      parish.stones.count >= 3, parish.walls.count >= 2 else {
                    throw Failure("Unsupported church foundation or incomplete churchyard")
                }
                for (item, outline) in zip(parish.stones + parish.walls, stoneBounds) {
                    let base = item.model.columns.3.y - item.model.columns.1.y * 0.5
                    let top = item.model.columns.3.y + item.model.columns.1.y * 0.5
                    guard BronzeHome.foundationSamples(outline).allSatisfy({
                        let y = scene.renderedTerrainHeight(at: $0)
                        return y >= base - tolerance && y < top
                    }), !surface.intersectsFootprint(outline) else {
                        throw Failure("Unsupported churchyard stone or obstructed gate")
                    }
                }
                let d = simd_normalize(parish.walk.b - parish.walk.a)
                let side = SIMD2(d.y, -d.x) * (0.32 / metres)
                for offset in [SIMD2<Float>.zero, side, -side] {
                    let walk = BronzeLayout.Walk(a: parish.walk.a + offset, b: parish.walk.b + offset)
                    guard ClassicalPaving.connected(walk, on: [surface, streets, scene.activityRoads]) else {
                        throw Failure("Parish entrance lane disconnected on the submitted mesh")
                    }
                }
                guard surface.covers(parish.gate),
                      simd_distance(parish.walk.a, parish.threshold) <= 0.201 / metres else {
                    throw Failure("Parish gate or west doorway does not meet its path")
                }
            }
            renderer.updateScene(simulation)
            let replay = renderer.medievalParishes
            guard replay.count == parishes.count else { throw Failure("Parish count changed on replay") }
            for (first, second) in zip(parishes, replay) {
                let boxes = (first.stones + first.walls).map(\.model)
                let repeated = (second.stones + second.walls).map(\.model)
                guard first.town == second.town, first.church.model == second.church.model,
                      first.walk.a == second.walk.a, first.walk.b == second.walk.b,
                      boxes == repeated else { throw Failure("Parish layouts changed on replay") }
            }
            print("PASS \(year): \(parishes.count) submitted churches, \(parishes.reduce(0) { $0 + $1.stones.count }) grounded yard markers, dry three-track entrances and exact replay")
            if !framed, let largest = parishes.max(by: { $0.stones.count < $1.stones.count }) {
                let model = largest.church.model
                let origin = SIMD3(model.columns.3.x, model.columns.3.y, model.columns.3.z)
                let front = simd_normalize(SIMD3(model.columns.2.x, 0, model.columns.2.z))
                let side = SIMD3(front.z, 0, -front.x)
                let streetOffset = front * Float(24) + side * Float(12)
                let yardOffset = front * Float(7) + side * Float(18)
                let cameras: [(String, SIMD3<Float>)] = [
                    ("street", streetOffset + SIMD3<Float>(0, 12, 0)),
                    ("yard", yardOffset + SIMD3<Float>(0, 11, 0)),
                    ("overhead", front * Float(3) + SIMD3<Float>(0, 44, 0))
                ]
                for (label, offset) in cameras {
                    let eye = origin + offset / metres
                    let target = origin + front * (2.7 / metres) + SIMD3(0, 2.5 / metres, 0)
                    let view = RiverReviewView(seed: seed, year: year, hour: 14.1, season: 0.67,
                        precipitation: 0, snow: false, animationTime: 25, eye: [eye.x, eye.y, eye.z],
                        target: [target.x, target.y, target.z], fov: 48, width: 1440, height: 900,
                        provenance: "MED-05 parish \(label)")
                    try view.write(to: directory.appendingPathComponent(label + ".json"))
                }
                framed = true
            }
        }
    }
}
