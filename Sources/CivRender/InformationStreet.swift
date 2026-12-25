import simd

/// Local street dimensions in metres. Convert to island coordinates at placement.
enum InformationStreet {
    typealias Point = SIMD2<Float>
    typealias Walk = BronzeLayout.Walk
    typealias Patch = FieldSurface.GroundPatch
    static let m = RiverGraph.metresPerUnit
    static let green = SIMD4<Float>(0.055, 0.36, 0.28, Float(RoadSurface.paint.rawValue))

    struct Signal {
        let base: Point
        let facing: Point
        let clock: InformationSignalClock
        let parts: [InstanceData]
    }

    struct Layout {
        var crossings: [ModernStreet.Crossing] = []
        var markings = FieldSurface.Mask()
        var signals: [Signal] = []
        var tracks: [Walk] = []
        var paving = ClassicalPaving.MeshData()
    }

    static func plan(_ geometry: inout CityBuilder.Geometry, scene: WorldScene, site: inout BronzeLayout.Site,
                     layout: ModernNeighbourhood.Layout, clearance: inout FieldSurface.Mask,
                     paving: inout ClassicalPaving.MeshData) -> Layout {
        var result = Layout()
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        let paths = paving.mask
        // The normal site reserves the pedestrian surfaces as well as buildings.
        // A crossing must meet the former and avoid the latter.
        var obstacles = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads,
                                                  treeOrigins: layout.trees.map { $0.model.columns.3 })
        ClassicalPaving.reserve(geometry, in: &obstacles)
        site.solid.insert(layout.pavement.mask)
        for line in geometry.streetLines {
            guard let a = line.points.first, let b = line.points.last else { continue }
            let length = simd_distance(a, b) * m
            let width = line.width * m
            guard length >= 6, width >= 2.2 else { continue }
            let along = simd_normalize(b - a)
            let side = Point(-along.y, along.x)
            for t in stride(from: Float(3), through: length - 3, by: 0.5) {
                let p = a + along * (t / m)
                let offset = side * ((width * 0.5 + 0.58) / m)
                let walk = Walk(a: p - offset, b: p + offset)
                guard paths.covers(walk.a) || paths.covers(walk.b),
                      !result.crossings.contains(where: { simd_distance($0.centre, p) < 24 / m }),
                      streets.coversFootprint(ModernStreet.rectangle(p, along: along, length: 2.6, width: width - 0.08)),
                      obstacles.clear(walk.outline, margin: 0.25 / m) else { continue }
                var pads = ClassicalPaving.MeshData()
                var served = true
                for end in [walk.a, walk.b] {
                    let pad = ModernStreet.rectangle(end, along: along, length: 1.06, width: 0.74)
                    if paths.coversFootprint(pad) { continue }
                    guard let extensionMesh = approach(end, along: along, scene: scene, streets: streets,
                                                       paths: paths, occupied: site.solid) else {
                        served = false
                        break
                    }
                    pads.append(extensionMesh)
                }
                guard served else { continue }
                let extra = pads.mask
                guard ModernStreet.continuous(walk, along: along, masks: [paths, streets, extra]) else { continue }
                let stripes = ModernStreet.zebra(p, along: along, width: width)
                let phase = Float(result.crossings.count % 7) / 7
                var pair: [Signal] = []
                for sign: Float in [-1, 1] {
                    let facing = along * sign
                    search: for kerb in [sign, -sign] {
                        for dx: Float in [1.75, 2.25, 2.75, 3.25, 3.75] {
                            for dz: Float in [0.48, 1.55, 2.05, 2.55, 1] {
                                let base = p + (facing * dx + side * kerb * (width * 0.5 + dz)) / m
                                let pad = ModernStreet.rectangle(base, along: along, length: 0.66, width: 0.62)
                                let y = site.ground(base)
                                guard !streets.intersectsFootprint(pad), !paths.intersectsFootprint(pad), !extra.intersectsFootprint(pad),
                                      site.clear(pad, margin: 0.4 / m),
                                      pad.allSatisfy({ abs(site.ground($0) - y) <= 0.10 / m }) else { continue }
                                pair.append(signal(base, facing: facing, ground: y, phase: phase))
                                break search
                            }
                        }
                    }
                }
                guard pair.count == 2 else { continue }
                for pole in pair {
                    let pad = ModernStreet.rectangle(pole.base, along: along, length: 0.66, width: 0.62)
                    geometry.boxes += pole.parts
                    site.solid.insertFootprint(pad)
                    clearance.insertFootprint(pad)
                    obstacles.solid.insertFootprint(pad)
                }
                result.paving.append(pads)
                site.solid.insert(extra)
                result.signals += pair
                result.crossings.append(.init(centre: p, along: along, walk: walk, stripes: stripes))
                for stripe in stripes { result.markings.insertFootprint(stripe) }
                site.solid.insertFootprint(ModernStreet.rectangle(p, along: along, length: 5, width: width + 2))
                break
            }
        }
        let destinations = (layout.links + layout.towerLinks).map { $0.walk.b }
            + layout.gardens.map { $0.walk.a } + result.crossings.map { $0.centre }
        cycleLanes(geometry.streetLines, scene: scene, site: &site, streets: streets,
                   destinations: destinations, layout: &result)
        clearance.insert(result.paving.mask)
        paving.append(result.paving)
        return result
    }

    /// Meet a nearby existing footway along the kerb. Reject isolated pads.
    private static func approach(_ end: Point, along: Point, scene: WorldScene, streets: FieldSurface.Mask,
                                 paths: FieldSurface.Mask, occupied: FieldSurface.Mask) -> ClassicalPaving.MeshData? {
        let side = Point(-along.y, along.x)
        for sign: Float in [1, -1] {
            let dir = along * sign
            for step in 0...16 {
                let meet = end + dir * (Float(step) * 0.5 / m)
                guard paths.covers(meet) else { continue }
                let patch = ModernNeighbourhood.strip(end - dir * (0.65 / m), meet + dir * (0.65 / m),
                                                       side: side, width: 1.3, colour: InformationGreen.stone)
                let mesh = ClassicalPaving.drape([patch], scene: scene, streets: streets, reserved: occupied)
                let added = mesh.mask
                let masks = [paths, added]
                guard [Float(-0.49), 0, 0.49].allSatisfy({ x in
                    let a = end + dir * (x / m)
                    return ClassicalPaving.connected(Walk(a: a - side * (0.38 / m), b: a + side * (0.38 / m)), on: masks)
                }), step == 0 || ClassicalPaving.connected(Walk(a: end, b: meet), on: masks)
                else { break }
                return mesh
            }
        }
        return nil
    }

    private static func signal(_ base: Point, facing: Point, ground: Float, phase: Float) -> Signal {
        let clock = InformationSignalClock(phase: phase, bias: 0.5)
        let iron = SIMD4<Float>(0.07, 0.09, 0.10, 0)
        func box(_ reach: Float, _ height: Float, _ size: SIMD3<Float>, _ colour: SIMD4<Float>,
                 lens: Bool = false) -> InstanceData {
            let p = base + facing * (reach / m)
            let x = facing * (size.x / m)
            let z = Point(-facing.y, facing.x) * (size.z / m)
            let model = simd_float4x4(columns: (SIMD4(x.x, 0, x.y, 0), SIMD4(0, size.y / m, 0, 0),
                SIMD4(z.x, 0, z.y, 0), SIMD4(p.x, ground + height / m, p.y, 1)))
            return InstanceData(model: model, color: colour, material: lens ? SIMD4(15, clock.phase, clock.bias, 0) : .zero)
        }
        var parts = [
            box(0, 0.05, SIMD3(0.34, 0.38, 0.34), iron),
            box(0, 1.16, SIMD3(0.115, 2.32, 0.115), iron),
            box(0, 2.65, SIMD3(0.25, 1.08, 0.46), iron)
        ]
        let colours: [SIMD4<Float>] = [SIMD4(1, 0.08, 0.04, 0), SIMD4(1, 0.62, 0.03, 0), SIMD4(0.06, 1, 0.32, 0)]
        for (i, colour) in colours.enumerated() {
            let h = 2.97 - Float(i) * 0.32
            parts.append(box(0.15, h, SIMD3(0.075, 0.225, 0.225), colour, lens: true))
            parts.append(box(0.19, h + 0.14, SIMD3(0.2, 0.035, 0.32), iron))
        }
        return Signal(base: base, facing: facing, clock: clock, parts: parts)
    }

    // Look for two side streets that can take the full width of a cycle lane.
    // Measure the open verge between them rather than prescribing a block length.
    private static func cycleLanes(_ lines: [CityBuilder.StreetLine], scene: WorldScene,
                                   site: inout BronzeLayout.Site, streets: FieldSurface.Mask,
                                   destinations: [Point], layout: inout Layout) {
        for line in lines {
            guard let a = line.points.first, let b = line.points.last else { continue }
            let length = simd_distance(a, b) * m
            guard length >= 9 else { continue }
            let axis = simd_normalize(b - a)
            search: for sign: Float in [1, -1] {
                let along = axis * sign
                let side = Point(-along.y, along.x)
                let origin = (sign > 0 ? a : b) + side * (line.width / 2 + 1 / m)
                var entry: Point?
                for t in stride(from: Float(0), through: length, by: 1) {
                    let p = origin + along * (t / m)
                    guard streets.covers(p) else { continue }
                    let end = ModernStreet.rectangle(p, along: along, length: 0.08, width: 1.6)
                    guard streets.coversFootprint(end) else { continue }
                    let prior = entry
                    entry = p
                    guard let start = prior else { continue }
                    let span = simd_distance(start, p) * m
                    guard span >= 8, span <= 45 else { continue }
                    let mid = (start + p) / 2
                    // Serve nearby doors, gardens and crossings. Avoid repeating
                    // the same short link on every parallel residential street.
                    guard destinations.contains(where: { simd_distance($0, mid) <= 30 / m }),
                          !layout.tracks.contains(where: { simd_distance(($0.a + $0.b) / 2, mid) < 40 / m })
                    else { continue }
                    let strip = ModernNeighbourhood.strip(start, p, side: side, width: 1.6,
                                                           colour: SIMD3(green.x, green.y, green.z), material: .paint)
                    let interior = ModernStreet.rectangle(mid, along: along, length: span - 2, width: 1.58)
                    guard !streets.intersectsFootprint(interior), site.clear(strip.outline, margin: 0.35 / m),
                          streets.covers(mid - side * (1.2 / m)) else { continue }
                    var mesh = ClassicalPaving.drape([strip], scene: scene, streets: streets)
                    let mask = mesh.mask
                    guard mask.coversFootprint(interior),
                          InformationGreen.connected(Walk(a: start, b: p), streets: streets, surface: mask)
                    else { continue }
                    let paint = stencil(mid, along: along, side: side, span: span)
                    FieldSurface.exclude(paint, from: &mesh.vertices, indices: &mesh.indices, inlay: ModernStreet.paint)
                    // A stencil edge through an existing corner can split off
                    // a collinear fan triangle. Retain only upward faces and
                    // decline the lane if a cut inverts or breaks its surface.
                    var upward: [UInt32] = []
                    for i in stride(from: 0, to: mesh.indices.count, by: 3) {
                        let ids = mesh.indices[i..<(i + 3)]
                        let area = RiverPolygon.area(ids.map { mesh.vertices[Int($0)] })
                        if area > RiverPolygon.areaEpsilon { upward.removeAll(); break }
                        if area < -RiverPolygon.areaEpsilon { upward.append(contentsOf: ids) }
                    }
                    guard !upward.isEmpty else { continue }
                    mesh.indices = upward
                    guard mesh.mask.coversFootprint(interior) else { continue }
                    site.solid.insertFootprint(strip.outline)
                    layout.tracks.append(Walk(a: start, b: p))
                    layout.paving.append(mesh)
                    break search
                }
            }
        }
    }

    // White edge lines, direction chevron and a bicycle in local metres.
    private static func stencil(_ centre: Point, along: Point, side: Point, span: Float) -> FieldSurface.Mask {
        var paint = FieldSurface.Mask()
        func point(_ local: Point) -> Point { centre + (along * local.x + side * local.y) / m }
        func stroke(_ a: Point, _ b: Point, width: Float = 0.075) {
            paint.insertFootprint(ModernStreet.rectangle(point((a + b) / 2), along: simd_normalize(point(b) - point(a)),
                                                        length: simd_distance(a, b) + 0.025, width: width))
        }
        for s: Float in [-1, 1] {
            let y = s * 0.73
            stroke(Point(1.1 - span/2, y), Point(span/2 - 1.1, y), width: 0.09)
            stroke(Point(1.23, s * 0.42), Point(1.83, 0), width: 0.14)
            let hub = Point(-0.35 + s * 0.57, 0.18)
            func rim(_ i: Int) -> Point {
                let angle = Float(i) * Float.pi / 4
                return hub + Point(cos(angle), sin(angle)) * 0.29
            }
            for i in 0..<8 { stroke(rim(i), rim(i+1)) }
        }
        let frame: [Point] = [Point(-0.92, 0.18), Point(-0.62, -0.24), Point(-0.39, 0.18),
                              Point(-0.92, 0.18)]
        stroke(Point(-0.39, 0.18), Point(0.02, -0.25))
        let top = [Point(0.02, -0.25), Point(-0.62, -0.24), Point(-0.71, -0.4)]
        for (a,b) in zip(frame, frame.dropFirst()) { stroke(a,b) }
        for (a,b) in zip(top, top.dropFirst()) { stroke(a,b) }
        stroke(Point(-0.87, -0.4), Point(-0.57, -0.4))
        stroke(Point(0.22, 0.18), Point(-0.05, -0.44))
        stroke(Point(-0.05, -0.44), Point(0.19, -0.44))
        return paint
    }
}
