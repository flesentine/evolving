import simd

/// Short harbour trips and loading runs accepted against submitted surfaces.
enum RenaissanceTraffic {
    private static let metres = RiverGraph.metresPerUnit
    static let boatScale: Float = 2.7 / RiverGraph.metresPerUnit
    private static let hull = Geometry.boatHull().map(\.position)
    private static let radius = hull.map { simd_length(SIMD2($0.x, $0.z)) }.max()! * boatScale + 0.15 / metres
    private static let waterline = RiverGraph.seaLevel - 0.18 / metres
    static let minimumDepth = RiverGraph.seaLevel - waterline - hull.map(\.y).min()! * boatScale + 0.28 / metres

    struct Plan {
        var cart: ClassicalTraffic.Cart?
        var boat: SailingRoute?
    }

    struct SailingRoute: Equatable {
        let start: SIMD2<Float>
        let forward: SIMD2<Float>
        let run: Float
        let turn: Float
        let phase: Float
        let envelope: [SIMD2<Float>]

        var period: Float { (2 * run + 2 * .pi * turn) * metres / 1.18 }

        func model(at time: Float) -> simd_float4x4 {
            let cycle = (time + phase) / period
            let distance = (cycle - floor(cycle)) * (2 * run + 2 * .pi * turn)
            let side = SIMD2(forward.y, -forward.x)
            let arc = .pi * turn
            let point: SIMD2<Float>
            let heading: SIMD2<Float>
            if distance < run {
                point = start + forward * distance + side * turn
                heading = forward
            } else if distance < run + arc {
                let angle = (distance - run) / turn
                point = start + forward * (run + turn * sin(angle)) + side * (turn * cos(angle))
                heading = forward * cos(angle) - side * sin(angle)
            } else if distance < 2 * run + arc {
                point = start + forward * (2 * run + arc - distance) - side * turn
                heading = -forward
            } else {
                let angle = (distance - 2 * run - arc) / turn
                point = start - forward * (turn * sin(angle)) - side * (turn * cos(angle))
                heading = -forward * cos(angle) + side * sin(angle)
            }
            return translation(SIMD3(point.x, waterline, point.y))
                * rotationY(atan2(heading.x, heading.y)) * scaleMatrix(SIMD3(repeating: boatScale))
        }
    }

    static func plan(port: ClassicalWaterfront.Port?, squares: [RenaissanceSquare.Placement],
                     scene: WorldScene, site: BronzeLayout.Site, seed: UInt64) -> Plan {
        let lanes = (port.map { [$0.route] } ?? []) + squares.map(\.street)
        return Plan(cart: MedievalTraffic.loadingCart(lanes: lanes, scene: scene, site: site,
                                                       reserved: site.solid, seed: seed),
                    boat: sailingRoute(port: port, scene: scene, seed: seed))
    }

    static func sailingRoute(port: ClassicalWaterfront.Port?, scene: WorldScene, seed: UInt64) -> SailingRoute? {
        guard let port else { return nil }
        let forward = port.survey.shore.outward
        let side = port.survey.shore.side
        let span = simd_distance(port.berth.a, port.berth.b)
        let window = 32 / metres
        let ocean = oceanFaces(in: scene, around: port.berth.a, extent: window)
        var rng = SplitMix64(seed: seed ^ UInt64(bitPattern: Int64(port.survey.shore.town)))
        let phase = rng.nextFloat(in: 0...12)
        for turnMetres: Float in [1.85, 1.35, 0.95] {
            let turn = turnMetres / metres
            let padding = turn + radius
            let start = port.berth.a + forward * padding
            let run = span - padding * 2
            guard run > 6 / metres else { continue }
            let a = start - forward * padding, b = start + forward * (run + padding)
            let edge = side * padding
            let envelope = [a - edge, b - edge, b + edge, a + edge]
            guard !scene.riverField.intersectsFootprint(envelope, margin: 0.45 / metres),
                  !scene.riverBankFootprint.intersectsFootprint(envelope),
                  ocean.coversFootprint(envelope),
                  let shallowest = shallowestBed(in: envelope, scene: scene),
                  shallowest <= RiverGraph.seaLevel - minimumDepth else { continue }
            return SailingRoute(start: start, forward: forward, run: run,
                                turn: turn, phase: phase, envelope: envelope)
        }
        return nil
    }

    private static func oceanFaces(in scene: WorldScene, around point: SIMD2<Float>, extent: Float) -> FieldSurface.Mask {
        let mesh = scene.waterMesh
        guard let indices = mesh.indexBuffer?.contents().assumingMemoryBound(to: UInt32.self)
        else { return FieldSurface.Mask() }
        let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let low = point - SIMD2(repeating: extent), high = point + SIMD2(repeating: extent)
        var mask = FieldSurface.Mask()
        for i in stride(from: 0, to: mesh.indexCount, by: 3) {
            let a = vertices[Int(indices[i])], b = vertices[Int(indices[i + 1])], c = vertices[Int(indices[i + 2])]
            let minimum = simd_min(a.position, simd_min(b.position, c.position))
            let maximum = simd_max(a.position, simd_max(b.position, c.position))
            if minimum.x < high.x, maximum.x > low.x, minimum.z < high.y, maximum.z > low.y {
                mask.insert([a, b, c])
            }
        }
        return mask
    }

    /// Clip actual terrain facets against the full turning envelope.
    static func shallowestBed(in outline: [SIMD2<Float>], scene: WorldScene) -> Float? {
        let spacing = scene.terrain.cellSize / 2
        let grid = (scene.terrain.size - 1) * 2 + 1
        let vertices = scene.terrainMesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let low = outline.dropFirst().reduce(outline[0], simd_min)
        let high = outline.dropFirst().reduce(outline[0], simd_max)
        func cell(_ x: Float) -> Int { min(max(Int(floor((x + 1) / spacing)), 0), grid - 2) }
        var mask = FieldSurface.Mask()
        for z in cell(low.y)...cell(high.y) {
            for x in cell(low.x)...cell(high.x) {
                let a = vertices[z * grid + x], b = vertices[z * grid + x + 1]
                let c = vertices[(z + 1) * grid + x + 1], d = vertices[(z + 1) * grid + x]
                mask.insert([a, c, b])
                mask.insert([a, d, c])
            }
        }
        return mask.highestSurface(over: outline)
    }
}
