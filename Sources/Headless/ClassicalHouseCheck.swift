import Foundation
import simd

enum ClassicalHouseCheck {
    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    private struct Face {
        let a: SIMD3<Float>
        let b: SIMD3<Float>
        let c: SIMD3<Float>

        // Intersect a face in authored metres, honoring normal back-face culling.
        func distance(from start: SIMD3<Float>, along direction: SIMD3<Float>, twoSided: Bool = false) -> Float? {
            let u = b - a, v = c - a
            let p = simd_cross(direction, v), det = simd_dot(u, p)
            guard (twoSided ? abs(det) : det) > 0.000001 else { return nil }
            let w = start - a
            let s = simd_dot(w, p) / det
            let q = simd_cross(w, u)
            let t = simd_dot(direction, q) / det
            guard s >= -0.00001, t >= -0.00001, s + t <= 1.00001 else { return nil }
            let d = simd_dot(v, q) / det
            return d > 0 ? d : nil
        }
    }

    private static func inspect(_ form: ClassicalHome, in scene: WorldScene) throws {
        guard let mesh = scene.buildingMeshes.first(where: { $0.path == form.path })?.mesh,
              let indexBuffer = mesh.indexBuffer else { throw Failure("Missing uploaded mesh for \(form.path)") }
        let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let indices = indexBuffer.contents().assumingMemoryBound(to: UInt32.self)
        var all: [Face] = []
        var roofs: [Face] = []
        for i in stride(from: 0, to: mesh.indexCount, by: 3) {
            let v = (0..<3).map { vertices[Int(indices[i + $0])] }
            let face = Face(a: v[0].position, b: v[1].position, c: v[2].position)
            all.append(face)
            // The atlas uses columns 2–3 of row 1 for slate and clay tile.
            if v.allSatisfy({ $0.uv.x > 0.5 && (0.25..<0.5).contains($0.uv.y) }) {
                roofs.append(face)
            }
        }

        let patches: [(ClosedRange<Float>, ClosedRange<Float>)]
        let entries: (x: Float, outer: Float, inner: Float)
        switch form {
        case .timber:
            patches = [(-2.05...2.05, -2.1...2.1)]
            entries = (0, 2.95, 2.04)
        case .shop:
            patches = [(-2.53...2.53, -1.93...1.71), (-2.46...2.46, 1.86...3.39)]
            entries = (-0.87, 4.0, 1.45)
        case .courtyard:
            patches = [(-3 ... -1.22, -1.88...2.68), (1.22...3, -1.88...2.68),
                       (-3...3, -3.10 ... -2.10)]
            entries = (0, 3.50, 2.03)
        }
        for (width, depth) in patches {
            for row in 0..<15 {
                for column in 0..<15 {
                    let x = width.lowerBound + (width.upperBound - width.lowerBound) * (Float(column) + 0.5) / 15
                    let z = depth.lowerBound + (depth.upperBound - depth.lowerBound) * (Float(row) + 0.5) / 15
                    let eye = SIMD3(x, 7, z), down = SIMD3<Float>(0, -1, 0)
                    let nearest = roofs.compactMap { $0.distance(from: eye, along: down, twoSided: true) }.min()
                    let front = roofs.compactMap { $0.distance(from: eye, along: down) }.min()
                    guard let nearest, let front, front - nearest <= 0.001 else {
                        throw Failure("\(form.path): open or reversed roof at (\(x), \(z)) m")
                    }
                }
            }
        }
        for y: Float in [1.25, 1.55] {
            let origin = SIMD3(entries.x, y, entries.outer)
            let intoDoor = SIMD3<Float>(0, 0, -1)
            guard !all.contains(where: {
                ($0.distance(from: origin, along: intoDoor, twoSided: true) ?? .infinity) < entries.outer - entries.inner
            }) else { throw Failure("\(form.path): blocked entrance at \(y) m") }
        }
        if form == .courtyard {
            let eye = SIMD3<Float>(0, 7, 0)
            guard !roofs.contains(where: { $0.distance(from: eye, along: SIMD3(0, -1, 0)) != nil })
            else { throw Failure("The courtyard roof covers its open court") }
        }
        print("PASS \(form.rawValue): \(patches.count * 225) submitted roof probes and open entry")
    }

    static func run(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let seed: UInt64 = 8
        let terrain = WorldGen.generate(seed: seed)
        var simulation = Simulation(seed: seed, terrain: terrain)
        let renderer = try Renderer(context: MetalContext(), terrain: terrain,
            colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        let forms = ClassicalHome.allCases
        for form in forms { try inspect(form, in: renderer.scene) }
        let paths = Set(forms.map(\.path))
        let scene = renderer.scene
        var framed = Set<String>()
        let metres = RiverGraph.metresPerUnit
        for year in [2010, 2750, 3490] {
            simulation.advance(to: Float(year))
            renderer.updateScene(simulation)
            let buildings = renderer.submittedBuildings()
            let housing = buildings.filter { paths.contains($0.path) }
            let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
            var occupied = FieldSurface.Mask()
            for item in buildings where !paths.contains(item.path) {
                occupied.insertFootprint(RiverPlacement.transformed(RiverPlacement.authoredBounds(item.path), by: item.instance.model))
            }
            guard !housing.isEmpty else { throw Failure("Year \(year) has no new houses") }
            for item in housing {
                let model = item.instance.model
                let bounds = RiverPlacement.transformed(RiverPlacement.authoredBounds(item.path), by: model)
                guard let form = forms.first(where: { $0.path == item.path }),
                      BronzeHome.foundationSamples(bounds).allSatisfy({ point in
                          let grade = scene.renderedTerrainHeight(at: point)
                          return !terrain.isWater(x: point.x, z: point.y)
                              && grade <= model.columns.3.y + 0.005 / metres
                              && grade >= model.columns.3.y - form.skirt * model.columns.1.y
                      }), !occupied.intersectsFootprint(bounds), !fields.intersectsFootprint(bounds),
                      !scene.activityStreets.intersectsFootprint(bounds), !scene.activityRoads.intersectsFootprint(bounds),
                      !scene.riverBankFootprint.intersectsFootprint(bounds),
                      !scene.riverField.intersectsFootprint(bounds, margin: 2 / metres)
                else { throw Failure("Overlapping or unsupported \(item.path) at year \(year)") }
                occupied.insertFootprint(bounds)
            }
            renderer.updateScene(simulation)
            let replay = renderer.submittedBuildings().filter { paths.contains($0.path) }
            guard replay.count == housing.count, zip(replay, housing).allSatisfy({
                $0.path == $1.path && $0.instance.model == $1.instance.model
            }) else { throw Failure("Year \(year) housing changed on replay") }
            for form in forms where !framed.contains(form.path) {
                let nearby = SIMD2<Float>(0.158, 0.075) // Beladale reference position in world units.
                let items = housing.filter { $0.path == form.path }
                guard let item = items.min(by: {
                    simd_distance_squared(NeolithicPeople.xz($0.instance.model.columns.3), nearby)
                      < simd_distance_squared(NeolithicPeople.xz($1.instance.model.columns.3), nearby)
                }) else { continue }
                let m = item.instance.model
                let origin = SIMD3(m.columns.3.x, m.columns.3.y, m.columns.3.z)
                let forward = simd_normalize(SIMD3(m.columns.2.x, 0, m.columns.2.z))
                let side = SIMD3(forward.z, 0, -forward.x)
                for (label, offset): (String, SIMD3<Float>) in [
                    ("close", forward * 13 + side * 4 + SIMD3(0, 7.5, 0)),
                    ("overhead", forward * 3 + SIMD3(0, 33, 0))
                ] {
                    let eye = origin + offset / metres
                    let target = origin + SIMD3(0, 1.1, 0) / metres
                    let name = "\(form.rawValue)-\(label)"
                    let view = RiverReviewView(seed: seed, year: Float(year), hour: 14.2,
                        season: 0.67, precipitation: 0, snow: false, animationTime: 25,
                        eye: [eye.x, eye.y, eye.z], target: [target.x, target.y, target.z],
                        fov: 42, width: 1440, height: 900, provenance: "CLA-03 \(name)")
                    try view.write(to: directory.appendingPathComponent(name + ".json"))
                    NeolithicReference.apply(view, to: renderer)
                    try Snapshot.write(renderer: renderer, width: view.width, height: view.height,
                                       time: view.animationTime, to: directory.appendingPathComponent(name + ".png"))
                }
                framed.insert(form.path)
            }
            let counts = forms.map { form in "\(form.rawValue) \(housing.count(where: { $0.path == form.path }))" }
            print("PASS year \(year): \(counts.joined(separator: ", ")); dry foundations and exact replay")
        }
        guard framed == paths else { throw Failure("Normal placement did not produce all three forms") }
    }
}
