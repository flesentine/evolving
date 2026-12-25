import simd

/// All authored widths and lengths below are metres.
enum ModernNeighbourhood {
    static let metres = RiverGraph.metresPerUnit
    typealias Point = SIMD2<Float>
    typealias Patch = FieldSurface.GroundPatch

    struct Link {
        let walk: BronzeLayout.Walk
        let side: Point
        let width: Float
        let patch: Patch
        let paving: ClassicalPaving.MeshData
        let shop: Bool
    }

    struct Layout {
        var links: [Link] = []
        var towerLinks: [Link] = []
        var pavement = ClassicalPaving.MeshData()
        var benches: [simd_float4x4] = []
        var parks: [Patch] = []
        var bays: [Patch] = []
        var gardens: [InformationGreen.Garden] = []
        var shortcuts: [BronzeLayout.Walk] = []
        var trees: [InstanceData] = []
        var greenPaving = ClassicalPaving.MeshData()
    }

    static func strip(_ a: Point, _ b: Point, side: Point, width: Float,
                      colour: SIMD3<Float>, material: RoadSurface = .macadam) -> Patch {
        let offset = side * (width * 0.5 / metres)
        return Patch(outline: [a - offset, a + offset, b + offset, b - offset],
                     colour: SIMD4(colour, Float(material.rawValue)), centre: a,
                     across: side, roadWidthMetres: width)
    }

    // Use the same cross-section at the lot boundary as the authored pavement.
    // Stop the strip inside a real street face, then trim it to the carriageway.
    static func connect(_ thresholds: [[Point]], form: ModernFrontage,
                        scene: WorldScene, site: BronzeLayout.Site, streets: FieldSurface.Mask,
                        originals: FieldSurface.Mask, own: Range<Int>, shopLevel: Float?) -> [Link]? {
        var result: [Link] = []
        for gate in thresholds {
            let start = (gate[0] + gate[1]) * 0.5
            let side = simd_normalize(gate[1] - gate[0])
            let front = SIMD2(-side.y, side.x)
            let widths: [Float] = form == .detached || form == .bungalow ? [2.6, 1] : [1]
            search: for width in widths {
                for slope: Float in [0, -0.35, 0.35, -0.8, 0.8] {
                    let direction = simd_normalize(front + side * slope)
                    for step in 4...48 {
                        let end = start + direction * (Float(step) * 0.25 / metres)
                        guard streets.covers(end) else { continue }
                        let patch = strip(start, end, side: side, width: width,
                            colour: width > 2 ? SIMD3(0.37, 0.36, 0.34) : SIMD3(0.66, 0.64, 0.59))
                        let outline = patch.outline
                        guard site.clear(outline, margin: 0.25 / metres),
                              !originals.intersectsFootprint(outline, excluding: own),
                              !result.contains(where: { RiverPlacement.rectanglesOverlap(outline, $0.patch.outline) })
                        else { break }
                        var paving = ClassicalPaving.drape([patch], scene: scene, streets: streets)
                        if let shopLevel {
                            // Ease into the first 0.8 m of path. A terrain edge
                            // can split a face arbitrarily close to the slab,
                            // so grade the whole approach, not just its seam.
                            let run = Float(0.8) / metres
                            for i in paving.vertices.indices {
                                let p = paving.vertices[i].position
                                let depth = simd_dot(Point(p.x, p.z) - start, front)
                                let weight = max(0, min(1, 1 - depth / run))
                                paving.vertices[i].position.y += (shopLevel - p.y) * weight
                            }
                        }
                        let link = Link(walk: .init(a: start, b: end), side: side, width: width,
                                        patch: patch, paving: paving, shop: form.isInformationShop || ModernFrontage.shops.contains(form))
                        if connected(link, streets: streets, paving: paving.mask) {
                            result.append(link)
                            break search
                        }
                    }
                }
            }
        }
        return result.count == thresholds.count ? result : nil
    }

    static func connected(_ link: Link, streets: FieldSurface.Mask, paving: FieldSurface.Mask) -> Bool {
        let walk = link.walk
        let inset = simd_normalize(walk.b - walk.a) * (0.02 / metres)
        return [Float(-0.4), 0, 0.4].allSatisfy { fraction in
            let shift = link.side * (fraction * link.width / metres)
            return streets.covers(walk.b + shift)
                && ClassicalPaving.connected(.init(a: walk.a + shift + inset, b: walk.b + shift),
                                             on: [paving, streets])
        }
    }

    // Fit kerbside strips only against the clipped street mesh. Gaps at
    // junctions, occupied plots, and wet or steep ground stay open.
    static func roadside(_ geometry: inout CityBuilder.Geometry, scene: WorldScene,
                         site: inout BronzeLayout.Site, layout: inout Layout,
                         clearance: inout FieldSurface.Mask, paving: inout ClassicalPaving.MeshData) {
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        for line in geometry.streetLines {
            guard let a = line.points.first, let b = line.points.last else { continue }
            let length = simd_distance(a, b) * metres
            guard length >= 8 else { continue }
            let along = simd_normalize(b - a)
            var added = false
            for sign: Float in [-1, 1] {
                let out = Point(-along.y, along.x) * sign
                for distance in stride(from: Float(4), through: length - 4, by: 7) {
                    let kerb = a + along * (distance / metres) + out * (line.width * 0.5)
                    let inside = kerb - out * (0.12 / metres)
                    guard [-2.8, 0, 2.8].allSatisfy({ streets.covers(inside + along * (Float($0) / metres)) }) else { continue }
                    func band(_ x: Float, _ y: Float, _ depth: Float, _ width: Float,
                              _ colour: SIMD3<Float>, _ material: RoadSurface = .macadam) -> Patch {
                        let start = kerb + (along * x + out * y) / metres
                        return strip(start, start + out * (depth / metres), side: along,
                                     width: width, colour: colour, material: material)
                    }
                    let pavement = SIMD3<Float>(0.62, 0.60, 0.56)
                    let park = layout.parks.count <= layout.bays.count
                    let depth: Float = park ? 6 : 3.9
                    let lot = band(0, 0.01, depth, 6, pavement)
                    guard !streets.intersectsFootprint(lot.outline),
                          site.clear(lot.outline, margin: 0.4 / metres) else { continue }
                    let samples = BronzeHome.foundationSamples(lot.outline)
                    let heights = samples.map(site.ground)
                    guard samples.allSatisfy(site.dry), let high = heights.max(), let low = heights.min(),
                          high - low < 0.38 / metres else { continue }
                    var patches: [Patch] = []
                    if park {
                        patches.append(band(0, -0.12, 1.52, 6, pavement))
                        patches.append(band(0, 1.4, 4.61, 1.3, pavement))
                        patches.append(band(0, 1.4, 4.61, 6, SIMD3(0.30, 0.49, 0.19), .dirt))
                    } else {
                        // Paint shares a boundary with the bay rather than
                        // stacking coplanar triangles on the asphalt.
                        for x: Float in [-2.86, 2.86] {
                            patches.append(band(x, 0, 2.5, 0.11, SIMD3(0.91, 0.88, 0.73), .paint))
                        }
                        patches.append(band(0, -0.12, 2.62, 6, SIMD3(0.25, 0.26, 0.28), .asphalt))
                        patches.append(band(0, 2.5, 1.41, 6, pavement))
                    }
                    let mesh = ClassicalPaving.drape(patches, scene: scene, streets: streets)
                    guard mesh.mask.coversFootprint(lot.outline) else {
                        continue
                    }
                    paving.append(mesh)
                    site.solid.insertFootprint(lot.outline)
                    clearance.insertFootprint(lot.outline)
                    if park {
                        layout.parks.append(lot)
                        func box(_ x: Float, _ z: Float, _ y: Float, _ size: SIMD3<Float>, _ colour: SIMD3<Float>) {
                            let p = kerb + (along * x + out * z) / metres
                            let w = along * (size.x / metres)
                            let d = out * (size.z * sign / metres)
                            let model = simd_float4x4(columns: (
                                SIMD4(w.x, 0, w.y, 0), SIMD4(0, size.y / metres, 0, 0),
                                SIMD4(d.x, 0, d.y, 0), SIMD4(p.x, site.ground(p) + y / metres, p.y, 1)))
                            geometry.boxes.append(InstanceData(model: model, color: SIMD4(colour, 0)))
                        }
                        for side: Float in [-1, 1] {
                            box(side * 1.75, 5.55, 0.32, SIMD3(2.25, 0.96, 0.7), SIMD3(0.13, 0.31, 0.11))
                            box(side * 2.66, 3.45, 0.25, SIMD3(0.48, 0.8, 3.5), SIMD3(0.21, 0.38, 0.14))
                        }
                        let oak = SIMD3<Float>(0.45, 0.26, 0.12)
                        box(-1.57, 3.5, 0.48, SIMD3(0.52, 0.12, 1.72), oak)
                        // Facing the park path, origin on the seat surface.
                        let seat = geometry.boxes.last!.model.columns.3
                        let point = SIMD3(seat.x,seat.y + 0.06/metres,seat.z)
                        let frame = translation(point) * rotationY(atan2(along.x,along.y))
                        layout.benches.append(frame * scaleMatrix(SIMD3(repeating:1/metres)))
                        box(-1.82, 3.5, 0.73, SIMD3(0.10, 0.52, 1.72), oak)
                        for z: Float in [2.9, 4.1] {
                            box(-1.57, z, 0.19, SIMD3(0.4, 0.58, 0.12), SIMD3(repeating: 0.17))
                        }
                    } else {
                        ModernVehicle.park(in: &geometry, lot: lot, paving: mesh.mask, index: layout.bays.count)
                        layout.bays.append(lot)
                    }
                    added = true
                    break
                }
                if added { break }
            }
        }

        footways(geometry, scene: scene, site: site, layout: &layout, clearance: &clearance, paving: &paving)
    }

    static func footways(_ geometry: CityBuilder.Geometry, scene: WorldScene, site: BronzeLayout.Site,
                         layout: inout Layout, clearance: inout FieldSurface.Mask,
                         paving: inout ClassicalPaving.MeshData) {
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        let entrances = layout.links + layout.towerLinks
        // Extend pavements along occupied street edges. Only retain spans with
        // actual asphalt alongside them. Clip around approaches and street furniture.
        var proposals: [Patch] = []
        for line in geometry.streetLines {
            guard let a = line.points.first, let b = line.points.last else { continue }
            let length = simd_distance(a, b)
            guard length > 4 / metres else { continue }
            let along = (b - a) / length
            for sign: Float in [-1, 1] {
                let out = Point(-along.y, along.x) * sign
                let edge = a + out * (line.width / 2)
                for link in entrances {
                    let delta = link.walk.b - edge
                    let t = simd_dot(delta, along)
                    guard t >= 0, t <= length, abs(simd_dot(delta, out)) < 1.25 / metres,
                          simd_dot(link.walk.a - edge, out) > 0 else { continue }
                    let origin = edge + along * t
                    for direction: Float in [-1, 1] {
                        var span: Float = 0
                        for step in 1...16 {
                            let offset = Float(step) * 0.5 / metres
                            let probe = origin + along * (direction * offset)
                            guard streets.covers(probe - out * (0.1 / metres)),
                                  !streets.covers(probe + out * (0.25 / metres)) else { break }
                            span = offset
                        }
                        if span < 2 / metres { continue }
                        let start = origin + out * (0.55 / metres)
                        proposals.append(strip(start, start + along * (direction * span), side: out,
                                               width: 1.2, colour: SIMD3(0.57, 0.55, 0.51)))
                    }
                }
            }
        }
        var occupied = site.solid
        occupied.insert(site.banks)
        let footways = ClassicalPaving.drape(proposals, scene: scene, streets: streets, reserved: occupied)
        layout.pavement = footways
        paving.append(footways)
        clearance.insert(footways.mask)
    }
}
