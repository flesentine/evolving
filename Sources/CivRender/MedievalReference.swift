import Foundation
import simd

/// The Corewatch shop-house prototype for the Medieval review views.
enum MedievalReference {
    static let shopPath = "variants/medieval-reference-shop"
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
        let shop: InstanceData
        let worker: [InstanceData]
    }

    static func stage(_ geometry: inout CityBuilder.Geometry, town: Settlement, scene: WorldScene,
                      path: String = shopPath, near landmark: SIMD2<Float>? = nil,
                      reservations: [[SIMD2<Float>]] = [], treeOrigins: [SIMD4<Float>] = []) -> Stage? {
        guard scene.buildingMeshes.contains(where: { $0.path == path }) else { return nil }
        let industrial = path == IndustrialReference.path
        let halfWidth: Float = industrial ? 6.55 : 3.1
        let doorX: Float = industrial ? 4.15 : 0
        let maximumGradeSpan: Float = industrial ? 1.25 : 0.55
        let step: Float = industrial ? 1 : 2
        let centre = SIMD2(town.x, town.z)
        var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: treeOrigins)
        ClassicalPaving.reserve(geometry, in: &site)
        if industrial {
            for footprint in reservations { site.solid.insertFootprint(footprint) }
            site.solid.insert(FieldSurface.Mask(mesh: scene.railMesh))
        }
        let streets = scene.activityStreets
        let fields = FieldSurface.Mask(mesh: scene.fieldMesh)
        let lines = landmark.map { point in
            geometry.streetLines.enumerated().sorted { a, b in
                func distance(_ line: CityBuilder.StreetLine) -> Float {
                    guard let start = line.points.first, let end = line.points.last else { return .infinity }
                    return RiverPolygon.segmentDistance(point, start, end)
                }
                let da = distance(a.element), db = distance(b.element)
                return da == db ? a.offset < b.offset : da < db
            }.map(\.element)
        } ?? geometry.streetLines
        for line in lines {
            guard let a = line.points.first, let b = line.points.last,
                  simd_distance(a, b) > 2 / metres else { continue }
            let lane = simd_normalize(b - a)
            for along in stride(from: Float(2), to: simd_distance(a, b) * metres, by: step) {
                let street = a + lane * (along / metres)
                guard simd_distance(street, centre) < 95 / metres, streets.covers(street) else { continue }
                if industrial, let landmark,
                   simd_distance(street, landmark) > IndustrialReference.streetRadius { continue }
                for sign: Float in [-1, 1] {
                    let setbacks: [Float] = industrial ? [2.6, 4, 6, 8, 12, 16, 22] :
                        (landmark == nil ? [2.6] : [2.6, 5, 8, 12])
                    for setback in setbacks {
                        let front = SIMD2(-lane.y, lane.x) * sign
                        let right = SIMD2(front.y, -front.x)
                        let door = street - front * (max(line.width * metres * 0.5, 0.55) + setback) / metres
                        let shop = door - (front * 3.5 + right * doorX) / metres
                        func point(_ x: Float, _ z: Float) -> SIMD2<Float> {
                            shop + (right * x + front * z) / metres
                        }
                        let lot = [point(-halfWidth, -4), point(halfWidth, -4),
                                   point(halfWidth, 5.2), point(-halfWidth, 5.2)]
                        guard site.clear(lot, margin: 1 / metres), !streets.intersectsFootprint(lot),
                              !fields.intersectsFootprint(lot) else { continue }
                        let samples = BronzeHome.foundationSamples(lot)
                        let heights = samples.map(site.ground)
                        guard samples.allSatisfy(site.dry), let low = heights.min(), let high = heights.max(),
                              high - low < maximumGradeSpan / metres else { continue }
                        let walk = BronzeLayout.Walk(a: door, b: street)
                        guard site.walkable(walk), !fields.intersectsFootprint(walk.outline) else { continue }
                        let courtLeft: Float = industrial ? -6.10 : -2.6
                        let courtRight: Float = industrial ? 6.1 : 2.6
                        let forecourt = FieldSurface.GroundPatch(
                            outline: [point(courtLeft, 3.5), point(courtRight, 3.5),
                                      point(courtRight, 5.2), point(courtLeft, 5.2)],
                            colour: SIMD4(0.59, 0.51, 0.39, Float(RoadSurface.gravel.rawValue)),
                            centre: point((courtLeft + courtRight) * 0.5, 3.5), across: right,
                            roadWidthMetres: courtRight - courtLeft)
                        let patch = FieldSurface.drape([forecourt, ClassicalPaving.path(walk)], scene: scene,
                            roads: site.roads, streets: streets, reserved: site.solid)
                        let paving = ClassicalPaving.MeshData(vertices: patch.vertices, indices: patch.indices)
                        guard ClassicalPaving.connected(walk, on: [paving.mask, streets]) else { continue }
                        let origin = SIMD3(shop.x, high, shop.y)
                        let transform = translation(origin) * rotationY(atan2(front.x, front.y))
                        let wood = SIMD3<Float>(0.26, 0.16, 0.09)
                        func instance(_ x: Float, _ y: Float, _ z: Float,
                                      _ width: Float, _ height: Float, _ depth: Float,
                                      _ colour: SIMD3<Float>) -> InstanceData {
                            InstanceData(model: transform * translation(SIMD3(x, y, z) / metres)
                                * scaleMatrix(SIMD3(width, height, depth) / metres),
                                color: SIMD4(colour, 0))
                        }
                        let shopInstance = InstanceData(model: transform * scaleMatrix(SIMD3(repeating: 1 / metres)),
                            color: SIMD4(1, 1, 1, 0), material: SIMD4(9, 0, 0, 0))
                        geometry.buildings[path, default: []].append(shopInstance)
                        let workerX = doorX + 1.4
                        let worker = point(workerX, 4.45)
                        let workerY = ((paving.mask.height(at: worker) ?? site.ground(worker)) - high) * metres
                        let workerParts = [
                            instance(workerX - 0.11, workerY + 0.42, 4.45, 0.15, 0.84, 0.20, wood),
                            instance(workerX + 0.11, workerY + 0.42, 4.45, 0.15, 0.84, 0.20, wood),
                            instance(workerX, workerY + 1.17, 4.45, 0.46, 0.7, 0.27, SIMD3(0.33, 0.36, 0.24)),
                            instance(workerX - 0.30, workerY + 1.16, 4.49, 0.14, 0.5, 0.16, SIMD3(0.33, 0.36, 0.24)),
                            instance(workerX + 0.30, workerY + 1.16, 4.49, 0.14, 0.5, 0.16, SIMD3(0.33, 0.36, 0.24)),
                            instance(workerX, workerY + 1.62, 4.45, 0.22, 0.25, 0.23, SIMD3(0.64, 0.45, 0.32))
                        ]
                        geometry.boxes += workerParts
                        return Stage(paving: paving, centre: origin, forward: front,
                                     approach: walk, shop: shopInstance, worker: workerParts)
                    }
                }
            }
        }
        return nil
    }
}
