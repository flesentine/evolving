import simd

/// Group the croft, barn, and parallel crop strips around one dry headland.
enum MedievalFarm {
    static let path = "variants/medieval-threshing-barn"
    private static let metres = RiverGraph.metresPerUnit
    private static let crops: [SIMD3<Float>] = [
        SIMD3(0.61, 0.51, 0.26), SIMD3(0.42, 0.50, 0.26), SIMD3(0.51, 0.37, 0.22)
    ]

    struct Holding {
        let town: Int32
        let barn: InstanceData
        let foundation: [SIMD2<Float>]
        let croft: [SIMD2<Float>]
        let strips: [[SIMD2<Float>]]
        let entry: BronzeLayout.Walk
        let headland: BronzeLayout.Walk
        let path: ClassicalPaving.MeshData
        let fields: ClassicalPaving.MeshData
    }

    struct Layout {
        var holdings: [Holding] = []
        var paths = ClassicalPaving.MeshData()
        var fields = ClassicalPaving.MeshData()
    }

    static func place(towns: [Settlement], streetLines: [CityBuilder.StreetLine], seed: UInt64, year: Float,
                      scene: WorldScene, site: BronzeLayout.Site, streets: FieldSurface.Mask,
                      civic: FieldSurface.Mask) -> Layout {
        let bounds = RiverPlacement.authoredBounds(path)
        guard bounds.count == 4, !streets.isEmpty else { return Layout() }
        var reserved = site.solid
        reserved.insert(site.banks)
        reserved.insert(site.communal)
        reserved.insert(civic)
        var result = Layout()
        for town in towns.sorted(by: { $0.id < $1.id }) {
            let centre = SIMD2(town.x, town.z)
            let radius = CityBuilder.cityRadius(town.population)
            let edge = max(radius * 0.65, 11 / metres)
            let limit = radius * 1.8 + 13 / metres
            let count = town.population > 1250 ? 2 : 1
            var placed = 0
            let phase = (Int(truncatingIfNeeded: seed) &+ Int(town.id)) & 1
            let signs: [Float] = phase == 0 ? [-1, 1] : [1, -1]
            for line in streetLines {
                guard placed < count else { break }
                guard let a = line.points.first, let b = line.points.last,
                      RiverPolygon.segmentDistance(centre, a, b) <= limit else { continue }
                let delta = b - a
                let length = simd_length(delta)
                guard length > 2 / metres else { continue }
                let tangent = delta / length
                let normal = SIMD2(-tangent.y, tangent.x)
                let inset = max(0, line.width * 0.5 - 0.58 / metres)
                for distance in stride(from: Float(1.25), through: length * metres - 1.25, by: 3.4) {
                    guard placed < count else { break }
                    let midline = a + tangent * (distance / metres)
                    let range = simd_distance(midline, centre)
                    guard range >= edge, range <= limit,
                          towns.allSatisfy({ $0.id == town.id || simd_distance(midline, SIMD2($0.x, $0.z)) >= range })
                    else { continue }
                    for sign in signs {
                        let out = normal * sign
                        let anchor = midline + out * inset
                        guard streets.covers(anchor), site.dry(anchor) else { continue }
                        let along = SIMD2(-out.y, out.x)
                        for fieldSide in signs {
                            guard let holding = fit(town: town.id, season: Int(year / 12), anchor: anchor,
                                out: out, along: along, fieldSide: fieldSide, bounds: bounds,
                                scene: scene, site: site, streets: streets, reserved: reserved) else { continue }
                            result.holdings.append(holding)
                            result.paths.append(holding.path)
                            result.fields.append(holding.fields)
                            reserved.insertFootprint(RiverPlacement.transformed(bounds, by: holding.barn.model))
                            reserved.insert(holding.path.mask)
                            for parcel in [holding.croft] + holding.strips { reserved.insertFootprint(parcel) }
                            placed += 1
                            break
                        }
                        if placed == count { break }
                    }
                }
            }
        }
        return result
    }

    private static func fit(town: Int32, season: Int, anchor: SIMD2<Float>, out: SIMD2<Float>,
                            along: SIMD2<Float>, fieldSide: Float, bounds: [SIMD2<Float>],
                            scene: WorldScene, site: BronzeLayout.Site, streets: FieldSurface.Mask,
                            reserved: FieldSurface.Mask) -> Holding? {
        func p(_ x: Float, _ y: Float) -> SIMD2<Float> {
            anchor + along * (x / metres) + out * (y / metres)
        }
        func parcel(_ left: Float, _ right: Float, _ near: Float, _ far: Float) -> [SIMD2<Float>] {
            [p(left, near), p(right, near), p(right, far), p(left, far)]
        }
        func available(_ outline: [SIMD2<Float>], margin: Float) -> Bool {
            // The reservation already contains the site's solid and bank masks.
            !reserved.intersectsFootprint(outline) && !streets.intersectsFootprint(outline)
                && !site.roads.intersectsFootprint(outline) && outline.allSatisfy(site.dry)
                && site.river?.intersectsFootprint(outline, margin: margin) != true
        }
        let centre = p(0, 8.15)
        let front = -out
        let scale = Float(1) / metres
        var model = translation(SIMD3(centre.x, 0, centre.y)) * rotationY(atan2(front.x, front.y))
            * scaleMatrix(SIMD3(repeating: scale))
        let envelope = RiverPlacement.transformed(bounds, by: model)
        guard available(envelope, margin: 1.4 / metres) else { return nil }
        let foundation = parcel(-3.8, 3.8, 5.55, 10.75)
        let probes = BronzeHome.foundationSamples(foundation)
        let heights = probes.map(site.ground)
        let doorstep = p(0, 5.47)
        guard probes.allSatisfy(site.dry), let high = heights.max(), let low = heights.min(),
              high - low <= 1.3 / metres, site.dry(doorstep),
              abs(high - site.ground(doorstep)) <= 0.32 / metres else { return nil }
        model.columns.3.y = high

        let croftCentre = -fieldSide * 6.65
        let croft = parcel(croftCentre - 1.85, croftCentre + 1.85, 5.24, 11.35)
        guard available(croft, margin: 0.45 / metres) else { return nil }
        var outlines: [[SIMD2<Float>]] = []
        var beds: [FieldSurface.GroundPatch] = [
            .init(outline: croft, colour: SIMD4(0.44, 0.50, 0.24, 0),
                  centre: p(croftCentre, 8.3), across: along)
        ]
        for i in 0..<4 {
            let x = (7.6 + Float(i) * 5.05) * fieldSide
            let length: Float = [17, 19, 18, 16][i]
            let outline = parcel(x - 2.05, x + 2.05, 5.24, 5.24 + length)
            guard available(outline, margin: 0.60 / metres) else { break }
            let crop = crops[(Int(town & 1) + season + i) % crops.count]
            beds.append(.init(outline: outline, colour: SIMD4(crop, 0), centre: p(x, 5.24), across: along))
            outlines.append(outline)
        }
        guard outlines.count >= 3 else { return nil }

        let span = (7.6 + Float(outlines.count - 1) * 5.05 + 1.6) * fieldSide
        let edge = p(span, 4.4)
        let farCroft = p(croftCentre, 4.4)
        let entry = BronzeLayout.Walk(a: doorstep, b: anchor)
        let headland = BronzeLayout.Walk(a: farCroft, b: edge)
        let drive = parcel(-0.79, 0.79, -0.1, 5.49)
        let apron = parcel(min(croftCentre - 0.70, span - 0.25),
                           max(croftCentre + 0.70, span + 0.25), 3.65, 5.20)
        for route in [drive, apron] {
            guard !reserved.intersectsFootprint(route),
                  site.river?.intersectsFootprint(route, margin: 0.40 / metres) != true else { return nil }
        }
        let colour = SIMD4<Float>(0.42, 0.34, 0.24, Float(RoadSurface.gravel.rawValue))
        let walks = [FieldSurface.GroundPatch(outline: drive, colour: colour, centre: anchor, across: along),
                     FieldSurface.GroundPatch(outline: apron, colour: colour, centre: farCroft, across: out)]
        let paving = ClassicalPaving.drape(walks, scene: scene, streets: streets, reserved: reserved)
        let track = paving.mask
        let network = [track, streets, site.roads]
        for (walk, side) in [(entry, along), (headland, out)] {
            for shift: Float in [-0.29, 0, 0.29] {
                let offset = side * (shift / metres)
                guard ClassicalPaving.connected(.init(a: walk.a + offset, b: walk.b + offset), on: network)
                else { return nil }
            }
        }
        var croppedStreets = streets
        croppedStreets.insert(track)
        let data = FieldSurface.drape(beds, scene: scene, roads: site.roads, streets: croppedStreets,
                                      reserved: reserved, maximumSlope: 0.32, uvScale: 0.8)
        let fields = ClassicalPaving.MeshData(vertices: data.vertices, indices: data.indices)
        let cultivated = fields.mask
        for outline in [croft] + outlines {
            let middle = outline.reduce(SIMD2<Float>.zero, +) * 0.25
            let interior = outline.map { middle + ($0 - middle) * 0.86 }
            guard (interior + [middle]).allSatisfy(cultivated.covers) else { return nil }
        }
        let barn = InstanceData(model: model, color: SIMD4(1, 1, 1, 0), material: SIMD4(9, 0, 0, 0))
        return Holding(town: town, barn: barn, foundation: foundation, croft: croft, strips: outlines,
                       entry: entry, headland: headland, path: paving, fields: fields)
    }
}
