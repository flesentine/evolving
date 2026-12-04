import Foundation
import simd

enum MedievalHouseCheck {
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
        let forms = MedievalHome.allCases
        let types = Dictionary(uniqueKeysWithValues: forms.map { ($0.path, $0) })
        for form in forms { try checkRoof(form, in: scene) }
        var framed: Set<MedievalHome> = []
        let metres = RiverGraph.metresPerUnit
        for year: Float in [3510, 4250, 4990] {
            simulation.advance(to: year)
            renderer.updateScene(simulation)
            let items = renderer.submittedBuildings().filter { types[$0.path] != nil }
            guard !items.isEmpty else { throw Failure("No ordinary Medieval houses at year \(year)") }
            let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
            let streets = FieldSurface.Mask(mesh: scene.streetMesh)
            let laneAccess = FieldSurface.Mask(mesh: scene.classicalPavingMesh)
            var used = FieldSurface.Mask()
            for item in items {
                guard let form = types[item.path] else { continue }
                let model = item.instance.model
                let outline = RiverPlacement.transformed(RiverPlacement.authoredBounds(item.path), by: model)
                let foundation = RiverPlacement.transformed(form.foundationBounds, by: model)
                let elevations = BronzeHome.foundationSamples(foundation).map(scene.renderedTerrainHeight(at:))
                let floor = model.columns.3.y
                let tolerance: Float = 0.001 / metres
                guard elevations.allSatisfy({
                    $0 <= floor + tolerance && $0 >= floor - form.skirt * model.columns.1.y - tolerance
                }), !used.intersectsFootprint(outline), !fields.intersectsFootprint(outline),
                    !streets.intersectsFootprint(outline), !laneAccess.intersectsFootprint(foundation),
                    !scene.activityRoads.intersectsFootprint(outline),
                    !scene.riverBankFootprint.intersectsFootprint(outline),
                    !scene.riverField.intersectsFootprint(outline, margin: 1.5 / metres)
                else { throw Failure("Unsupported or obstructed \(item.path) in year \(year)") }
                used.insertFootprint(outline)
            }
            renderer.updateScene(simulation)
            let replay = renderer.submittedBuildings().filter { types[$0.path] != nil }
            guard replay.count == items.count, zip(replay, items).allSatisfy({
                $0.path == $1.path && $0.instance.model == $1.instance.model
            }) else { throw Failure("Medieval placement changed on replay in year \(year)") }
            for form in forms where !framed.contains(form) {
                let corewatch = simulation.settlements.first { $0.name == "Corewatch" }
                let centre = corewatch.map { SIMD2($0.x, $0.z) } ?? .zero
                let homes = items.filter { $0.path == form.path }
                let towns = simulation.settlements.filter(\.isAlive).map { SIMD2($0.x, $0.z) }
                func cameraScore(_ instance: InstanceData) -> Float {
                    let point = NeolithicPeople.xz(instance.model.columns.3)
                    if form == .longhouse {
                        // Frame a home outside the immediate market area, with
                        // its door visible from the front.
                        return -(towns.map { simd_distance_squared(point, $0) }.min() ?? 0)
                    }
                    return simd_distance_squared(point, centre)
                }
                let nearby = homes.min { cameraScore($0.instance) < cameraScore($1.instance) }
                guard let model = nearby?.instance.model else { continue }
                let origin = SIMD3(model.columns.3.x, model.columns.3.y, model.columns.3.z)
                let forward = simd_normalize(SIMD3(model.columns.2.x, 0, model.columns.2.z))
                let cross = SIMD3(forward.z, 0, -forward.x)
                for (label, offset) in [("street", forward * 18 + cross * 7 + SIMD3(0, 10, 0)),
                                        ("overhead", forward * 3 + SIMD3(0, 43, 0))] {
                    let eye = origin + offset / metres
                    let name = "\(form.rawValue)-\(label)"
                    let view = RiverReviewView(seed: seed, year: year, hour: 14.1, season: 0.67,
                        precipitation: 0, snow: false, animationTime: 25, eye: [eye.x, eye.y, eye.z],
                        target: [origin.x, origin.y + 1.3 / metres, origin.z], fov: 47,
                        width: 1440, height: 900, provenance: "MED-03 \(name)")
                    try view.write(to: directory.appendingPathComponent(name + ".json"))
                }
                framed.insert(form)
            }
            let summary = forms.map { form in "\(form.rawValue) \(items.count { $0.path == form.path })" }
            print("PASS year \(year): \(summary.joined(separator: ", ")); foundations, clearance and exact replay")
        }
        guard framed.count == forms.count else { throw Failure("Ordinary placement did not produce all three forms") }
    }

    private static func checkRoof(_ form: MedievalHome, in scene: WorldScene) throws {
        guard let mesh = scene.buildingMeshes.first(where: { $0.path == form.path })?.mesh,
              let indexBuffer = mesh.indexBuffer else { throw Failure("Missing submitted mesh for \(form.path)") }
        let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let indices = indexBuffer.contents().assumingMemoryBound(to: UInt32.self)
        let eave: Float
        switch form {
        case .longhouse: eave = 2.45
        case .shop: eave = 3.9
        case .merchant: eave = 6.35
        }
        var roofs: [ClassicalHouseCheck.Face] = []
        for index in stride(from: 0, to: mesh.indexCount, by: 3) {
            let a = vertices[Int(indices[index])].position
            let b = vertices[Int(indices[index + 1])].position
            let c = vertices[Int(indices[index + 2])].position
            let low = min(a.y, b.y, c.y)
            if low >= eave - 0.001 && max(a.y, b.y, c.y) - low > 0.05 {
                roofs.append(.init(a: a, b: b, c: c))
            }
        }
        let box = form.foundationBounds
        for row in 0..<21 {
            for column in 0..<21 {
                let fraction = (SIMD2(Float(column), Float(row)) + 0.5) / 21
                let p = box[0] + fraction * (box[2] - box[0])
                guard roofs.contains(where: {
                    $0.distance(from: SIMD3(p.x, 14, p.y), along: SIMD3(0, -1, 0)) != nil
                }) else { throw Failure("Open or reversed \(form.path) roof at \(p) metres") }
            }
        }
        print("PASS \(form.rawValue): 441 upward roof probes on the submitted mesh")
    }
}
