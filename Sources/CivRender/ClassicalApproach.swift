import simd

/// A local paved link from a gate road's town-side endpoint to submitted paving.
enum ClassicalApproach {
    private static let metres = RiverGraph.metresPerUnit
    private static let lane: Float = 0.72 / metres
    private static let shoulder: Float = 0.62 / metres

    struct Link {
        let town: Int32
        let walk: BronzeLayout.Walk
        let outline: [SIMD2<Float>]
    }

    static func place(gates: [ClassicalFortification.Gate], towns: [Settlement], scene: WorldScene,
                      site: BronzeLayout.Site, civic: FieldSurface.Mask, reserved: FieldSurface.Mask)
        -> (links: [Link], paving: ClassicalPaving.MeshData) {
        var streets = scene.activityStreets
        streets.insert(civic)
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        var occupied = reserved
        var paving = ClassicalPaving.MeshData()
        var links: [Link] = []
        for gate in gates {
            guard let town = towns.first(where: { $0.id == gate.town }),
                  let end = gate.townRoad.first,
                  let next = gate.townRoad.dropFirst().first(where: { simd_distance(end, $0) > 0.85 / metres })
            else { continue }
            let intoTown = simd_normalize(end - next)
            let start = end - intoTown * (0.85 / metres)
            let origin = SIMD2(town.x, town.z)
            guard let (link, patch) = fit(gate.town, start: start, inward: intoTown, origin: origin,
                                          scene: scene, site: site, streets: streets, fields: fields,
                                          occupied: occupied) else { continue }
            links.append(link)
            paving.append(patch)
            occupied.insertFootprint(link.outline)
        }
        return (links, paving)
    }

    private static func fit(_ town: Int32, start: SIMD2<Float>, inward: SIMD2<Float>, origin: SIMD2<Float>,
                            scene: WorldScene, site: BronzeLayout.Site, streets: FieldSurface.Mask,
                            fields: FieldSurface.Mask, occupied: FieldSurface.Mask)
        -> (Link, ClassicalPaving.MeshData)? {
        let cross = SIMD2(-inward.y, inward.x)
        let range = simd_distance(start, origin)
        for degrees: Float in [0, -15, 15, -30, 30, -45, 45, -60, 60, -75, 75] {
            let angle = degrees * .pi / 180
            let forward = cos(angle) * inward + sin(angle) * cross
            for step in 4...44 {
                let end = start + forward * (Float(step) * 0.5 / metres)
                guard simd_distance(end, origin) < range, streets.covers(end) else { continue }
                let walk = BronzeLayout.Walk(a: start, b: end)
                if let result = ramp(walk, scene: scene, site: site, streets: streets, fields: fields,
                                     occupied: occupied) {
                    return (Link(town: town, walk: walk, outline: result.0), result.1)
                }
            }
        }
        return nil
    }

    static func ramp(_ walk: BronzeLayout.Walk, scene: WorldScene, site: BronzeLayout.Site,
                     streets: FieldSurface.Mask, fields: FieldSurface.Mask, occupied: FieldSurface.Mask,
                     raisedNetwork: FieldSurface.Mask? = nil)
        -> ([SIMD2<Float>], ClassicalPaving.MeshData)? {
        let network = raisedNetwork ?? site.roads
        let length = simd_distance(walk.a, walk.b)
        let forward = (walk.b - walk.a) / length
        let across = SIMD2(-forward.y, forward.x)
        let apron = lane + shoulder
        func strip(_ left: Float, _ right: Float) -> [SIMD2<Float>] {
            [walk.a + across * left, walk.b + across * left, walk.b + across * right, walk.a + across * right]
        }
        let outline = strip(-apron, apron)
        guard !site.solid.intersectsFootprint(outline), !site.banks.intersectsFootprint(outline),
              !fields.intersectsFootprint(outline), !occupied.intersectsFootprint(outline),
              site.river?.intersectsFootprint(outline, margin: 0.5 / metres) != true else { return nil }

        // Find the two joins on each side of the lane. The road can be cambered
        // and the street may cross at an angle, so use the submitted heights.
        let width = lane * 2
        let steps = Int(ceil(length / (0.025 / metres)))
        let position = (0...steps).map { length * Float($0) / Float(steps) }
        var grades: [(start: Float, end: Float, lift: Float)] = []
        for fraction: Float in [0, 0.25, 0.5, 0.75, 1] {
            let origin = walk.a + across * (fraction * width - lane)
            func point(_ x: Float) -> SIMD2<Float> { origin + forward * x }
            guard let roadExit = position.firstIndex(where: { !network.covers(point($0)) }), roadExit > 0,
                  let streetEntry = position[roadExit...].first(where: { streets.covers(point($0)) }),
                  let road = network.height(at: point(position[roadExit - 1])) else { return nil }
            let start = (position[roadExit - 1] + position[roadExit]) * 0.5
            let lift = road - site.ground(point(start)) - FieldSurface.cropLift
            guard streetEntry - start > 0.35 / metres, lift >= -0.03 / metres,
                  lift / (streetEntry - start) <= 0.45 else { return nil }
            grades.append((start, streetEntry, max(0, lift)))
        }
        let colour = Renderer.roadStyle(for: .classical).color
        let patches = [(-apron, -lane), (-lane, lane), (lane, apron)].map {
            ClassicalPaving.patch(strip($0.0, $0.1), centre: walk.a, across: across, colour: colour)
        }
        var mesh = ClassicalPaving.drape(patches, scene: scene, streets: streets, roads: raisedNetwork)
        guard !mesh.indices.isEmpty else { return nil }
        for i in mesh.vertices.indices {
            let p = mesh.vertices[i].position
            let fromStart = SIMD2(p.x, p.z) - walk.a
            let lateral = simd_dot(fromStart, across)
            let x = simd_dot(fromStart, forward)
            let gradeIndex = min(4, max(0, (lateral + lane) / width * 4))
            let lo = min(3, Int(gradeIndex)), t = gradeIndex - Float(lo)
            let left = grades[lo], right = grades[lo + 1]
            let start = left.start + (right.start - left.start) * t
            let end = left.end + (right.end - left.end) * t
            let lift = left.lift + (right.lift - left.lift) * t
            let taper = min(1, max(0, (end - x) / (end - start)))
            let side = min(1, max(0, (apron - abs(lateral)) / shoulder))
            mesh.vertices[i].position.y += lift * taper * side
        }
        let masks = [mesh.mask, network, streets]
        for offset: Float in [-0.4, 0, 0.4] {
            let side = across * offset / metres
            guard ClassicalPaving.connected(.init(a: walk.a + side, b: walk.b + side), on: masks) else { return nil }
        }
        return (outline, mesh)
    }
}
