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
        var driveway: BronzeLayout.Walk? = nil
        let shop: InstanceData
        let worker: [InstanceData]
    }

    static func stage(_ geometry: inout CityBuilder.Geometry, town: Settlement, scene: WorldScene,
                      path: String = shopPath, near landmark: SIMD2<Float>? = nil,
                      reservations: [[SIMD2<Float>]] = [], treeOrigins: [SIMD4<Float>] = []) -> Stage? {
        guard scene.buildingMeshes.contains(where: { $0.path == path }) else { return nil }
        // The two mill streets share a 13.1 m lot and the same shop threshold.
        let modern = path == ModernReference.path
        let millStreet = modern || path == IndustrialReference.path
        let halfWidth: Float = millStreet ? 6.55 : 3.1
        let doorX: Float = millStreet ? 4.15 : 0
        let maximumGradeSpan: Float = modern ? 0.86 : (millStreet ? 1.25 : 0.55)
        let step: Float = millStreet ? 1 : 2
        let centre = SIMD2(town.x, town.z)
        var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: treeOrigins)
        ClassicalPaving.reserve(geometry, in: &site)
        if millStreet {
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
                if millStreet, let landmark,
                   simd_distance(street, landmark) > IndustrialReference.streetRadius { continue }
                for sign: Float in [-1, 1] {
                    // Candidate setbacks in metres, nearest first.
                    let setbacks: [Float]
                    if modern {
                        setbacks = [2.6, 3.5, 4.5, 6, 8, 10, 12, 16, 22]
                    } else if millStreet {
                        setbacks = [2.6, 4, 6, 8, 12, 16, 22]
                    } else {
                        setbacks = landmark == nil ? [2.6] : [2.6, 5, 8, 12]
                    }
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
                        if modern && high - site.ground(door) > 0.25 / metres { continue }
                        let walk = BronzeLayout.Walk(a: door, b: street)
                        guard site.walkable(walk), !fields.intersectsFootprint(walk.outline) else { continue }
                        let courtLeft: Float = millStreet ? -6.10 : -2.6
                        let courtRight: Float = millStreet ? 6.1 : 2.6
                        let forecourt = FieldSurface.GroundPatch(
                            outline: [point(courtLeft, 3.5), point(courtRight, 3.5),
                                      point(courtRight, 5.2), point(courtLeft, 5.2)],
                            colour: modern ? SIMD4(0.43, 0.42, 0.40, Float(RoadSurface.bridgeConcrete.rawValue))
                                : SIMD4(0.59, 0.51, 0.39, Float(RoadSurface.gravel.rawValue)),
                            centre: point((courtLeft + courtRight) * 0.5, 3.5), across: right,
                            roadWidthMetres: courtRight - courtLeft)
                        var patches = [forecourt, ClassicalPaving.path(walk)]
                        if modern {
                            // Extend the paved apron out to the kerb, including
                            // the parked saloon's 2.2 m drive on the left.
                            let end = simd_distance(street, door) * metres + 3.5
                            let drive = [point(-6.1, 5.2), point(-3.9, 5.2),
                                         point(-3.9, end), point(-6.1, end)]
                            guard site.clear(drive, margin: 0.25 / metres),
                                  !fields.intersectsFootprint(drive) else { continue }
                            patches[1] = FieldSurface.GroundPatch(outline: walk.outline,
                                colour: forecourt.colour, centre: door, across: right, roadWidthMetres: 1.5)
                            patches.append(FieldSurface.GroundPatch(outline: drive, colour: forecourt.colour,
                                centre: point(-5, 5.2), across: right, roadWidthMetres: 2.2))
                        }
                        let patch = FieldSurface.drape(patches, scene: scene,
                            roads: site.roads, streets: streets, reserved: site.solid)
                        let paving = ClassicalPaving.MeshData(vertices: patch.vertices, indices: patch.indices)
                        guard ClassicalPaving.connected(walk, on: [paving.mask, streets]) else { continue }
                        var driveway: BronzeLayout.Walk?
                        if modern {
                            let drive = BronzeLayout.Walk(a: point(-5, 3.6), b: street - right * ((doorX + 5) / metres))
                            guard streets.covers(drive.b),
                                  ClassicalPaving.connected(drive, on: [paving.mask, streets]) else { continue }
                            driveway = drive
                        }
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
                                     approach: walk, driveway: driveway, shop: shopInstance, worker: workerParts)
                    }
                }
            }
        }
        return nil
    }
}
