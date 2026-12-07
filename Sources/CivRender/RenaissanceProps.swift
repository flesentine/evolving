import simd

/// Printing materials inside workshops and stock along the dry quay apron.
enum RenaissanceProps {
    private static let metres = RiverGraph.metresPerUnit

    enum Kind: String, CaseIterable {
        case typeCase = "type-case"
        case paper, cask, bale

        var path: String { "variants/renaissance-prop-" + rawValue }
    }

    enum Location { case workshop, quay }

    struct Item {
        let kind: Kind
        let location: Location
        let instance: InstanceData
        let outline: [SIMD2<Float>]
        let workshop: simd_float4x4?
    }

    static func place(in geometry: CityBuilder.Geometry, port: ClassicalWaterfront.Port?,
                      cart: ClassicalTraffic.Cart?, scene: WorldScene) -> [Item] {
        var items: [Item] = []
        let workshops = geometry.buildings[RenaissanceHome.workshop.path, default: []]
        for shop in workshops {
            // On the authored floor flanking the open bay. The press bed and
            // the inward run from the threshold stay clear between the props.
            for (kind, centre) in [(Kind.typeCase, SIMD3<Float>(-1.12, 0.08, 3.06)),
                                   (.paper, SIMD3<Float>(1.37, 0.08, 2.86))] {
                let model = shop.model * translation(centre)
                if let item = make(kind, location: .workshop, model: model, workshop: shop.model) {
                    items.append(item)
                }
            }
        }

        guard let port else { return items }
        var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        ClassicalPaving.reserve(geometry, in: &site)
        let join = BronzeLayout.Walk(a: port.route.a,
            b: port.survey.root + port.survey.shore.outward * (1.5 / metres))
        for lane in [port.route, port.doorway, join] { site.solid.insertFootprint(lane.outline) }
        for outline in cart?.swept ?? [] { site.solid.insertFootprint(outline) }

        let floor = port.paving.mask
        let shore = port.survey.shore
        let angle = atan2(shore.outward.x, shore.outward.y)
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        for kind in [Kind.cask, .bale] {
            search: for along: Float in [1.05, -0.72, 1.55, -1.45, 0] {
                for across: Float in [-2.12, 2.12, -2.48, 2.48, -1.66, 1.66] {
                    let point = port.route.a + (shore.side * across + shore.outward * along) / metres
                    var model = translation(SIMD3(point.x, 0, point.y)) * rotationY(angle)
                        * scaleMatrix(SIMD3(repeating: 1 / metres))
                    let bounds = RiverPlacement.authoredBounds(kind.path)
                    let outline = RiverPlacement.transformed(bounds, by: model)
                    guard outline.count == 4, site.clear(outline, margin: 0.20 / metres),
                          !fields.intersectsFootprint(outline), floor.coversFootprint(outline) else { continue }
                    let probes = BronzeHome.foundationSamples(outline)
                    let heights = outline.compactMap(floor.height)
                    guard heights.count == 4 else { continue }
                    let size = bounds[2] - bounds[0]
                    let dx = (heights[1] + heights[2] - heights[0] - heights[3]) / (2 * size.x)
                    let dz = (heights[2] + heights[3] - heights[0] - heights[1]) / (2 * size.y)
                    guard hypot(dx, dz) <= 0.26 / metres else { continue }
                    let inverse = simd_inverse(model)
                    let levels = probes.compactMap { sample -> Float? in
                        let local = inverse * SIMD4(sample.x, 0, sample.y, 1)
                        return floor.height(at: sample).map { $0 - dx * local.x - dz * local.z }
                    }
                    guard levels.count == probes.count, let low = levels.min(), let high = levels.max(),
                          high - low <= 0.045 / metres else { continue }
                    model.columns.0.y = dx
                    model.columns.2.y = dz
                    // Both authored cargo bases begin 45 mm below their origin.
                    model.columns.3.y = low + 0.043 / metres
                    if let item = make(kind, location: .quay, model: model, workshop: nil) {
                        items.append(item)
                        site.solid.insertFootprint(outline)
                        break search
                    }
                }
            }
        }
        return items
    }

    private static func make(_ kind: Kind, location: Location, model: simd_float4x4,
                             workshop: simd_float4x4?) -> Item? {
        let outline = RiverPlacement.transformed(RiverPlacement.authoredBounds(kind.path), by: model)
        guard outline.count == 4 else { return nil }
        return Item(kind: kind, location: location,
                    instance: InstanceData(model: model, color: SIMD4(1, 1, 1, 0), material: SIMD4(9, 0, 0, 0)),
                    outline: outline, workshop: workshop)
    }
}
