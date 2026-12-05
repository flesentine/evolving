import simd

/// Carry one recognizable landmark from the last Medieval layout.
enum MedievalInheritance {
    static let boundaryYear = Era.renaissance.startYear - 1
    private static let metres = RiverGraph.metresPerUnit

    struct Landmark {
        let town: Int32
        let path: String
        let instance: InstanceData
        let footprint: [SIMD2<Float>]
        let foundations: [[SIMD2<Float>]]
        let skirtDepth: Float

        var clearance: [SIMD2<Float>] {
            let x = simd_normalize(footprint[1] - footprint[0]) * (0.35 / metres)
            let z = simd_normalize(footprint[3] - footprint[0]) * (0.35 / metres)
            return [footprint[0] - x - z, footprint[1] + x - z,
                    footprint[2] + x + z, footprint[3] - x + z]
        }
    }

    static func candidates(manor: MedievalManor.Placement?, parishes: [MedievalParish.Placement]) -> [Landmark] {
        var result: [Landmark] = []
        if let manor {
            result.append(Landmark(town: manor.town, path: MedievalManor.path,
                instance: manor.manor, footprint: manor.precinct, foundations: [manor.precinct],
                skirtDepth: MedievalManor.foundationDepth))
        }
        let bounds = RiverPlacement.authoredBounds(MedievalParish.path)
        for parish in parishes.sorted(by: { $0.town < $1.town }) where bounds.count == 4 {
            result.append(Landmark(town: parish.town, path: MedievalParish.path,
                instance: parish.church, footprint: RiverPlacement.transformed(bounds, by: parish.church.model),
                foundations: parish.foundations, skirtDepth: 1.5 * parish.church.model.columns.1.y))
        }
        return result
    }

    static func select(_ candidates: [Landmark], towns: [Settlement], site: BronzeLayout.Site) -> Landmark? {
        let living = Set(towns.filter(\.isAlive).map(\.id))
        return candidates.first { landmark in
            guard living.contains(landmark.town), site.clear(landmark.clearance, margin: 0.65 / metres)
            else { return false }
            let bottom = landmark.instance.model.columns.3.y - landmark.skirtDepth
            return landmark.foundations.flatMap(BronzeHome.foundationSamples).allSatisfy {
                site.dry($0) && site.ground($0) >= bottom
            }
        }
    }

    static func retain(_ landmark: Landmark, in geometry: inout CityBuilder.Geometry) -> FieldSurface.Mask {
        var mask = FieldSurface.Mask()
        mask.insertFootprint(landmark.clearance)
        BronzeInheritance.clear(mask, from: &geometry)
        geometry.smoke.removeAll { mask.covers(SIMD2($0.x, $0.z)) }
        geometry.buildings[landmark.path, default: []].append(landmark.instance)
        return mask
    }
}
