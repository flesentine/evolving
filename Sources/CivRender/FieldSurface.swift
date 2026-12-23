import Dispatch
import Foundation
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

        func overlaps(_ other: Bounds, margin: Float = 0) -> Bool {
            low.x < other.high.x + margin && high.x + margin > other.low.x
                && low.y < other.high.y + margin && high.y + margin > other.low.y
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

        fileprivate var faceCount: Int { polygons.count }

        fileprivate mutating func insertTriangles(count: Int, vertexAt: (Int) -> Vertex) {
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

        var polygonCount: Int { polygons.count }

        func intersectsFootprint(_ points: [SIMD2<Float>]) -> Bool {
            intersectsFootprint(points, excluding: 0..<0)
        }

        func intersectsFootprint(_ points: [SIMD2<Float>], excluding range: Range<Int>) -> Bool {
            intersects(points.map(FieldSurface.projection), excluding: range)
        }

        // Convex triangles and rectangles dominate placement queries. Test both
        // sets of separating axes without constructing clipped Vertex arrays.
        // Thin faces, non-convex turns and near contact still use the original
        // Float clipper, including its vertex welding and area threshold.
        private static func overlap(_ a: [Vertex], _ b: [Vertex]) -> Bool? {
            guard (3...4).contains(a.count), (3...4).contains(b.count) else { return nil }
            let tolerance = 0.002 / Double(FieldSurface.metres) // 2 mm uncertainty band
            func axes(_ face: [Vertex], _ other: [Vertex]) -> Bool? {
                let sign: Double = RiverPolygon.area(face) < 0 ? -1 : 1
                var start = RiverPolygon.point(face.last!)
                for i in face.indices {
                    let end = RiverPolygon.point(face[i])
                    let edge = end - start
                    let band = tolerance * simd_length(edge)
                    var furthest = -Double.infinity
                    for v in other {
                        furthest = max(furthest, sign * RiverPolygon.cross(edge, RiverPolygon.point(v) - start))
                    }
                    // Require every non-edge vertex strictly on the interior side.
                    for j in 1...(face.count - 2) {
                        let point = RiverPolygon.point(face[(i + j) % face.count])
                        if sign * RiverPolygon.cross(edge, point - start) <= band { return nil }
                    }
                    if furthest < -band { return false }
                    if furthest <= band { return nil }
                    start = end
                }
                return true
            }
            guard let result = axes(a, b) else { return nil }
            return result ? axes(b, a) : false
        }

        fileprivate func intersects(_ polygon: [Vertex], excluding excluded: Range<Int> = 0..<0) -> Bool {
            let box = Bounds(polygon)
            for z in Self.bucket(box.low.y)...Self.bucket(box.high.y) {
                for x in Self.bucket(box.low.x)...Self.bucket(box.high.x) {
                    for id in buckets[SIMD2(x, z)] ?? [] where !excluded.contains(id) && bounds[id].overlaps(box) {
                        if let hit = Self.overlap(polygon, polygons[id]) {
                            if hit { return true }
                            continue
                        }
                        if abs(RiverPolygon.area(RiverGeometryChecks.intersection(polygon, polygons[id])))
                            > RiverPolygon.areaEpsilon { return true }
                    }
                }
            }
            return false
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

        /// Require submitted upward faces across a compact footprint.
        func coversFootprint(_ points: [SIMD2<Float>]) -> Bool {
            let polygon = points.map(FieldSurface.projection)
            return FieldSurface.cut(polygon, around: nearby(polygon)).isEmpty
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

    private static func cut(_ field: [Vertex], around obstacles: [[Vertex]],
                            inlay: SIMD4<Float>? = nil) -> [[Vertex]] {
        // Paint is a partition of a continuous surface. The crop sliver
        // filter would leave holes between adjacent crossing stripes.
        let minimum = inlay == nil ? minFragmentArea : RiverPolygon.areaEpsilon
        var painted: [[Vertex]] = []
        var pieces = [(polygon: field, box: Bounds(field))]
        var next: [(polygon: [Vertex], box: Bounds)] = []
        for obstacle in obstacles {
            guard !pieces.isEmpty else { break }
            let box = Bounds(obstacle)
            let boundary = RiverPolygon.area(obstacle) >= 0 ? obstacle : Array(obstacle.reversed())
            let points = boundary.map(RiverPolygon.point)
            next.removeAll(keepingCapacity: true)
            for piece in pieces {
                guard box.overlaps(piece.box) else {
                    next.append(piece)
                    continue
                }
                // Subtraction uses the same inward clips as the overlap test.
                // Retain those intermediate polygons for the outward cuts.
                var inside = [piece.polygon]
                for i in points.indices {
                    let remainder = RiverPolygon.clip(inside[i], a: points[i],
                        b: points[(i + 1) % points.count], inside: true)
                    if remainder.isEmpty { break }
                    inside.append(remainder)
                }
                guard inside.count == points.count + 1 else {
                    next.append(piece)
                    continue
                }
                if let inlay {
                    var face = inside[points.count]
                    for k in face.indices { face[k].color = inlay }
                    painted.append(face)
                }
                for i in points.indices {
                    let fragment = RiverPolygon.clip(inside[i], a: points[i],
                        b: points[(i + 1) % points.count], inside: false)
                    if abs(RiverPolygon.area(fragment)) >= minimum {
                        next.append((fragment, Bounds(fragment)))
                    }
                }
            }
            swap(&pieces, &next)
        }
        return pieces.map(\.polygon) + painted
    }

    /// Clip uploaded ribbons around reserved pads without resampling or
    /// offsetting the triangles outside the pads.
    static func exclude(_ clearance: Mask, from vertices: inout [Vertex], indices: inout [UInt32],
                        inlay: SIMD4<Float>? = nil) {
        guard !clearance.isEmpty else { return }
        // Face cuts are independent. Only collect replacements concurrently,
        // then append vertices and assign indices in original submission order.
        let source = vertices, faces = indices
        let batchSize = 384 // triangles
        let count = (faces.count / 3 + batchSize - 1) / batchSize
        let lock = NSLock()
        typealias Replacement = (offset: Int, pieces: [[Vertex]])
        var batches = Array(repeating: [Replacement](), count: count)
        DispatchQueue.concurrentPerform(iterations: count) { batch in
            var changed: [Replacement] = []
            let start = batch * batchSize * 3
            for i in stride(from: start, to: min(start + batchSize * 3, faces.count), by: 3) {
                let triangle = [source[Int(faces[i])], source[Int(faces[i + 1])], source[Int(faces[i + 2])]]
                let obstacles = clearance.nearby(triangle).filter {
                    abs(RiverPolygon.area(RiverGeometryChecks.intersection(triangle, $0))) > RiverPolygon.areaEpsilon
                }
                guard !obstacles.isEmpty else { continue }
                let winding = RiverPolygon.area(triangle)
                var pieces = cut(triangle, around: obstacles, inlay: inlay)
                for k in pieces.indices where RiverPolygon.area(pieces[k]) * winding < 0 {
                    pieces[k].reverse()
                }
                changed.append((i, pieces))
            }
            lock.lock()
            batches[batch] = changed
            lock.unlock()
        }
        guard batches.contains(where: { !$0.isEmpty }) else { return }
        var remaining: [UInt32] = []
        remaining.reserveCapacity(faces.count)
        var cursor = 0
        for batch in batches {
            for replacement in batch {
                remaining.append(contentsOf: faces[cursor..<replacement.offset])
                cursor = replacement.offset + 3
                for piece in replacement.pieces {
                    let base = UInt32(vertices.count)
                    vertices.append(contentsOf: piece)
                    for corner in 1..<(piece.count - 1) {
                        remaining.append(contentsOf: [base, base + UInt32(corner), base + UInt32(corner + 1)])
                    }
                }
            }
        }
        remaining.append(contentsOf: faces[cursor...])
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
        var roadWidthMetres: Float? = nil
    }

    private static let streetJoinTolerance: Float = 0.03 / metres

    static func drapeStreetNetwork(_ patches: [GroundPatch], scene: WorldScene, reserved: Mask,
                                   maximumSlope: Float, uvScale: Float)
        -> (vertices: [Vertex], indices: [UInt32]) {
        let bounds = patches.map { Bounds($0.outline.map(projection)) }
        var remaining = Array(repeating: true, count: patches.count)
        var groups: [[Int]] = []
        for first in patches.indices where remaining[first] {
            var group = [first]
            remaining[first] = false
            var next = 0
            while next < group.count {
                let box = bounds[group[next]]
                next += 1
                for i in bounds.indices where remaining[i] && box.overlaps(bounds[i], margin: streetJoinTolerance) {
                    remaining[i] = false
                    group.append(i)
                }
            }
            groups.append(group.sorted())
        }

        // Only overlapping proposals can cut one another. Process those in
        // their original order and assemble independent groups in input order.
        let roads = scene.activityRoads
        let lock = NSLock()
        var meshes = groups.map { _ in (vertices: [Vertex](), indices: [UInt32]()) }
        DispatchQueue.concurrentPerform(iterations: groups.count) { i in
            let mesh = drapePatches(groups[i].map { patches[$0] }, scene: scene, roads: roads,
                streets: Mask(), reserved: reserved, maximumSlope: maximumSlope,
                uvScale: uvScale, requireStreetLane: true)
            let connected = connectedStreetFaces(mesh.indices, vertices: mesh.vertices,
                                                 sections: mesh.sections, roads: roads)
            lock.lock()
            meshes[i] = (mesh.vertices, connected)
            lock.unlock()
        }
        var vertices: [Vertex] = []
        var indices: [UInt32] = []
        for mesh in meshes {
            let base = UInt32(vertices.count)
            vertices.append(contentsOf: mesh.vertices)
            indices.append(contentsOf: mesh.indices.map { base + $0 })
        }
        return (vertices, indices)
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
                      reserved: Mask = Mask(), maximumSlope: Float = 0.72, uvScale: Float = 1)
        -> (vertices: [Vertex], indices: [UInt32]) {
        let mesh = drapePatches(patches, scene: scene, roads: roads, streets: streets, reserved: reserved,
                                maximumSlope: maximumSlope, uvScale: uvScale, requireStreetLane: false)
        return (mesh.vertices, mesh.indices)
    }

    private static func drapePatches(_ patches: [GroundPatch], scene: WorldScene, roads: Mask, streets: Mask,
                                     reserved: Mask, maximumSlope: Float, uvScale: Float, requireStreetLane: Bool)
        -> (vertices: [Vertex], indices: [UInt32], sections: [Range<Int>]) {
        let grid = (scene.terrain.size - 1) * 2 + 1
        let spacing = scene.terrain.cellSize / 2
        let ground = scene.terrainMesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        var vertices: [Vertex] = []
        var indices: [UInt32] = []
        var sections: [Range<Int>] = []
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
            let roadWidth = patch.roadWidthMetres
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
                                let surface = SIMD2(simd_dot(local, across), simd_dot(local, along))
                                if let width = roadWidth {
                                    vertex.uv = surface / width + SIMD2(0.5, 0)
                                } else {
                                    vertex.uv = surface * uvScale
                                }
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
                let usable = usableStreetSections(street, vertices: vertices, patch: patch)
                for section in usable {
                    let start = indices.count
                    indices.append(contentsOf: section)
                    sections.append(start..<indices.count)
                    occupied.insert(vertices: vertices, indices: section)
                }
            } else {
                for piece in footprint { occupied.insert(piece) }
            }
        }
        return (vertices, indices, sections)
    }

    /// Clipping can leave isolated pieces between an arterial and the slope it crosses.
    /// Keep connected sections that include the proposed lane and room to walk beside it.
    private static func usableStreetSections(_ indices: [UInt32], vertices: [Vertex], patch: GroundPatch)
        -> [[UInt32]] {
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
        var usable: [[UInt32]] = []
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
                usable.append(section.sorted().flatMap { faces[$0] })
            }
        }
        return usable
    }

    private static func connectedStreetFaces(_ indices: [UInt32], vertices: [Vertex],
                                             sections: [Range<Int>], roads: Mask) -> [UInt32] {
        let r = streetJoinTolerance
        let independentSpan: Float = 15 / metres
        var network = Mask()
        var faceRanges: [Range<Int>] = []
        for section in sections {
            let first = network.faceCount
            network.insertTriangles(count: section.count) { vertices[Int(indices[section.lowerBound + $0])] }
            faceRanges.append(first..<network.faceCount)
        }
        return sections.enumerated().flatMap { id, section -> ArraySlice<UInt32> in
            let corners = indices[section].map { vertices[Int($0)] }
            let box = Bounds(corners)
            // Short, detached pieces are remnants of clipped lanes. Keep a
            // short cul-de-sac when its submitted end still meets pavement.
            if simd_length(box.high - box.low) >= independentSpan { return indices[section] }
            let joined = corners.contains { vertex in
                let p = xz(vertex)
                let probe = [p + SIMD2(-r, -r), p + SIMD2(r, -r),
                             p + SIMD2(r, r), p + SIMD2(-r, r)].map(projection)
                return network.intersects(probe, excluding: faceRanges[id])
                    || roads.intersects(probe)
            }
            return joined ? indices[section] : []
        }
    }
}
