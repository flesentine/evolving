import Foundation
import simd

/// A short tramway from a production building's loading yard to a goods depot.
enum IndustrialRail {
    static let metres = RiverGraph.metresPerUnit
    static let halfWidth: Float = 1.8 / metres
    static let shoulder: Float = 3 / metres
    static let railRise: Float = 0.22 / metres
    static let maximumGrade: Float = 0.045
    static let minimumRadius: Float = 36 / metres
    static let maximumFill: Float = 0.95 / metres

    struct Origin {
        let path: String
        let model: simd_float4x4
    }

    struct Row {
        let point: SIMD2<Float>
        let side: SIMD2<Float>
        let height: Float // top of ballast, in world units
    }

    struct Terminal {
        let outline: [SIMD2<Float>]
        let paving: ClassicalPaving.MeshData
    }

    struct Plan {
        let origin: Origin
        let rows: [Row]
        let loadingYard: Terminal
        let depot: Terminal
        let depotAccess: IndustrialAccess.Link?
        let boxes: [InstanceData]
        let roof: InstanceData
    }

    static func plan(origins: [Origin], scene: WorldScene, site: BronzeLayout.Site,
                     streets: FieldSurface.Mask) -> Plan? {
        var railSite = site
        railSite.solid.insert(streets)
        var dryOrigins = 0, dryDepots = 0, gradeFits = 0, pavedYards = 0
        var railServedDepot: Plan?
        for origin in origins {
            let building = RiverPlacement.transformed(RiverPlacement.authoredBounds(origin.path), by: origin.model)
            guard building.count == 4 else { continue }
            let centre = (building[0] + building[2]) * 0.5
            for index in [2, 1, 3, 0] {
                let edge = (building[index] + building[(index + 1) % 4]) * 0.5
                let forward = simd_normalize(edge - centre)
                let start = edge + forward * (6.6 / metres)
                let sourceOutline = rectangle(edge + forward * (3.38 / metres), along: forward,
                                              depth: 6.44, width: 5.8)
                guard railSite.clear(sourceOutline, margin: 0.4 / metres) else { continue }
                dryOrigins += 1
                for length: Float in [64, 52, 42, 34, 78, 94, 110] {
                    for bend: Float in [0, 5, -5, 9, -9] {
                        let path = alignment(start: start, forward: forward, length: length, bend: bend)
                        guard let finish = path.last else { continue }
                        let depotCentre = finish + forward * (5.15 / metres)
                        let depotOutline = rectangle(depotCentre, along: forward, depth: 10.3, width: 9.2)
                        guard railSite.clear(depotOutline, margin: 0.4 / metres) else { continue }
                        dryDepots += 1
                        guard let rows = profile(path, site: railSite) else { continue }
                        gradeFits += 1
                        guard let loading = terminal(sourceOutline, forward: forward, scene: scene, streets: streets),
                              let depot = terminal(depotOutline, forward: forward, scene: scene, streets: streets)
                        else { continue }
                        pavedYards += 1

                        let right = SIMD2(forward.y, -forward.x)
                        let shedCentre = depotCentre + right * (2.35 / metres)
                        let shed = rectangle(shedCentre, along: forward, depth: 7.2, width: 4.2)
                        let heights = BronzeHome.foundationSamples(shed).map(site.ground)
                        guard let high = heights.max(), let low = heights.min(), high - low <= 0.65 / metres else { continue }
                        var accessSite = site
                        accessSite.solid.insertFootprint(shed)
                        // Reserve the entire rail envelope while fitting the freight exit.
                        for area in envelopes(rows) { accessSite.solid.insertFootprint(area) }
                        let access = IndustrialAccess.yard(depot.outline, surface: depot.paving.mask,
                            scene: scene, site: accessSite, streets: streets)
                        let parts = depotParts(centre: shedCentre, forward: forward, height: high)
                        let ends = [rows[0], rows[rows.count - 1]].map(buffer)
                        let plan = Plan(origin: origin, rows: rows, loadingYard: loading, depot: depot,
                                        depotAccess: access, boxes: parts.boxes + ends, roof: parts.roof)
                        if access != nil { return plan }
                        if railServedDepot == nil { railServedDepot = plan }
                    }
                }
            }
        }
        if railServedDepot == nil && ProcessInfo.processInfo.environment["EVOLVING_IND06_CHECK"] == "1" {
            print("IND-06 search: \(origins.count) origins, \(dryOrigins) dry faces, \(dryDepots) dry depots, \(gradeFits) grade fits, \(pavedYards) paved yards")
        }
        return railServedDepot
    }

    /// The cosine easement is tangent to both terminal aprons. Length and bend are in metres.
    static func alignment(start: SIMD2<Float>, forward: SIMD2<Float>, length: Float, bend: Float) -> [SIMD2<Float>] {
        let side = SIMD2(-forward.y, forward.x)
        let steps = Int(ceil(length))
        return (0...steps).map { step in
            let t = Float(step) / Float(steps)
            let offset = bend * pow(sin(.pi * t), 2)
            return start + (forward * (length * t) + side * offset) / metres
        }
    }

    static func profile(_ path: [SIMD2<Float>], site: BronzeLayout.Site) -> [Row]? {
        guard path.count >= 3 else { return nil }
        var rows: [Row] = []
        var grades: [Float] = []
        var lowGround: [Float] = []
        for index in path.indices {
            let a = path[max(0, index - 1)]
            let b = path[index]
            let c = path[min(path.count - 1, index + 1)]
            let direction = c - a
            guard simd_length_squared(direction) > 0 else { return nil }
            if index > 0 && index + 1 < path.count, radius(a, b, c) < minimumRadius { return nil }
            let tangent = simd_normalize(direction)
            let side = SIMD2(-tangent.y, tangent.x)
            let ground = [-halfWidth, 0, halfWidth].map { site.ground(b + side * $0) }
            guard let low = ground.min(), let high = ground.max(), high - low <= 0.50 / metres else { return nil }
            let row = Row(point: b, side: side, height: high + 0.12 / metres)
            if let previous = rows.last {
                guard simd_distance_squared(previous.point, row.point) > 0,
                      site.clear(envelope(previous, row), margin: 0.35 / metres) else { return nil }
            }
            rows.append(row)
            grades.append(row.height)
            lowGround.append(low)
        }
        // Raise only where needed to bridge short undulations in the submitted ground.
        // The two sweeps give the lowest grade-limited profile above every row.
        for i in 1..<rows.count {
            let run = simd_distance(rows[i - 1].point, rows[i].point)
            grades[i] = max(grades[i], grades[i - 1] - maximumGrade * run)
        }
        for i in stride(from: rows.count - 2, through: 0, by: -1) {
            let run = simd_distance(rows[i + 1].point, rows[i].point)
            grades[i] = max(grades[i], grades[i + 1] - maximumGrade * run)
        }
        guard grades.indices.allSatisfy({ grades[$0] - lowGround[$0] <= maximumFill }),
              grades[0] - lowGround[0] <= 0.45 / metres,
              grades.last! - lowGround.last! <= 0.45 / metres else { return nil }
        return rows.indices.map { Row(point: rows[$0].point, side: rows[$0].side, height: grades[$0]) }
    }

    static func radius(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>) -> Float {
        let u = b - a, v = c - b
        let cross = abs(u.x * v.y - u.y * v.x)
        return cross > 0 ? simd_length(u) * simd_length(v) * simd_distance(a, c) / (2 * cross) : .infinity
    }

    static func envelopes(_ rows: [Row]) -> [[SIMD2<Float>]] {
        zip(rows, rows.dropFirst()).map { envelope($0, $1) }
    }

    private static func envelope(_ a: Row, _ b: Row) -> [SIMD2<Float>] {
        [a.point - a.side * shoulder, b.point - b.side * shoulder,
         b.point + b.side * shoulder, a.point + a.side * shoulder]
    }

    private static func rectangle(_ centre: SIMD2<Float>, along: SIMD2<Float>, depth: Float, width: Float) -> [SIMD2<Float>] {
        let front = along * (depth * 0.5 / metres)
        let side = SIMD2(along.y, -along.x) * (width * 0.5 / metres)
        return [centre - front - side, centre + front - side, centre + front + side, centre - front + side]
    }

    private static func terminal(_ outline: [SIMD2<Float>], forward: SIMD2<Float>,
                                 scene: WorldScene, streets: FieldSurface.Mask) -> Terminal? {
        let patch = FieldSurface.GroundPatch(outline: outline, colour: SIMD4(0.51, 0.45, 0.36, Float(RoadSurface.gravel.rawValue)),
            centre: (outline[0] + outline[2]) * 0.5, across: SIMD2(forward.y, -forward.x))
        let paving = ClassicalPaving.drape([patch], scene: scene, streets: streets)
        guard paving.mask.coversFootprint(outline) else { return nil }
        return Terminal(outline: outline, paving: paving)
    }

    private static func buffer(_ row: Row) -> InstanceData {
        let tangent = SIMD2(row.side.y, -row.side.x)
        let model = translation(SIMD3(row.point.x, row.height + 0.35 / metres, row.point.y))
            * rotationY(atan2(tangent.x, tangent.y))
            * scaleMatrix(SIMD3(2.5, 0.65, 0.4) / metres)
        return InstanceData(model: model, color: SIMD4(0.29, 0.21, 0.14, 0))
    }

    private static func depotParts(centre: SIMD2<Float>, forward: SIMD2<Float>, height: Float)
        -> (boxes: [InstanceData], roof: InstanceData) {
        let transform = translation(SIMD3(centre.x, height, centre.y)) * rotationY(atan2(forward.x, forward.y))
        func piece(_ offset: SIMD3<Float>, _ size: SIMD3<Float>, _ colour: SIMD3<Float>) -> InstanceData {
            .init(model: transform * translation(offset / metres) * scaleMatrix(size / metres),
                  color: SIMD4(colour, 0))
        }
        let boxes = [
            piece(SIMD3(0, -0.32, 0), SIMD3(3.7, 0.72, 6.6), SIMD3(0.33, 0.32, 0.29)),
            piece(SIMD3(0, 1.38, 0), SIMD3(3.7, 2.76, 6.6), SIMD3(0.41, 0.22, 0.16)),
            piece(SIMD3(-1.89, 1.12, -1.05), SIMD3(0.12, 2.16, 1.85), SIMD3(0.16, 0.13, 0.10)),
            piece(SIMD3(-1.9, 1.66, 1.65), SIMD3(0.12, 0.75, 1.14), SIMD3(0.22, 0.32, 0.36)),
        ]
        let roof = piece(SIMD3(0, 2.76, 0), SIMD3(4.16, 1.02, 7.12), SIMD3(0.23, 0.27, 0.29))
        return (boxes, roof)
    }
}
