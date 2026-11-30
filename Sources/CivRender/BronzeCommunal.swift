import simd

/// The single late Bronze communal court, with a dry approach from a settlement.
enum BronzeCommunal {
    private static let metres = RiverGraph.metresPerUnit
    static let bankScale: Float = 1.65
    static let gateWidth: Float = 4.4 / metres

    struct Plan {
        let origin: BronzeLayout.Court
        let centre: SIMD2<Float>
        let gate: SIMD2<Float>
        let inward: SIMD2<Float>
        let boundary: [SIMD2<Float>]
        let reserve: [SIMD2<Float>]
        let court: [SIMD2<Float>]
        let access: [BronzeLayout.Walk]

        var groundPatches: [FieldSurface.GroundPatch] {
            let clearing = FieldSurface.GroundPatch(outline: court,
                colour: SIMD4(0.43, 0.35, 0.24, 0), centre: centre, across: SIMD2(1, 0))
            return [clearing] + access.map {
                FieldSurface.GroundPatch(outline: $0.outline, colour: SIMD4(0.36, 0.29, 0.19, 0),
                                         centre: $0.a, across: SIMD2(1, 0))
            }
        }
    }

    static func plan(year: Float, seed: UInt64, courts: [BronzeLayout.Court],
                     site: BronzeLayout.Site, paths: FieldSurface.Mask,
                     connects: (Plan) -> Bool = { _ in true }) -> Plan? {
        guard year >= 1700 && year < 2000 else { return nil }
        let halfWidth: Float = 13 / metres
        let halfDepth: Float = 10.5 / metres
        let gap = asin(gateWidth / (2 * halfWidth))
        let wallAngles = (0...20).map { gap + (2 * .pi - 2 * gap) * Float($0) / 20 }

        for origin in courts where paths.covers(origin.centre) {
            let identity = UInt64(bitPattern: Int64(origin.town))
            var rng = SplitMix64(seed: seed ^ (identity &* 0xA375_639D))
            let heading = rng.nextFloat(in: 0...(2 * .pi))
            for distance: Float in [19, 27, 36, 48] {
                for direction in 0..<16 {
                    let angle = heading + Float(direction) * .pi / 8
                    let inward = SIMD2(cos(angle), sin(angle))
                    let side = SIMD2(-inward.y, inward.x)
                    let gate = origin.centre + inward * (distance / metres)
                    let centre = gate + inward * (halfDepth * cos(gap))
                    func ellipse(_ angle: Float, scale: Float) -> SIMD2<Float> {
                        centre + (side * (halfWidth * sin(angle)) - inward * (halfDepth * cos(angle))) * scale
                    }
                    let boundary = wallAngles.map { ellipse($0, scale: 1) }
                    // A conservative reserve includes the entire court and
                    // both toes of the enlarged wall.
                    let x = side * (halfWidth + 0.9 / metres)
                    let z = inward * (halfDepth + 0.9 / metres)
                    let outline = [centre - x - z, centre + x - z, centre + x + z, centre - x + z]
                    guard site.ground(centre) >= 4 / metres,
                          site.clear(outline, margin: 0.85 / metres),
                          !paths.intersectsFootprint(outline) else { continue }
                    let probes = BronzeHome.foundationSamples(outline)
                    let heights = probes.map(site.ground)
                    guard probes.allSatisfy(site.dry),
                          heights.max()! - heights.min()! < 4.4 / metres,
                          zip(boundary, boundary.dropFirst()).allSatisfy({
                              abs(site.ground($1) - site.ground($0)) < simd_distance($0, $1) * 0.34
                          }) else { continue }
                    let court = (0..<20).map { ellipse(2 * .pi * Float($0) / 20, scale: 0.78) }
                    var banks = FieldSurface.Mask()
                    for strip in BronzeEnclosures.bankFootprints(boundary, scale: bankScale) {
                        banks.insertFootprint(strip)
                    }
                    let landing = gate - inward * (2.6 / metres)
                    let turn = (origin.centre + landing) * 0.5
                    for detour: Float in [0, 5.5, -5.5, 10.5, -10.5] {
                        let route = detour == 0 ? [origin.centre, landing, centre]
                            : [origin.centre, turn + side * (detour / metres), landing, centre]
                        let walks = zip(route, route.dropFirst()).map { BronzeLayout.Walk(a: $0, b: $1) }
                        guard walks.allSatisfy({
                            site.walkable($0) && !banks.intersectsFootprint($0.outline)
                        }) else { continue }
                        let proposal = Plan(origin: origin, centre: centre, gate: gate, inward: inward,
                                            boundary: boundary, reserve: outline, court: court, access: walks)
                        if connects(proposal) { return proposal }
                    }
                }
            }
        }
        return nil
    }
}
