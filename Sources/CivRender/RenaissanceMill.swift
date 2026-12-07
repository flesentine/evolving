import simd

/// One bank-side mill. The wheel uses existing wet triangles and never cuts a channel.
enum RenaissanceMill {
    static let years: Range<Float> = 5950..<6200
    static let radius: Float = 1.4
    private static let metres = RiverGraph.metresPerUnit

    struct Placement {
        let reach: Int
        let wheelBase: simd_float4x4
        let wheelArea: [SIMD2<Float>]
        let shaftArea: [SIMD2<Float>]
        let bearings: [InstanceData]
        let water: Float
        let building: [SIMD2<Float>]
        let yard: [SIMD2<Float>]
        let ground: ClassicalPaving.MeshData
        let boxes: [InstanceData]
        let roof: InstanceData

        func wheel(at time: Float) -> InstanceData {
            InstanceData(model: wheelBase * rotationX(time * 0.58), color: SIMD4(1, 1, 1, 0))
        }
    }

    static func place(year: Float, scene: WorldScene, site: BronzeLayout.Site,
                      towns: [Settlement]) -> Placement? {
        guard years.contains(year) else { return nil }
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        let streets = scene.activityStreets
        let centers = towns.map { (SIMD2($0.x, $0.z), CityBuilder.cityRadius($0.population)) }
        for reach in RiverNetwork.build(scene.terrain).reaches {
            guard reach.samples.count >= 7 else { continue }
            for index in stride(from: 3, to: reach.samples.count - 3, by: 2) {
                let p = reach.samples[index].position
                guard centers.contains(where: {
                    let d = simd_distance($0.0, p)
                    return d > $0.1 + 6 / metres && d < $0.1 + 140 / metres
                }) else { continue }
                let flow = simd_normalize(reach.samples[index + 1].position - reach.samples[index - 1].position)
                for sign: Float in [-1, 1] {
                    let bank = SIMD2(flow.y, -flow.x) * sign
                    if let mill = fit(reach: reach.id, river: p, bank: bank, scene: scene, site: site,
                                      streets: streets, fields: fields) { return mill }
                }
            }
        }
        return nil
    }

    private static func fit(reach: Int, river: SIMD2<Float>, bank: SIMD2<Float>, scene: WorldScene,
                            site: BronzeLayout.Site, streets: FieldSurface.Mask, fields: FieldSurface.Mask) -> Placement? {
        let forward = SIMD2(-bank.y, bank.x)
        let limit: Float = 32
        let across = river + bank * (limit / metres)
        guard let channel = scene.riverField.wetIntervals(from: river, to: across).first,
              channel.lowerBound <= 0.001, channel.upperBound < 0.95 else { return nil }
        let edge = channel.upperBound * limit
        guard edge >= 1.05 else { return nil }
        let wheelX = edge - 0.82
        func point(_ x: Float, _ z: Float) -> SIMD2<Float> { river + (bank * x + forward * z) / metres }
        func area(_ a: Float, _ b: Float, _ near: Float, _ far: Float) -> [SIMD2<Float>] {
            [point(a, near), point(b, near), point(b, far), point(a, far)]
        }
        let wheel = area(wheelX - 0.48, wheelX + 0.48, -radius, radius)
        guard let water = scene.riverField.waterLevel(at: point(wheelX, 0)),
              !site.roads.intersectsFootprint(wheel), !site.solid.intersectsFootprint(wheel) else { return nil }
        let axis = water + (radius - 0.16) / metres
        let probes = BronzeHome.foundationSamples(wheel)
        guard probes.allSatisfy({ p in
            let z = simd_dot(p - river, forward) * metres
            let bottom = axis - sqrt(max(0, radius * radius - z * z)) / metres
            guard let level = scene.riverField.waterLevel(at: p) else { return false }
            return abs(level - water) <= 0.16 / metres && site.ground(p) + 0.055 / metres <= bottom
        }) else { return nil }

        func dry(_ outline: [SIMD2<Float>]) -> Bool {
            site.clear(outline, margin: 0.20 / metres) && !streets.intersectsFootprint(outline)
                && !fields.intersectsFootprint(outline) && BronzeHome.foundationSamples(outline).allSatisfy(site.dry)
        }
        let yaw = atan2(forward.x, forward.y)
        let basePoint = point(wheelX, 0)
        let wheelBase = translation(SIMD3(basePoint.x, axis, basePoint.y)) * rotationY(yaw)
            * scaleMatrix(SIMD3(repeating: 1 / metres))
        for setback: Float in [1.75, 2.35, 3, 3.7, 4.4] {
            let face = edge + setback
            let house = area(face, face + 4.8, -3.25, 3.25)
            let yard = area(face + 4.86, face + 8.7, -3.25, 3.25)
            guard dry(house), dry(yard) else { continue }
            let heights = BronzeHome.foundationSamples(house).map(site.ground)
            guard let high = heights.max(), let low = heights.min(), high - low <= 0.95 / metres,
                  axis > low + 0.27 / metres, axis < high + 2.5 / metres else { continue }
            let shaft = area(wheelX, face + 0.12, -0.61, 0.61)
            let centreline = area(wheelX, face, -0.12, 0.12)
            let supportX = edge + 0.87
            let support = area(supportX - 0.22, supportX + 0.22, -0.61, 0.61)
            guard !site.solid.intersectsFootprint(shaft), !site.roads.intersectsFootprint(shaft),
                  !streets.intersectsFootprint(shaft), !fields.intersectsFootprint(shaft),
                  !scene.riverField.intersectsFootprint(support, margin: 0.12 / metres),
                  BronzeHome.foundationSamples(support).allSatisfy(site.dry),
                  BronzeHome.foundationSamples(centreline).allSatisfy({ site.ground($0) < axis - 0.10 / metres })
            else { continue }
            let patch = FieldSurface.GroundPatch(outline: yard, colour: SIMD4(0.42, 0.32, 0.22, 0),
                centre: point(face + 6.75, 0), across: bank)
            let earth = FieldSurface.drape([patch], scene: scene, roads: site.roads, streets: streets,
                                          reserved: site.solid, maximumSlope: 0.24)
            let ground = ClassicalPaving.MeshData(vertices: earth.vertices, indices: earth.indices)
            let paving = ground.mask
            guard paving.coversFootprint(yard) else { continue }

            func piece(_ x: Float, _ z: Float, _ y: Float, _ size: SIMD3<Float>,
                       _ tint: SIMD3<Float>) -> InstanceData {
                let p = point(x, z)
                return InstanceData(model: translation(SIMD3(p.x, y, p.y)) * rotationY(yaw)
                    * scaleMatrix(size / metres), color: SIMD4(tint, 0))
            }
            let height = (high - low) * metres + 3.65
            let top = low + (height - 0.12) / metres
            let stone = SIMD3<Float>(0.44, 0.39, 0.31)
            let wood = SIMD3<Float>(0.26, 0.17, 0.11)
            var boxes = [piece(face + 2.4, 0, top - height * 0.5 / metres,
                              SIMD3(4.8, height, 6.5), stone),
                         piece((wheelX + face + 0.12) * 0.5, 0, axis,
                               SIMD3(face + 0.12 - wheelX, 0.22, 0.22), wood)]
            // A dry timber trestle carries the axle just beyond the paddle sweep.
            var bearings: [InstanceData] = []
            let head = axis - 0.18 / metres
            for z: Float in [-0.41, 0.41] {
                let bed = area(supportX - 0.19, supportX + 0.19, z - 0.15, z + 0.15)
                guard let grade = BronzeHome.foundationSamples(bed).map(site.ground).min() else { break }
                let bottom = grade - 0.09 / metres
                guard head - bottom >= 0.22 / metres else { break }
                bearings.append(piece(supportX, z, (head + bottom) * 0.5,
                                      SIMD3(0.38, (head - bottom) * metres, 0.30), wood))
            }
            guard bearings.count == 2 else { continue }
            boxes += bearings
            boxes.append(piece(supportX, 0, axis - 0.15 / metres, SIMD3(0.44, 0.18, 1.17), wood))
            boxes.append(piece(face + 4.81, 0, high + 0.98 / metres, SIMD3(0.07, 1.90, 0.99), wood))
            boxes.append(piece(face + 4.84, 0, high + 2.01 / metres, SIMD3(0.14, 0.16, 1.21), wood))
            for z: Float in [-2.17, 2.17] {
                boxes.append(piece(face - 0.035, z, high + 2.06 / metres, SIMD3(0.09, 0.82, 0.72), wood))
                boxes.append(piece(face - 0.087, z, high + 2.08 / metres, SIMD3(0.035, 0.59, 0.49),
                                   SIMD3(0.16, 0.20, 0.21)))
            }
            for (x, z): (Float, Float) in [(face + 6.02, -2.15), (face + 6.72, -2.15), (face + 6.02, -1.54)] {
                let pallet = area(x - 0.26, x + 0.26, z - 0.25, z + 0.25)
                guard let base = BronzeHome.foundationSamples(pallet).compactMap(paving.height).min() else { continue }
                boxes.append(piece(x, z, base + 0.21 / metres, SIMD3(0.52, 0.44, 0.50),
                                   SIMD3(0.45, 0.30, 0.17)))
                for batten: Float in [-0.16, 0.16] {
                    boxes.append(piece(x + batten, z, base + 0.435 / metres, SIMD3(0.07, 0.04, 0.52), wood))
                }
            }
            for z: Float in [-2.05, 2.05] {
                boxes.append(piece(face + 4.81, z, high + 1.95 / metres, SIMD3(0.08, 0.69, 0.66),
                                   SIMD3(0.20, 0.24, 0.25)))
            }
            let roof = piece(face + 2.4, 0, top, SIMD3(5.22, 1.76, 6.94), SIMD3(0.33, 0.17, 0.11))
            return Placement(reach: reach, wheelBase: wheelBase, wheelArea: wheel, shaftArea: shaft,
                             bearings: bearings, water: water,
                             building: house, yard: yard, ground: ground, boxes: boxes, roof: roof)
        }
        return nil
    }
}
