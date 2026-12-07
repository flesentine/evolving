import simd

enum RenaissanceYards {
    private static let metres = RiverGraph.metresPerUnit

    struct Chicken: Equatable {
        let start: SIMD2<Float>
        let end: SIMD2<Float>
        let outline: [SIMD2<Float>]
        let phase: Float

        func sample(at time: Float, in scene: WorldScene) -> (frame: Int, instance: InstanceData) {
            let cycle = (time + phase) / 7
            let t = cycle - floor(cycle)
            let distance = smoothstep(0.02, 0.35, t) - smoothstep(0.51, 0.84, t)
            let point = simd_mix(start, end, SIMD2(repeating: distance))
            let angle = atan2(end.x - start.x, end.y - start.y)
                + .pi * (smoothstep(0.40, 0.51, t) + smoothstep(0.89, 1, t))
            let pecking = (0.35..<0.40).contains(t) || (0.84..<0.89).contains(t)
            let alternate = Int((cycle * 42).truncatingRemainder(dividingBy: 2)) != 0
            let ground = MedievalPeople.ground(point, scene: scene)
            let model = translation(SIMD3(point.x, ground, point.y)) * rotationY(angle)
                * scaleMatrix(SIMD3(repeating: 1 / metres))
            return (pecking ? 2 : alternate ? 1 : 0,
                    InstanceData(model: model, color: SIMD4(1, 1, 1, 0)))
        }
    }

    struct Yard {
        let house: simd_float4x4
        let outline: [SIMD2<Float>]
        let beds: [[SIMD2<Float>]]
        let access: [BronzeLayout.Walk]
        let chicken: Chicken
        let worker: RenaissancePeople.Routine
    }

    struct Layout {
        var yards: [Yard] = []
        var ground = ClassicalPaving.MeshData()
        var boxes: [InstanceData] = []
    }

    static func place(in geometry: CityBuilder.Geometry, scene: WorldScene,
                      site: BronzeLayout.Site, seed: UInt64) -> Layout {
        var result = Layout()
        var reserved = site.solid
        let streets = scene.activityStreets
        let agriculture = FieldSurface.Mask(mesh: scene.fieldMesh)
        for home in [RenaissanceHome.merchant, .courtyard] {
            let bounds = RiverPlacement.authoredBounds(home.path)
            guard bounds.count == 4 else { continue }
            for house in geometry.buildings[home.path, default: []] {
                let model = house.model
                let rear = NeolithicPeople.xz(model * SIMD4(0, 0, bounds[0].y, 1))
                let side = simd_normalize(NeolithicPeople.xz(model.columns.0))
                let outward = -simd_normalize(NeolithicPeople.xz(model.columns.2))
                let flank = max(abs(bounds[0].x), abs(bounds[2].x)) * simd_length(NeolithicPeople.xz(model.columns.0)) * metres
                let length = (bounds[2].y - bounds[0].y) * simd_length(NeolithicPeople.xz(model.columns.2)) * metres
                let identity = UInt64(rear.x.bitPattern) << 32 | UInt64(rear.y.bitPattern)
                var rng = SplitMix64(seed: seed ^ identity)
                let sign: Float = rng.nextFloat() < 0.5 ? -1 : 1
                let phase = rng.nextFloat()
                func p(_ x: Float, _ z: Float) -> SIMD2<Float> {
                    rear + (side * x + outward * z) / metres
                }
                func rect(_ a: Float, _ b: Float, _ near: Float, _ far: Float) -> [SIMD2<Float>] {
                    [p(a, near), p(b, near), p(b, far), p(a, far)]
                }
                let parcel = rect(-2.65, 2.65, 0.12, 5.55)
                func clear(_ area: [SIMD2<Float>]) -> Bool {
                    site.clear(area, margin: 0.30 / metres)
                        && !reserved.intersectsFootprint(area)
                        && !agriculture.intersectsFootprint(area)
                        && BronzeHome.foundationSamples(area).allSatisfy(site.dry)
                }
                guard clear(parcel), !streets.intersectsFootprint(parcel) else { continue }

                for direction in [sign, -sign] {
                    let x = direction * (max(flank, 2.65) + 0.93)
                    let turn = p(x, 0.98)
                    let entry = BronzeLayout.Walk(a: turn, b: p(0.83 * direction, 0.98))
                    let near = -length - 0.38
                    guard let end = stride(from: near, through: near - 5, by: -0.28)
                        .map({ p(x, $0) }).first(where: streets.covers) else { continue }
                    let sideWalk = BronzeLayout.Walk(a: end, b: turn)
                    let paths = [sideWalk, entry]
                    guard paths.allSatisfy({ clear($0.outline) }) else { continue }

                    let lo = min(-2.25 * direction, -0.69 * direction)
                    let hi = max(-2.25 * direction, -0.69 * direction)
                    let beds = (0..<3).map { row in
                        let z = Float(row) * 1.20 + 1.53
                        return rect(lo, hi, z, z + 0.80)
                    }
                    let henX = direction * 1.75
                    let hen = Chicken(start: p(henX, 2.20), end: p(henX, 4.80),
                                      outline: rect(henX - 0.43, henX + 0.43, 1.77, 5.23), phase: phase * 7)
                    let workerX = direction * 0.31
                    let work = RenaissancePeople.Routine(kind: .gardening, start: p(workerX, 2.37),
                        forward: outward, run: 2.10 / metres, floor: nil, phase: phase,
                        clearance: rect(workerX - 0.49, workerX + 0.49, 1.81, 5.02))
                    guard !RiverPlacement.rectanglesOverlap(hen.outline, work.clearance),
                          beds.allSatisfy({ !RiverPlacement.rectanglesOverlap($0, work.clearance) }) else { continue }
                    var patches: [FieldSurface.GroundPatch] = []
                    for bed in beds {
                        patches.append(.init(outline: bed, colour: SIMD4(0.22, 0.13, 0.075, 0),
                                             centre: bed[0], across: side))
                    }
                    for walk in paths {
                        patches.append(.init(outline: walk.outline, colour: SIMD4(0.50, 0.41, 0.29, 0),
                                             centre: walk.a, across: side))
                    }
                    patches.append(.init(outline: parcel, colour: SIMD4(0.45, 0.37, 0.25, 0),
                                         centre: rear, across: side))
                    let raw = FieldSurface.drape(patches, scene: scene, roads: site.roads,
                                                streets: streets, reserved: reserved, maximumSlope: 0.23)
                    let ground = ClassicalPaving.MeshData(vertices: raw.vertices, indices: raw.indices)
                    let mask = ground.mask
                    guard mask.coversFootprint(parcel),
                          paths.allSatisfy({ ClassicalPaving.connected($0, on: [streets, mask]) }) else { continue }
                    result.yards.append(.init(house: model, outline: parcel, beds: beds, access: paths,
                                             chicken: hen, worker: work))
                    result.ground.append(ground)
                    reserved.insertFootprint(parcel)
                    reserved.insert(mask)

                    let timber = SIMD4<Float>(0.31, 0.22, 0.13, 0)
                    func box(_ point: SIMD2<Float>, _ size: SIMD3<Float>, _ centreY: Float,
                             _ colour: SIMD4<Float>) -> InstanceData {
                        let y = mask.height(at: point) ?? site.ground(point)
                        return InstanceData(model: translation(SIMD3(point.x, y + centreY / metres, point.y))
                            * rotationY(atan2(outward.x, outward.y)) * scaleMatrix(size / metres), color: colour)
                    }
                    for x: Float in [-2.42, 0, 2.42] {
                        result.boxes.append(box(p(x, 5.32), SIMD3(0.12, 0.81, 0.12), 0.34, timber))
                    }
                    for span in [(-2.42 as Float, 0 as Float), (0, 2.42)] {
                        let a = p(span.0, 5.32), b = p(span.1, 5.32)
                        let ay = mask.height(at: a) ?? site.ground(a), by = mask.height(at: b) ?? site.ground(b)
                        let center = (a + b) / 2
                        for lift: Float in [0.29, 0.59] {
                            let model = simd_float4x4(columns: (SIMD4(b.x - a.x, by - ay, b.y - a.y, 0),
                                SIMD4(0, 0.10 / metres, 0, 0),
                                SIMD4(-outward.x, 0, -outward.y, 0) * (0.075 / metres),
                                SIMD4(center.x, (ay + by) * 0.5 + lift / metres, center.y, 1)))
                            result.boxes.append(InstanceData(model: model, color: timber))
                        }
                    }
                    for (row, bed) in beds.enumerated() {
                        let swatches: [SIMD4<Float>] = [SIMD4(0.30, 0.43, 0.18, 0),
                            SIMD4(0.36, 0.49, 0.23, 0), SIMD4(0.25, 0.36, 0.20, 0)]
                        for i in 0..<4 {
                            let centre = bed[0] + (bed[1] - bed[0]) * (Float(i) + 0.5) / 4
                                + (bed[3] - bed[0]) * 0.5
                            let tone = swatches[row]
                            result.boxes.append(box(centre, SIMD3(0.10, 0.24, 0.10), 0.10, tone))
                            for leaf in 0..<3 {
                                let angle = Float(leaf) * 2.1 + Float(i) * 0.8
                                var instance = box(centre, SIMD3(0.085, 0.034, 0.19), 0.12 + 0.022 * Float(leaf),
                                                   tone * (leaf == 1 ? 0.83 : 1.12))
                                let base = instance.model.columns.3
                                instance.model = translation(SIMD3(base.x, base.y, base.z)) * rotationY(angle)
                                    * rotationX(-0.48) * translation(SIMD3(0, 0, 0.064 / metres))
                                    * scaleMatrix(SIMD3(0.085, 0.034, 0.19) / metres)
                                result.boxes.append(instance)
                            }
                        }
                    }
                    break
                }
            }
        }
        return result
    }
}
