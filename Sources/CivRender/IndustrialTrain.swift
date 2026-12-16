import Foundation
import simd

/// Fixed formation, shunting back without turning or spawning cars at the buffers.
/// Chainage and model coordinates are metres. Rail rows and translations are world units.
struct IndustrialTrain {
    enum Part: String, CaseIterable {
        case shunter, coal, crates, axle, link
        var path: String { "variants/industrial-" + rawValue }
    }

    static let bodies: [Part] = [.shunter, .coal, .crates]
    static let metres = IndustrialRail.metres
    static let wheelRadius: Float = 0.42
    static let pitch: Float = 5.8
    static let dwell: Float = 2
    let rows: [IndustrialRail.Row]
    let distances: [Float]
    let travel: Float
    var run: Float { max(8, travel / 3) }
    var period: Float { 2 * (run + Self.dwell) }

    init?(_ rows: [IndustrialRail.Row]) {
        var distances: [Float] = [0]
        for (a, b) in zip(rows, rows.dropFirst()) {
            let length = simd_distance(a.point, b.point) * Self.metres
            guard length > 0 else { return nil }
            distances.append(distances.last! + length)
        }
        // Leave 1.5 m clear beyond each 2.5 m half-body.
        travel = distances.last! - 8 - 2 * Self.pitch
        guard travel > 0 else { return nil }
        self.rows = rows
        self.distances = distances
    }

    func motion(_ time: Float) -> Float {
        let phase = time - floor(time / period) * period
        let t = min(1, max(0, (min(phase, period - phase) - Self.dwell * 0.5) / run))
        return travel * t * t * (3 - 2 * t)
    }

    func rail(_ distance: Float) -> SIMD3<Float> {
        var i = 1
        while i < rows.count - 1 && distances[i] < distance { i += 1 }
        let t = (distance - distances[i-1]) / (distances[i] - distances[i-1])
        let a = rows[i-1], b = rows[i]
        let p = a.point + (b.point - a.point) * t
        return SIMD3(p.x, a.height + (b.height - a.height) * t + IndustrialRail.railRise, p.y)
    }

    private func frame(_ position: SIMD3<Float>, along direction: SIMD3<Float>) -> simd_float4x4 {
        let z = simd_normalize(direction)
        let x = simd_normalize(SIMD3(z.z, 0, -z.x))
        let y = simd_cross(z, x)
        return simd_float4x4(columns: (SIMD4(x / Self.metres, 0), SIMD4(y / Self.metres, 0),
                                     SIMD4(z / Self.metres, 0), SIMD4(position, 1)))
    }

    private func bodyFrame(_ centre: Float) -> simd_float4x4 {
        let rear = rail(centre - 1.5), front = rail(centre + 1.5)
        return frame((rear + front) * 0.5, along: front - rear)
    }

    // Metres along rail and local metres from the authored shunter origin.
    func funnel(at time: Float) -> SIMD3<Float> {
        let body = bodyFrame(4 + motion(time) + 2 * Self.pitch)
        return NeolithicPeople.xyz(body * SIMD4(0, 3.515, 1.83, 1))
    }

    func poses(at time: Float) -> [Part: [InstanceData]] {
        var result: [Part: [InstanceData]] = [:]
        func add(_ part: Part, _ model: simd_float4x4) {
            result[part, default: []].append(InstanceData(model: model, color: SIMD4(1, 1, 1, 0),
                                                         material: SIMD4(9, 0, 0, 0)))
        }
        let advance = motion(time)
        var previous: SIMD3<Float>?
        for (i, part) in Self.bodies.enumerated() {
            let centre = 4 + advance + Float(2 - i) * Self.pitch
            let body = bodyFrame(centre)
            add(part, body)
            for d in [centre - 1.5, centre + 1.5] {
                let tangent = rail(d + 0.05) - rail(d - 0.05)
                let axle = frame(rail(d), along: tangent)
                add(.axle, axle * translation(SIMD3(0, Self.wheelRadius, 0))
                    * rotationX(advance / Self.wheelRadius))
            }
            // Stretch only the drawbar between the two rigid buffer beams.
            if let previous {
                let pin = NeolithicPeople.xyz(body * SIMD4(0, 0.93, 2.45, 1))
                let link = frame((previous + pin) * 0.5, along: previous - pin)
                add(.link, link * scaleMatrix(SIMD3(1, 1, simd_distance(previous, pin) * Self.metres)))
            }
            previous = NeolithicPeople.xyz(body * SIMD4(0, 0.93, -2.45, 1))
        }
        return result
    }
}
