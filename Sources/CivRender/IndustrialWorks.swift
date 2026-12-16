import simd

/// Site the two production buildings on dry plots beside the submitted town streets.
enum IndustrialWorks: String, CaseIterable {
    case mill = "textile-mill"
    case foundry = "iron-foundry"

    private static let metres = RiverGraph.metresPerUnit
    var path: String { "variants/industrial-" + rawValue }

    struct SiteCandidate {
        let centre: SIMD2<Float>
        let front: SIMD2<Float>
        let street: SIMD2<Float>
    }

    struct Placement {
        let kind: IndustrialWorks
        let candidate: SiteCandidate
        let instance: InstanceData
        let footprint: [SIMD2<Float>]
        let yard: [SIMD2<Float>]
        let walk: BronzeLayout.Walk
        let paving: ClassicalPaving.MeshData
        let resource: Float // river distance in metres for mills, ore score for foundries
    }

    static func place(lines: [CityBuilder.StreetLine], seed: UInt64, scene: WorldScene,
                      site: inout BronzeLayout.Site, streets: FieldSurface.Mask) -> [Placement] {
        let resources = ResourceMap(terrain: scene.terrain, seed: seed)
        var result: [Placement] = []
        for kind in allCases {
            guard let bounds = try? CivMesh.bounds(named: kind.path + ".civmesh") else { continue }
            var best: Placement?
            for line in lines {
                guard let a = line.points.first, let b = line.points.last else { continue }
                let length = simd_distance(a, b) * metres
                guard length >= 4 else { continue }
                let along = simd_normalize(b - a)
                let normal = SIMD2(-along.y, along.x)
                for distance in stride(from: Float(2), through: length - 2, by: 3) {
                    let street = a + along * (distance / metres)
                    guard streets.covers(street) else { continue }
                    for sign: Float in [-1, 1] {
                        let front = normal * sign
                        for setback: Float in [2.6, 4.5, 6.5] {
                            let centre = street - front * (line.width * 0.5 + (bounds.max.z + setback) / metres)
                            let candidate = SiteCandidate(centre: centre, front: front, street: street)
                            guard let resource = kind.resource(at: centre, scene: scene, resources: resources),
                                  best.map({ kind == .mill ? resource < $0.resource : resource > $0.resource }) ?? true,
                                  let fit = kind.fit(candidate, resource: resource, scene: scene, site: site, streets: streets)
                            else { continue }
                            best = fit
                        }
                    }
                }
            }
            if let best {
                site.solid.insertFootprint(best.footprint)
                site.solid.insertFootprint(best.yard)
                result.append(best)
            }
        }
        return result
    }

    func resource(at point: SIMD2<Float>, scene: WorldScene, resources: ResourceMap) -> Float? {
        switch self {
        case .mill:
            guard let distance = scene.riverField.signedDistance(at: point),
                  distance >= 6 / Self.metres, distance <= 36 / Self.metres else { return nil }
            return distance * Self.metres
        case .foundry:
            // The works can receive ore from nearby high ground. The plot itself
            // still has to fit on the dry, usable ground beside the street.
            let reach: Float = 75 / Self.metres
            let ore = [SIMD2<Float>.zero, SIMD2(reach, 0), SIMD2(-reach, 0),
                       SIMD2(0, reach), SIMD2(0, -reach)].map { resources.sample(point + $0).ore }.max() ?? 0
            return ore > 0.008 ? ore : nil
        }
    }

    func fit(_ candidate: SiteCandidate, resource: Float, scene: WorldScene, site: BronzeLayout.Site,
             streets: FieldSurface.Mask) -> Placement? {
        let bounds = RiverPlacement.authoredBounds(path)
        guard bounds.count == 4 else { return nil }
        let right = SIMD2(candidate.front.y, -candidate.front.x)
        var model = translation(SIMD3(candidate.centre.x, 0, candidate.centre.y))
            * rotationY(atan2(candidate.front.x, candidate.front.y))
            * scaleMatrix(SIMD3(repeating: 1 / Self.metres))
        let footprint = RiverPlacement.transformed(bounds, by: model)
        guard site.clear(footprint, margin: 0.6 / Self.metres),
              !streets.intersectsFootprint(footprint) else { return nil }
        let heights = BronzeHome.foundationSamples(footprint).map(site.ground)
        let door = candidate.centre + candidate.front * ((bounds[2].y + 0.07) / Self.metres)
        guard let high = heights.max(), let low = heights.min(),
              high - low <= 1.35 / Self.metres,
              abs(high - site.ground(door)) <= 0.45 / Self.metres else { return nil }

        let side = right * ((self == .mill ? 2.0 : 2.45) / Self.metres)
        let end = candidate.street + candidate.front * (0.12 / Self.metres)
        let yard = [door - side, end - side, end + side, door + side]
        guard site.clear(yard, margin: 0.35 / Self.metres) else { return nil }
        let patch = FieldSurface.GroundPatch(outline: yard,
            colour: SIMD4(0.53, 0.46, 0.37, Float(RoadSurface.gravel.rawValue)), centre: door, across: right)
        let paving = ClassicalPaving.drape([patch], scene: scene, streets: streets)
        let surfaces = [paving.mask, streets]
        let walk = BronzeLayout.Walk(a: door + candidate.front * (0.02 / Self.metres), b: candidate.street)
        guard [Float(-0.35), 0, 0.35].allSatisfy({ offset in
            let shift = right * (offset / Self.metres)
            return ClassicalPaving.connected(.init(a: walk.a + shift, b: walk.b + shift), on: surfaces)
        }) else { return nil }
        model.columns.3.y = high
        let instance = InstanceData(model: model, color: SIMD4(1, 1, 1, 0), material: SIMD4(9, 0, 0, 0))
        return Placement(kind: self, candidate: candidate, instance: instance, footprint: footprint,
                         yard: yard, walk: walk, paving: paving, resource: resource)
    }
}
