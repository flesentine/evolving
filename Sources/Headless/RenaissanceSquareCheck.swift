import Foundation
import simd

enum RenaissanceSquareCheck {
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
        func renderer() throws -> Renderer {
            try Renderer(context: context, terrain: terrain,
                         colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        }
        let direct = try renderer()
        var simulation = Simulation(seed: seed, terrain: terrain)
        simulation.advance(to: year)
        direct.updateScene(simulation)
        let squares = direct.renaissanceSquares
        let linked = squares.filter { !$0.quarter.isEmpty }
        print("REN-04 seed \(seed), year \(Int(year)): \(squares.count) squares, \(linked.count) churchyard walks")
        guard let square = linked.max(by: {
            simd_distance($0.centre, $0.quarter.last!.b) < simd_distance($1.centre, $1.quarter.last!.b)
        }), let mesh = direct.scene.classicalPavingMesh else {
            throw Failure("No submitted square and churchyard walk")
        }

        let floor = FieldSurface.Mask(mesh: mesh)
        let scene = direct.scene
        let streets = scene.activityStreets
        let surfaces = [floor, streets]
        let buildings = direct.submittedBuildings()
        var occupied = FieldSurface.Mask()
        for building in buildings {
            let bounds = RiverPlacement.authoredBounds(building.path)
            occupied.insertFootprint(RiverPlacement.transformed(bounds, by: building.instance.model))
        }
        for room in squares {
            let walks = [room.street] + room.quarter
            let probes = BronzeHome.foundationSamples(room.outline).map { room.centre + ($0 - room.centre) * 0.90 }
            guard probes.allSatisfy({ floor.covers($0) || streets.covers($0) }),
                  streets.covers(room.street.b), floor.covers(room.centre),
                  ([room.outline] + walks.map(\.outline)).allSatisfy({
                      !occupied.intersectsFootprint($0) &&
                          !scene.riverBankFootprint.intersectsFootprint($0) && !scene.riverField.intersectsFootprint($0)
                  }),
                  walks.allSatisfy({ RenaissanceSquare.isWalkable($0, on: surfaces) }) else {
                throw Failure("Square, street access, or quarter walk fails submitted clearance for town \(room.town)")
            }
            if !room.quarter.isEmpty {
                guard let church = room.church, buildings.contains(where: {
                    $0.path == HistoricQuarter.mesh && NeolithicPeople.xz($0.instance.model.columns.3) == church
                }) else { throw Failure("The linked historic church was not submitted") }
            }
        }
        let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let indices = submittedIndices(mesh)
        let supported = Set(indices).allSatisfy { index in
            let point = vertices[Int(index)].position
            let ground = scene.renderedTerrainHeight(at: SIMD2(point.x, point.z))
            return abs(point.y - ground - FieldSurface.cropLift) <= 0.01 / metres
        }
        guard supported else { throw Failure("Submitted civic paving departs from terrain by more than 1 cm") }
        print("PASS submitted square paving, dry street connections, and retained churches")

        let scrub = try renderer()
        var earlier = Simulation(seed: seed, terrain: terrain)
        earlier.advance(to: year - 1)
        scrub.updateScene(earlier)
        earlier.advance(to: year)
        scrub.updateScene(earlier)
        guard earlier.settlements.count == simulation.settlements.count,
              scrub.renaissanceSquares.map(\.centre) == squares.map(\.centre),
              let replay = scrub.scene.classicalPavingMesh,
              identical(mesh, replay), identical(scene.streetMesh, scrub.scene.streetMesh) else {
            throw Failure("Direct-open and scrub produced different submitted streets or paving")
        }
        print("PASS direct-open and scrub submit identical street and square buffers")

        let town = simulation.settlements.first { $0.id == square.town }
        print("REVIEW \(town?.name ?? "town"), square \(square.centre), church \(String(describing: square.church))")
        let end = square.quarter.last!.b
        try save("square", focus: square.centre, eyeOffset: (end - square.centre) * 0.46,
                 lift: 27, simulation: simulation, scene: scene, directory: directory)
        try save("old-quarter", focus: (square.centre + end) * 0.5, eyeOffset: SIMD2(0.015, 0.013),
                 lift: max(47, simd_distance(square.centre, end) * metres * 1.3),
                 simulation: simulation, scene: scene, directory: directory)
    }

    private static func submittedIndices(_ mesh: Mesh) -> [UInt32] {
        guard let indices = mesh.indexBuffer?.contents().assumingMemoryBound(to: UInt32.self) else { return [] }
        return Array(UnsafeBufferPointer(start: indices, count: mesh.indexCount))
    }

    private static func identical(_ left: Mesh?, _ right: Mesh?) -> Bool {
        guard let left, let right, left.vertexCount == right.vertexCount,
              submittedIndices(left) == submittedIndices(right) else { return false }
        let a = left.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let b = right.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        return (0..<left.vertexCount).allSatisfy {
            a[$0].position == b[$0].position && a[$0].normal == b[$0].normal &&
                a[$0].color == b[$0].color && a[$0].uv == b[$0].uv
        }
    }

    private static func save(_ name: String, focus: SIMD2<Float>, eyeOffset: SIMD2<Float>, lift: Float,
                             simulation: Simulation, scene: WorldScene, directory: URL) throws {
        let eye = focus + eyeOffset
        let y = scene.renderedTerrainHeight(at: focus)
        let altitude = max(y, scene.renderedTerrainHeight(at: eye)) + lift / metres
        let view = RiverReviewView(seed: simulation.seed, year: simulation.year, hour: 13.4, season: 0.61,
            precipitation: 0, snow: false, animationTime: 17.4, eye: [eye.x, altitude, eye.y],
            target: [focus.x, y + 1 / metres, focus.y], fov: 49, width: 1440, height: 900,
            provenance: "REN-04 \(name)")
        try view.write(to: directory.appendingPathComponent(name + ".json"))
    }
}
