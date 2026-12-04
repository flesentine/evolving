import Foundation
import simd

/// The Corewatch shop-house prototype for the Medieval review views.
enum MedievalReference {
    private static let metres = RiverGraph.metresPerUnit
    static var enabled: Bool {
        let env = ProcessInfo.processInfo.environment
        return env["EVOLVING_DEV"] == "1" && env["EVOLVING_MED01"] == "1"
    }

    struct Stage {
        let paving: ClassicalPaving.MeshData
        let centre: SIMD3<Float>
        let forward: SIMD2<Float>
        let approach: BronzeLayout.Walk
        let foundation: InstanceData
        let roof: InstanceData
    }

    static func stage(_ geometry: inout CityBuilder.Geometry, town: Settlement, scene: WorldScene)
        -> Stage? {
        let centre = SIMD2(town.x, town.z)
        var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        ClassicalPaving.reserve(geometry, in: &site)
        let streets = scene.activityStreets
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        for line in geometry.streetLines {
            guard let a = line.points.first, let b = line.points.last,
                  simd_distance(a, b) > 2 / metres else { continue }
            let lane = simd_normalize(b - a)
            for along in stride(from: Float(2), to: simd_distance(a, b) * metres, by: 2) {
                let street = a + lane * (along / metres)
                guard simd_distance(street, centre) < 95 / metres, streets.covers(street) else { continue }
                for sign: Float in [-1, 1] {
                    let front = SIMD2(-lane.y, lane.x) * sign
                    let right = SIMD2(front.y, -front.x)
                    let door = street - front * (max(line.width * metres * 0.5, 0.55) + 2.6) / metres
                    let shop = door - front * (3.5 / metres)
                    func point(_ x: Float, _ z: Float) -> SIMD2<Float> {
                        shop + (right * x + front * z) / metres
                    }
                    let lot = [point(-3.1, -4), point(3.1, -4), point(3.1, 5.2), point(-3.1, 5.2)]
                    guard site.clear(lot, margin: 1 / metres), !streets.intersectsFootprint(lot),
                          !fields.intersectsFootprint(lot) else { continue }
                    let samples = BronzeHome.foundationSamples(lot)
                    let heights = samples.map(site.ground)
                    guard samples.allSatisfy(site.dry), let low = heights.min(), let high = heights.max(),
                          high - low < 0.55 / metres else { continue }
                    let walk = BronzeLayout.Walk(a: door, b: street)
                    guard site.walkable(walk), !fields.intersectsFootprint(walk.outline) else { continue }
                    let courtHalfWidth: Float = 2.6
                    let forecourt = FieldSurface.GroundPatch(
                        outline: [point(-courtHalfWidth, 3.5), point(courtHalfWidth, 3.5),
                                  point(courtHalfWidth, 5.2), point(-courtHalfWidth, 5.2)],
                        colour: SIMD4(0.59, 0.51, 0.39, Float(RoadSurface.gravel.rawValue)),
                        centre: door, across: right, roadWidthMetres: 2 * courtHalfWidth)
                    let patch = FieldSurface.drape([forecourt, ClassicalPaving.path(walk)], scene: scene,
                        roads: site.roads, streets: streets, reserved: site.solid)
                    let paving = ClassicalPaving.MeshData(vertices: patch.vertices, indices: patch.indices)
                    guard ClassicalPaving.connected(walk, on: [paving.mask, streets]) else { continue }
                    let origin = SIMD3(shop.x, high, shop.y)
                    let transform = translation(origin) * rotationY(atan2(front.x, front.y))
                    let wood = SIMD3<Float>(0.26, 0.16, 0.09)
                    let plaster = SIMD3<Float>(0.75, 0.67, 0.49)
                    func instance(_ x: Float, _ y: Float, _ z: Float,
                                  _ width: Float, _ height: Float, _ depth: Float,
                                  _ colour: SIMD3<Float>, material: Float = 0) -> InstanceData {
                        InstanceData(model: transform * translation(SIMD3(x, y, z) / metres)
                            * scaleMatrix(SIMD3(width, height, depth) / metres),
                            color: SIMD4(colour, 0), material: SIMD4(material, 0, 0, 0))
                    }
                    let foundation = instance(0, -0.32, 0, 5.8, 0.64, 7, SIMD3(0.43, 0.42, 0.38))
                    geometry.boxes += [
                        foundation,
                        instance(0, 1.95, -0.55, 5.6, 3.9, 5.9, plaster),
                        instance(0, 3.28, 2.95, 5.6, 1.24, 1.1, plaster),
                        instance(-2.5, 1.33, 2.95, 0.6, 2.66, 1.1, plaster),
                        instance(2.49, 1.33, 2.95, 0.62, 2.66, 1.1, plaster),
                        instance(-0.03, 1.1, 2.98, 1.27, 2.2, 1.04, plaster),
                        instance(-1.35, 1.07, 2.52, 1.85, 1.96, 0.10, wood),
                        instance(1.36, 1.1, 2.52, 1.48, 2.2, 0.10, wood),
                        instance(0, 2.52, 3.87, 4.5, 0.13, 0.85, wood),
                        instance(-1.35, 0.86, 3.81, 1.8, 0.18, 0.66, wood),
                        instance(-1.35, 0.61, 3.83, 1.5, 0.46, 0.6, wood)
                    ]
                    for x: Float in [-2.72, -0.7, 1.0, 2.72] {
                        geometry.boxes.append(instance(x, 1.95, 3.54, 0.19, 3.9, 0.2, wood))
                    }
                    let roof = instance(0, 3.9, 0, 6.2, 2.65, 7.7, SIMD3(0.37, 0.23, 0.17), material: 3)
                    geometry.gables.append(roof)
                    let worker = point(1.4, 4.45)
                    let workerY = ((paving.mask.height(at: worker) ?? site.ground(worker)) - high) * metres
                    geometry.boxes += [
                        instance(1.29, workerY + 0.42, 4.45, 0.15, 0.84, 0.20, wood),
                        instance(1.51, workerY + 0.42, 4.45, 0.15, 0.84, 0.20, wood),
                        instance(1.4, workerY + 1.17, 4.45, 0.46, 0.7, 0.27, SIMD3(0.33, 0.36, 0.24)),
                        instance(1.10, workerY + 1.16, 4.49, 0.14, 0.5, 0.16, SIMD3(0.33, 0.36, 0.24)),
                        instance(1.70, workerY + 1.16, 4.49, 0.14, 0.5, 0.16, SIMD3(0.33, 0.36, 0.24)),
                        instance(1.4, workerY + 1.62, 4.45, 0.22, 0.25, 0.23, SIMD3(0.64, 0.45, 0.32))
                    ]
                    return Stage(paving: paving, centre: origin, forward: front,
                                 approach: walk, foundation: foundation, roof: roof)
                }
            }
        }
        return nil
    }
}
