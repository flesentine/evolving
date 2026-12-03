import simd

/// A short curtain-wall fragment from the last submitted Classical layout.
enum ClassicalInheritance {
    static let boundaryYear = Era.medieval.startYear - 1
    private static let metres = RiverGraph.metresPerUnit

    struct Fragment {
        let town: Int32
        let gateCentre: SIMD2<Float>
        let foundations: [InstanceData]
        let pieces: [InstanceData]

        var footprints: [[SIMD2<Float>]] {
            foundations.map { RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: $0.model) }
        }

        var clearance: [[SIMD2<Float>]] {
            footprints.map { outline in
                let x = simd_normalize(outline[1] - outline[0]) * (0.34 / metres)
                let z = simd_normalize(outline[3] - outline[0]) * (0.34 / metres)
                return [outline[0] - x - z, outline[1] + x - z,
                        outline[2] + x + z, outline[3] - x + z]
            }
        }
    }

    static func select(gates: [ClassicalFortification.Gate], towns: [Settlement],
                       site: BronzeLayout.Site) -> Fragment? {
        let living = Set(towns.filter(\.isAlive).map(\.id))
        for gate in gates where living.contains(gate.town) {
            var offset = 0
            for spans in gate.wingLengths {
                // Each wing starts with a tower. Only the adjoining wall
                // sections are eligible to survive as a fragment.
                let wall = Array(gate.foundations[(offset + 1)..<(offset + spans + 1)])
                offset += spans + 1
                for count in [2, 1] where count <= wall.count {
                    for start in 0...(wall.count - count) {
                        let pieces = Array(wall[start..<(start + count)])
                        let caps = pieces.compactMap { base in
                            let p = base.model.columns.3
                            return gate.boxes.dropFirst(gate.foundations.count).first {
                                let q = $0.model.columns.3
                                return q.x == p.x && q.z == p.z
                            }
                        }
                        guard caps.count == pieces.count else { continue }
                        let fragment = Fragment(town: gate.town, gateCentre: gate.centre,
                            foundations: pieces, pieces: pieces + caps)
                        guard fragment.clearance.allSatisfy({ site.clear($0, margin: 0.55 / metres) }),
                              zip(pieces, fragment.footprints).allSatisfy({ base, outline in
                                  let y = base.model.columns.3.y
                                  let half = base.model.columns.1.y * 0.5
                                  return BronzeHome.foundationSamples(outline).allSatisfy { p in
                                      let h = site.ground(p)
                                      return h > y - half && h < y + half - 0.10 / metres
                                  }
                              })
                        else { continue }
                        return fragment
                    }
                }
            }
        }
        return nil
    }

    static func retain(_ fragment: Fragment, in geometry: inout CityBuilder.Geometry) -> FieldSurface.Mask {
        var mask = FieldSurface.Mask()
        for outline in fragment.clearance { mask.insertFootprint(outline) }
        BronzeInheritance.clear(mask, from: &geometry)
        geometry.smoke.removeAll { mask.covers(SIMD2($0.x, $0.z)) }
        geometry.boxes += fragment.pieces
        return mask
    }
}
