import simd

/// Carry one submitted late-Renaissance landmark into the Industrial layout.
enum RenaissanceInheritance {
    static let boundaryYear = Era.industrial.startYear - 1
    private static let metres = RiverGraph.metresPerUnit

    struct Landmark {
        let town: Int32
        let name: String
        let footprint: [SIMD2<Float>]
        let boxes: [InstanceData]
        let roof: InstanceData?
        let workshop: InstanceData?
        let mill: RenaissanceMill.Placement?

        var clearance: [[SIMD2<Float>]] {
            var areas = [footprint]
            if let roof { areas.append(RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: roof.model)) }
            areas += boxes.map { RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: $0.model) }
            if let mill { areas += [mill.yard, mill.shaftArea, mill.wheelArea] }
            return areas
        }
    }

    static func candidates(mill: RenaissanceMill.Placement?, port: ClassicalWaterfront.Port?,
                           workshops: [InstanceData], towns: [Settlement]) -> [Landmark] {
        func nearestTown(to centre: SIMD2<Float>) -> Settlement? {
            towns.min { a, b in
                let da = simd_distance_squared(centre, SIMD2(a.x, a.z))
                let db = simd_distance_squared(centre, SIMD2(b.x, b.z))
                return da == db ? a.id < b.id : da < db
            }
        }
        var landmarks: [Landmark] = []
        if let mill, let town = nearestTown(to: (mill.building[0] + mill.building[2]) * 0.5) {
            landmarks.append(Landmark(town: town.id, name: "watermill", footprint: mill.building,
                                     boxes: mill.boxes, roof: mill.roof, workshop: nil, mill: mill))
        }
        if let port {
            landmarks.append(Landmark(town: port.survey.shore.town, name: "storehouse",
                                     footprint: port.store, boxes: port.warehouseBoxes,
                                     roof: port.roof, workshop: nil, mill: nil))
        }
        // A small print shop can survive where Industrial infrastructure
        // reaches both the mill precinct and the harbour.
        let bounds = RiverPlacement.authoredBounds(RenaissanceHome.workshop.path)
        guard bounds.count == 4 else { return landmarks }
        for workshop in workshops {
            guard let town = nearestTown(to: NeolithicPeople.xz(workshop.model.columns.3)) else { continue }
            landmarks.append(Landmark(town: town.id, name: "printing workshop",
                footprint: RiverPlacement.transformed(bounds, by: workshop.model),
                boxes: [], roof: nil, workshop: workshop, mill: nil))
        }
        return landmarks
    }

    enum Rejection: String {
        case vanishedTown, road, obstruction, wetGround
    }

    static func select(_ candidates: [Landmark], towns: [Settlement], site: BronzeLayout.Site,
                       rejections: inout [Rejection: Int]) -> Landmark? {
        let living = Set(towns.filter(\.isAlive).map(\.id))
        for landmark in candidates {
            let dry = [landmark.footprint] + (landmark.mill.map { [$0.yard] } ?? [])
            let areas = landmark.clearance
            let rejection: Rejection
            if !living.contains(landmark.town) {
                rejection = .vanishedTown
            } else if areas.contains(where: site.roads.intersectsFootprint) {
                rejection = .road
            } else if areas.contains(where: site.solid.intersectsFootprint) {
                rejection = .obstruction
            } else if dry.contains(where: { area in
                site.banks.intersectsFootprint(area) || site.river?.intersectsFootprint(area, margin: 0.15 / metres) == true
                    || !BronzeHome.foundationSamples(area).allSatisfy(site.dry)
            }) {
                rejection = .wetGround
            } else {
                return landmark
            }
            rejections[rejection, default: 0] += 1
        }
        return nil
    }

    static func retain(_ landmark: Landmark, in geometry: inout CityBuilder.Geometry) -> FieldSurface.Mask {
        var mask = FieldSurface.Mask()
        for area in landmark.clearance { mask.insertFootprint(area) }
        BronzeInheritance.clear(mask, from: &geometry)
        geometry.smoke.removeAll { mask.covers(SIMD2($0.x, $0.z)) }
        geometry.boxes += landmark.boxes
        if let roof = landmark.roof { geometry.gables.append(roof) }
        if let workshop = landmark.workshop {
            geometry.buildings[RenaissanceHome.workshop.path, default: []].append(workshop)
        }
        return mask
    }
}
