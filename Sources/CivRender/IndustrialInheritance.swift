import simd

/// One surviving Industrial building, fitted to the existing Modern street network.
enum IndustrialInheritance {
    static let boundaryYear = Era.modern.startYear - 1
    private static let metres = RiverGraph.metresPerUnit

    struct Landmark {
        let town: Int32
        let path: String
        let instance: InstanceData
        let footprint: [SIMD2<Float>]
        let door: SIMD2<Float>
        let stepHeight: Float
        let front: SIMD2<Float>
    }

    struct Retained {
        let building: Landmark
        let walk: BronzeLayout.Walk
        let apron: [SIMD2<Float>]
        let landing: [SIMD2<Float>]
        let paving: ClassicalPaving.MeshData
    }

    /// Prefer a works building, then a shop or villa with one public entrance.
    /// Iterate authored paths and instance arrays in fixed order.
    static func candidates(_ geometry: CityBuilder.Geometry, towns: [Settlement]) -> [Landmark] {
        var result: [Landmark] = []
        let paths = IndustrialWorks.allCases.map(\.path) + [IndustrialHome.shop.path, IndustrialHome.villa.path]
        for path in paths {
            let bounds = RiverPlacement.authoredBounds(path)
            // The low stone step projects beyond the wall. The awning can
            // project still farther, so overall bounds cannot locate the door.
            // Authored coordinates are metres, with +Z facing the street.
            let steps = RiverPlacement.authoredVertices(path).map(\.position).filter {
                $0.y > 0 && $0.y <= 0.20
            }
            guard bounds.count == 4, let lip = steps.map(\.z).max() else { continue }
            let edge = steps.filter { $0.z == lip }
            guard let left = edge.map(\.x).min(), let right = edge.map(\.x).max(),
                  let top = edge.map(\.y).max(), right - left >= 1 else { continue }
            for item in geometry.buildings[path, default: []] {
                let model = item.model
                let centre = NeolithicPeople.xz(model.columns.3)
                guard let town = towns.min(by: { a, b in
                    let da = simd_distance_squared(centre, SIMD2(a.x, a.z))
                    let db = simd_distance_squared(centre, SIMD2(b.x, b.z))
                    return da == db ? a.id < b.id : da < db
                }) else { continue }
                let front = simd_normalize(NeolithicPeople.xz(model.columns.2))
                let step = model * SIMD4((left + right) * 0.5, top, lip, 1)
                result.append(.init(town: town.id, path: path, instance: item,
                    footprint: RiverPlacement.transformed(bounds, by: model), door: NeolithicPeople.xz(step), stepHeight: step.y, front: front))
            }
        }
        return result
    }

    static func select(_ candidates: [Landmark], towns: [Settlement], site: BronzeLayout.Site,
                       scene: WorldScene) -> Retained? {
        let living = Set(towns.map(\.id))
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        var network = site.roads
        network.insert(streets)
        for building in candidates where living.contains(building.town) {
            guard site.clear(building.footprint, margin: 0.35 / metres),
                  !streets.intersectsFootprint(building.footprint) else { continue }
            let front = building.front
            let right = SIMD2(front.y, -front.x)
            let start = building.door - front * (0.10 / metres)
            let end = building.door + front * (2.1 / metres)
            let side = right * (1.5 / metres)
            let landing = [start - side, end - side, end + side, start + side]
            guard site.clear(landing, margin: 0.25 / metres), !streets.intersectsFootprint(landing),
                  abs(building.instance.model.columns.3.y - site.ground(start)) <= 0.45 / metres else { continue }
            let patch = FieldSurface.GroundPatch(outline: landing,
                colour: SIMD4(0.56, 0.52, 0.47, Float(RoadSurface.sett.rawValue)), centre: start, across: right)
            var paving = ClassicalPaving.drape([patch], scene: scene, streets: streets)
            // Taper any exposed foundation into the landing before the ramp join.
            let blend = 1.1 / metres
            for index in paving.vertices.indices {
                let point = paving.vertices[index].position
                let distance = simd_dot(SIMD2(point.x, point.z) - building.door, front)
                let weight = max(0, min(1, 1 - distance / blend))
                let lift = max(0, building.stepHeight - 0.14 / metres - point.y)
                paving.vertices[index].position.y += weight * lift
            }
            let pad = paving.mask
            guard pad.coversFootprint(landing), let stepGround = pad.height(at: building.door),
                  (0...0.20 / metres).contains(building.stepHeight - stepGround) else { continue }
            let inner = building.door + front * (1.3 / metres)
            for degrees: Float in [0, -20, 20, -35, 35] {
                let angle = degrees * .pi / 180
                let direction = front * cos(angle) + right * sin(angle)
                for step in 4...60 {
                    let road = inner + direction * (Float(step) * 0.25 / metres)
                    guard network.covers(road) else { continue }
                    let exit = road + direction * (1.1 / metres)
                    guard network.covers(exit),
                          let (apron, ramp) = ClassicalApproach.ramp(.init(a: exit, b: inner),
                            scene: scene, site: site, streets: pad, fields: .init(), occupied: .init(),
                            raisedNetwork: network),
                          !RiverPlacement.rectanglesOverlap(apron, building.footprint) else { break }
                    let walk = BronzeLayout.Walk(a: inner, b: exit)
                    let masks = [network, pad, ramp.mask]
                    guard ClassicalPaving.connected(.init(a: start, b: inner), on: masks),
                          ClassicalPaving.connected(walk, on: masks) else { break }
                    paving.append(ramp)
                    return Retained(building: building, walk: walk, apron: apron, landing: landing, paving: paving)
                }
            }
        }
        return nil
    }
}
