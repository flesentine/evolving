import Foundation
import simd

enum IndustrialTrainCheck {
    typealias Part = IndustrialTrain.Part
    static let metres = IndustrialRail.metres

    static func run(_ renderer: Renderer, time: Float) throws {
        try IndustrialRailCheck.run(renderer)
        guard let train = renderer.freight else { throw SnapshotError.write("IND-07 missing freight") }
        let replay = train.poses(at: time)
        for part in Part.allCases {
            let actual = renderer.submittedFreight(part)
            guard actual.count == (part == .axle ? 6 : part == .link ? 2 : 1),
                  actual.map(\.model) == replay[part]?.map(\.model) else {
                throw SnapshotError.write("IND-07 missing or mismatched submitted \(part) at \(time)")
            }
        }
        try sweep(train)
        let radius = IndustrialRail.minimumRadius
        let turn = (0...60).map { i -> IndustrialRail.Row in
            let angle = Float(i) / (radius * metres)
            let side = SIMD2<Float>(-sin(angle), cos(angle))
            return IndustrialRail.Row(point: -side * radius, side: side, height: 0)
        }
        guard let curve = IndustrialTrain(turn), IndustrialTrain(Array(turn.prefix(12))) == nil else {
            throw SnapshotError.write("IND-07 curve or short-track suppression failed")
        }
        try sweep(curve)
        print("PASS IND-07 submitted replay at \(time)s, loaded run and reverse, stops, wheels, links and 36 m turn")
    }

    static func sweep(_ train: IndustrialTrain) throws {
        let end = train.period / 2
        guard train.motion(0) == train.motion(0.8), train.motion(end - 0.8) == train.motion(end + 0.8),
              abs(train.motion(end) - train.travel) < 0.001, train.motion(train.period) == 0 else {
            throw SnapshotError.write("IND-07 terminal dwell failed")
        }
        let bounds = IndustrialTrain.bodies.map { RiverPlacement.authoredBounds($0.path) }
        let wheels = RiverPlacement.authoredVertices(Part.axle.path).map(\.position)
        for step in 0...240 {
            let time = train.period * Float(step) / 240
            let frame = train.poses(at: time)
            var prior: [SIMD2<Float>] = []
            var pin: SIMD3<Float>?
            for (i, part) in IndustrialTrain.bodies.enumerated() {
                let model = frame[part]![0].model
                let outline = RiverPlacement.transformed(bounds[i], by: model)
                guard outline.count == 4, !RiverPlacement.rectanglesOverlap(outline, prior) else {
                    throw SnapshotError.write("IND-07 body collision or absent asset")
                }
                prior = outline
                let d = 4 + train.motion(time) + Float(2 - i) * IndustrialTrain.pitch
                for corner in outline {
                    let along = simd_dot(corner - NeolithicPeople.xz(model.columns.3),
                                         simd_normalize(NeolithicPeople.xz(model.columns.2))) * metres
                    let point = train.rail(d + along)
                    guard d + along >= 1, d + along <= train.distances.last! - 1,
                          simd_distance(corner, SIMD2(point.x, point.z)) <= IndustrialRail.halfWidth else {
                        throw SnapshotError.write("IND-07 \(part) left reserved corridor")
                    }
                }
                if let pin {
                    let link = frame[.link]![i-1].model
                    let front = NeolithicPeople.xyz(model * SIMD4(0, 0.93, 2.45, 1))
                    guard simd_distance(NeolithicPeople.xyz(link * SIMD4(0, 0, 0.5, 1)), pin) * metres < 0.002,
                          simd_distance(NeolithicPeople.xyz(link * SIMD4(0, 0, -0.5, 1)), front) * metres < 0.002 else {
                        throw SnapshotError.write("IND-07 detached drawbar")
                    }
                }
                pin = NeolithicPeople.xyz(model * SIMD4(0, 0.93, -2.45, 1))
                for j in 0...1 {
                    let axle = frame[.axle]![2*i+j].model
                    let chainage = d + (j == 0 ? -1.5 : 1.5)
                    let rail = train.rail(chainage)
                    // Resolve the rotating spoke in the sloping track frame.
                    let tangent = simd_normalize(train.rail(chainage + 0.05) - train.rail(chainage - 0.05))
                    let side = simd_normalize(SIMD3(tangent.z, 0, -tangent.x))
                    let up = simd_cross(tangent, side)
                    let spoke = NeolithicPeople.xyz(axle.columns.1) * metres
                    let spin = train.motion(time) / IndustrialTrain.wheelRadius
                    guard abs(simd_dot(spoke, up) - cos(spin)) < 0.002,
                          abs(simd_dot(spoke, tangent) - sin(spin)) < 0.002 else {
                        throw SnapshotError.write("IND-07 wheel phase")
                    }
                    for sign: Float in [-1, 1] {
                        let bottom = wheels.lazy.filter { abs($0.x * sign - 0.9) <= 0.101 }
                            .map { (axle * SIMD4($0, 1)).y }.min()
                        guard let bottom, abs(bottom - rail.y) * metres < 0.004,
                              simd_distance(NeolithicPeople.xyz(axle.columns.3), rail + up * (IndustrialTrain.wheelRadius / metres)) * metres < 0.002 else {
                            throw SnapshotError.write("IND-07 wheel contact at \(time)s")
                        }
                    }
                }
            }
        }
    }
}
