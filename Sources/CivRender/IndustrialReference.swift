import Foundation
import simd

/// Opt-in reference street beside Zorenfell's inherited watermill.
enum IndustrialReference {
    static let path = "variants/industrial-reference-mill-street"
    static let streetRadius: Float = 72 / RiverGraph.metresPerUnit

    static var enabled: Bool {
        let environment = ProcessInfo.processInfo.environment
        return environment["EVOLVING_DEV"] == "1" && environment["EVOLVING_IND01"] == "1"
    }

    static func streetIndices(_ lines: [CityBuilder.StreetLine], near mill: SIMD2<Float>) -> Set<Int> {
        Set(lines.indices.filter { index in
            let points = lines[index].points
            return zip(points, points.dropFirst()).contains {
                RiverPolygon.segmentDistance(mill, $0.0, $0.1) <= streetRadius
            }
        })
    }
}
