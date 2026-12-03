import simd

/// A single late Classical arena, fitted to existing ground at a town edge.
enum ClassicalAmphitheatre {
    private static let metres = RiverGraph.metresPerUnit
    private static let opening: Float = 0.205 // Radians at each end of the long axis.

    struct Plan {
        let town: Int32
        let centre: SIMD2<Float>
        let forward: SIMD2<Float>
        let outline: [SIMD2<Float>]
        let floor: [SIMD2<Float>]
        let entrances: [BronzeLayout.Walk]
        let banks: [Vertex]
        let ground: ClassicalPaving.MeshData
    }

    static func place(year: Float, seed: UInt64, towns: [ClassicalForum.Request],
                      lines: [CityBuilder.StreetLine], scene: WorldScene, site: BronzeLayout.Site,
                      occupied: FieldSurface.Mask) -> Plan? {
        guard year >= 3200, year < 3500 else { return nil }
        let streets = scene.activityStreets
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        let ordered = towns.filter { $0.population >= 250 }.sorted {
            $0.population == $1.population ? $0.town < $1.town : $0.population > $1.population
        }
        for town in ordered {
            let radius = CityBuilder.cityRadius(town.population)
            let inner = radius * 0.54
            let outer = radius * 1.60 + 20 / metres
            var anchors: [SIMD2<Float>] = []
            for line in lines {
                for (a, b) in zip(line.points, line.points.dropFirst()) {
                    let delta = b - a
                    let length = simd_length(delta)
                    guard simd_distance(a, town.centre) < outer + length else { continue }
                    let pieces = max(1, Int(ceil(length / (4.0 / metres))))
                    for step in 0...pieces {
                        let p = a + delta * (Float(step) / Float(pieces))
                        let r = simd_distance(p, town.centre)
                        guard r > inner, r < outer, streets.covers(p),
                              !anchors.contains(where: { simd_distance_squared(p, $0) < pow(2.7 / metres, 2) })
                        else { continue }
                        anchors.append(p)
                    }
                }
            }
            let ideal = radius * 0.92
            let edge = anchors.enumerated().sorted {
                let a = abs(simd_distance($0.element, town.centre) - ideal)
                let b = abs(simd_distance($1.element, town.centre) - ideal)
                return a == b ? $0.offset < $1.offset : a < b
            }
            var rng = SplitMix64(seed: seed ^ (UInt64(bitPattern: Int64(town.town)) &* 0xAD56_1415))
            let sign: Float = rng.nextFloat() < 0.5 ? -1 : 1
            for scale: Float in [1, 0.83] {
                for anchor in edge.prefix(56).map(\.element) {
                    let radial = simd_normalize(anchor - town.centre)
                    let cross = SIMD2(radial.y, -radial.x)
                    for turn: Float in [0, 30, -30, 61, -61, 90, -90] {
                        let angle = turn * sign * .pi / 180
                        let forward = cos(angle) * radial + sin(angle) * cross
                        for setback: Float in [4.1, 8.3, 13, 19, 26] {
                            if let plan = fit(town: town.town, anchor: anchor, forward: forward,
                                setback: setback, scale: scale, scene: scene, site: site,
                                occupied: occupied, streets: streets, fields: fields) {
                                return plan
                            }
                        }
                    }
                }
            }
        }
        return nil
    }

    private static func fit(town: Int32, anchor: SIMD2<Float>, forward: SIMD2<Float>,
                            setback: Float, scale: Float, scene: WorldScene, site: BronzeLayout.Site,
                            occupied: FieldSurface.Mask, streets: FieldSurface.Mask,
                            fields: FieldSurface.Mask) -> Plan? {
        let side = SIMD2(forward.y, -forward.x)
        let across: Float = 9.4, along: Float = 12.1, outer: Float = 5.0
        let unit = scale / metres
        let centre = anchor + forward * ((along + outer) * unit + setback / metres)
        func ellipse(_ theta: Float, _ offset: Float) -> SIMD2<Float> {
            centre + (side * ((across + offset) * sin(theta))
                        - forward * ((along + offset) * cos(theta))) * unit
        }

        let outline = (0..<28).map { ellipse(Float($0) * 2 * .pi / 28, outer + 0.17) }
        let points = outline + (0..<8).map { ellipse(Float($0) * .pi / 4, -3.0) } + [centre]
        let heights = points.map(site.ground)
        guard let high = heights.max(), let low = heights.min(), low > 1.2 / metres,
              high - low < 3.6 / metres,
              site.clear(outline, margin: 0.65 / metres), !occupied.intersectsFootprint(outline),
              !fields.intersectsFootprint(outline), !streets.intersectsFootprint(outline)
        else { return nil }

        let end = centre + forward * ((along + outer) * unit + 2.8 / metres)
        let walks = [BronzeLayout.Walk(a: anchor, b: centre), BronzeLayout.Walk(a: centre, b: end)]
        guard walks.allSatisfy({ walk in
            let area = walk.outline
            return !site.solid.intersectsFootprint(area) && !occupied.intersectsFootprint(area)
                && !fields.intersectsFootprint(area) && !site.banks.intersectsFootprint(area)
                && site.river?.intersectsFootprint(area, margin: 0.45 / metres) != true
                && walk.samples().allSatisfy(site.dry)
        }) else { return nil }

        // The packed arena and the two passages are clipped to the actual terrain mesh.
        let floor = (0..<48).map { ellipse(Float($0) * 2 * .pi / 48, -0.08) }
        let soil = SIMD3<Float>(0.62, 0.49, 0.34)
        let apron = SIMD3<Float>(0.49, 0.39, 0.26)
        let patches = [ClassicalPaving.patch(floor, centre: centre, across: side, colour: soil)] + walks.map { route in
            let x = side * (0.86 / metres)
            let z = forward * (0.12 / metres)
            let strip = [route.a - x - z, route.b - x + z, route.b + x + z, route.a + x - z]
            return ClassicalPaving.patch(strip, centre: route.a, across: side, colour: apron)
        }
        let draped = FieldSurface.drape(patches, scene: scene, roads: site.roads,
            streets: streets, maximumSlope: 0.34)
        guard !draped.indices.isEmpty else { return nil }
        let ground = ClassicalPaving.MeshData(vertices: draped.vertices, indices: draped.indices)
        let masks = [ground.mask, streets, site.roads]
        guard floor.allSatisfy({ masks[0].covers(centre + ($0 - centre) * 0.96) }),
              walks.allSatisfy({ walk in
                  [Float(-0.60), 0, 0.60].allSatisfy { shift in
                      let x = side * shift / metres
                      return ClassicalPaving.connected(.init(a: walk.a + x, b: walk.b + x), on: masks)
                  }
              })
        else { return nil }
        let banks = bankMesh(ellipse: ellipse, height: site.ground, scale: unit)
        return Plan(town: town, centre: centre, forward: forward, outline: outline, floor: floor,
                    entrances: walks, banks: banks, ground: ground)
    }

    private static func bankMesh(ellipse: (Float, Float) -> SIMD2<Float>,
                                 height: (SIMD2<Float>) -> Float, scale: Float) -> [Vertex] {
        let stone = SIMD3<Float>(0.54, 0.49, 0.40), turf = SIMD3<Float>(0.34, 0.39, 0.21)
        let soil = SIMD3<Float>(0.44, 0.35, 0.23), tread = SIMD3<Float>(0.57, 0.49, 0.36)
        // Arena lip, three tiered seating treads, grass crown, outer earth slope.
        let profile: [(Float, Float, SIMD3<Float>)] = [
            (0, -0.035, stone), (0.07, 0.36, stone), (0.28, 0.36, tread),
            (0.91, 0.40, stone), (0.99, 0.75, stone), (1.70, 0.78, tread),
            (1.79, 1.12, stone), (2.49, 1.16, tread), (2.58, 1.46, stone),
            (3.08, 1.50, turf), (3.34, 1.45, turf), (3.89, 1.04, turf),
            (4.48, 0.50, turf), (5.0, -0.035, soil)
        ]
        var vertices: [Vertex] = []
        func triangle(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>,
                      toward: SIMD3<Float>, colour: SIMD3<Float>) {
            let cross = simd_cross(b - a, c - a)
            guard simd_length_squared(cross) > 1e-22 else { return }
            let normal = simd_normalize(cross)
            let flip = simd_dot(normal, toward) < 0
            for p in flip ? [a, c, b] : [a, b, c] {
                vertices.append(Vertex(position: p, normal: flip ? -normal : normal, rgb: colour))
            }
        }
        for start: Float in [0, .pi] {
            let rows = (0...42).map { i -> [SIMD3<Float>] in
                let theta = start + opening + (.pi - 2 * opening) * Float(i) / 42
                return profile.map { offset, lift, _ in
                    let p = ellipse(theta, offset)
                    return SIMD3(p.x, height(p) + lift * scale, p.y)
                }
            }
            for i in rows.indices.dropLast() {
                for j in profile.indices.dropLast() {
                    let colour = profile[j].2 * (i % 5 == 2 ? 0.94 : 1)
                    let a = rows[i][j], b = rows[i + 1][j], c = rows[i + 1][j + 1], d = rows[i][j + 1]
                    let up = SIMD3<Float>(0, 1, 0)
                    triangle(a, b, c, toward: up, colour: colour)
                    triangle(a, c, d, toward: up, colour: colour)
                }
            }
            // Close the exposed soil at all four entry cheeks, with pale stone facing.
            for end in [0, rows.count - 1] {
                let path = rows[end]
                let neighbour = rows[end == 0 ? 1 : end - 1]
                let outward = path[0] - neighbour[0]
                for j in path.indices.dropLast() {
                    let a = path[j], b = path[j + 1]
                    let lowA = SIMD3(a.x, height(SIMD2(a.x, a.z)) - 0.035 * scale, a.z)
                    let lowB = SIMD3(b.x, height(SIMD2(b.x, b.z)) - 0.035 * scale, b.z)
                    triangle(a, b, lowB, toward: outward, colour: stone)
                    triangle(a, lowB, lowA, toward: outward, colour: stone)
                }
            }
        }
        return vertices
    }
}
