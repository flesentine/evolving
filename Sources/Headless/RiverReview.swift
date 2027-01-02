import Foundation
import simd

/// Replay a portable view through the production renderer, then isolate each
/// contributing layer without rebuilding a diagnostic-only water surface.
enum RiverReview {
    static func lakeFixture(_ directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let terrain = RiverEndpointValidation.fixtureTerrain()
        let renderer = try Renderer(context: MetalContext(), terrain: terrain,
            colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        renderer.hourOverride = 10; renderer.seasonOverride = 0.3
        renderer.weatherOverride = 0; renderer.snowOverride = false
        renderer.cameraOverride = Renderer.Camera(eye: SIMD3(0.5, 0.6, 0.6),
            target: SIMD3(0.05, 0.1, 0), fov: 52) // world units
        for mode in ["normal", "flat", "wire", "terrain", "banks"] {
            renderer.riverReviewMode = mode == "normal" ? "" : mode
            _ = try Snapshot.write(renderer: renderer, width: 1600, height: 1000,
                time: 0, to: directory.appendingPathComponent(mode + ".png"))
        }
        print("bounded lake/island fixture rendered; reproduce with riverlakefixture \(directory.path)")
    }

    static func replay(_ record: RiverReviewView, directory: URL, allPasses: Bool, includeIDs: Bool = true,
                       classicalReference: Bool = false) throws {
        _ = try record.validated()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let terrain = WorldGen.generate(seed: record.seed)
        var simulation = Simulation(seed: record.seed, terrain: terrain)
        simulation.advance(to: record.year)
        let renderer = try Renderer(context: MetalContext(), terrain: terrain,
            colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        renderer.hourOverride = record.hour; renderer.seasonOverride = record.season
        renderer.weatherOverride = record.precipitation; renderer.snowOverride = record.snow
        renderer.cameraOverride = Renderer.Camera(eye: SIMD3(record.eye[0], record.eye[1], record.eye[2]),
            target: SIMD3(record.target[0], record.target[1], record.target[2]), fov: record.fov)
        renderer.showsClassicalReference = classicalReference
        if ProcessInfo.processInfo.environment["EVOLVING_IND12_CHECK"] == "scrub" {
            var prior = Simulation(seed: record.seed, terrain: terrain)
            prior.advance(to: 7099)
            renderer.updateScene(prior)
            try IndustrialStationCheck.run(renderer, year: prior.year, expected: false)
        }
        renderer.updateScene(simulation)
        if let mode = ProcessInfo.processInfo.environment["EVOLVING_IND12_CHECK"] {
            try IndustrialStationCheck.run(renderer, year: record.year, expected: mode != "suppressed")
        }
        if classicalReference && renderer.classicalReferenceStage == nil {
            throw SnapshotError.write("CLA-01 prototype is unavailable for this saved view")
        }
        if MedievalReference.enabled && record.seed == 1 && record.year == 3510 {
            guard let stage = renderer.medievalReferenceStage else {
                throw SnapshotError.write("MED-01 could not fit a supported Corewatch shop")
            }
            let scene = renderer.scene
            guard renderer.submittedBuildings().contains(where: {
                $0.path == MedievalReference.shopPath && $0.instance.model == stage.shop.model
            }), let mesh = scene.buildingMeshes.first(where: { $0.path == MedievalReference.shopPath })?.mesh else {
                throw SnapshotError.write("MED-02 authored shop was not submitted")
            }
            let vertexBuffer = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
            let vertices = Array(UnsafeBufferPointer(start: vertexBuffer, count: mesh.vertexCount))
            guard let base = vertices.map(\.position.y).min(), base < 0 else {
                throw SnapshotError.write("MED-02 shop has no buried foundation")
            }
            let localFoot = RiverPlacement.bounds(vertices.filter { $0.position.y == base })
            let footprint = RiverPlacement.transformed(localFoot, by: stage.shop.model)
            let bottom = (stage.shop.model * SIMD4(0, base, 0, 1)).y
            let metres = RiverGraph.metresPerUnit
            guard footprint.count == 4,
                  BronzeHome.foundationSamples(footprint).allSatisfy({ scene.renderedTerrainHeight(at: $0) >= bottom }),
                  ClassicalPaving.connected(stage.approach, on: [scene.activityStreets]),
                  stage.approach.samples().allSatisfy({ point in
                      guard let height = scene.activityStreets.height(at: point) else { return false }
                      return abs(height - scene.renderedTerrainHeight(at: point) - FieldSurface.cropLift) < 0.008 / metres
                  }) else { throw SnapshotError.write("MED-01 submitted roof, foundation, or paved approach failed") }
            print("PASS submitted Medieval .civmesh, grounded foundation, and continuous terrain-supported approach")
            print("Medieval reference centre \(stage.centre.x) \(stage.centre.y) \(stage.centre.z), facing \(stage.forward.x) \(stage.forward.y)")
        }
        if RenaissanceReference.enabled && record.seed == 1 && record.year == 5010 {
            guard let manor = renderer.renaissanceMedievalLandmark, manor.path == MedievalManor.path else {
                throw SnapshotError.write("REN-01 inherited Pelorgate manor is unavailable")
            }
            guard let stage = renderer.renaissanceReferenceStage else {
                throw SnapshotError.write("REN-01 could not fit a print shop beside a continuous approach")
            }
            guard renderer.submittedBuildings().contains(where: {
                      $0.path == RenaissanceReference.shopPath && $0.instance.model == stage.shop.model
                  }),
                  renderer.submittedBuildings().contains(where: {
                      $0.path == manor.path && $0.instance.model == manor.instance.model
                  }),
                  ClassicalPaving.connected(stage.approach, on: [renderer.scene.activityStreets])
            else { throw SnapshotError.write("REN-01 needs a submitted print shop, connected approach, and inherited manor") }
            print("PASS Pelorgate print shop and exact inherited manor submitted")
            print("Renaissance reference centre \(stage.centre.x) \(stage.centre.y) \(stage.centre.z), facing \(stage.forward.x) \(stage.forward.y)")
        }
        if InformationReference.applies(seed: record.seed, year: record.year) {
            guard let corner = renderer.informationReference, let tower = renderer.waterTower,
                  let town = simulation.settlements.first(where: { $0.id == tower.town && $0.isAlive }),
                  town.name == "Harimfell" else {
                throw SnapshotError.write("INF-01 requires the Harimfell café and inherited tower")
            }
            var submitted = CityBuilder.Geometry()
            _ = renderer.readSubmittedStaticInstances(into: &submitted)
            let scene = renderer.scene
            let (frame, tank) = tower.towerParts()
            let expectedTower = frame + tank
            let actualTower = renderer.submittedTower()
            let shop = Array(submitted.boxes.suffix(corner.parts.count))
            func matches(_ actual: [InstanceData], _ expected: [InstanceData]) -> Bool {
                actual.count == expected.count && zip(actual, expected).allSatisfy {
                    $0.model == $1.model && $0.color == $1.color && $0.material == $1.material
                }
            }
            let shell = submitted.buildings[InformationReference.path, default: []]
            guard matches(shell, [corner.building]), matches(actualTower, expectedTower),
                  matches(shop, corner.parts), let slab = shop.first else {
                throw SnapshotError.write("INF-01 submitted tower, apartments or café props differ")
            }
            let ground = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: slab.model)
            let top = slab.model.columns.3.y + slab.model.columns.1.y / 2
            let base = slab.model.columns.3.y - slab.model.columns.1.y / 2
            let tolerance = Float(0.001) / InformationReference.m // one millimetre
            let mesh = try CivMesh.bounds(named: InformationReference.path + ".civmesh")
            let foot = (shell[0].model * SIMD4(0, mesh.min.y, 0, 1)).y
            guard abs(foot - top) <= tolerance,
                  submitted.buildings.allSatisfy({ path, instances in
                      if path == InformationReference.path { return true }
                      let bounds = RiverPlacement.authoredBounds(path)
                      return instances.allSatisfy {
                          !RiverPlacement.rectanglesOverlap(ground, RiverPlacement.transformed(bounds, by: $0.model))
                      }
                  }),
                  !scene.activityStreets.intersectsFootprint(ground),
                  !scene.activityRoads.intersectsFootprint(ground),
                  !scene.riverField.intersectsFootprint(ground, margin: 1/InformationReference.m),
                  !scene.riverBankFootprint.intersectsFootprint(ground),
                  corner.contacts.allSatisfy(scene.activityStreets.covers),
                  BronzeHome.foundationSamples(ground).allSatisfy({
                      (base...top+tolerance).contains(scene.renderedTerrainHeight(at: $0))
                  }) else {
                throw SnapshotError.write("INF-01 foundation or street clearance failed")
            }
            print("PASS INF-01 Harimfell: INF-02 café mesh, \(shop.count) submitted parts, street access, foundation, inherited tower")
        }
        if ModernReference.applies(seed: record.seed, year: record.year) {
            guard let mill = renderer.modernIndustrial?.building else {
                throw SnapshotError.write("MOD-01 missing inherited mill")
            }
            guard let stage = renderer.modernReferenceStage, let drive = stage.driveway else {
                throw SnapshotError.write("MOD-01 could not fit the Coranwick street")
            }
            var submitted = CityBuilder.Geometry()
            _ = renderer.readSubmittedStaticInstances(into: &submitted)
            let scene = renderer.scene
            let path = ModernReference.path
            let lot = RiverPlacement.transformed(RiverPlacement.authoredBounds(path), by: stage.shop.model)
            let bounds = try CivMesh.bounds(named: path + ".civmesh")
            let base = (stage.shop.model * SIMD4(0, bounds.min.y, 0, 1)).y
            guard ClassicalPaving.connected(drive, on: [scene.activityStreets]),
                  submitted.buildings[path, default: []].map({ $0.model }) == [stage.shop.model],
                  submitted.buildings[mill.path, default: []].contains(where: { $0.model == mill.instance.model }),
                  stage.worker.allSatisfy({ part in submitted.boxes.contains(where: { $0.model == part.model }) }),
                  !scene.riverField.intersectsFootprint(lot), !scene.riverBankFootprint.intersectsFootprint(lot),
                  BronzeHome.foundationSamples(lot).allSatisfy({ scene.renderedTerrainHeight(at: $0) >= base }),
                  ClassicalPaving.connected(stage.approach, on: [scene.activityStreets]) else {
                throw SnapshotError.write("MOD-01 submitted frontage, mill, worker, ground or access failed")
            }
            print("PASS MOD-01 centre \(stage.centre), facing \(stage.forward)")
        }
        if IndustrialReference.enabled && record.seed == 1 && record.year == 6210 {
            try checkIndustrialReference(renderer)
        }
        if ProcessInfo.processInfo.environment["EVOLVING_MOD08_CHECK"] == "1" {
            try ModernVehicleCheck.run(renderer)
        }
        if ProcessInfo.processInfo.environment["EVOLVING_INF08_CHECK"] == "1" {
            try ModernVehicleCheck.run(renderer, information: true)
        }
        if ProcessInfo.processInfo.environment["EVOLVING_INF07_CHECK"] == "1" {
            try InformationStreetCheck.run(renderer)
        }
        if ProcessInfo.processInfo.environment["EVOLVING_MOD07_CHECK"] == "1" {
            try ModernStreetCheck.run(renderer, near: SIMD2(record.target[0], record.target[2]))
        }
        if ProcessInfo.processInfo.environment["EVOLVING_MOD06_CHECK"] == "1" {
            try ModernNeighbourhoodCheck.run(renderer)
        }
        if ProcessInfo.processInfo.environment["EVOLVING_MOD05_CHECK"] == "1" {
            try ModernHomeCheck.run(renderer, near: SIMD2(record.target[0], record.target[2]), blocks: true)
        }
        if ProcessInfo.processInfo.environment["EVOLVING_MOD04_CHECK"] == "1" {
            try ModernHomeCheck.run(renderer, near: SIMD2(record.target[0], record.target[2]), shops: true)
        }
        if ProcessInfo.processInfo.environment["EVOLVING_INF04_CHECK"] == "1" {
            try ModernHomeCheck.run(renderer, near: SIMD2(record.target[0], record.target[2]), shops: true, information: true)
        }
        if ProcessInfo.processInfo.environment["EVOLVING_INF03_CHECK"] == "1" {
            try ModernHomeCheck.run(renderer, near: SIMD2(record.target[0], record.target[2]), information: true)
        }
        if ProcessInfo.processInfo.environment["EVOLVING_MOD03_CHECK"] == "1" {
            try ModernHomeCheck.run(renderer, near: SIMD2(record.target[0], record.target[2]))
        }
        if ProcessInfo.processInfo.environment["EVOLVING_IND03_CHECK"] == "1" {
            try IndustrialHomeCheck.run(renderer, near: SIMD2(record.target[0], record.target[2]))
        }
        if ProcessInfo.processInfo.environment["EVOLVING_IND04_CHECK"] == "1" {
            try IndustrialAccessCheck.run(renderer)
        }
        if ProcessInfo.processInfo.environment["EVOLVING_IND05_CHECK"] == "1" {
            try IndustrialWorksCheck.run(renderer, seed: record.seed)
        }
        if ProcessInfo.processInfo.environment["EVOLVING_IND06_CHECK"] == "1" {
            try IndustrialRailCheck.run(renderer)
        }
        if ProcessInfo.processInfo.environment["EVOLVING_REN03"] == "1" {
            let scene = renderer.scene
            let submitted = Dictionary(grouping: renderer.submittedBuildings(), by: \.path)
            let paving = FieldSurface.Mask(mesh: scene.classicalPavingMesh)
            for form in RenaissanceHome.allCases {
                let houses = submitted[form.path, default: []]
                guard !houses.isEmpty else { throw SnapshotError.write("REN-03 missing \(form.path)") }
                guard let mesh = scene.buildingMeshes.first(where: { $0.path == form.path })?.mesh else {
                    throw SnapshotError.write("REN-03 mesh missing for \(form.path)")
                }
                let buffer = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
                let vertices = Array(UnsafeBufferPointer(start: buffer, count: mesh.vertexCount))
                let bounds = RiverPlacement.bounds(vertices)
                guard let base = vertices.map(\.position.y).min(), base < 0 else {
                    throw SnapshotError.write("REN-03 no foundation for \(form.path)")
                }
                for house in houses {
                    let model = house.instance.model
                    let footprint = RiverPlacement.transformed(bounds, by: model)
                    guard footprint.count == 4 else {
                        throw SnapshotError.write("REN-03 missing bounds for \(form.path)")
                    }
                    var overlaps: [String] = []
                    if scene.riverField.intersectsFootprint(footprint) { overlaps.append("water") }
                    if scene.activityRoads.intersectsFootprint(footprint) { overlaps.append("road") }
                    if scene.activityStreets.intersectsFootprint(footprint) { overlaps.append("street") }
                    if scene.riverBankFootprint.intersectsFootprint(footprint) { overlaps.append("bank") }
                    if paving.intersectsFootprint(footprint) { overlaps.append("paving") }
                    if !overlaps.isEmpty {
                        let origin = NeolithicPeople.xz(model.columns.3)
                        throw SnapshotError.write("REN-03 \(form.path) at \(origin) overlaps \(overlaps.joined(separator: ", "))")
                    }
                    let bottom = (model * SIMD4(0, base, 0, 1)).y
                    guard BronzeHome.foundationSamples(footprint).allSatisfy({
                        scene.renderedTerrainHeight(at: $0) >= bottom
                    }) else { throw SnapshotError.write("REN-03 exposed foundation for \(form.path)") }
                }
                let target = SIMD2(record.target[0], record.target[2])
                let nearest = houses.min {
                    simd_distance(NeolithicPeople.xz($0.instance.model.columns.3), target)
                        < simd_distance(NeolithicPeople.xz($1.instance.model.columns.3), target)
                }!.instance.model
                let p = nearest.columns.3
                let front = simd_normalize(NeolithicPeople.xz(nearest.columns.2))
                print("PASS REN-03 \(form.path): \(houses.count) grounded, clear instances. Nearest: \(p.x) \(p.y) \(p.z); front: \(front.x) \(front.y)")
            }
        }
        for mode in allPasses ? ["normal", "flat", "wire", "height", "depth", "terrain", "banks"] : ["normal"] {
            renderer.riverReviewMode = mode == "normal" ? "" : mode
            let output = directory.appendingPathComponent(mode + ".png")
            _ = try Snapshot.write(renderer: renderer, width: record.width, height: record.height,
                time: record.animationTime, to: output)
            if mode == "normal", ProcessInfo.processInfo.environment["EVOLVING_INF09_CHECK"] == "1" {
                try InformationTrafficCheck.run(renderer, time: record.animationTime)
            }
            if mode == "normal", ProcessInfo.processInfo.environment["EVOLVING_INF06_CHECK"] == "1" {
                try InformationGreenCheck.run(renderer)
            }
            if mode == "normal", ProcessInfo.processInfo.environment["EVOLVING_INF05_CHECK"] == "1" {
                try ModernHomeCheck.run(renderer, near: SIMD2(record.target[0], record.target[2]),
                                        information: true, towers: true)
                try ModernHomeCheck.checkTowerDraws(renderer, eye: SIMD3(record.eye[0], record.eye[1], record.eye[2]))
            }
            if mode == "normal", ProcessInfo.processInfo.environment["EVOLVING_IND11_CHECK"] == "1" {
                try IndustrialAtmosphereCheck.run(renderer, time: record.animationTime, rain: record.precipitation)
            }
            if mode == "normal", ProcessInfo.processInfo.environment["EVOLVING_IND07_CHECK"] == "1" {
                try IndustrialTrainCheck.run(renderer, time: record.animationTime)
            }
            if mode == "normal", ProcessInfo.processInfo.environment["EVOLVING_MOD09_CHECK"] == "1"
                || ProcessInfo.processInfo.environment["EVOLVING_MOD10_CHECK"] == "1" {
                try ModernTrafficCheck.run(renderer, time: record.animationTime)
            }
            if mode == "normal", ProcessInfo.processInfo.environment["EVOLVING_MOD12_CHECK"] == "1" {
                try ModernPortCheck.run(renderer, time: record.animationTime)
            } else if mode == "normal", ProcessInfo.processInfo.environment["EVOLVING_MOD12_EXPECT_EMPTY"] == "1" {
                try ModernPortCheck.checkOmitted(renderer)
            }
            if mode == "normal", let check = ProcessInfo.processInfo.environment["EVOLVING_INF16_CHECK"],
               check == "1" || check == "matrix" {
                try InformationCivicCheck.run(renderer, allowOmission: check == "matrix")
            }
            if mode == "normal", let check = ProcessInfo.processInfo.environment["EVOLVING_INF15_CHECK"],
               check == "1" || check == "matrix" {
                try InformationEnergyCheck.run(renderer, time: record.animationTime, allowOmission: check == "matrix")
            }
            if mode == "normal", let check = ProcessInfo.processInfo.environment["EVOLVING_INF14_CHECK"],
               check == "1" || check == "matrix" {
                try InformationTelecomCheck.run(renderer, allowOmission: check == "matrix")
            }
            if mode == "normal", let check = ProcessInfo.processInfo.environment["EVOLVING_INF13_CHECK"],
               check == "1" || check == "matrix" {
                try ModernAirportCheck.run(renderer, time: record.animationTime,
                                           expectEmpty: check == "matrix" && renderer.airport == nil, information: true)
            }
            if mode == "normal", let check = ProcessInfo.processInfo.environment["EVOLVING_INF12_CHECK"],
               check == "1" || check == "matrix" {
                try InformationFerryCheck.run(renderer, time: record.animationTime, allowOmission: check == "matrix")
            }
            if mode == "normal", let check = ProcessInfo.processInfo.environment["EVOLVING_INF11_CHECK"],
               check == "1" || check == "matrix" {
                try InformationWaterfrontCheck.run(renderer, allowOmission: check == "matrix")
            }
            if mode == "normal", ProcessInfo.processInfo.environment["EVOLVING_INF10_CHECK"] == "1" {
                try InformationRailCheck.run(renderer, time: record.animationTime)
            }
            if mode == "normal", ProcessInfo.processInfo.environment["EVOLVING_MOD11_CHECK"] == "1" {
                try ModernRailCheck.run(renderer, time: record.animationTime)
            }
            if mode == "normal", let check = ProcessInfo.processInfo.environment["EVOLVING_INF20_CHECK"] {
                try ModernStreetCheck.lights(renderer, empty: check == "empty", information: true)
            }
            if mode == "normal", let check = ProcessInfo.processInfo.environment["EVOLVING_MOD20_CHECK"] {
                try ModernStreetCheck.lights(renderer, empty: check == "empty")
            }
            if mode == "normal", let check = ProcessInfo.processInfo.environment["EVOLVING_MOD19_CHECK"] {
                try ModernFarmCheck.run(renderer,time:record.animationTime,empty:check == "empty")
            }
            if mode == "normal", let check = ProcessInfo.processInfo.environment["EVOLVING_MOD18_CHECK"] {
                try ModernLeisureCheck.run(renderer,time:record.animationTime,empty:check == "empty")
            }
            if mode == "normal", let check = ProcessInfo.processInfo.environment["EVOLVING_INF19_CHECK"] {
                try InformationLeisureCheck.run(renderer, time:record.animationTime, empty:check == "empty")
            }
            if mode == "normal", ProcessInfo.processInfo.environment["EVOLVING_INF18_CHECK"] != nil {
                try ModernPeopleCheck.run(renderer, time: record.animationTime, empty: false, information: true, routines: true)
            } else if mode == "normal", let check = ProcessInfo.processInfo.environment["EVOLVING_INF17_CHECK"] {
                try ModernPeopleCheck.run(renderer, time: record.animationTime, empty: check == "empty", information: true)
            }
            if mode == "normal", let check = ProcessInfo.processInfo.environment["EVOLVING_MOD17_CHECK"] {
                try ModernPeopleCheck.run(renderer, time: record.animationTime, empty: check == "empty")
            }
            if mode == "normal", let check = ProcessInfo.processInfo.environment["EVOLVING_MOD16_CHECK"] {
                try ModernServicesCheck.run(renderer, mode: check)
            }
            if mode == "normal", let check = ProcessInfo.processInfo.environment["EVOLVING_MOD15_CHECK"] {
                try ModernPowerCheck.run(renderer, expectEmpty: check == "empty")
            }
            if mode == "normal", let check = ProcessInfo.processInfo.environment["EVOLVING_MOD14_CHECK"] {
                try ModernFactoryCheck.run(renderer, time: record.animationTime, expectEmpty: check == "empty")
            }
            if mode == "normal", let check = ProcessInfo.processInfo.environment["EVOLVING_MOD13_CHECK"],
               check == "1" || check == "empty" {
                try ModernAirportCheck.run(renderer, time: record.animationTime, expectEmpty: check == "empty")
            }
            try verifyCapture(record, renderer: renderer)
            print("wrote \(output.path)")
        }
        try record.write(to: directory.appendingPathComponent("view.json"))
        if allPasses && includeIDs {
            try RiverDebugImage.write(terrain: terrain, network: renderer.scene.riverField.network,
                field: renderer.scene.riverField, directory: directory.appendingPathComponent("junction-ids"))
        }
        print("review view: \(record.provenance), seed \(record.seed), year \(record.year)")
    }

    private static func checkIndustrialReference(_ renderer: Renderer) throws {
        guard let stage = renderer.industrialReferenceStage,
              let landmark = renderer.industrialRenaissanceLandmark, let mill = landmark.mill else {
            throw SnapshotError.write("IND-01 could not fit a supported street near the Zorenfell mill")
        }
        var submitted = CityBuilder.Geometry()
        _ = renderer.readSubmittedStaticInstances(into: &submitted)
        let scene = renderer.scene
        let footprint = RiverPlacement.transformed(RiverPlacement.authoredBounds(IndustrialReference.path),
                                                   by: stage.shop.model)
        let bounds = try CivMesh.bounds(named: IndustrialReference.path + ".civmesh")
        let base = (stage.shop.model * SIMD4(0, bounds.min.y, 0, 1)).y
        guard submitted.buildings[IndustrialReference.path, default: []].contains(where: { $0.model == stage.shop.model }),
              stage.worker.allSatisfy({ part in submitted.boxes.contains(where: { $0.model == part.model }) }),
              footprint.count == 4, !scene.riverField.intersectsFootprint(footprint),
              !scene.riverBankFootprint.intersectsFootprint(footprint),
              BronzeHome.foundationSamples(footprint).allSatisfy({ scene.renderedTerrainHeight(at: $0) >= base }),
              ClassicalPaving.connected(stage.approach, on: [scene.activityStreets]),
              mill.boxes.allSatisfy({ piece in submitted.boxes.contains(where: { $0.model == piece.model }) }),
              submitted.gables.contains(where: { $0.model == mill.roof.model }) else {
            throw SnapshotError.write("IND-01 submitted frontage, worker, ground contact, access, or mill failed")
        }
        print("PASS IND-01 submitted frontage and worker, grounded foundations, connected approach, and inherited mill")
        print("IND-01 centre \(stage.centre.x) \(stage.centre.y) \(stage.centre.z), front \(stage.forward.x) \(stage.forward.y)")
    }

    private static func verifyCapture(_ expected: RiverReviewView, renderer: Renderer) throws {
        guard var actual = renderer.lastReviewView else { throw SnapshotError.write("frame did not produce a review record") }
        actual.provenance = expected.provenance
        guard actual == expected else { throw SnapshotError.write("rendered camera/weather/time differs from requested review record: \(actual)") }
    }

    /// Every frame gets a portable record, so any visual failure can be
    /// replayed with all isolation passes without manually finding its camera.
    static func matrix(_ directory: URL) throws {
        for seed: UInt64 in Array(1...11) + [6393821808673518700] {
            let terrain = WorldGen.generate(seed: seed)
            var simulation = Simulation(seed: seed, terrain: terrain); simulation.advance(to: 2336)
            let renderer = try Renderer(context: MetalContext(), terrain: terrain,
                colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
            renderer.updateScene(simulation)
            let town = simulation.largestSettlement()
            let p = town.map { SIMD2($0.x, $0.z) } ?? .zero
            let y = renderer.scene.terrain.interpolatedHeight(x: p.x, z: p.y)
            let target = SIMD3<Float>(p.x, y + 5 / RiverGraph.metresPerUnit, p.y)
            let views: [(String, SIMD3<Float>, SIMD3<Float>)] = [
                ("island", SIMD3(1.6, 1.9, 1.6), SIMD3(0, 0.025, 0)), // world units
                ("town", target + SIMD3(0.14, 0.16, 0.20), target),
                ("overhead", target + SIMD3(0, 0.45, 0.001), target)]
            for (name, eye, look) in views {
                for (condition, hour, rain, snow): (String, Float, Float, Bool) in [
                    ("day", 10, 0, false), ("night", 22, 0, false), ("rain", 10, 0.8, false)] {
                    let record = RiverReviewView(seed: seed, year: simulation.year, hour: hour, season: 0.7,
                        precipitation: rain, snow: snow, animationTime: 40,
                        eye: [eye.x, eye.y, eye.z], target: [look.x, look.y, look.z],
                        fov: 52, width: 1600, height: 1000, provenance: "automated \(name) / \(condition) acceptance view")
                    let out = directory.appendingPathComponent("\(seed)/\(name)-\(condition)")
                    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
                    renderer.hourOverride = hour; renderer.seasonOverride = record.season
                    renderer.weatherOverride = rain; renderer.snowOverride = snow
                    renderer.cameraOverride = Renderer.Camera(eye: eye, target: look, fov: record.fov)
                    _ = try Snapshot.write(renderer: renderer, width: record.width, height: record.height,
                        time: record.animationTime, to: out.appendingPathComponent("normal.png"))
                    try verifyCapture(record, renderer: renderer)
                    try record.write(to: out.appendingPathComponent("view.json"))
                    print("matrix seed \(seed): \(name)-\(condition)")
                }
            }
        }
    }
}
