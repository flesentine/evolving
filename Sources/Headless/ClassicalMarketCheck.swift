import Foundation
import simd

enum ClassicalMarketCheck {
    private static let metres = RiverGraph.metresPerUnit

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    static func run(directory: URL, seed: UInt64, year: Float, landing: Bool) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let context = try MetalContext(), terrain = WorldGen.generate(seed: seed)
        func makeRenderer() throws -> Renderer {
            try Renderer(context: context, terrain: terrain, colorPixelFormat: .bgra8Unorm_srgb,
                         depthPixelFormat: .depth32Float)
        }
        let renderer = try makeRenderer()
        var sim = Simulation(seed: seed, terrain: terrain)
        sim.advance(to: year)
        renderer.updateScene(sim)
        let location: ClassicalMarket.Location = landing ? .landing : .shop
        let required: Set<ClassicalMarket> = landing ? [.amphora, .basket] : [.stall, .pottery, .balance]
        guard let display = renderer.classicalMarket.first(where: {
            $0.location == location && required.isSubset(of: Set($0.items.map(\.kind)))
        }) else { throw Failure("Missing complete \(location) display for seed \(seed), year \(year)") }
        try inspect(renderer)
        let scrub = try makeRenderer()
        var earlier = Simulation(seed: seed, terrain: terrain)
        earlier.advance(to: year - 1)
        scrub.updateScene(earlier)
        earlier.advance(to: year)
        scrub.updateScene(earlier)
        let direct = renderer.classicalMarket.flatMap(\.items), replay = scrub.classicalMarket.flatMap(\.items)
        guard direct.map(\.kind) == replay.map(\.kind),
              direct.map({ $0.instance.model }) == replay.map({ $0.instance.model })
        else { throw Failure("Display placement changed after scrub") }

        let focus = display.items[0].instance.model.columns.3
        let side = SIMD2(display.facing.y, -display.facing.x)
        let anchor = SIMD2(focus.x, focus.z)
        let label = landing ? "landing" : "shop"
        let offset = display.facing * (landing ? 6.5 : 5.5) + side * (landing ? 2.6 : 1.7)
        let position = anchor + offset / metres
        let height = max(focus.y, renderer.scene.renderedTerrainHeight(at: position)) + (landing ? 3.55 : 3.0) / metres
        let look = anchor + (landing ? -side * (simd_dot(side, anchor - renderer.classicalPort!.route.a) * 0.40) : .zero)
        let view = RiverReviewView(seed: seed, year: year, hour: 14.2, season: 0.67, precipitation: 0,
            snow: false, animationTime: 25, eye: [position.x, height, position.y],
            target: [look.x, focus.y + (landing ? 0.55 : 0.86) / metres, look.y],
            fov: 47, width: 1440, height: 900, provenance: "CLA-09 market \(label)")
        try view.write(to: directory.appendingPathComponent(label + ".json"))
        for (render, name) in [(renderer, label), (scrub, label + "-replay")] {
            NeolithicReference.apply(view, to: render)
            try Snapshot.write(renderer: render, width: view.width, height: view.height,
                time: view.animationTime, to: directory.appendingPathComponent(name + ".png"))
        }
        print("PASS \(location), seed \(seed), year \(Int(year)): \(direct.count) supported submitted props, clear access and exact scrub transforms")
    }

    private static func inspect(_ renderer: Renderer) throws {
        let scene = renderer.scene
        let props = renderer.classicalMarket.flatMap(\.items)
        let catalogue = Set(ClassicalMarket.allCases.map(\.path))
        let submitted = renderer.submittedBuildings().filter { catalogue.contains($0.path) }
        guard submitted.count == props.count else { throw Failure("Submitted prop count differs from layout") }
        var lanes = FieldSurface.Mask()
        for entrance in renderer.classicalEntrances { lanes.insertFootprint(entrance.walk.outline) }
        for bath in renderer.classicalBaths { lanes.insertFootprint(bath.access.outline) }
        let port = renderer.classicalPort
        if let port {
            lanes.insertFootprint(port.route.outline)
            lanes.insertFootprint(port.doorway.outline)
            let dock = BronzeLayout.Walk(a: port.route.a, b: port.survey.root + port.survey.shore.outward * (1.5 / metres))
            lanes.insertFootprint(dock.outline)
        }

        let dimensions: [ClassicalMarket: ClosedRange<Float>] = [
            .stall: 1.65...2.0, .balance: 0.42...0.52, .pottery: 0.28...0.43,
            .basket: 0.42...0.55, .amphora: 0.90...1.05
        ]
        var reserved = FieldSurface.Mask()
        for display in renderer.classicalMarket {
            let stall = display.items.first(where: { $0.kind == .stall })
            for item in display.items {
                guard let match = submitted.first(where: { $0.path == item.kind.path && $0.instance.model == item.instance.model }),
                      let mesh = scene.buildingMeshes.first(where: { $0.path == item.kind.path })?.mesh
                else { throw Failure("A market mesh or instance was not submitted") }
                let model = match.instance.model
                let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
                let local = (0..<mesh.vertexCount).map { vertices[$0].position }
                guard let bottom = local.map(\.y).min(), let top = local.map(\.y).max(),
                      dimensions[item.kind]!.contains(top - bottom) else { throw Failure("Prop exceeds human scale") }
                guard !lanes.intersectsFootprint(item.outline), !scene.activityRoads.intersectsFootprint(item.outline),
                      !scene.riverField.intersectsFootprint(item.outline),
                      !scene.riverBankFootprint.intersectsFootprint(item.outline)
                else { throw Failure("Submitted \(item.kind) obstructs a lane or wet ground") }

                if item.kind == .balance || item.kind == .pottery {
                    guard let stall, let table = scene.buildingMeshes.first(where: { $0.path == stall.kind.path })?.mesh,
                          let index = table.indexBuffer else { throw Failure("Tableware lacks a submitted stall") }
                    let inverse = stall.instance.model.inverse
                    let tv = table.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
                    let ti = index.contents().assumingMemoryBound(to: UInt32.self)
                    let faces = stride(from: 0, to: table.indexCount, by: 3).map { i in
                        ClassicalHouseCheck.Face(a: tv[Int(ti[i])].position,
                            b: tv[Int(ti[i+1])].position, c: tv[Int(ti[i+2])].position)
                    }
                    for vertex in local where vertex.y < bottom + 0.001 {
                        let p = inverse * model * SIMD4(vertex.x, vertex.y, vertex.z, 1)
                        let ray = SIMD3(p.x, p.y + 0.03, p.z)
                        guard faces.contains(where: {
                            ($0.distance(from: ray, along: SIMD3(0, -1, 0)).map { abs($0 - 0.03) } ?? .infinity) <= 0.002
                        }) else { throw Failure("Submitted \(item.kind) does not rest on a tabletop triangle") }
                    }
                    continue
                }

                guard !reserved.intersectsFootprint(item.outline) else { throw Failure("Ground props intersect") }
                reserved.insertFootprint(item.outline)
                for vertex in local where vertex.y <= 0.007 {
                    let p = model * SIMD4(vertex.x, vertex.y, vertex.z, 1)
                    let xz = SIMD2(p.x, p.z)
                    let support = display.location == .landing
                        ? scene.activityStreets.height(at: xz) : scene.renderedTerrainHeight(at: xz)
                    guard let support, abs(support - p.y) <= 0.06 / metres
                    else { throw Failure("A submitted \(item.kind) foot floats or sinks") }
                }
            }
        }
    }
}
