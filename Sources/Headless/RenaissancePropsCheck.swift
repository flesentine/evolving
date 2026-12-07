import Foundation
import simd

enum RenaissancePropsCheck {
    private static let metres = RiverGraph.metresPerUnit

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    static func run(directory: URL, seed: UInt64, year: Float) throws {
        guard Era.at(year) == .renaissance else { throw Failure("Select a Renaissance year") }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let terrain = WorldGen.generate(seed: seed)
        let context = try MetalContext()
        func open(scrub: Bool) throws -> Renderer {
            let renderer = try Renderer(context: context, terrain: terrain,
                colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
            var simulation = Simulation(seed: seed, terrain: terrain)
            if scrub {
                simulation.advance(to: year - 1)
                renderer.updateScene(simulation)
            }
            simulation.advance(to: year)
            renderer.updateScene(simulation)
            return renderer
        }
        let direct = try open(scrub: false)
        let items = direct.renaissanceProps, scene = direct.scene
        let groups = Dictionary(grouping: items, by: \.kind)
        print("REN-08 seed \(seed), year \(Int(year)): " + RenaissanceProps.Kind.allCases.map {
            "\($0.rawValue) \(groups[$0, default: []].count)"
        }.joined(separator: ", "))
        guard let port = direct.renaissancePort,
              RenaissanceProps.Kind.allCases.allSatisfy({ !groups[$0, default: []].isEmpty }) else {
            throw Failure("The fixture needs a workshop and both kinds of quay cargo")
        }
        let buildings = Dictionary(grouping: direct.submittedBuildings(), by: \.path)
        let shopVertices = try triangles(RenaissanceHome.workshop.path, scene: scene)
        let floor = FieldSurface.Mask(mesh: scene.classicalPavingMesh)
        let join = BronzeLayout.Walk(a: port.route.a,
            b: port.survey.root + port.survey.shore.outward * (1.5 / metres))
        let cart = direct.renaissanceTraffic.cart?.swept ?? []
        var cargoClearance = FieldSurface.Mask()
        for outline in [port.route.outline, port.doorway.outline, join.outline, port.store] + cart {
            cargoClearance.insertFootprint(outline)
        }
        let renderGeometry = Dictionary(uniqueKeysWithValues: try RenaissanceProps.Kind.allCases.map {
            ($0, try triangles($0.path, scene: scene))
        })
        for kind in RenaissanceProps.Kind.allCases {
            guard buildings[kind.path, default: []].map(\.instance.model) ==
                    groups[kind, default: []].map(\.instance.model) else {
                throw Failure("A \(kind.rawValue) failed to reach the draw buffer")
            }
        }

        for item in items {
            let model = item.instance.model
            let mesh = renderGeometry[item.kind, default: []]
            let bounds = RiverPlacement.bounds(mesh)
            guard let bottom = mesh.map(\.position.y).min(), let top = mesh.map(\.position.y).max(),
                  bounds.count == 4, top - bottom <= 1.02, top - bottom > 0.25
            else { throw Failure("Asset scale is outside the authored hand and workbench range") }
            let outline = RiverPlacement.transformed(bounds, by: model)
            guard outline == item.outline else { throw Failure("Prop bounds differ from the submitted mesh") }
            let y = (model * SIMD4(0, bottom, 0, 1)).y
            if let shop = item.workshop {
                let inverse = simd_inverse(shop)
                let local = outline.map { p in
                    let q = inverse * SIMD4(p.x, y, p.y, 1)
                    return SIMD2(q.x, q.z)
                }
                let walk = [SIMD2<Float>(0.45, 2.74), SIMD2(1.05, 2.74),
                            SIMD2(1.05, 3.78), SIMD2(0.45, 3.78)]
                guard !RiverPlacement.rectanglesOverlap(local, walk),
                      buildings[RenaissanceHome.workshop.path, default: []].contains(where: { $0.instance.model == shop })
                else { throw Failure("Printing stock obstructs its workshop door") }
                let base = (inverse * SIMD4(0, y, 0, 1)).y
                let facets = stride(from: 0, to: shopVertices.count, by: 3).map {
                    ClassicalHouseCheck.Face(a: shopVertices[$0].position, b: shopVertices[$0 + 1].position,
                                             c: shopVertices[$0 + 2].position)
                }
                for p in BronzeHome.foundationSamples(local) {
                    let origin = SIMD3(p.x, base + 0.12, p.y)
                    guard let distance = facets.compactMap({ $0.distance(from: origin, along: SIMD3(0, -1, 0)) }).min(),
                          abs(distance - 0.12) <= 0.006 else {
                        throw Failure("Printing stock does not sit on the submitted plank floor")
                    }
                }
            } else {
                let inverse = simd_inverse(model)
                guard !cargoClearance.intersectsFootprint(outline), floor.coversFootprint(outline),
                      !scene.riverField.intersectsFootprint(outline), !scene.riverBankFootprint.intersectsFootprint(outline),
                      BronzeHome.foundationSamples(outline).allSatisfy({ p in
                          guard let grade = floor.height(at: p) else { return false }
                          let local = inverse * SIMD4(p.x, y, p.y, 1)
                          let base = (model * SIMD4(local.x, bottom, local.z, 1)).y
                          return base - grade <= 0.001 / metres && grade - base <= 0.048 / metres
                      }) else { throw Failure("Quay cargo floats or obstructs a submitted walking or loading lane") }
                cargoClearance.insertFootprint(outline)
            }
        }
        print("PASS uploaded meshes, hand scale, submitted floors, open doorways and dry cart clearance")
        let replay = try open(scrub: true)
        let other = replay.renaissanceProps
        guard items.map(\.kind) == other.map(\.kind),
              items.map(\.instance.model) == other.map(\.instance.model), items.map(\.outline) == other.map(\.outline)
        else { throw Failure("Trade props changed on scrub") }
        print("PASS exact direct-open and scrub placement")

        let quay = port.route.a
        let printCase = groups[.typeCase, default: []].min {
            simd_distance(NeolithicPeople.xz($0.instance.model.columns.3), quay)
                < simd_distance(NeolithicPeople.xz($1.instance.model.columns.3), quay)
        }!
        let shop = printCase.workshop!
        let front = simd_normalize(NeolithicPeople.xz(shop.columns.2))
        let entry = NeolithicPeople.xz(shop * SIMD4(0, 0, 3.05, 1))
        try capture("workshop", point: entry, front: front, reach: 6.6, lift: 2.4,
                    seed: seed, year: year, renderer: direct, directory: directory,
                    cross: -1.8, fieldOfView: 37, hour: 16.2)
        try capture("quay", point: quay, front: port.survey.shore.outward, reach: 6.3, lift: 3.7,
                    seed: seed, year: year, renderer: direct, directory: directory)
    }

    private static func triangles(_ path: String, scene: WorldScene) throws -> [Vertex] {
        guard let mesh = scene.buildingMeshes.first(where: { $0.path == path })?.mesh,
              let index = mesh.indexBuffer?.contents().assumingMemoryBound(to: UInt32.self)
        else { throw Failure("Missing submitted mesh \(path)") }
        let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        return (0..<mesh.indexCount).map { vertices[Int(index[$0])] }
    }

    private static func capture(_ label: String, point: SIMD2<Float>, front: SIMD2<Float>, reach: Float,
                                lift: Float, seed: UInt64, year: Float, renderer: Renderer, directory: URL,
                                cross: Float? = nil, fieldOfView: Float = 47, hour: Float = 13.7) throws {
        let eye = point + (front * reach + SIMD2(front.y, -front.x) * (cross ?? reach * 0.30)) / metres
        let ground = renderer.scene.renderedTerrainHeight(at: point)
        let altitude = max(ground, renderer.scene.renderedTerrainHeight(at: eye)) + lift / metres
        let view = RiverReviewView(seed: seed, year: year, hour: hour, season: 0.64, precipitation: 0,
            snow: false, animationTime: 25, eye: [eye.x, altitude, eye.y],
            target: [point.x, ground + 0.6 / metres, point.y], fov: fieldOfView, width: 1440, height: 900,
            provenance: "REN-08 \(label)")
        try view.write(to: directory.appendingPathComponent(label + ".json"))
        NeolithicReference.apply(view, to: renderer)
        try Snapshot.write(renderer: renderer, width: view.width, height: view.height, time: view.animationTime,
                           to: directory.appendingPathComponent(label + ".png"))
    }
}
