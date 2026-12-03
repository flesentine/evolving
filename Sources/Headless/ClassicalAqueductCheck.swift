import Foundation
import simd

enum ClassicalAqueductCheck {
    private static let metres = RiverGraph.metresPerUnit

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    private static func signature(_ renderer: Renderer) -> [UInt32] {
        guard let mesh = renderer.scene.classicalAqueductMesh else { return [] }
        let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        return (0..<mesh.vertexCount).flatMap {
            let v = vertices[$0]
            return [v.position.x, v.position.y, v.position.z, v.normal.x, v.normal.y, v.normal.z,
                    v.color.x, v.color.y, v.color.z, v.color.w].map(\.bitPattern)
        }
    }

    private static func inspect(_ renderer: Renderer) throws -> (spans: Int, crossings: Int) {
        let scene = renderer.scene
        guard let mesh = scene.classicalAqueductMesh else { throw Failure("No submitted aqueducts") }
        let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let roads = scene.activityRoads, streets = scene.activityStreets
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        var offset = 0, crossings = 0, spans = 0
        for supply in renderer.classicalWaterSupplies {
            let actual = renderer.submittedWaterworks(supply)
            guard actual.boxes.count == supply.boxes.count, actual.arches.count == supply.arches.count,
                  let first = supply.stations.first, let last = supply.stations.last,
                  supply.channel.count == (supply.stations.count - 1) * ClassicalAqueduct.verticesPerSpan + 12,
                  offset + supply.channel.count <= mesh.vertexCount,
                  let head = scene.riverField.surface(at: supply.intake.wet)?.water,
                  abs(head - supply.intake.head) < 0.001 / metres, head > first.level,
                  abs(last.level - supply.basinGround - 0.85 / metres) < 0.001 / metres
            else { throw Failure("Waterworks \(supply.town) lack a source, basin, or submitted part") }
            for support in supply.supports {
                let footprint = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: support.model)
                let probes = BronzeHome.foundationSamples(footprint)
                let base = support.model.columns.3.y - support.model.columns.1.y / 2
                guard probes.allSatisfy({ base <= scene.renderedTerrainHeight(at: $0) + 0.001 / metres }),
                      !roads.intersectsFootprint(footprint), !streets.intersectsFootprint(footprint),
                      !fields.intersectsFootprint(footprint), !scene.riverField.intersectsFootprint(footprint),
                      !scene.riverBankFootprint.intersectsFootprint(footprint)
                else { throw Failure("Unsupported or obstructing foundation in town \(supply.town)") }
            }
            for arch in actual.arches {
                let footprint = RiverPlacement.transformed(RiverPlacement.bounds(Geometry.arch()), by: arch.model)
                if let height = [roads.highestSurface(over: footprint), streets.highestSurface(over: footprint)]
                    .compactMap({ $0 }).max() {
                    let archVertices = scene.archMesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
                    let bottom = (0..<scene.archMesh.vertexCount).map {
                        (arch.model * SIMD4(archVertices[$0].position, 1)).y
                    }.min()!
                    guard bottom - height >= 2.8 / metres else { throw Failure("Arcade obstructs the road") }
                    crossings += 1
                }
            }
            var previous: Set<SIMD3<Float>>?
            for (index, a) in supply.stations.dropLast().enumerated() {
                let b = supply.stations[index + 1]
                let row = offset + index * ClassicalAqueduct.verticesPerSpan
                let entry = [vertices[row].position, vertices[row + 1].position]
                let exit = [vertices[row + 2].position, vertices[row + 5].position]
                let length = simd_distance(a.point, b.point)
                guard (previous == nil || previous == Set(entry)),
                      entry.allSatisfy({ abs($0.y - a.level) < 0.001 / metres }),
                      exit.allSatisfy({ abs($0.y - b.level) < 0.001 / metres }),
                      a.level - b.level >= length * 0.00099,
                      !scene.riverField.intersectsFootprint((entry + exit).map { SIMD2($0.x, $0.z) })
                else { throw Failure("A submitted channel span rises, touches river water, or fails to weld") }
                previous = Set(exit)
                spans += 1
            }
            let basin = offset + (supply.stations.count - 1) * ClassicalAqueduct.verticesPerSpan
            let pool = vertices[basin].position.y
            let feeder = (6..<12).map { vertices[basin + $0].position.y }
            guard pool < last.level, abs(pool - (supply.basinGround + 0.63 / metres)) < 0.001 / metres,
                  abs(feeder.max()! - (head - 0.05 / metres)) < 0.001 / metres,
                  abs(feeder.min()! - first.level) < 0.001 / metres
            else { throw Failure("The submitted intake or basin cannot feed by gravity") }
            offset += supply.channel.count
        }
        guard offset == mesh.vertexCount else { throw Failure("Unexpected waterworks geometry was submitted") }
        return (spans, crossings)
    }

    private static func capture(_ supply: ClassicalAqueduct.Supply, renderer: Renderer,
                                directory: URL, name: String, target: SIMD2<Float>,
                                direction: SIMD2<Float>, height: Float, reach: Float) throws {
        let side = SIMD2(-direction.y, direction.x)
        let xz = target + (direction * reach + side * (reach * 0.48)) / metres
        let ground = renderer.scene.renderedTerrainHeight(at: target)
        let eye = max(ground, renderer.scene.renderedTerrainHeight(at: xz)) + height / metres
        let view = RiverReviewView(seed: 10, year: 2750, hour: 14.2, season: 0.67,
            precipitation: 0, snow: false, animationTime: 25,
            eye: [xz.x, eye, xz.y], target: [target.x, ground + 1.1 / metres, target.y],
            fov: 48, width: 1440, height: 900, provenance: "CLA-06 \(name) for settlement \(supply.town)")
        try view.write(to: directory.appendingPathComponent(name + ".json"))
        NeolithicReference.apply(view, to: renderer)
        try Snapshot.write(renderer: renderer, width: view.width, height: view.height,
                           time: view.animationTime, to: directory.appendingPathComponent(name + ".png"))
    }

    private static func checkCrossing() throws {
        // The highest part of the inclined road lies to the side of the
        // channel centreline. Clearance must use the full footprint.
        let road = [SIMD3<Float>(-4, 2, -1), SIMD3<Float>(-4, 2, 1),
                    SIMD3<Float>(4, 4, 1), SIMD3<Float>(4, 4, -1)].map {
            Vertex(position: $0 / metres, normal: SIMD3(0, 1, 0), rgb: .zero)
        }
        let roads = FieldSurface.Mask(vertices: road, indices: [0, 1, 2, 0, 2, 3])
        let trace = [SIMD2<Float>(-1, -3), SIMD2<Float>(1, -3),
                     SIMD2<Float>(1, 3), SIMD2<Float>(-1, 3)].map { $0 / metres }
        let noStreets = FieldSurface.Mask()
        guard let clear = ClassicalAqueduct.crossingClearance(under: 6.1 / metres, over: trace,
                                                               roads: roads, streets: noStreets),
              let low = ClassicalAqueduct.crossingClearance(under: 6.0 / metres, over: trace,
                                                             roads: roads, streets: noStreets),
              abs(clear * metres - 2.85) < 0.001, clear >= ClassicalAqueduct.roadHeadroom,
              low < ClassicalAqueduct.roadHeadroom
        else { throw Failure("Road crossing clearance ignores the high side of the submitted road") }
        print("PASS inclined road fixture: 2.85 m clearance accepted, 2.75 m rejected")
    }

    private static func checkPedestrians(_ renderer: Renderer, directory: URL) throws {
        var solid = FieldSurface.Mask()
        for instance in renderer.classicalWaterSupplies.flatMap(\.boxes) {
            solid.insertFootprint(RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: instance.model))
        }
        let output = directory.appendingPathComponent("pedestrian-probe.png")
        var count = 0
        for tick in 0...24 {
            try Snapshot.write(renderer: renderer, width: 64, height: 40,
                               time: Float(tick) + 1, to: output)
            let pedestrians = renderer.submittedPersonOrigins()
            count += pedestrians.count
            guard pedestrians.allSatisfy({ !solid.covers($0) }) else {
                throw Failure("A submitted pedestrian walks through a basin or masonry")
            }
        }
        guard count > 0 else { throw Failure("No submitted pedestrians in the basin fixture") }
        print("PASS \(count) pedestrian positions clear of submitted waterworks")
    }

    static func run(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let context = try MetalContext()
        let terrain = WorldGen.generate(seed: 10)
        let renderer = try Renderer(context: context, terrain: terrain,
            colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        var direct = Simulation(seed: 10, terrain: terrain)
        direct.advance(to: 2750)
        renderer.updateScene(direct)
        let measured = try inspect(renderer)
        try checkCrossing()
        try checkPedestrians(renderer, directory: directory)
        let scrub = try Renderer(context: context, terrain: terrain,
            colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        var earlier = Simulation(seed: 10, terrain: terrain)
        earlier.advance(to: 2749)
        scrub.updateScene(earlier)
        earlier.advance(to: 2750)
        scrub.updateScene(earlier)
        let directBoxes = renderer.classicalWaterSupplies.flatMap(\.boxes).map(\.model)
        let scrubBoxes = scrub.classicalWaterSupplies.flatMap(\.boxes).map(\.model)
        let directArches = renderer.classicalWaterSupplies.flatMap(\.arches).map(\.model)
        let scrubArches = scrub.classicalWaterSupplies.flatMap(\.arches).map(\.model)
        guard signature(renderer) == signature(scrub), directBoxes == scrubBoxes, directArches == scrubArches,
              let supply = renderer.classicalWaterSupplies.max(by: { $0.stations.count < $1.stations.count }),
              let last = supply.stations.last else { throw Failure("Waterworks differ on replay") }
        let name = direct.settlements.first(where: { $0.id == supply.town })?.name ?? "\(supply.town)"
        let direction = simd_normalize(supply.intake.bank - last.point)
        try capture(supply, renderer: renderer, directory: directory, name: "basin", target: last.point,
                    direction: direction, height: 14, reach: 18)
        try capture(supply, renderer: renderer, directory: directory, name: "intake", target: supply.intake.bank,
                    direction: -direction, height: 17, reach: 19)
        let middle = (supply.intake.bank + last.point) / 2
        try capture(supply, renderer: renderer, directory: directory, name: "route", target: middle,
                    direction: direction, height: 0.9 * simd_distance(supply.intake.bank, last.point) * metres + 24, reach: 25)
        print("PASS seed 10, year 2750: \(renderer.classicalWaterSupplies.count) supplies, \(measured.spans) downhill welded spans, \(measured.crossings) road arcades, exact direct-open and scrub")
        print("PASS intake and basin at \(name)")
        let noHead = WorldGen.generate(seed: 8)
        let dryRenderer = try Renderer(context: context, terrain: noHead,
            colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        var dry = Simulation(seed: 8, terrain: noHead)
        dry.advance(to: 2010)
        dryRenderer.updateScene(dry)
        guard dry.settlements.contains(where: { $0.isAlive && $0.population > 220 }),
              dryRenderer.classicalWaterSupplies.isEmpty, dryRenderer.scene.classicalAqueductMesh == nil
        else { throw Failure("Expected an eligible world with no suitable intake-to-basin route") }
        print("PASS seed 8, year 2010: unsuitable routes suppressed")
    }
}
