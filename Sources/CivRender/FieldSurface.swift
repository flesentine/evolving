import simd

/// Cultivated ground is cut from the submitted terrain triangles. Planar
/// parcel boundaries and obstacle cuts are independent of the terrain grid.
enum FieldSurface {
    private static let metres = RiverGraph.metresPerUnit
    static let cropLift: Float = 0.04 / metres // 4 cm surface relief above the soil
    private static let minFragmentArea = 0.02 / pow(Double(metres), 2) // square metres

    private struct Bounds {
        let low: SIMD2<Float>
        let high: SIMD2<Float>

        init(_ polygon: [Vertex]) {
            let first = FieldSurface.xz(polygon[0])
            low = polygon.dropFirst().reduce(first) { simd_min($0, FieldSurface.xz($1)) }
            high = polygon.dropFirst().reduce(first) { simd_max($0, FieldSurface.xz($1)) }
        }

        func overlaps(_ other: Bounds) -> Bool {
            low.x < other.high.x && high.x > other.low.x && low.y < other.high.y && high.y > other.low.y
        }
    }

    /// The road and street exclusion uses the actual uploaded geometry,
    /// including curbs, berms and bridge approaches.
    struct Mask {
        private static let bucketSize: Float = 20 / FieldSurface.metres
        private var polygons: [[Vertex]] = []
        private var bounds: [Bounds] = []
        private var buckets: [SIMD2<Int32>: [Int]] = [:]

        init() {}

        var isEmpty: Bool { polygons.isEmpty }

        mutating func insert(_ mask: Mask) {
            for polygon in mask.polygons { insert(polygon) }
        }

        init(mesh: Mesh?) {
            guard let mesh, let indexBuffer = mesh.indexBuffer else { return }
            let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
            let indices = indexBuffer.contents().assumingMemoryBound(to: UInt32.self)
            insertTriangles(count: mesh.indexCount) { vertices[Int(indices[$0])] }
        }

        init(vertices: [Vertex], indices: [UInt32]) {
            insert(vertices: vertices, indices: indices)
        }

        mutating func insert(vertices: [Vertex], indices: [UInt32]) {
            insertTriangles(count: indices.count) { vertices[Int(indices[$0])] }
        }

        private mutating func insertTriangles(count: Int, vertexAt: (Int) -> Vertex) {
            for i in stride(from: 0, to: count, by: 3) {
                let a = vertexAt(i), b = vertexAt(i + 1), c = vertexAt(i + 2)
                let ab = FieldSurface.xz(b) - FieldSurface.xz(a), ac = FieldSurface.xz(c) - FieldSurface.xz(a)
                // Upward projected faces carry the visible road footprint.
                if Double(ab.x) * Double(ac.y) - Double(ab.y) * Double(ac.x) < -2 * RiverPolygon.areaEpsilon {
                    insert([a, b, c])
                }
            }
        }

        private static func bucket(_ value: Float) -> Int32 {
            Int32(floor(value / bucketSize))
        }

        mutating func insert(_ polygon: [Vertex]) {
            let box = Bounds(polygon), id = polygons.count
            polygons.append(polygon)
            bounds.append(box)
            for z in Self.bucket(box.low.y)...Self.bucket(box.high.y) {
                for x in Self.bucket(box.low.x)...Self.bucket(box.high.x) {
                    buckets[SIMD2(x, z), default: []].append(id)
                }
            }
        }

        mutating func insertFootprint(_ points: [SIMD2<Float>]) {
            let polygon = points.map(FieldSurface.projection)
            guard abs(RiverPolygon.area(polygon)) > RiverPolygon.areaEpsilon else { return }
            insert(polygon)
        }

        func intersectsFootprint(_ points: [SIMD2<Float>]) -> Bool {
            let polygon = points.map(FieldSurface.projection)
            return nearby(polygon).contains {
                abs(RiverPolygon.area(RiverGeometryChecks.intersection(polygon, $0)))
                    > RiverPolygon.areaEpsilon
            }
        }

        func highestSurface(over points: [SIMD2<Float>]) -> Float? {
            let footprint = points.map(FieldSurface.projection)
            return nearby(footprint).compactMap { face -> Float? in
                let overlap = RiverGeometryChecks.intersection(face, footprint)
                guard abs(RiverPolygon.area(overlap)) > RiverPolygon.areaEpsilon else { return nil }
                return overlap.map(\.position.y).max()
            }.max()
        }

        func covers(_ point: SIMD2<Float>) -> Bool {
            height(at: point) != nil
        }

        func height(at point: SIMD2<Float>) -> Float? {
            // Give the spatial lookup a nonzero bounds box at triangle edges.
            let half: Float = 0.01 / FieldSurface.metres
            let corners = [point - SIMD2(half, half), point + SIMD2(half, -half),
                           point + SIMD2(half, half), point + SIMD2(-half, half)]
            var height: Float?
            for triangle in nearby(corners.map(FieldSurface.projection)) {
                let a = FieldSurface.xz(triangle[0])
                let u = FieldSurface.xz(triangle[1]) - a
                let v = FieldSurface.xz(triangle[2]) - a
                let w = point - a
                func cross(_ lhs: SIMD2<Float>, _ rhs: SIMD2<Float>) -> Float {
                    lhs.x * rhs.y - lhs.y * rhs.x
                }
                let area = cross(u, v)
                guard area != 0 else { continue }
                let t = cross(w, v) / area
                let s = cross(u, w) / area
                guard t >= 0, s >= 0, t + s <= 1 else { continue }
                let y = triangle[0].position.y * (1 - t - s)
                    + triangle[1].position.y * t + triangle[2].position.y * s
                height = max(height ?? y, y)
            }
            return height
        }

        func nearby(_ polygon: [Vertex]) -> [[Vertex]] {
            let box = Bounds(polygon)
            var ids: Set<Int> = []
            for z in Self.bucket(box.low.y)...Self.bucket(box.high.y) {
                for x in Self.bucket(box.low.x)...Self.bucket(box.high.x) {
                    for id in buckets[SIMD2(x, z)] ?? [] where bounds[id].overlaps(box) { ids.insert(id) }
                }
            }
            return ids.sorted().map { polygons[$0] }
        }
    }

    private static func xz(_ v: Vertex) -> SIMD2<Float> { SIMD2(v.position.x, v.position.z) }

    private static func projection(_ p: SIMD2<Float>) -> Vertex {
        Vertex(position: SIMD3(p.x, 0, p.y), normal: SIMD3(0, 1, 0), rgb: .zero)
    }

    private static func cut(_ field: [Vertex], around obstacles: [[Vertex]]) -> [[Vertex]] {
        var pieces = [field]
        for obstacle in obstacles {
            guard !pieces.isEmpty else { break }
            let box = Bounds(obstacle)
            pieces = pieces.flatMap { piece in
                guard box.overlaps(Bounds(piece)),
                      abs(RiverPolygon.area(RiverGeometryChecks.intersection(piece, obstacle))) > RiverPolygon.areaEpsilon
                else { return [piece] }
                return RiverPolygon.subtract(piece, obstacle).filter { abs(RiverPolygon.area($0)) >= minFragmentArea }
            }
        }
        return pieces
    }

    /// Clip uploaded ribbons around reserved pads without resampling or
    /// offsetting the triangles outside the pads.
    static func exclude(_ clearance: Mask, from vertices: inout [Vertex], indices: inout [UInt32]) {
        guard !clearance.isEmpty else { return }
        var remaining: [UInt32] = []
        remaining.reserveCapacity(indices.count)
        for i in stride(from: 0, to: indices.count, by: 3) {
            let face = indices[i..<(i + 3)]
            let triangle = face.map { vertices[Int($0)] }
            let obstacles = clearance.nearby(triangle).filter {
                abs(RiverPolygon.area(RiverGeometryChecks.intersection(triangle, $0))) > RiverPolygon.areaEpsilon
            }
            guard !obstacles.isEmpty else {
                remaining.append(contentsOf: face)
                continue
            }
            let winding = RiverPolygon.area(triangle)
            for var piece in cut(triangle, around: obstacles) {
                if RiverPolygon.area(piece) * winding < 0 { piece.reverse() }
                let base = UInt32(vertices.count)
                vertices.append(contentsOf: piece)
                for corner in 1..<(piece.count - 1) {
                    remaining.append(contentsOf: [base, base + UInt32(corner), base + UInt32(corner + 1)])
                }
            }
        }
        indices = remaining
    }

    private static func dryGround(_ polygon: [Vertex]) -> [Vertex] {
        let shore: Float = 0.25 / metres // keep crops above the sea wash
        var result: [Vertex] = []
        var previous = polygon.last!
        for current in polygon {
            let a = previous.position.y - shore, b = current.position.y - shore
            if (a >= 0) != (b >= 0) {
                result.append(RiverPolygon.interpolate(previous, current, a / (a - b)))
            }
            if b >= 0 { result.append(current) }
            previous = current
        }
        return result
    }

    struct GroundPatch {
        let outline: [SIMD2<Float>]
        let colour: SIMD4<Float>
        let centre: SIMD2<Float>
        let across: SIMD2<Float>
    }

    /// Preserve each parcel's placement and crop rotation. Chamfer the
    /// corners and turn furrows across the fall line on inclined ground.
    static func build(_ plots: [InstanceData], scene: WorldScene, roads: Mask, streets: Mask)
        -> (vertices: [Vertex], indices: [UInt32]) {
        let outline: [SIMD2<Float>] = [SIMD2(-0.44, -0.50), SIMD2(0.40, -0.50), SIMD2(0.50, -0.40),
            SIMD2(0.50, 0.44), SIMD2(0.44, 0.50), SIMD2(-0.40, 0.50),
            SIMD2(-0.50, 0.40), SIMD2(-0.50, -0.44)]

        let patches = plots.map { plot in
            let centre = SIMD2(plot.model.columns.3.x, plot.model.columns.3.z)
            let gradient = scene.terrain.gradientAt(x: centre.x, z: centre.y)
            let axis = SIMD2(plot.model.columns.0.x, plot.model.columns.0.z)
            let across = simd_length(gradient) > 0.08 ? simd_normalize(gradient) : simd_normalize(axis)
            return GroundPatch(outline: RiverPlacement.transformed(outline, by: plot.model),
                               colour: plot.color, centre: centre, across: across)
        }
        return drape(patches, scene: scene, roads: roads, streets: streets)
    }

    /// Clip proposed ground patches against the submitted terrain triangles.
    /// Resolve overlap in input order so surfaces cannot fight for depth.
    static func drape(_ patches: [GroundPatch], scene: WorldScene, roads: Mask, streets: Mask,
                      reserved: Mask = Mask(), maximumSlope: Float = 0.72, uvScale: Float = 1,
                      requireStreetLane: Bool = false)
        -> (vertices: [Vertex], indices: [UInt32]) {
        let grid = (scene.terrain.size - 1) * 2 + 1
        let spacing = scene.terrain.cellSize / 2
        let ground = scene.terrainMesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        var vertices: [Vertex] = []
        var indices: [UInt32] = []
        var occupied = Mask()

        func cell(_ x: Float) -> Int { min(max(Int(floor((x + 1) / spacing)), 0), grid - 2) }

        for patch in patches {
            let parcel = patch.outline.map(projection)
            let water = scene.riverField.nearbyTriangles(parcel).filter {
                RiverPolygon.area($0) < 0 && RiverPolygon.overlaps(parcel, $0)
            }
            let obstacles = water + roads.nearby(parcel) + streets.nearby(parcel)
                + reserved.nearby(parcel) + occupied.nearby(parcel)
            let pieces = cut(parcel, around: obstacles)
            let centre = patch.centre
            let across = patch.across
            let along = SIMD2(-across.y, across.x)
            let colour = patch.colour
            let firstIndex = indices.count
            var footprint: [[Vertex]] = []

            for piece in pieces {
                let box = Bounds(piece)
                let first = vertices.count
                for z in cell(box.low.y)...cell(box.high.y) {
                    for x in cell(box.low.x)...cell(box.high.x) {
                        let a = ground[z * grid + x], b = ground[z * grid + x + 1]
                        let c = ground[(z + 1) * grid + x + 1], d = ground[(z + 1) * grid + x]
                        for facet in [[a, c, b], [a, d, c]] {
                            let normal = simd_cross(facet[1].position - facet[0].position,
                                                    facet[2].position - facet[0].position)
                            // Stop at steep escarpments rather than planting
                            // crops on cuts that cannot be worked.
                            guard normal.y > 0, simd_length(SIMD2(normal.x, normal.z)) <= normal.y * maximumSlope else { continue }
                            let intersection = RiverGeometryChecks.intersection(facet, piece)
                            guard intersection.count >= 3 else { continue }
                            var patch = dryGround(intersection)
                            let area = RiverPolygon.area(patch)
                            guard abs(area) > RiverPolygon.areaEpsilon else { continue }
                            if area > 0 { patch.reverse() }
                            let base = UInt32(vertices.count)
                            for var vertex in patch {
                                let local = (xz(vertex) - centre) * metres
                                vertex.position.y += cropLift
                                vertex.uv = SIMD2(simd_dot(local, across), simd_dot(local, along)) * uvScale
                                vertex.color = colour
                                vertices.append(vertex)
                            }
                            for i in 1..<(patch.count - 1) {
                                let a = xz(patch[i]) - xz(patch[0]), b = xz(patch[i + 1]) - xz(patch[0])
                                if Double(a.x) * Double(b.y) - Double(a.y) * Double(b.x) < -2 * RiverPolygon.areaEpsilon {
                                    indices.append(contentsOf: [base, base + UInt32(i), base + UInt32(i + 1)])
                                }
                            }
                        }
                    }
                }
                if vertices.count > first { footprint.append(piece) }
            }
            if requireStreetLane {
                let street = Array(indices[firstIndex...])
                indices.removeSubrange(firstIndex...)
                let usable = usableStreetFaces(street, vertices: vertices, patch: patch)
                indices.append(contentsOf: usable)
                occupied.insert(vertices: vertices, indices: usable)
            } else {
                for piece in footprint { occupied.insert(piece) }
            }
        }
        return (vertices, indices)
    }

    /// Clipping can leave isolated pieces between an arterial and the slope it crosses.
    /// Keep connected sections that include the proposed lane and room to walk beside it.
    private static func usableStreetFaces(_ indices: [UInt32], vertices: [Vertex], patch: GroundPatch)
        -> [UInt32] {
        let weld: Float = 0.002 / metres
        let faces = stride(from: 0, to: indices.count, by: 3).map { Array(indices[$0..<($0 + 3)]) }
        var byPoint: [SIMD2<Int32>: [Int]] = [:]
        let keys = faces.enumerated().map { face, indices in
            indices.map { index -> SIMD2<Int32> in
                let point = xz(vertices[Int(index)]) / weld
                let key = SIMD2(Int32(point.x.rounded()), Int32(point.y.rounded()))
                byPoint[key, default: []].append(face)
                return key
            }
        }
        var visited = Array(repeating: false, count: faces.count)
        var keep = visited
        for start in faces.indices where !visited[start] {
            var section = [start]
            visited[start] = true
            var next = 0
            var minCross = Float.infinity
            var maxCross = -Float.infinity
            var area: Double = 0
            while next < section.count {
                let face = section[next]
                next += 1
                let triangle = faces[face].map { vertices[Int($0)] }
                for vertex in triangle {
                    let across = simd_dot(xz(vertex) - patch.centre, patch.across)
                    minCross = min(minCross, across)
                    maxCross = max(maxCross, across)
                }
                area += abs(RiverPolygon.area(triangle))
                for key in keys[face] {
                    for neighbour in byPoint.removeValue(forKey: key) ?? [] where !visited[neighbour] {
                        visited[neighbour] = true
                        section.append(neighbour)
                    }
                }
            }
            if minCross <= -0.18 / metres, maxCross >= 0.18 / metres,
               area >= 1.15 / Double(metres * metres) {
                for face in section { keep[face] = true }
            }
        }
        return faces.indices.filter { keep[$0] }.flatMap { faces[$0] }
    }
}
