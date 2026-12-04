import simd

/// Widen the market street where the ground allows it, then connect entrances
/// and rear yards to the streets that actually survived terrain clipping.
enum MedievalPublicSpace {
    private static let metres = RiverGraph.metresPerUnit

    struct Market {
        let centre: SIMD2<Float>
        let axis: Float
        let cell: Float
    }

    struct Access {
        enum Kind: String, CaseIterable { case market, entrance, yard }
        let kind: Kind
        let walk: BronzeLayout.Walk
        let width: Float // world units
        let apron: BronzeLayout.Walk?
    }

    struct Layout {
        var paving = ClassicalPaving.MeshData()
        var access: [Access] = []
    }

    static func place(markets: [Market], frontages: [MedievalHome.Frontage],
                      scene: WorldScene, site: BronzeLayout.Site) -> Layout {
        var network = scene.activityStreets
        let roads = site.roads
        var reserved = site.solid
        reserved.insert(site.banks)
        reserved.insert(site.communal)
        reserved.insert(FieldSurface.Mask(mesh: scene.fieldMesh))
        for home in frontages {
            reserved.insertFootprint(home.foundation)
            if let step = home.step {
                reserved.insertFootprint(RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: step.model))
            }
        }
        var layout = Layout()

        func strip(_ walk: BronzeLayout.Walk, width: Float, material: RoadSurface,
                   doorstep: Bool = false) -> FieldSurface.GroundPatch? {
            let d = simd_normalize(walk.b - walk.a)
            let cross = SIMD2(d.y, -d.x)
            let side = cross * (width * 0.5)
            let start = walk.a - d * ((doorstep ? 0.03 : 0.12) / metres)
            let end = walk.b + d * (0.12 / metres)
            let outline = [start - side, end - side, end + side, start + side]
            guard !reserved.intersectsFootprint(outline),
                  site.river?.intersectsFootprint(outline, margin: 0.25 / metres) != true else { return nil }
            let colour = material == .cobble ? SIMD3<Float>(0.37, 0.34, 0.29) : SIMD3(0.43, 0.36, 0.27)
            return .init(outline: outline, colour: SIMD4(colour, Float(material.rawValue)), centre: start,
                         across: cross, roadWidthMetres: material == .cobble ? 11.6 : nil)
        }

        func submit(_ walk: BronzeLayout.Walk, width: Float, kind: Access.Kind,
                    room: FieldSurface.GroundPatch? = nil, apron: BronzeLayout.Walk? = nil) -> Bool {
            let material: RoadSurface = kind == .market ? .cobble : .gravel
            guard let lane = strip(walk, width: width, material: material, doorstep: kind == .entrance && apron == nil)
            else { return false }
            var patches: [FieldSurface.GroundPatch] = []
            if let room { patches.append(room) }
            if let apron {
                guard let entrance = strip(apron, width: width, material: material, doorstep: true) else { return false }
                patches.append(entrance)
            }
            patches.append(lane)
            let mesh = ClassicalPaving.drape(patches, scene: scene, streets: network, reserved: reserved)
            guard !mesh.indices.isEmpty else { return false }
            let mask = mesh.mask
            let surfaces = [mask, network, roads]
            for leg in [apron, walk].compactMap({ $0 }) {
                let direction = simd_normalize(leg.b - leg.a)
                let cross = SIMD2(direction.y, -direction.x)
                let span = min(width * 0.20, 0.45 / metres)
                for offset in [SIMD2<Float>.zero, cross * span, -cross * span] {
                    let probe = BronzeLayout.Walk(a: leg.a + offset, b: leg.b + offset)
                    guard ClassicalPaving.connected(probe, on: surfaces) else { return false }
                }
            }
            guard mask.covers(walk.a) || network.covers(walk.a) else { return false }
            if let room {
                let inside = room.outline.map { room.centre + ($0 - room.centre) * 0.80 }
                guard (inside + [room.centre]).allSatisfy(mask.covers) else { return false }
            }
            layout.paving.append(mesh)
            network.insert(mask)
            layout.access.append(Access(kind: kind, walk: walk, width: width, apron: apron))
            return true
        }

        func connect(_ start: SIMD2<Float>, toward direction: SIMD2<Float>, limit: Float,
                     kind: Access.Kind, room: FieldSurface.GroundPatch? = nil, apron: BronzeLayout.Walk? = nil) {
            guard site.dry(start) else { return }
            if network.covers(start) || roads.covers(start) {
                if let apron { _ = submit(apron, width: 1.35 / metres, kind: kind) }
                return
            }
            let cross = SIMD2(direction.y, -direction.x)
            for turn: Float in [0, -0.45, 0.45, -0.95, 0.95, -1.7, 1.7] {
                let ray = simd_normalize(direction + cross * turn)
                for range in stride(from: Float(1), through: limit, by: 0.65) {
                    let destination = start + ray * (range / metres)
                    guard site.dry(destination) else { break }
                    guard network.covers(destination) || roads.covers(destination) else { continue }
                    let leg = BronzeLayout.Walk(a: start, b: destination)
                    if submit(leg, width: 1.35 / metres, kind: kind, room: room, apron: apron) { return }
                    break
                }
            }
        }

        for market in markets {
            let along = SIMD2(cos(market.axis), sin(market.axis))
            let side = SIMD2(-along.y, along.x)
            // Widen the clear portions near the centre. The existing well,
            // cross, stalls and roads keep their original positions.
            for position: Float in [0.18, -0.18, 0.45, -0.45] {
                let centre = market.centre + along * (market.cell * position)
                for sign: Float in [-1, 1] {
                    let direction = side * sign
                    for length: Float in [10, 8, 6.5] {
                        let shoulder = centre + direction * (length / metres)
                        guard !network.covers(shoulder), !roads.covers(shoulder), site.dry(shoulder) else { continue }
                        let street = centre + direction * (2.8 / metres)
                        guard network.covers(street) else { continue }
                        let walk = BronzeLayout.Walk(a: shoulder, b: street)
                        if [8, 5.5].contains(where: { submit(walk, width: $0 / metres, kind: .market) }) { break }
                    }
                }
            }
        }

        for home in frontages {
            let front = home.plot.frontage
            connect(home.apron.b, toward: front, limit: 22, kind: .entrance, apron: home.apron)
            guard home.plot.ring == 0 else { continue }
            let side = SIMD2(front.y, -front.x)
            let rear = (home.outline[0] + home.outline[1]) * 0.5
            let remaining = simd_dot(rear - home.plot.center, front) + home.plot.depth * 0.5
            guard remaining >= 6 / metres else { continue }
            let centre = rear - front * (3.2 / metres)
            let across = side * (min(home.plot.width * 0.26, 2.2 / metres))
            let depth = front * (1.65 / metres)
            let outline = [centre - across - depth, centre + across - depth,
                           centre + across + depth, centre - across + depth]
            guard site.clear(outline, margin: 0.25 / metres),
                  !reserved.intersectsFootprint(outline), !network.intersectsFootprint(outline) else { continue }
            let room = FieldSurface.GroundPatch(outline: outline, colour: SIMD4(0.40, 0.33, 0.24, 0),
                                                centre: centre, across: side)
            connect(centre, toward: -front, limit: 30, kind: .yard, room: room)
        }
        return layout
    }
}
