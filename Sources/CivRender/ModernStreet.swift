import simd

/// Modern local streets only. Dimensions are metres until converted by m.
enum ModernStreet {
    typealias Point = SIMD2<Float>
    private static let m = RiverGraph.metresPerUnit
    static let paint = SIMD4<Float>(0.94, 0.92, 0.79, Float(RoadSurface.paint.rawValue))

    struct Crossing {
        let centre: Point
        let along: Point
        let walk: BronzeLayout.Walk
        let stripes: [[Point]]
    }

    struct Lamp {
        let base: Point
        let parts: [InstanceData]
    }

    struct Layout {
        var crossings: [Crossing] = []
        var dashes: [[Point]] = []
        var lamps: [Lamp] = []
        var markings: FieldSurface.Mask = .init()
    }

    static func rectangle(_ p: Point, along: Point, length: Float, width: Float) -> [Point] {
        let a = along * (length * 0.5 / m)
        let b = Point(-along.y, along.x) * (width * 0.5 / m)
        return [p - a - b, p + a - b, p + a + b, p - a + b]
    }

    // Painted rectangles are disjoint. Split the actual asphalt faces so
    // every piece inherits the local grade with no second sheet of geometry.
    static func plan(_ geometry: inout CityBuilder.Geometry, scene: WorldScene,
                     site: inout BronzeLayout.Site, clearance: inout FieldSurface.Mask,
                     paving: ClassicalPaving.MeshData) -> Layout {
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        let paths = paving.mask
        var layout = Layout()
        var reserved = FieldSurface.Mask()
        var wide: [(Point, Point, Float, Float)] = []

        for line in geometry.streetLines {
            guard let a = line.points.first, let b = line.points.last else { continue }
            let length = simd_distance(a, b) * m
            let width = line.width * m
            guard length >= 6, width >= 2.6 else { continue }
            let along = simd_normalize(b - a)
            let across = Point(-along.y, along.x)
            if width >= 5 { wide.append((a, along, length, width)) }
            let half = width * 0.5

            // Both kerbs must already have usable footways, not isolated pads.
            for distance in stride(from: Float(3), through: length - 3, by: 1) {
                let centre = a + along * (distance / m)
                let shift = across * ((half + 0.65) / m)
                let ends = [centre - shift, centre + shift]
                guard ends.allSatisfy(paths.covers),
                      !layout.crossings.contains(where: { simd_distance($0.centre, centre) < 26 / m }),
                      streets.coversFootprint(rectangle(centre, along: along, length: 2.8, width: width - 0.08))
                else { continue }
                let walk = BronzeLayout.Walk(a: ends[0], b: ends[1])
                let clear = ends.allSatisfy { end in
                    let pad = rectangle(end, along: along, length: 1.15, width: 0.75)
                    return !streets.intersectsFootprint(pad) && paths.coversFootprint(pad)
                }
                guard clear, continuous(walk, along: along, masks: [streets, paths]) else { continue }

                let stripes = zebra(centre, along: along, width: width)
                layout.crossings.append(.init(centre: centre, along: along, walk: walk, stripes: stripes))
                for stripe in stripes { layout.markings.insertFootprint(stripe) }
                reserved.insertFootprint(rectangle(centre, along: along, length: 6, width: width + 2))
                for end in ends {
                    let pad = rectangle(end, along: along, length: 2.4, width: 1.5)
                    site.solid.insertFootprint(pad)
                    clearance.insertFootprint(pad)
                }
                break
            }
        }

        for (a, along, length, width) in wide {
            let across = Point(-along.y, along.x)
            for distance in stride(from: Float(3), through: length - 3, by: 6) {
                let p = a + along * (distance / m)
                // Fit a complete pair at three-metre centres or leave the
                // section unmarked. Test both ends for open intersections.
                let span = rectangle(p, along: along, length: 4.5, width: 0.16)
                guard !reserved.intersectsFootprint(span),
                      streets.coversFootprint(rectangle(p, along: along, length: 4.5, width: width - 0.2))
                else { continue }
                let side = across * ((width * 0.5 + 0.35) / m)
                let centres = [p - along * (1.5 / m), p + along * (1.5 / m)]
                guard (centres + [p]).allSatisfy({ !streets.covers($0 + side) && !streets.covers($0 - side) })
                else { continue }
                for centre in centres {
                    let dash = rectangle(centre, along: along, length: 1.3, width: 0.16)
                    layout.dashes.append(dash)
                    layout.markings.insertFootprint(dash)
                }
                reserved.insertFootprint(rectangle(p, along: along, length: 5, width: 1))
            }
        }
        layout.lamps = lighting(geometry.streetLines, crossings:layout.crossings, scene:scene,
                                streets:streets, paths:paths, site:&site, clearance:&clearance)
        geometry.boxes += layout.lamps.flatMap(\.parts)
        return layout
    }

    static func lighting(_ lines: [CityBuilder.StreetLine], crossings: [Crossing], scene: WorldScene,
                         streets: FieldSurface.Mask, paths: FieldSurface.Mask,
                         site: inout BronzeLayout.Site, clearance: inout FieldSurface.Mask) -> [Lamp] {
        var lamps = [Lamp]()
        // Keep poles behind the kerb, out of the walking and driving lanes.
        // Place crossing lights first, then fill gaps along the wider avenues.
        func light(_ p: Point, inward: Point) {
            let base = rectangle(p, along: inward, length: 0.58, width: 0.58)
            guard !lamps.contains(where: { simd_distance($0.base, p) < 13 / m }),
                  site.clear(base, margin: 0.4 / m), !paths.intersectsFootprint(base),
                  !streets.intersectsFootprint(base) else { return }
            let y = site.ground(p)
            guard base.allSatisfy({ abs(site.ground($0) - y) < 0.1 / m }) else { return }
            let lamp = standard(at: p, ground: y, inward: inward)
            lamps.append(lamp)
            site.solid.insertFootprint(base)
            clearance.insertFootprint(base)
        }
        for crossing in crossings {
            for end in [crossing.walk.a, crossing.walk.b] {
                let inward = simd_normalize(crossing.centre - end)
                let before = lamps.count
                for dx: Float in [-1.9, 1.9, -2.6, 2.6] {
                    for setback: Float in [0.9, 0] {
                        light(end + (crossing.along * dx - inward * setback) / m, inward: inward)
                    }
                }
                if lamps.count > before { break }
            }
        }
        // Light arterial verges even if a junction prevents centre paint.
        // On narrower streets, require an existing footway beside the lamp.
        for line in lines {
            guard let a = line.points.first, let b = line.points.last else { continue }
            let length = simd_distance(a, b) * m
            guard length >= 8 else { continue }
            let along = simd_normalize(b - a)
            for distance in stride(from: Float(4), through: length - 4, by: 8) {
                let p = a + along * (distance / m)
                for sign: Float in [-1, 1] {
                    let out = Point(-along.y, along.x) * sign
                    let edge = p + out * (line.width * 0.5)
                    guard line.width * m >= 5 || paths.covers(edge + out * (0.55 / m)),
                          streets.covers(edge - out * (0.25 / m)),
                          !streets.covers(edge + out * (0.25 / m)) else { continue }
                    light(edge + out * (1.55 / m), inward: -out)
                }
            }
        }
        // The same clear, dry verge is required on town approaches. Keep
        // columns off raised decks and use the town standard at both ends.
        for road in scene.motorRoads {
            var next: Float = 6 // metres
            for row in road.rows {
                let at = row.distance * m
                guard at >= next, !road.decks.contains(where: { $0.contains(at) }) else { continue }
                for sign: Float in [-1, 1] {
                    let before = lamps.count
                    let out = row.side * sign
                    light(row.centre + out * ((road.halfWidth + 1.25) / m), inward: -out)
                    if lamps.count > before {
                        next = at + 18
                        break
                    }
                }
            }
        }
        return lamps
    }

    static func zebra(_ centre: Point, along: Point, width: Float) -> [[Point]] {
        let across = Point(-along.y, along.x)
        let half = width * 0.5
        let count = max(3, Int(width / 0.82))
        let spacing = width / Float(count)
        return (0..<count).map { i -> [Point] in
            let offset = (Float(i) + 0.5) * spacing - half
            return rectangle(centre + across * (offset / m), along: along, length: 2.4, width: spacing * 0.52)
        }
    }

    static func continuous(_ walk: BronzeLayout.Walk, along: Point, masks: [FieldSurface.Mask]) -> Bool {
        [Float(-0.48), 0, 0.48].allSatisfy { offset in
            let shift = along * (offset / m)
            return ClassicalPaving.connected(.init(a: walk.a + shift, b: walk.b + shift), on: masks)
        }
    }

    private static func standard(at p: Point, ground: Float, inward: Point) -> Lamp {
        let iron = SIMD4<Float>(0.105, 0.135, 0.13, 0)
        func box(_ reach: Float, _ height: Float, _ length: Float, _ h: Float, _ width: Float,
                 _ colour: SIMD4<Float>) -> InstanceData {
            let centre = p + inward * (reach / m)
            let x = inward * (length / m)
            let z = Point(-inward.y, inward.x) * (width / m)
            let model = simd_float4x4(columns: (
                SIMD4(x.x, 0, x.y, 0), SIMD4(0, h / m, 0, 0),
                SIMD4(z.x, 0, z.y, 0), SIMD4(centre.x, ground + height / m, centre.y, 1)))
            return InstanceData(model: model, color: colour)
        }
        return Lamp(base: p, parts: [
            box(0, 0.28, 0.38, 0.84, 0.38, iron),
            box(0, 2.65, 0.15, 4.9, 0.15, iron),
            box(0.52, 5.06, 1.18, 0.12, 0.14, iron),
            box(1.18, 5.02, 0.86, 0.2, 0.44, iron),
            box(1.18, 4.82, 0.72, 0.2, 0.36, SIMD4(0.98, 0.89, 0.67, 2))
        ])
    }
}
