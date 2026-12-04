import Foundation
import simd

enum MedievalSpaceCheck {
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
        var witnessed = Set<String>()
        for year: Float in [3510, 4250, 4990] {
            simulation.advance(to: year)
            renderer.updateScene(simulation)
            let access = renderer.medievalAccess
            guard !access.isEmpty, let mesh = scene.classicalPavingMesh, let buffer = mesh.indexBuffer
            else { throw Failure("No submitted Medieval public space at year \(year)") }
            let original = FieldSurface.Mask(mesh: scene.streetMesh)
            let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
            let paving = FieldSurface.Mask(mesh: mesh)
            let streets = [paving, original, scene.activityRoads]
            let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
            let indices = buffer.contents().assumingMemoryBound(to: UInt32.self)
            for i in stride(from: 0, to: mesh.indexCount, by: 3) {
                let faces = (0..<3).map { vertices[Int(indices[i + $0])].position }
                let outline = faces.map { SIMD2($0.x, $0.z) }
                guard !scene.riverField.intersectsFootprint(outline),
                      !scene.riverBankFootprint.intersectsFootprint(outline),
                      !fields.intersectsFootprint(outline),
                      zip(faces, outline).allSatisfy({ vertex, point in
                          abs(vertex.y - scene.renderedTerrainHeight(at: point) - FieldSurface.cropLift)
                              <= 0.008 / metres
                      }) else { throw Failure("A public-space face overlaps water or crops or misses terrain at \(year)") }
            }
            for item in access {
                for leg in [item.apron, item.walk].compactMap({ $0 }) {
                    let d = simd_normalize(leg.b - leg.a)
                    let across = SIMD2(d.y, -d.x) * min(item.width * 0.20, 0.45 / metres)
                    for offset in [SIMD2<Float>.zero, across, -across] {
                        let lane = BronzeLayout.Walk(a: leg.a + offset, b: leg.b + offset)
                        guard ClassicalPaving.connected(lane, on: streets) else {
                            throw Failure("Disconnected \(item.kind.rawValue) lane at \(year)")
                        }
                    }
                }
            }
            let counts = MedievalPublicSpace.Access.Kind.allCases.map { kind in
                "\(kind.rawValue) \(access.count { $0.kind == kind })"
            }
            print("PASS \(year): \(counts.joined(separator: ", ")); \(mesh.indexCount / 3) dry, terrain-supported faces")
            let expected = access.map { [$0.walk.a, $0.walk.b] }
            let digest = (0..<mesh.indexCount).map { vertices[Int(indices[$0])].position }
            renderer.updateScene(simulation)
            guard expected == renderer.medievalAccess.map({ [$0.walk.a, $0.walk.b] }),
                  let replay = scene.classicalPavingMesh, let replayBuffer = replay.indexBuffer,
                  replay.indexCount == digest.count else { throw Failure("Medieval layout changed on replay") }
            let replayVertices = replay.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
            let replayIndices = replayBuffer.contents().assumingMemoryBound(to: UInt32.self)
            guard (0..<replay.indexCount).allSatisfy({ replayVertices[Int(replayIndices[$0])].position == digest[$0] })
            else { throw Failure("Submitted paving changed on replay") }
            for kind in MedievalPublicSpace.Access.Kind.allCases where !witnessed.contains(kind.rawValue) {
                let candidates = access.filter { $0.kind == kind }
                let item = kind == .market ? candidates.max(by: {
                    $0.width * simd_distance($0.walk.a, $0.walk.b) < $1.width * simd_distance($1.walk.a, $1.walk.b)
                }) : candidates.first
                guard let item else { continue }
                let p = (item.walk.a + item.walk.b) * 0.5
                let elevation = scene.renderedTerrainHeight(at: p)
                let target = SIMD3(p.x, elevation + 1 / metres, p.y)
                let d = simd_normalize(item.walk.b - item.walk.a)
                let side = SIMD3(d.y, 0, -d.x)
                let along = SIMD3(d.x, 0, d.y)
                for (label, offset) in [("street", along * 11 + side * 15 + SIMD3(0, 11, 0)),
                                        ("overhead", along * 3 + SIMD3(0, 43, 0))] {
                    let eye = target + offset / metres
                    let name = "\(kind.rawValue)-\(label)"
                    let view = RiverReviewView(seed: seed, year: year, hour: 14.1, season: 0.67,
                        precipitation: 0, snow: false, animationTime: 25, eye: [eye.x, eye.y, eye.z],
                        target: [target.x, target.y, target.z], fov: 50, width: 1440, height: 900,
                        provenance: "MED-04 \(name)")
                    try view.write(to: directory.appendingPathComponent(name + ".json"))
                }
                witnessed.insert(kind.rawValue)
            }
        }
        guard witnessed.count == MedievalPublicSpace.Access.Kind.allCases.count else {
            throw Failure("Missing a market shoulder, entrance link, or rear yard in ordinary placement")
        }
    }
}
