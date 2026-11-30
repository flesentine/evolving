import simd

/// The opt-in Beladale shop-house used to review the Classical asset style.
enum ClassicalReference {
    static let seed: UInt64 = 8
    static let year: Float = 2010
    static let town = "Beladale"
    static let shop = "variants/classical-reference-shop"
    static let worker = "variants/classical-reference-worker"
    static let paths = [shop, worker]
    private static let metres = RiverGraph.metresPerUnit

    struct Stage {
        let centre: SIMD3<Float>
        let forward: SIMD2<Float>
        let footprint: [SIMD2<Float>]

        func views(matching continuity: RiverReviewView) -> [(String, RiverReviewView)] {
            let side = SIMD2(forward.y, -forward.x)
            func offset(_ across: Float, _ height: Float, _ front: Float) -> SIMD3<Float> {
                let xz = side * across + forward * front
                return centre + SIMD3(xz.x, height, xz.y) / metres
            }
            func view(_ name: String, eye: SIMD3<Float>, target: SIMD3<Float>, fov: Float) -> (String, RiverReviewView) {
                var record = continuity
                record.eye = [eye.x, eye.y, eye.z]
                record.target = [target.x, target.y, target.z]
                record.fov = fov
                record.provenance = "CLA-01 Beladale \(name)"
                return (name, record)
            }
            return [
                ("continuity", continuity),
                view("street", eye: offset(14, 15, 34), target: offset(0, 2, 1), fov: 48),
                view("close", eye: offset(-4, 3.8, 14), target: offset(0, 1.6, 3.2), fov: 43),
                view("overhead", eye: offset(0, 56, 2), target: offset(0, 0, 1), fov: 50),
                // Fixed island camera in world units.
                view("island", eye: SIMD3(0.85, 1.18, 1.52), target: SIMD3(0, 0.06, 0), fov: 55)
            ]
        }
    }

    static func stage(_ geometry: inout CityBuilder.Geometry, scene: WorldScene,
                      settlement: Settlement, site: BronzeLayout.Site) -> Stage? {
        let townCentre = SIMD2(settlement.x, settlement.z)
        let footprint = RiverPlacement.authoredBounds(shop)
        guard footprint.count == 4, RiverPlacement.authoredBounds(worker).count == 4 else { return nil }

        var site = site
        for path in geometry.buildings.keys.sorted() {
            let bounds = RiverPlacement.authoredBounds(path)
            for instance in geometry.buildings[path, default: []] {
                site.solid.insertFootprint(RiverPlacement.transformed(bounds, by: instance.model))
            }
        }
        for (instances, bounds) in [(geometry.boxes, RiverPlacement.unitBoxBounds),
                                    (geometry.arches, RiverPlacement.bounds(Geometry.arch())),
                                    (geometry.cones, RiverPlacement.bounds(Geometry.cone())),
                                    (geometry.gables, RiverPlacement.bounds(Geometry.gable()))] {
            for instance in instances {
                // An arcade deck may span a shop with usable clearance below.
                // Reserving its projection is conservative for the prototype.
                site.solid.insertFootprint(RiverPlacement.transformed(bounds, by: instance.model))
            }
        }
        let streets = scene.activityStreets
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)

        let front = footprint.map(\.y).max()! / metres
        var frontage: [(point: SIMD2<Float>, outward: SIMD2<Float>)] = []
        for line in geometry.streetLines {
            for (a, b) in zip(line.points, line.points.dropFirst()) {
                let delta = b - a
                let length = simd_length(delta)
                guard length > 0.2 / metres,
                      min(simd_distance(a, townCentre), simd_distance(b, townCentre))
                          <= 130 / metres + length else { continue }
                let normal = SIMD2(-delta.y, delta.x) / length
                let steps = max(1, Int(ceil(length / (3 / metres))))
                for step in 0..<steps {
                    let point = a + delta * ((Float(step) + 0.5) / Float(steps))
                    guard simd_distance(point, townCentre) <= 130 / metres, streets.covers(point) else { continue }
                    frontage.append((point, normal))
                    frontage.append((point, -normal))
                }
            }
        }
        let order = frontage.indices.sorted {
            let a = simd_distance_squared(frontage[$0].point, townCentre)
            let b = simd_distance_squared(frontage[$1].point, townCentre)
            return a == b ? $0 < $1 : a < b
        }
        for index in order {
            let edge = frontage[index]
            let forward = -edge.outward
            let heading = atan2(forward.x, forward.y)
            for gap in [Float(1.8), 2.6, 3.5, 4.6, 6.0] {
                let step = edge.point + edge.outward * (gap / metres)
                let point = step + edge.outward * front
                var model = translation(SIMD3(point.x, 0, point.y))
                    * rotationY(heading) * scaleMatrix(SIMD3(repeating: 1 / metres))
                let bounds = RiverPlacement.transformed(footprint, by: model)
                guard site.clear(bounds, margin: 1 / metres),
                      !streets.intersectsFootprint(bounds), !fields.intersectsFootprint(bounds) else { continue }

                let samples = BronzeHome.foundationSamples(bounds)
                let heights = samples.map(site.ground)
                guard samples.allSatisfy(site.dry), let high = heights.max(), let low = heights.min(),
                      high - low <= 0.82 / metres else { continue }

                let approach = BronzeLayout.Walk(a: step, b: edge.point)
                guard (approach.samples() + approach.outline).allSatisfy(site.dry),
                      !site.banks.intersectsFootprint(approach.outline),
                      !fields.intersectsFootprint(approach.outline),
                      !scene.riverField.intersectsFootprint(approach.outline, margin: 0.25 / metres),
                      !site.solid.intersectsFootprint(approach.outline) else { continue }

                model.columns.3.y = high
                let porch = model * SIMD4(-0.89, 0.194, 4.34, 1)
                let person = translation(SIMD3(porch.x, porch.y, porch.z))
                    * rotationY(heading + .pi * 0.39) * scaleMatrix(SIMD3(repeating: 1 / metres))
                let white = SIMD4<Float>(1, 1, 1, 0)
                let atlas = SIMD4<Float>(9, 0, 0, 0)
                geometry.buildings[shop] = [InstanceData(model: model, color: white, material: atlas)]
                geometry.buildings[worker] = [InstanceData(model: person, color: white, material: atlas)]
                return Stage(centre: SIMD3(point.x, high, point.y), forward: forward, footprint: bounds)
            }
        }
        return nil
    }
}
