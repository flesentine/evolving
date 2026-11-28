import simd

/// Bronze Age livestock occupy dry group sites and move on reserved routes.
enum BronzeHerds {
    typealias Species = NeolithicLivestock.Species
    private static let metres = RiverGraph.metresPerUnit

    enum Habitat: String {
        case paddock, pasture, yardEdge
    }

    struct Group {
        let town: Int32
        let species: Species
        let habitat: Habitat
        let centre: SIMD2<Float>
        let outline: [SIMD2<Float>]
        let members: [NeolithicLivestock.Placement]
        var routes: [BronzeHerdMotion.Route?] = []

        func placements(at time: Float, in scene: WorldScene) -> [NeolithicLivestock.Placement] {
            zip(members, routes).map { member, route in
                route?.placement(at: time, in: scene) ?? member
            }
        }
    }

    /// Reserve the nominal opening as well as the submitted approach. A
    /// resting animal's silhouette must stay out of both.
    static func gateAisle(_ pen: BronzeEnclosures.Pen) -> [SIMD2<Float>] {
        let half = BronzeEnclosures.clearGateWidth * 0.5
        let across = SIMD2(-pen.inward.y, pen.inward.x) * half
        let outside = pen.gate - pen.inward * (1.2 / metres)
        let inside = pen.gate + pen.inward * (2.3 / metres)
        return [outside - across, outside + across, inside + across, inside - across]
    }

    static func plan(in scene: WorldScene, geometry: CityBuilder.Geometry,
                     routines: [BronzePeople.Routine], harvest: [BronzeHarvest.Station],
                     site: BronzeLayout.Site, seed: UInt64) -> [Group] {
        let courts = geometry.bronzeLayout.courts
        guard !courts.isEmpty else { return [] }
        var site = site
        for path in geometry.buildings.keys.sorted() {
            let bounds = RiverPlacement.authoredBounds(path)
            for instance in geometry.buildings[path, default: []] {
                site.solid.insertFootprint(RiverPlacement.transformed(bounds, by: instance.model))
            }
        }
        for box in geometry.boxes {
            site.solid.insertFootprint(RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: box.model))
        }
        for routine in routines { site.solid.insertFootprint(routine.clearance) }
        let bundleBounds = RiverPlacement.authoredBounds(NeolithicHarvest.Part.sheaves.path)
        for station in harvest {
            site.solid.insertFootprint(RiverPlacement.transformed(bundleBounds, by: station.bundles.model))
        }
        var pens = FieldSurface.Mask()
        var gates = FieldSurface.Mask()
        for pen in scene.bronzePens {
            let footprints = BronzeEnclosures.footprints(pen)
            pens.insertFootprint(pen.outline)
            for strip in footprints.dropFirst() { site.solid.insertFootprint(strip) }
            gates.insertFootprint(gateAisle(pen))
        }
        let paths = scene.activityStreets
        let approach = FieldSurface.Mask(mesh: scene.bronzeAccessMesh)
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        let cereals = FieldSurface.Mask(mesh: scene.cerealMesh)
        var groups: [Group] = []
        var used = FieldSurface.Mask()

        func append(_ group: Group) {
            groups.append(group)
            used.insertFootprint(group.outline)
        }

        func fit(town: Int32, species: Species, habitat: Habitat, centre: SIMD2<Float>,
                 forward: SIMD2<Float>, pen: BronzeEnclosures.Pen? = nil) -> Group? {
            let side = SIMD2(forward.y, -forward.x)
            let offsets: [SIMD2<Float>]
            let grade: Float
            switch species {
            case .sheep:
                offsets = [SIMD2(-2.20, -0.36), SIMD2(0, 0.64), SIMD2(2.25, -0.28)]
                grade = 0.24
            case .cattle:
                offsets = [SIMD2(-2.46, -0.50), SIMD2(2.46, 0.65)]
                grade = 0.16
            case .pig:
                offsets = [SIMD2(-1.59, -0.40), SIMD2(0.04, 1.05), SIMD2(1.68, -0.42)]
                grade = 0.21
            }
            let radius = NeolithicLivestock.sweptRadii[species.rawValue]
            guard radius > 0 else { return nil }
            // The full authored radius includes every pose and projects safely
            // onto the ground even where the body follows a slope.
            let margin = radius * 1.04 + 0.17
            let minX = offsets.map(\.x).min()! - margin
            let maxX = offsets.map(\.x).max()! + margin
            let minZ = offsets.map(\.y).min()! - margin
            let maxZ = offsets.map(\.y).max()! + margin
            func world(_ offset: SIMD2<Float>) -> SIMD2<Float> {
                centre + (side * offset.x + forward * offset.y) / metres
            }
            let outline = [SIMD2(minX, minZ), SIMD2(maxX, minZ), SIMD2(maxX, maxZ), SIMD2(minX, maxZ)].map(world)
            let probes = BronzeHome.foundationSamples(outline)
            let rise = probes.map(site.ground)
            guard probes.allSatisfy(site.dry),
                  rise.max()! - rise.min()! <= simd_distance(outline[0], outline[2]) * grade,
                  site.clear(outline, margin: 0.4 / metres), !used.intersectsFootprint(outline),
                  !paths.intersectsFootprint(outline), !approach.intersectsFootprint(outline),
                  !gates.intersectsFootprint(outline),
                  !fields.intersectsFootprint(outline), !cereals.intersectsFootprint(outline)
            else { return nil }
            if let pen {
                guard outline.allSatisfy({ contains($0, in: pen) }) else { return nil }
            } else if pens.intersectsFootprint(outline) { return nil }

            let id = UInt64(bitPattern: Int64(town))
            var rng = SplitMix64(seed: seed ^ (id &* 0x654C_56D1) ^ UInt64(species.rawValue))
            let members = offsets.enumerated().compactMap { slot, offset -> NeolithicLivestock.Placement? in
                let point = world(offset)
                let scale = rng.nextFloat(in: 0.93...1.04) / metres
                let heading = atan2(forward.x, forward.y) + rng.nextFloat(in: -1.65...1.65)
                let pose = NeolithicLivestock.Pose(species: species, frame: slot == 1 ? 0 : 4)
                let model = NeolithicLivestock.model(at: point, heading: heading, scale: scale, in: scene)
                let up = model.columns.1
                guard hypot(up.x, up.z) / scale <= grade,
                      NeolithicLivestock.hoovesSupported(pose, by: model, in: scene)
                else { return nil }
                return NeolithicLivestock.Placement(pose: pose, instance: InstanceData(model: model,
                    color: SIMD4(1, 1, 1, 0), material: SIMD4(9, 0, 0, 0)))
            }
            guard members.count == offsets.count else { return nil }
            return Group(town: town, species: species, habitat: habitat, centre: centre,
                         outline: outline, members: members)
        }

        var penned = Set<Int32>()
        for pen in scene.bronzePens {
            let midpoint = (pen.outline[0] + pen.outline[2]) * 0.5
            for shift: Float in [0.9, 1.25, 0.55] {
                let centre = midpoint + pen.inward * (shift / metres)
                if let group = fit(town: pen.town, species: .sheep, habitat: .paddock,
                                   centre: centre, forward: pen.inward, pen: pen) {
                    append(group)
                    penned.insert(pen.town)
                    break
                }
            }
        }

        for species in Species.allCases {
            let distances: [Float]
            switch species {
            case .sheep: distances = [17, 27, 39, 53]
            case .cattle: distances = [29, 41, 56, 73]
            case .pig: distances = [5.7, 8.3, 11.1, 14.6]
            }
            var stocked = species == .sheep ? penned : Set<Int32>()
            for court in courts where stocked.count < 8 && !stocked.contains(court.town) {
                guard paths.covers(court.centre) else { continue }
                let id = UInt64(bitPattern: Int64(court.town))
                var rng = SplitMix64(seed: seed ^ (id &* 0x1EF0_54A3) ^ UInt64(species.rawValue))
                let heading = rng.nextFloat(in: 0...(2 * .pi))
                let habitat: Habitat = species == .pig ? .yardEdge : .pasture
                search: for distance in distances {
                    for direction in 0..<12 {
                        let angle = heading + Float(direction) * .pi / 6
                        let axis = SIMD2(cos(angle), sin(angle))
                        let centre = court.centre + axis * (distance / metres)
                        if let group = fit(town: court.town, species: species, habitat: habitat,
                                           centre: centre, forward: axis) {
                            append(group)
                            stocked.insert(court.town)
                            break search
                        }
                    }
                }
            }
        }
        let routes = BronzeHerdMotion.plan(groups, in: scene, seed: seed) { outline, pen, crossesGate in
            guard site.clear(outline, margin: 0.4 / metres),
                  BronzeHome.foundationSamples(outline).allSatisfy(site.dry),
                  !paths.intersectsFootprint(outline), !fields.intersectsFootprint(outline),
                  !cereals.intersectsFootprint(outline) else { return false }
            if crossesGate {
                // The crossing can use its own submitted approach and gate.
                return !scene.bronzePens.contains { other in
                    guard other.town != pen?.town else { return false }
                    var otherAccess = FieldSurface.Mask()
                    otherAccess.insertFootprint(other.outline)
                    for walk in other.access { otherAccess.insertFootprint(walk.outline) }
                    return otherAccess.intersectsFootprint(outline)
                }
            }
            guard !approach.intersectsFootprint(outline), !gates.intersectsFootprint(outline) else { return false }
            if let pen { return outline.allSatisfy { contains($0, in: pen) } }
            return !pens.intersectsFootprint(outline)
        }
        for index in groups.indices { groups[index].routes = routes[index] }
        return groups
    }

    static func contains(_ point: SIMD2<Float>, in pen: BronzeEnclosures.Pen) -> Bool {
        let origin = pen.outline[0]
        let side = pen.outline[1] - origin
        let depth = pen.outline[3] - origin
        let local = point - origin
        let x = simd_dot(local, side), z = simd_dot(local, depth)
        return x >= 0 && x <= simd_length_squared(side) && z >= 0 && z <= simd_length_squared(depth)
    }
}
