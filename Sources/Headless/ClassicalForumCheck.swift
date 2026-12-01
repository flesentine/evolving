import Foundation
import simd

enum ClassicalForumCheck {
    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }
    private static let metres = RiverGraph.metresPerUnit

    private static func inspect(_ mesh: Mesh, scene: WorldScene) throws -> Int {
        guard let indexBuffer = mesh.indexBuffer else { throw Failure("Paving is missing uploaded indices") }
        let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let indices = indexBuffer.contents().assumingMemoryBound(to: UInt32.self)
        var count = 0
        for i in stride(from: 0, to: mesh.indexCount, by: 3) {
            let face = (0..<3).map { vertices[Int(indices[i + $0])] }
            let centre = face.map(\.position).reduce(.zero, +) / 3
            for p in face.map(\.position) + [centre] {
                let ground = scene.renderedTerrainHeight(at: SIMD2(p.x, p.z))
                let lift = (p.y - ground) * metres
                guard abs(lift - FieldSurface.cropLift * metres) < 0.008 else {
                    throw Failure("Paving is \(lift) m above submitted ground at \(p)")
                }
            }
            let wet = scene.riverField.nearbyTriangles(face).contains {
                RiverPolygon.area($0) < 0 && abs(RiverPolygon.area(RiverGeometryChecks.intersection(face, $0)))
                    > 0.0005 / (Double(metres) * Double(metres))
            }
            guard !wet else { throw Failure("Submitted paving touches water at \(centre)") }
            count += 1
        }
        return count
    }

    private static func bits(_ mesh: Mesh?) -> [UInt32] {
        guard let mesh, let indexBuffer = mesh.indexBuffer else { return [] }
        let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let indices = indexBuffer.contents().assumingMemoryBound(to: UInt32.self)
        var signature = [UInt32(mesh.vertexCount), UInt32(mesh.indexCount)]
        for i in 0..<mesh.vertexCount {
            let v = vertices[i]
            signature.append(contentsOf: [v.position.x, v.position.y, v.position.z,
                v.normal.x, v.normal.y, v.normal.z, v.uv.x, v.uv.y,
                v.color.x, v.color.y, v.color.z, v.color.w].map(\.bitPattern))
        }
        signature.append(contentsOf: UnsafeBufferPointer(start: indices, count: mesh.indexCount))
        return signature
    }

    private static func capture(_ renderer: Renderer, seed: UInt64, year: Int, name: String,
                                target: SIMD2<Float>, outward: SIMD2<Float>, directory: URL) throws {
        let xz = target + (outward * 22 + SIMD2(outward.y, -outward.x) * 15) / metres
        let y = renderer.scene.renderedTerrainHeight(at: target)
        let eyeHeight = max(y, renderer.scene.renderedTerrainHeight(at: xz)) + 19 / metres
        let view = RiverReviewView(seed: seed, year: Float(year), hour: 14.2, season: 0.67,
            precipitation: 0, snow: false, animationTime: 25,
            eye: [xz.x, eyeHeight, xz.y], target: [target.x, y + 0.85 / metres, target.y], fov: 48,
            width: 1440, height: 900, provenance: "CLA-04 \(name)")
        try view.write(to: directory.appendingPathComponent(name + ".json"))
        NeolithicReference.apply(view, to: renderer)
        try Snapshot.write(renderer: renderer, width: view.width, height: view.height,
                           time: view.animationTime, to: directory.appendingPathComponent(name + ".png"))
    }

    static func run(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let seed: UInt64 = 8
        let terrain = WorldGen.generate(seed: seed)
        let context = try MetalContext()
        let render = try Renderer(context: context, terrain: terrain,
            colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        let scrubbed = try Renderer(context: context, terrain: terrain,
            colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        var framed: Set<String> = []
        for year in [2010, 2750, 3490] {
            var direct = Simulation(seed: seed, terrain: terrain)
            direct.advance(to: Float(year))
            let living = direct.settlements.filter(\.isAlive).count
            var earlier = Simulation(seed: seed, terrain: terrain)
            earlier.advance(to: Float(year - 1))
            guard earlier.settlements.filter(\.isAlive).count == living,
                  earlier.settlements.map(\.population) != direct.settlements.map(\.population)
            else { throw Failure("Year \(year) must exercise different populations at the same living settlement count") }
            render.updateScene(direct)
            scrubbed.updateScene(earlier)
            earlier.advance(to: Float(year))
            scrubbed.updateScene(earlier)
            let scene = render.scene
            let buildings = render.submittedBuildings()
            let otherBuildings = scrubbed.submittedBuildings()
            guard buildings.count == otherBuildings.count, zip(buildings, otherBuildings).allSatisfy({
                $0.path == $1.path && $0.instance.model == $1.instance.model &&
                    $0.instance.color == $1.instance.color && $0.instance.material == $1.instance.material
            }), bits(scene.streetMesh) == bits(scrubbed.scene.streetMesh),
                bits(scene.classicalPavingMesh) == bits(scrubbed.scene.classicalPavingMesh)
            else { throw Failure("Direct-open and scrub disagree at year \(year)") }
            guard let streets = scene.streetMesh, let paving = scene.classicalPavingMesh else {
                throw Failure("Missing streets or civic paving at year \(year)")
            }
            let totalTriangles = try inspect(streets, scene: scene) + inspect(paving, scene: scene)
            let inherited = render.classicalBronzeHomes.map(\.footprint)
            let masks = [scene.activityStreets, scene.activityRoads]
            guard inherited.allSatisfy({ !scene.activityStreets.intersectsFootprint($0) }),
                  !render.classicalEntrances.isEmpty else { throw Failure("No ground-level entrances, or paving reaches a Bronze home") }
            let structures = render.submittedStructureFootprints()
            for entrance in render.classicalEntrances {
                guard ClassicalPaving.connected(entrance.walk, on: masks),
                      let foot = ClassicalPaving.height(entrance.walk.a, in: masks)
                else { throw Failure("A submitted entrance is disconnected at year \(year)") }
                if let step = entrance.step {
                    let footprint = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: step.model)
                    let top = step.model.columns.3.y + step.model.columns.1.y * 0.5
                    let bottom = step.model.columns.3.y - step.model.columns.1.y * 0.5
                    guard structures.contains(footprint), top >= foot, top - foot <= 0.33 / metres,
                          entrance.threshold >= top, entrance.threshold - top <= 0.30 / metres,
                          footprint.allSatisfy({ bottom <= scene.renderedTerrainHeight(at: $0) + 0.002 / metres })
                    else { throw Failure("A doorstep lacks a submitted support or exceeds its rise limit at year \(year)") }
                } else if abs(entrance.threshold - foot) > 0.35 / metres {
                    throw Failure("The entrance step is too high at year \(year)")
                }
            }
            for plaza in render.classicalForums {
                guard ClassicalPaving.connected(plaza.access, on: masks),
                      scene.activityStreets.covers(plaza.centre)
                else { throw Failure("Forum \(plaza.town) is disconnected at year \(year)") }
                let title = plaza.hallAccess == nil ? "square" : "forum"
                if let approach = plaza.hallAccess {
                    guard ClassicalPaving.connected(approach, on: masks),
                          !plaza.stall.isEmpty, plaza.stall.allSatisfy(scene.activityStreets.covers)
                    else { throw Failure("Forum \(plaza.town) lacks a usable market edge or basilica approach") }
                }
                if framed.insert(title).inserted {
                    try capture(render, seed: seed, year: year, name: title, target: plaza.centre,
                        outward: simd_normalize(plaza.access.b - plaza.centre), directory: directory)
                }
            }
            let civic = render.classicalForums.filter { $0.hallAccess != nil }.count
            guard buildings.filter({ $0.path == ClassicalForum.basilica }).count == civic else {
                throw Failure("Forum basilicas are missing from the submitted building batches")
            }
            print("PASS year \(year): \(totalTriangles) supported, dry paving triangles, \(render.classicalEntrances.count) entrances, \(civic) forums and \(render.classicalForums.count - civic) small squares; identical direct-open and scrub")
        }
        guard framed == Set(["forum", "square"]) else { throw Failure("Missing civic or small-square fixture in normal play") }
    }
}
