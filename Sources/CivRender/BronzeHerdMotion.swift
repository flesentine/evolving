import simd

/// Reserve a complete swept corridor for each animal before animating it.
enum BronzeHerdMotion {
    private static let metres = RiverGraph.metresPerUnit

    struct Route {
        let start: SIMD2<Float>
        let end: SIMD2<Float>
        let outline: [SIMD2<Float>]
        let scale: Float
        let species: NeolithicLivestock.Species
        let phase: Float
        let gateTown: Int32?

        var direction: SIMD2<Float> { simd_normalize(end - start) }
        var leg: Float { simd_distance(start, end) * metres / species.speedMetres }
        private var graze: Float { species == .pig ? 2.7 : 3.6 }
        private var turn: Float { 1.35 }
        var period: Float { 2 * (leg + graze + turn) }

        func motion(at time: Float) -> (point: SIMD2<Float>, heading: Float, frame: Int) {
            let half = leg + graze + turn
            let raw = (time + phase).truncatingRemainder(dividingBy: period)
            let clock = raw < 0 ? raw + period : raw
            let returning = clock >= half
            let elapsed = returning ? clock - half : clock
            let heading = atan2(direction.x, direction.y) + (returning ? .pi : 0)
            let from = returning ? end : start
            let to = returning ? start : end
            if elapsed < leg {
                let point = from + (to - from) * (elapsed / leg)
                return (point, heading, Int(elapsed * 4.8) % 4)
            }
            if elapsed < leg + graze {
                let rooting = species == .pig ? 0.115 * sin(elapsed * 4.6) : 0
                return (to, heading + rooting, 4)
            }
            let turnTime = elapsed - leg - graze
            return (to, heading + .pi * smoothstep(0, turn, turnTime), Int(turnTime * 4.8) % 4)
        }

        func placement(at time: Float, in scene: WorldScene) -> NeolithicLivestock.Placement {
            let state = motion(at: time)
            let pose = NeolithicLivestock.Pose(species: species, frame: state.frame)
            var model = NeolithicLivestock.model(at: state.point, heading: state.heading, scale: scale, in: scene)
            // Split small support differences between the planted hooves at
            // triangle boundaries, including where the animal turns.
            if let relief = NeolithicLivestock.hoofRelief(pose, by: model, in: scene) {
                model.columns.3.y += (relief.lowerBound + relief.upperBound) * 0.5
            }
            return NeolithicLivestock.Placement(pose: pose, instance: InstanceData(model: model,
                color: SIMD4(1, 1, 1, 0), material: SIMD4(9, 0, 0, 0)))
        }
    }

    private struct Anchor {
        let point: SIMD2<Float>
        let scale: Float
        let radius: Float
        let bearing: Float
    }

    static func plan(_ groups: [BronzeHerds.Group], in scene: WorldScene, seed: UInt64,
                     clear: ([SIMD2<Float>], BronzeEnclosures.Pen?, Bool) -> Bool) -> [[Route?]] {
        let anchors = groups.map { group in
            group.members.map { member in
                let model = member.instance.model
                let scale = simd_length(NeolithicPeople.xyz(model.columns.1))
                return Anchor(point: NeolithicPeople.xz(model.columns.3), scale: scale,
                    radius: NeolithicLivestock.sweptRadii[group.species.rawValue] * scale,
                    bearing: atan2(model.columns.2.x, model.columns.2.z))
            }
        }
        var reserved = FieldSurface.Mask()
        var routes = groups.map { Array<Route?>(repeating: nil, count: $0.members.count) }
        let access = FieldSurface.Mask(mesh: scene.bronzeAccessMesh)

        func route(_ g: Int, member: Int, to end: SIMD2<Float>,
                   pen: BronzeEnclosures.Pen?, crossesGate: Bool = false) -> Route? {
            let group = groups[g]
            let start = anchors[g][member]
            let delta = end - start.point
            let length = simd_length(delta)
            guard length > 0.52 / metres else { return nil }
            let forward = delta / length
            let side = SIMD2(-forward.y, forward.x)
            let pad = start.radius + 0.035 / metres
            let a = start.point - forward * pad, b = end + forward * pad
            let across = side * pad
            let outline = [a - across, b - across, b + across, a + across]
            guard !reserved.intersectsFootprint(outline), clear(outline, pen, crossesGate) else { return nil }
            for i in anchors.indices {
                for j in anchors[i].indices where i != g || j != member {
                    let other = anchors[i][j]
                    let blend = min(max(simd_dot(other.point - start.point, forward) / length, 0), 1)
                    let margin = start.radius + other.radius + 0.025 / metres
                    guard simd_distance_squared(other.point, start.point + delta * blend) > margin * margin
                    else { return nil }
                }
            }

            let heading = atan2(forward.x, forward.y)
            let count = Int(ceil(length / (0.24 / metres)))
            let slope = NeolithicHerds.Habitat.forSpecies(group.species).slope
            let poses = NeolithicLivestock.poses.filter { $0.species == group.species }
            for index in 0...count {
                let point = start.point + delta * (Float(index) / Float(count))
                if crossesGate, let pen, abs(simd_dot(point - pen.gate, pen.inward)) < 0.55 / metres,
                   !access.covers(point) { return nil }
                // Both directions use all four gait poses. At each endpoint
                // the animal can stand, graze and pivot through a half turn.
                let headings: [Float]
                if index == 0 || index == count {
                    headings = (0..<8).map { heading + Float($0) * .pi / 4 }
                } else {
                    headings = [heading, heading + .pi]
                }
                for angle in headings {
                    let model = NeolithicLivestock.model(at: point, heading: angle, scale: start.scale, in: scene)
                    let up = model.columns.1
                    guard hypot(up.x, up.z) / start.scale <= slope,
                          poses.allSatisfy({ pose in
                              guard let relief = NeolithicLivestock.hoofRelief(pose, by: model, in: scene)
                              else { return false }
                              return relief.upperBound - relief.lowerBound <= 0.17 / metres
                          })
                    else { return nil }
                }
            }
            let identity = UInt64(bitPattern: Int64(group.town))
            var rng = SplitMix64(seed: seed ^ (identity &* 0xAE53_A319)
                ^ UInt64(group.species.rawValue * 31 + member))
            return Route(start: start.point, end: end, outline: outline, scale: start.scale,
                species: group.species, phase: rng.nextFloat(in: 0...24), gateTown: crossesGate ? pen?.town : nil)
        }

        // Claim gate routes first. The centre sheep approaches the opening
        // in single file while its neighbours stay on their own routes.
        for g in groups.indices where groups[g].habitat == .paddock {
            guard let pen = scene.bronzePens.first(where: { $0.town == groups[g].town }),
                  let member = anchors[g].indices.min(by: {
                      let side = SIMD2(-pen.inward.y, pen.inward.x)
                      return abs(simd_dot(anchors[g][$0].point - pen.gate, side))
                          < abs(simd_dot(anchors[g][$1].point - pen.gate, side))
                  }) else { continue }
            let end = pen.gate - pen.inward * (1.85 / metres)
            if let accepted = route(g, member: member, to: end, pen: pen, crossesGate: true) {
                routes[g][member] = accepted
                reserved.insertFootprint(accepted.outline)
            }
        }
        for g in groups.indices {
            let group = groups[g]
            let pen = group.habitat == .paddock ? scene.bronzePens.first { $0.town == group.town } : nil
            let distances: [Float] = group.species == .cattle ? [3.2, 2.1, 1.25] : [2.1, 1.35, 0.75]
            for member in anchors[g].indices where routes[g][member] == nil {
                let start = anchors[g][member]
                search: for distance in distances {
                    for direction in 0..<8 {
                        let bearing = start.bearing + Float(direction) * .pi / 4
                        let axis = SIMD2(sin(bearing), cos(bearing))
                        let end = start.point + axis * (distance / metres)
                        if let accepted = route(g, member: member, to: end, pen: pen) {
                            routes[g][member] = accepted
                            reserved.insertFootprint(accepted.outline)
                            break search
                        }
                    }
                }
            }
        }
        return routes
    }
}
