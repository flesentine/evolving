import simd

/// One through shed on a straight run of the existing freight line.
/// Local coordinates in metres. +X faces the public entrance, Z follows the track.
enum IndustrialStation {
    static let metres = RiverGraph.metresPerUnit
    static let firstYear: Float = 7100

    struct Placement {
        let centre: SIMD2<Float>
        let outward: SIMD2<Float>
        let outline: [SIMD2<Float>]
        let platform: [SIMD2<Float>]
        let paving: ClassicalPaving.MeshData
        let access: IndustrialAccess.Link
        let height: Float
        var boxes: [InstanceData] = []
        var roofs: [InstanceData] = []

        func point(_ x: Float, _ z: Float) -> SIMD2<Float> {
            centre + (x * outward + z * SIMD2(-outward.y, outward.x)) / metres
        }
    }

    static func place(year: Float, rail: IndustrialRail.Plan, scene: WorldScene,
                      site: BronzeLayout.Site, streets: FieldSurface.Mask) -> Placement? {
        let rows = rail.rows
        guard year >= firstYear, year < Era.modern.startYear, rows.count >= 15,
              !streets.isEmpty, scene.railMesh != nil else { return nil }
        var clear = site
        clear.solid.insert(streets)
        var approach = site
        approach.solid.insert(FieldSurface.Mask(mesh: scene.railMesh))
        // Start at the depot end. Keep both buffers and their yards outside the shed.
        for i in stride(from: rows.count - 8, through: 7, by: -1) {
            let run = rows[(i - 6)...(i + 6)]
            let centre = rows[i].point
            let normal = rows[i].side
            guard run.allSatisfy({ abs(simd_dot($0.point - centre, normal)) < 0.10 / metres }) else { continue }
            for outward in [normal, -normal] {
                let along = SIMD2(-outward.y, outward.x)
                func point(_ x: Float, _ z: Float) -> SIMD2<Float> {
                    centre + (outward * x + along * z) / metres
                }
                func strip(_ a: Float, _ b: Float) -> [SIMD2<Float>] {
                    [point(a,-6), point(a,6), point(b,6), point(b,-6)]
                }
                let outline = strip(-3.8, 6.2)
                // The rendered embankment extends beyond the ballast to the shoulder.
                let edge = IndustrialRail.shoulder * metres + 0.12
                let platform = strip(edge, 6.2)
                guard !approach.solid.intersectsFootprint(platform),
                      !approach.solid.intersectsFootprint(strip(-3.8, -3.18)) else { continue }
                guard clear.clear(outline, margin: 0.4 / metres),
                      run.allSatisfy({ row in
                          let ground = site.ground(row.point + outward * (edge / metres))
                          return abs(row.height - ground) <= 0.55 / metres
                      }) else { continue }
                let patch = FieldSurface.GroundPatch(outline: platform,
                    colour: SIMD4(0.68, 0.57, 0.43, Float(RoadSurface.sett.rawValue)),
                    centre: point(4.66, 0), across: outward)
                let paving = ClassicalPaving.drape([patch], scene: scene, streets: streets)
                let surface = paving.mask
                // Keep the full width of an angled approach out of the two booking rooms.
                let rooms = [Float(-3.65), 3.65].map { z in
                    [point(4.82, z - 2.08), point(4.82, z + 2.08),
                     point(6.02, z + 2.08), point(6.02, z - 2.08)]
                }
                guard surface.coversFootprint(platform),
                      let link = IndustrialAccess.link(from: point(6.08, 0), outward: outward,
                          rangeMetres: 30, scene: scene, site: approach, streets: streets, source: surface, excluding: rooms),
                      [Float(-0.5), 0, 0.5].allSatisfy({ z in
                          ClassicalPaving.connected(.init(a: point(3.32, z), b: point(6.08, z)), on: [surface])
                      })
                else { continue }
                let heights = BronzeHome.foundationSamples(outline).map(site.ground)
                guard let high = heights.max(), let low = heights.min(), high - low <= 1.2 / metres else { continue }
                let railTop = run.map(\.height).max()! + IndustrialRail.railRise
                var station = Placement(centre: centre, outward: outward, outline: outline, platform: platform,
                    paving: paving, access: link, height: max(high, railTop))
                build(&station, site: site)
                return station
            }
        }
        return nil
    }

    /// Brick booking rooms flank a public passage. The open ends of the shed
    /// leave the whole running line clear below the iron crossbeams.
    private static func build(_ station: inout Placement, site: BronzeLayout.Site) {
        let axis = station.outward
        let base = SIMD3(station.centre.x, station.height, station.centre.y)
        let frame = translation(base) * rotationY(atan2(-axis.y, axis.x))
        let brick = SIMD3<Float>(0.53, 0.22, 0.13)
        let iron = SIMD3<Float>(0.10, 0.23, 0.21)
        let stone = SIMD3<Float>(0.86, 0.74, 0.52)
        let glass = SIMD3<Float>(0.22, 0.39, 0.46)
        let slate = SIMD3<Float>(0.16, 0.21, 0.27)
        var boxes: [InstanceData] = []
        func part(_ x: Float, _ y: Float, _ z: Float, _ size: SIMD3<Float>, _ rgb: SIMD3<Float>) -> InstanceData {
            let model = frame * translation(SIMD3(x, y, z) / metres) * scaleMatrix(size / metres)
            return InstanceData(model: model, color: SIMD4(rgb, 0))
        }
        func pier(_ x: Float, _ z: Float, width: Float, depth: Float, top: Float, colour: SIMD3<Float>) {
            let footprint = [station.point(x-width/2, z-depth/2), station.point(x-width/2, z+depth/2),
                             station.point(x+width/2, z+depth/2), station.point(x+width/2, z-depth/2)]
            let low = BronzeHome.foundationSamples(footprint).map(site.ground).min()!
            let foot = (low - base.y) * metres - 0.08
            boxes.append(part(x, (foot + top) / 2, z, SIMD3(width, top - foot, depth), colour))
        }

        for z: Float in [-5.6, -1.9, 1.9, 5.6] {
            pier(-3.45, z, width: 0.25, depth: 0.25, top: 4.6, colour: iron)
            boxes.append(part(1.20, 4.48, z, SIMD3(9.45, 0.24, 0.20), iron))
        }
        for sign: Float in [-1, 1] {
            let z = sign * 3.65
            pier(5.42, z, width: 1.20, depth: 4.16, top: 4.6, colour: brick)
            boxes.append(part(5.42, 3.92, z, SIMD3(1.39, 0.20, 4.26), stone))
            for face: Float in [-1, 1] {
                let x = 5.42 + face * 0.62
                for offset: Float in [-0.94, 0.94] {
                    boxes.append(part(x, 2.04, z+offset, SIMD3(0.10, 1.8, 1.27), stone))
                    boxes.append(part(x+face*0.06, 2.04, z+offset, SIMD3(0.04, 1.59, 1.06), glass))
                    boxes.append(part(x+face*0.09, 2.04, z+offset, SIMD3(0.03, 1.59, 0.07), iron))
                    boxes.append(part(x+face*0.09, 2.31, z+offset, SIMD3(0.03, 0.07, 1.06), iron))
                }
            }
        }
        // A dark fascia and stone sill frame the windows on both sides.
        for sign: Float in [-1, 1] {
            boxes.append(part(5.42, 1.12, 3.65 * sign, SIMD3(1.49, 0.12, 4.22), stone))
            boxes.append(part(1.20, 4.56, 5.89 * sign, SIMD3(9.90, 0.16, 0.16), iron))
        }
        // Lintel and station clock above the 3.14 m wide entrance.
        boxes.append(part(5.04, 4.03, 0, SIMD3(1.96, 1.14, 3.14), brick))
        boxes.append(part(5.04, 3.46, 0, SIMD3(2.13, 0.18, 3.24), stone))
        boxes.append(part(6.07, 4.14, 0, SIMD3(0.12, 1.01, 1.01), iron))
        boxes.append(part(6.14, 4.14, 0, SIMD3(0.04, 0.88, 0.88), stone))
        boxes.append(part(6.17, 4.29, 0, SIMD3(0.02, 0.32, 0.06), iron))
        boxes.append(part(6.17, 4.14, 0.10, SIMD3(0.02, 0.06, 0.25), iron))
        for k in 0..<12 {
            let angle = Float(k) * .pi / 6
            boxes.append(part(6.17, 4.14 + 0.38 * cos(angle), 0.38 * sin(angle), SIMD3(0.02, 0.055, 0.055), iron))
        }
        // Raised ridge glazing and repeating ribs make the shed visible from above.
        boxes.append(part(1.20, 6.05, 0, SIMD3(1.38, 0.85, 10.6), glass))
        for z: Float in [-5.15, -3.1, -1.05, 1.05, 3.1, 5.15] {
            boxes.append(part(1.20, 6.05, z, SIMD3(1.43, 0.86, 0.10), iron))
        }
        station.boxes = boxes
        station.roofs = [part(1.20, 4.60, 0, SIMD3(9.94, 1.48, 11.94), slate),
                         part(1.20, 6.47, 0, SIMD3(1.65, 0.32, 10.9), iron)]
    }
}
