import Foundation
import AppKit
import QuartzCore
import ScreenSaver
import simd

let launchTime = CACurrentMediaTime()

// A small development tool:
//
//   civheadless snapshot <out.png> [width] [height] [seconds]
//   civheadless checkbundle <path-to.saver> [seconds]
//   civheadless info
//
// `snapshot` renders one frame of the scene offscreen so the visuals can be
// inspected without going through the screen saver host.
// `checkbundle` loads the built .saver bundle the way the system does, builds
// the view, runs it for a moment and reports how many frames were presented.

func fail(_ message: String) -> Never {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    exit(1)
}

func usage() -> Never {
    print("""
    usage:
      civheadless snapshot <out.png> [width] [height] [seconds]
      civheadless checkbundle <path-to.saver> [seconds]
      civheadless hostshot <out.png> [seconds]
      civheadless sheet <out.png>
      civheadless map <out.png> [seed]
      civheadless sim <out.png> [year] [hour] [seed] [cameraTime]
      civheadless rivermaterialcheck <directory>
      civheadless riverreview <view.json> <directory> [all] [--classical-reference]
      civheadless cameracheck <directory>
      civheadless cameraautocheck <directory> <seed> <year> [--render]
      civheadless bridgecheck <directory> <seed> <year>
      civheadless bridgefixtures
      civheadless farmcheck <directory> <seed> <year>
      civheadless farmfixtures
      civheadless townhistorycheck <seed> <town-id>
      civheadless worldupgradecheck
      civheadless classicalforumcheck <directory>
      civheadless classicalgatecheck <directory>
      civheadless classicalaqueductcheck <directory>
      civheadless classicalwaterfrontcheck <directory> <seed> <year>
      civheadless industrialcartcheck <directory> <seed> <year>
      civheadless industrialpeoplecheck <directory> <seed> <year>
      civheadless industrialwharfcheck <directory> <seed> <year>
      civheadless renaissanceharbourcheck <directory> <seed> <year>
      civheadless renaissancetrafficcheck <directory> <seed> <year>
      civheadless renaissancetransition <directory> [seed]
      civheadless informationtransition <directory> [seed]
      civheadless moderntransition <directory> [seed]
      civheadless industrialtransition <directory> [seed]
      civheadless renaissancemillcheck <directory> <seed> <year>
      civheadless renaissanceyardcheck <directory> <seed> <year>
      civheadless renaissancepeoplecheck <directory> <seed> <year>
      civheadless renaissancepropscheck <directory> <seed> <year>
      civheadless medievalhouses <directory>
      civheadless medievalspaces <directory>
      civheadless medievalparish <directory>
      civheadless medievalgates <directory>
      civheadless medievalfarms <directory>
      civheadless medievalquay <directory>
      civheadless medievaltransition <directory> [seed]
      civheadless renaissancesquarecheck <directory> [seed] [year]
      civheadless renaissancegatecheck <directory> [seed] [year]
      civheadless medievalmanor <directory> [seed]
      civheadless medievaltraffic <directory> [seed] [year]
      civheadless medievalpeople <directory>
      civheadless medievalprops <directory>
      civheadless classicaltransitioncheck <directory> <seed>
      civheadless classicalarenacheck <directory> <seed> <year>
      civheadless classicaltrafficcheck <directory> <seed> <year>
      civheadless classicalpeoplecheck <directory> <seed> <year> <shop|landing>
      civheadless classicalmarketcheck <directory> <seed> <year> <shop|landing>
      civheadless classicalbathcheck <directory> <seed> <year>
      civheadless classicalhousecheck <directory>
      civheadless classicalreference <Beladale-view.json> <directory>
      civheadless neolithicreference <directory>
      civheadless neolithichouses <directory>
      civheadless neolithicstone <directory>
      civheadless neolithicanimals <directory>
      civheadless neolithicherds <directory>
      civheadless neolithicbarrow <directory>
      civheadless neolithictransition <directory>
      civheadless bronzeroofcheck [review-directory]
      civheadless bronzefamilycheck <review-directory>
      civheadless bronzecourtcheck <review-directory>
      civheadless bronzeenclosurecheck <review-directory>
      civheadless bronzecraftcheck <review-directory>
      civheadless bronzeworkcheck <review-directory>
      civheadless bronzeharvestcheck <review-directory>
      civheadless bronzeherdplacementcheck <review-directory>
      civheadless bronzeherdmotioncheck <review-directory>
      civheadless bronzecommunalcheck <review-directory>
      civheadless bronzetransitioncheck <review-directory>
      civheadless neolithicyards <directory>
      civheadless neolithicprops <directory>
      civheadless neolithicpeople <directory>
      civheadless neolithicharvest <directory>
      civheadless lifecyclecheck <saver-path> [screenshots-directory]
      civheadless worldtransfercheck [fixture-output]
      civheadless townactivitycheck <directory> <seed>
      civheadless bench [year] [width] [height] [frames]
      civheadless resources [seed]
      civheadless determinism [year] [seed]
      civheadless plan [year] [seed]
      civheadless river [seed] [year]
      civheadless riverfixtures
      civheadless riverroutingfixtures
      civheadless rivertrace <json> [seed]
      civheadless riverterrainfixtures
      civheadless riverdebug <directory> [seed]
      civheadless riverreview <view.json> <directory> [all]
      civheadless riverreviewmatrix <directory>
      civheadless riverlakefixture <directory>
      civheadless rivermaterialcheck <directory>
      civheadless info
    """)
    exit(2)
}

/// `EVOLVING_SEASON=0…1` pins the season for stills (0 summer, 1 winter).
/// `EVOLVING_CAMERA=ex,ey,ez,tx,ty,tz,fov` pins the camera for inspection.
func applyCameraOverride(_ renderer: Renderer) {
    guard let text = ProcessInfo.processInfo.environment["EVOLVING_CAMERA"] else { return }
    let parts = text.split(separator: ",").compactMap { Float($0.trimmingCharacters(in: .whitespaces)) }
    guard parts.count == 7 else { return }
    renderer.cameraOverride = Renderer.Camera(
        eye: SIMD3(parts[0], parts[1], parts[2]),
        target: SIMD3(parts[3], parts[4], parts[5]),
        fov: parts[6])
}

/// `EVOLVING_WEATHER=0…1` and `EVOLVING_SNOW=1` pin precipitation for stills.
func applyWeatherOverride(_ renderer: Renderer) {
    let env = ProcessInfo.processInfo.environment
    if let text = env["EVOLVING_WEATHER"], let weather = Float(text) {
        renderer.weatherOverride = min(max(weather, 0), 1)
    }
    if let text = env["EVOLVING_SNOW"] {
        renderer.snowOverride = text == "1"
    }
}

/// `EVOLVING_CAMERA_MODE=auto|wide|coast|city` pins the camera for stills.
func applyCameraMode(_ renderer: Renderer) {
    if let text = ProcessInfo.processInfo.environment["EVOLVING_CAMERA_MODE"],
       let mode = CameraMode(rawValue: text.capitalized) {
        renderer.cameraMode = mode
    }
}

func applySeasonOverride(_ renderer: Renderer) {
    if let text = ProcessInfo.processInfo.environment["EVOLVING_SEASON"],
       let season = Float(text) {
        renderer.seasonOverride = min(max(season, 0), 1)
    }
}

let arguments = CommandLine.arguments
guard arguments.count >= 2 else { usage() }

switch arguments[1] {

case "neolithicharvest":
    guard arguments.count == 3 else { usage() }
    do {
        try NeolithicHarvestCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("Neolithic harvest check failed — \(error)") }

case "neolithicpeople":
    guard arguments.count == 3 else { usage() }
    do {
        try NeolithicPeopleCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("Neolithic people check failed — \(error)") }

case "neolithicprops":
    guard arguments.count == 3 else { usage() }
    do {
        let directory = URL(fileURLWithPath: arguments[2], isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let terrain = WorldGen.generate(seed: 1)
        var sim = Simulation(seed: 1, terrain: terrain)
        sim.advance(to: 450)
        let renderer = try Renderer(context: MetalContext(), terrain: terrain,
                                    colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        renderer.updateScene(sim)
        let scene = renderer.scene
        let props = NeolithicProps.paths.map { renderer.submittedHouseholdProps($0) }
        let roads = scene.activityRoads
        let banks = scene.riverBankFootprint
        let crops = FieldSurface.Mask(mesh: scene.fieldMesh)
        var occupied = FieldSurface.Mask()
        let metres = RiverGraph.metresPerUnit
        for (path, items) in zip(NeolithicProps.paths, props) {
            guard !items.isEmpty else { fail("missing submitted household prop \(path)") }
            let bounds = RiverPlacement.authoredBounds(path)
            let asset = try CivMesh.bounds(named: path + ".civmesh")
            for item in items {
                let footprint = RiverPlacement.transformed(bounds, by: item.model)
                let base = item.model.columns.3
                let probes = footprint + [SIMD2(base.x, base.z)]
                let sole = base.y + asset.min.y / metres
                guard footprint.count == 4,
                      probes.allSatisfy({ abs(sole - scene.renderedTerrainHeight(at: $0)) <= 0.035 / metres
                          && !scene.terrain.isWater(x: $0.x, z: $0.y) }),
                      !scene.riverField.intersectsFootprint(footprint, margin: 0.3 / metres),
                      !banks.intersectsFootprint(footprint), !roads.intersectsFootprint(footprint),
                      !scene.activityStreets.intersectsFootprint(footprint),
                      !crops.intersectsFootprint(footprint), !occupied.intersectsFootprint(footprint)
                else { fail("unsupported or obstructing submitted household prop \(path)") }
                occupied.insertFootprint(footprint)
            }
            print("PASS \(path): \(items.count) submitted instances, grounded and clear of banks, paths, and crops")
        }
        renderer.updateScene(sim)
        for (path, items) in zip(NeolithicProps.paths, props) {
            let replay = renderer.submittedHouseholdProps(path)
            guard items.count == replay.count,
                  zip(items, replay).allSatisfy({ $0.model == $1.model })
            else { fail("household prop placement differs on replay for \(path)") }
        }
        print("PASS household prop placement replays exactly")
        let existing = try RiverReviewView.read(URL(fileURLWithPath: "review/neolithic/neo-05/inland.json"))
        NeolithicReference.apply(existing, to: renderer)
        _ = try Snapshot.write(renderer: renderer, width: existing.width, height: existing.height,
                               time: existing.animationTime, to: directory.appendingPathComponent("inland-after.png"))
        for (path, items) in zip(NeolithicProps.paths, props) {
            let base = items[0].model.columns.3
            let target = SIMD3(base.x, base.y + 0.25 / metres, base.z)
            let eye = target + SIMD3<Float>(2.0, 2.4, 4.1) / metres
            var view = existing
            view.eye = [eye.x, eye.y, eye.z]
            view.target = [target.x, target.y, target.z]
            view.fov = 20
            view.provenance = "NEO-06 placed household prop"
            NeolithicReference.apply(view, to: renderer)
            let name = URL(fileURLWithPath: path).lastPathComponent
            try view.write(to: directory.appendingPathComponent(name + ".json"))
            _ = try Snapshot.write(renderer: renderer, width: view.width, height: view.height,
                                   time: view.animationTime, to: directory.appendingPathComponent(name + ".png"))
        }
        sim.advance(to: 810)
        renderer.updateScene(sim)
        guard NeolithicProps.paths.allSatisfy({ renderer.submittedHouseholdProps($0).isEmpty })
        else { fail("Neolithic household props leaked into Bronze Age batches") }
        print("PASS year-810 transition clears Neolithic household prop batches")
    } catch { fail("Neolithic prop check failed — \(error)") }

case "bronzeroofcheck":
    guard arguments.count <= 3 else { usage() }
    let directory = arguments.dropFirst(2).first.map { URL(fileURLWithPath: $0, isDirectory: true) }
    do {
        try BronzeRoofCheck.run(directory: directory)
    } catch { fail("Bronze roof check failed — \(error)") }

case "bronzefamilycheck":
    guard arguments.count == 3 else { usage() }
    do {
        try BronzeRoofCheck.runFamily(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("Bronze family check failed — \(error)") }

case "bronzecourtcheck":
    guard arguments.count == 3 else { usage() }
    do {
        try BronzeCourtCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("Bronze court check failed — \(error)") }

case "bronzeenclosurecheck":
    guard arguments.count == 3 else { usage() }
    do {
        try BronzeEnclosureCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("Bronze enclosure check failed — \(error)") }

case "bronzecraftcheck":
    guard arguments.count == 3 else { usage() }
    do {
        try BronzeCraftCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("Bronze craft check failed — \(error)") }

case "bronzeworkcheck":
    guard arguments.count == 3 else { usage() }
    do {
        try BronzeWorkCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("Bronze work check failed — \(error)") }

case "bronzeharvestcheck":
    guard arguments.count == 3 else { usage() }
    do {
        try BronzeHarvestCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("Bronze harvest check failed — \(error)") }

case "bronzeherdplacementcheck":
    guard arguments.count == 3 else { usage() }
    do {
        try BronzeHerdPlacementCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("Bronze herd placement check failed — \(error)") }

case "bronzeherdmotioncheck":
    guard arguments.count == 3 else { usage() }
    do {
        try BronzeHerdMotionCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("Bronze herd motion check failed — \(error)") }

case "bronzecommunalcheck":
    guard arguments.count == 3 else { usage() }
    do {
        try BronzeCommunalCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("Bronze communal check failed — \(error)") }

case "bronzetransitioncheck":
    guard arguments.count == 3 else { usage() }
    do {
        try BronzeTransitionCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("Bronze transition check failed — \(error)") }

case "neolithictransition":
    guard arguments.count == 3 else { usage() }
    do {
        try NeolithicTransitionCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("NEO-12 transition check failed — \(error)") }

case "neolithicbarrow":
    guard arguments.count == 3 else { usage() }
    do {
        try NeolithicBarrowCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("NEO-11 barrow check failed — \(error)") }

case "neolithicherds":
    guard arguments.count == 3 else { usage() }
    do {
        try NeolithicHerdCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("Neolithic herd check failed — \(error)") }

case "neolithicanimals":
    guard arguments.count == 3 else { usage() }
    do {
        try NeolithicLivestockCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("NEO-09 livestock check failed — \(error)") }

case "neolithicyards":
    guard arguments.count == 3 else { usage() }
    do {
        try NeolithicYardCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("NEO-05 yard check failed — \(error)") }

case "neolithicstone":
    guard arguments.count == 3 else { usage() }
    do {
        try NeolithicStoneCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("NEO-04 stone house check failed — \(error)") }

case "neolithichouses":
    guard arguments.count == 3 else { usage() }
    do {
        try NeolithicHouseCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("NEO-03 house check failed — \(error)") }

case "renaissancetransition":
    guard (3...4).contains(arguments.count) else { usage() }
    let seed = arguments.count > 3 ? UInt64(arguments[3]) ?? 1 : 1
    do {
        try RenaissanceTransitionCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true), seed: seed)
    } catch { fail("REN-12 transition check failed — \(error.localizedDescription)") }

case "moderntransition", "informationtransition":
    let information = arguments[1] == "informationtransition"
    guard (3...4).contains(arguments.count) else { usage() }
    let seed = arguments.count > 3 ? UInt64(arguments[3]) ?? 7 : 7
    do {
        try ModernTransitionCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true), seed: seed, information: information)
    } catch { fail("Landmark transition check failed — \(error)") }

case "industrialtransition":
    guard (3...4).contains(arguments.count) else { usage() }
    let seed = arguments.count > 3 ? UInt64(arguments[3]) ?? 1 : 1
    do {
        try IndustrialTransitionCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true), seed: seed)
    } catch { fail("IND-13 transition check failed — \(error)") }

case "renaissancemillcheck":
    guard arguments.count == 5, let seed = UInt64(arguments[3]), let year = Float(arguments[4]) else { usage() }
    do {
        try RenaissanceMillCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true),
                                     seed: seed, year: year)
    } catch { fail("REN-11 mill check failed — \(error.localizedDescription)") }

case "renaissanceyardcheck":
    guard arguments.count == 5, let seed = UInt64(arguments[3]), let year = Float(arguments[4]) else { usage() }
    do {
        try RenaissanceYardCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true),
                                     seed: seed, year: year)
    } catch { fail("REN-10 yard check failed — \(error.localizedDescription)") }

case "industrialcartcheck":
    guard arguments.count == 5, let seed = UInt64(arguments[3]), let year = Float(arguments[4]),
          Era.at(year) == .industrial else { usage() }
    do {
        try IndustrialCartCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true),
                                    seed: seed, year: year)
    } catch { fail("IND-10 cart check failed — \(error)") }

case "industrialpeoplecheck":
    guard arguments.count == 5, let seed = UInt64(arguments[3]), let year = Float(arguments[4]),
          Era.at(year) == .industrial else { usage() }
    do {
        try IndustrialPeopleCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true),
                                      seed: seed, year: year)
    } catch { fail("IND-09 worker check failed — \(error.localizedDescription)") }

case "renaissancepeoplecheck":
    guard arguments.count == 5, let seed = UInt64(arguments[3]), let year = Float(arguments[4]) else { usage() }
    do {
        try RenaissancePeopleCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true),
                                       seed: seed, year: year)
    } catch { fail("REN-09 people check failed — \(error.localizedDescription)") }

case "renaissancepropscheck":
    guard arguments.count == 5, let seed = UInt64(arguments[3]), let year = Float(arguments[4]) else { usage() }
    do {
        try RenaissancePropsCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true),
                                      seed: seed, year: year)
    } catch { fail("REN-08 prop check failed — \(error.localizedDescription)") }

case "renaissancetrafficcheck":
    guard arguments.count == 5, let seed = UInt64(arguments[3]), let year = Float(arguments[4]) else { usage() }
    do {
        try RenaissanceTrafficCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true),
                                        seed: seed, year: year)
    } catch { fail("REN-07 traffic check failed — \(error.localizedDescription)") }

case "renaissancegatecheck":
    guard (3...5).contains(arguments.count) else { usage() }
    let seed = arguments.count > 3 ? UInt64(arguments[3]) ?? 3 : 3
    let year = arguments.count > 4 ? Float(arguments[4]) ?? 6190 : 6190
    do {
        try RenaissanceGateCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true),
                                     seed: seed, year: year)
    } catch { fail("REN-05 gate check failed — \(error.localizedDescription)") }

case "renaissancesquarecheck":
    guard (3...5).contains(arguments.count) else { usage() }
    let seed = arguments.count > 3 ? UInt64(arguments[3]) ?? 1 : 1
    let year = arguments.count > 4 ? Float(arguments[4]) ?? 6190 : 6190
    do {
        try RenaissanceSquareCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true),
                                       seed: seed, year: year)
    } catch { fail("REN-04 square check failed — \(error.localizedDescription)") }

case "medievaltransition":
    guard (3...4).contains(arguments.count) else { usage() }
    let seed = arguments.count > 3 ? UInt64(arguments[3]) ?? 1 : 1
    do {
        try MedievalTransitionCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true), seed: seed)
    } catch { fail("MED-13 transition check failed — \(error.localizedDescription)") }

case "medievalmanor":
    guard (3...4).contains(arguments.count) else { usage() }
    let seed = arguments.count > 3 ? UInt64(arguments[3]) ?? 1 : 1
    do {
        try MedievalManorCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true), seed: seed)
    } catch { fail("MED-12 manor check failed — \(error.localizedDescription)") }

case "medievaltraffic":
    guard (3...5).contains(arguments.count) else { usage() }
    let seed = arguments.count > 3 ? UInt64(arguments[3]) ?? 1 : 1
    let year = arguments.count > 4 ? Float(arguments[4]) ?? 4250 : 4250
    do {
        try MedievalTrafficCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true),
                                     seed: seed, year: year)
    } catch { fail("MED-11 traffic check failed — \(error.localizedDescription)") }

case "medievalpeople":
    guard arguments.count == 3 else { usage() }
    do {
        try MedievalPeopleCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("MED-10 work loop check failed — \(error.localizedDescription)") }

case "medievalprops":
    guard arguments.count == 3 else { usage() }
    do {
        try MedievalPropsCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("MED-09 prop check failed — \(error.localizedDescription)") }

case "medievalquay":
    guard arguments.count == 3 else { usage() }
    do {
        try MedievalQuayCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("MED-08 quay check failed — \(error.localizedDescription)") }

case "medievalfarms":
    guard arguments.count == 3 else { usage() }
    do {
        try MedievalFarmCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("MED-07 farm check failed — \(error.localizedDescription)") }

case "medievalgates":
    guard arguments.count == 3 else { usage() }
    do {
        try MedievalGateCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("MED-06 gate check failed — \(error.localizedDescription)") }

case "medievalparish":
    guard arguments.count == 3 else { usage() }
    do {
        try MedievalParishCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("MED-05 parish check failed — \(error.localizedDescription)") }

case "medievalspaces":
    guard arguments.count == 3 else { usage() }
    do {
        try MedievalSpaceCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("MED-04 public space check failed — \(error.localizedDescription)") }

case "medievalhouses":
    guard arguments.count == 3 else { usage() }
    do {
        try MedievalHouseCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("MED-03 house check failed — \(error.localizedDescription)") }

case "classicaltransitioncheck":
    guard arguments.count == 4, let seed = UInt64(arguments[3]) else { usage() }
    do {
        try ClassicalTransitionCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true),
                                         seed: seed)
    } catch { fail("CLA-13 transition check failed — \(error.localizedDescription)") }

case "classicalarenacheck":
    guard arguments.count == 5, let seed = UInt64(arguments[3]), let year = Float(arguments[4]) else { usage() }
    do {
        try ClassicalArenaCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true),
                                    seed: seed, year: year)
    } catch { fail("CLA-12 arena check failed — \(error.localizedDescription)") }

case "classicaltrafficcheck":
    guard arguments.count == 5, let seed = UInt64(arguments[3]), let year = Float(arguments[4]) else { usage() }
    do {
        try ClassicalTrafficCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true),
                                      seed: seed, year: year)
    } catch { fail("CLA-11 traffic check failed — \(error.localizedDescription)") }

case "classicalpeoplecheck":
    guard arguments.count == 6, let seed = UInt64(arguments[3]), let year = Float(arguments[4]),
          ["shop", "landing"].contains(arguments[5]) else { usage() }
    do {
        try ClassicalPeopleCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true),
                                    seed: seed, year: year, landing: arguments[5] == "landing")
    } catch { fail("CLA-10 people check failed — \(error.localizedDescription)") }

case "classicalmarketcheck":
    guard arguments.count == 6, let seed = UInt64(arguments[3]), let year = Float(arguments[4]),
          ["shop", "landing"].contains(arguments[5]) else { usage() }
    do {
        try ClassicalMarketCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true),
                                    seed: seed, year: year, landing: arguments[5] == "landing")
    } catch { fail("CLA-09 market check failed — \(error.localizedDescription)") }

case "classicalbathcheck":
    guard arguments.count == 5, let seed = UInt64(arguments[3]), let year = Float(arguments[4]) else { usage() }
    do {
        try ClassicalBathCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true),
                                  seed: seed, year: year)
    } catch { fail("CLA-08 bath check failed — \(error.localizedDescription)") }

case "classicalwaterfrontcheck", "renaissanceharbourcheck", "industrialwharfcheck":
    guard arguments.count == 5, let seed = UInt64(arguments[3]), let year = Float(arguments[4]) else { usage() }
    if arguments[1] == "industrialwharfcheck", Era.at(year) != .industrial { usage() }
    let ticket = ClassicalWaterfrontCheck.ticket(Era.at(year))
    do {
        try ClassicalWaterfrontCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true),
                                        seed: seed, year: year)
    } catch { fail("\(ticket) waterfront check failed — \(error.localizedDescription)") }

case "classicalaqueductcheck":
    guard arguments.count == 3 else { usage() }
    do {
        try ClassicalAqueductCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("CLA-06 aqueduct check failed — \(error.localizedDescription)") }

case "classicalgatecheck":
    guard arguments.count == 3 else { usage() }
    do {
        try ClassicalGateCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("CLA-05 gate check failed — \(error.localizedDescription)") }

case "classicalforumcheck":
    guard arguments.count == 3 else { usage() }
    do {
        try ClassicalForumCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("CLA-04 forum check failed — \(error.localizedDescription)") }

case "classicalhousecheck":
    guard arguments.count == 3 else { usage() }
    do {
        try ClassicalHouseCheck.run(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
    } catch { fail("CLA-03 house check failed — \(error.localizedDescription)") }

case "classicalreference":
    guard arguments.count == 4 else { usage() }
    do {
        let continuity = try RiverReviewView.read(URL(fileURLWithPath: arguments[2]))
        try ClassicalReferenceCheck.run(continuity: continuity,
            directory: URL(fileURLWithPath: arguments[3], isDirectory: true))
    } catch { fail("CLA-01 reference failed — \(error.localizedDescription)") }

case "neolithicreference":
    guard arguments.count == 3 else { usage() }
    do {
        let directory = URL(fileURLWithPath: arguments[2], isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let terrain = WorldGen.generate(seed: NeolithicReference.seed)
        var simulation = Simulation(seed: NeolithicReference.seed, terrain: terrain)
        simulation.advance(to: NeolithicReference.year)
        let renderer = try Renderer(context: MetalContext(), terrain: terrain,
                                    colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        renderer.showsNeolithicReference = true
        renderer.updateScene(simulation)
        guard let stage = renderer.neolithicReferenceStage else {
            fail("NEO-01 could not fit its assets on dry terrain in the reference hamlet")
        }
        let views = stage.views()
        for (name, view) in views {
            try view.write(to: directory.appendingPathComponent(name + ".json"))
        }
        for (pass, show) in [("before", false), ("after", true)] {
            renderer.showsNeolithicReference = show
            renderer.updateScene(simulation)
            guard (renderer.neolithicReferenceStage != nil) == show else {
                fail("NEO-01 staging did not match pass \(pass)")
            }
            for (name, view) in views {
                NeolithicReference.apply(view, to: renderer)
                _ = try Snapshot.write(renderer: renderer, width: view.width, height: view.height,
                                       time: view.animationTime,
                                       to: directory.appendingPathComponent(name + "-" + pass + ".png"))
            }
        }
        print("PASS NEO-01 dry reference stage, three saved views and six renders")
    } catch { fail("NEO-01 reference failed — \(error)") }

case "lifecyclecheck":
    guard arguments.count == 3 || arguments.count == 4 else { usage() }
    do {
        let output = arguments.count == 4 ? URL(fileURLWithPath: arguments[3], isDirectory: true) : nil
        try WorldLifecycleCheck.run(bundlePath: arguments[2], output: output)
    } catch { fail("native lifecycle check failed — \(error)") }

case "worldtransfercheck":
    do {
        let output = arguments.count > 2 ? URL(fileURLWithPath: arguments[2]) : nil
        try WorldTransferCheck.run(output: output)
    } catch { fail("world transfer check failed — \(error)") }

case "worldupgradecheck":
    do { try WorldUpgradeCheck.run() }
    catch { fail("world upgrade check failed — \(error)") }

case "townactivitycheck":
    guard arguments.count == 4, let seed = UInt64(arguments[3]) else { usage() }
    do {
        try TownActivityCheck.run(directory: URL(fileURLWithPath: arguments[2]), seed: seed)
    } catch { fail("town activity check failed — \(error)") }

case "townhistorycheck":
    guard arguments.count == 4, let seed = UInt64(arguments[2]),
          let townID = Int32(arguments[3]) else { usage() }
    TownHistoryCheck.run(seed: seed, townID: townID)

case "info":
    print("Evolving headless tool")
    if let device = MTLCreateSystemDefaultDevice() {
        print("metal device: \(device.name)")
    } else {
        print("metal device: none")
    }
    if let source = EvolvingShaderSource.source {
        print("shader source: \(source.count) bytes")
    } else {
        print("shader source: missing")
    }

case "river":
    let seed = arguments.count >= 3 ? UInt64(arguments[2]) ?? 1 : 1
    let year: Float = arguments.count >= 4 ? Float(arguments[3]) ?? 2336 : 2336
    let terrain = WorldGen.generate(seed: seed)
    let network = RiverNetwork.build(terrain)
    print("seed \(seed), year \(year)")
    print(network.diagnostics.summary)
    print("-- channel --")
    let field = RiverChannel.Field(terrain: terrain, network: network.reaches)
    var channel = RiverChannel.diagnostics(terrain, network: network.reaches, suppliedField: field)

    // Check the objects the renderer will place against the same water
    // polygons it draws. Trees and buildings must stand clear of the channel.
    var simulation = Simulation(seed: seed, terrain: terrain)
    simulation.advance(to: year)
    // Match WorldScene's actual placement heightfield, not original terrain
    // that can leave diagnostic houses above the displayed carved surface.
    let placementTerrain = RiverChannel.supportedTerrain(RiverChannel.carvedTerrain(terrain,field:field),
        field:field,radius:RiverChannel.terrainSupportRadius(terrain,detail:2))
    var geometry = CityBuilder.build(settlements: simulation.settlements,
                                     era: simulation.era,
                                     year: simulation.year,
                                     terrain: placementTerrain,
                                     seed: seed,
                                     riverField: field)
    if simulation.era == .classical {
        do {
            // The renderer adds civic structures after the CPU builder
            // returns. Read their actual draw buffers for placement checks.
            let renderer = try Renderer(context: MetalContext(), terrain: terrain,
                colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
            renderer.updateScene(simulation)
            let piles = renderer.readSubmittedStaticInstances(into: &geometry)
            print("submitted Classical primitives: \(geometry.boxes.count) boxes, \(geometry.cones.count) cones, "
                + "\(geometry.arches.count) arches, \(geometry.gables.count) gables, "
                + "\(piles) waterfront piles included in river footprint checks")
        } catch { fail("Could not inspect submitted Classical structures — \(error)") }
    }
    let trees = CityBuilder.trees(terrain: placementTerrain,
                                  settlements: simulation.settlements,
                                  seed: seed,
                                  riverField: field)

    var clearance = Float.greatestFiniteMagnitude
    func check(_ instances: [InstanceData]) -> Int {
        var submerged = 0
        for instance in instances {
            let p = instance.model.columns.3
            if let water = field.waterLevel(at: SIMD2(p.x, p.z)),
               p.y < water + 0.000002 {
                submerged += 1
            }
            if let d = field.signedDistance(at: SIMD2(p.x, p.z)) {
                clearance = min(clearance, max(d, 0))
            }
        }
        return submerged
    }

    channel.submergedTrees = check(trees.conifers) + check(trees.broadleaves)
    channel.submergedBuildings = geometry.buildings.values.reduce(0) {
        $0 + check($1)
    }

    // Roads are lifted onto a ford or bridge at every crossing, so a street
    // point inside the water is a crossing rather than a submerged surface.
    var crossings: [SIMD2<Float>] = []
    for line in geometry.streetLines {
        for p in line.points where field.waterLevel(at: p) != nil {
            if crossings.allSatisfy({ simd_distance($0, p) > 0.005 }) {
                crossings.append(p)
            }
        }
    }
    channel.roadCrossings = crossings.count
    channel.minObjectClearance = clearance == .greatestFiniteMagnitude
        ? 0 : clearance * RiverChannel.metresPerUnit

    print(channel.summary)
    for reach in network.reaches.prefix(8) where reach.samples.count > 10 {
        let sample = reach.samples[reach.samples.count / 2]
        let ground = terrain.interpolatedHeight(x: sample.position.x,
                                                z: sample.position.y)
        print(String(format: "sample %+.4f,%+.4f ground %.5f water %.5f width %.1f m",
                     sample.position.x, sample.position.y, ground,
                     field.waterLevel(at: sample.position) ?? RiverGraph.waterLevel(sample),
                     RiverChannel.halfWidth(sample) * 2
                        * RiverChannel.metresPerUnit))
    }
    var reported = 0
    for (path, list) in geometry.buildings {
        for instance in list where reported < 6 {
            let p = instance.model.columns.3
            if let water = field.waterLevel(at: SIMD2(p.x, p.z)),
               p.y < water + 0.000002 {
                print(String(format: "  wet building %@ at %+.4f,%+.4f ground %.5f water %.5f",
                             path as NSString, p.x, p.z, p.y, water))
                reported += 1
            }
        }
    }
    for p in crossings.prefix(6) {
        print(String(format: "crossing %+.4f, %+.4f", p.x, p.y))
    }
    let placementFailures = RiverPlacement.violations(geometry,field:field)
    print("submitted static placement footprint violations \(placementFailures): \(placementFailures == 0 ? "PASS" : "FAIL")")
    let meshResult = RiverMeshValidation.run(terrain, network: network.reaches, field: field)
    print(meshResult.summary)
    let endpointsPass = RiverEndpointValidation.run(terrain, network: network.reaches, field: field)
    if !network.diagnostics.passes || !channel.passes || !meshResult.passes || !endpointsPass || placementFailures > 0 {
        exit(1)
    }

case "riverdebug":
    guard arguments.count >= 3 else { usage() }
    let seed = arguments.count >= 4 ? UInt64(arguments[3]) ?? 1 : 1
    let terrain = WorldGen.generate(seed: seed)
    let network = RiverNetwork.build(terrain).reaches
    let field = RiverChannel.Field(terrain: terrain, network: network)
    do {
        try RiverDebugImage.write(terrain: terrain, network: network, field: field,
                                  directory: URL(fileURLWithPath: arguments[2]))
    } catch { fail("riverdebug failed — \(error)") }

case "riverroutingfixtures":
    if !RiverRoutingFixtures.run() { exit(1) }

case "rivertrace":
    guard arguments.count >= 3 else { usage() }
    let seed = arguments.count >= 4 ? UInt64(arguments[3]) ?? 1 : 1
    let terrain = WorldGen.generate(seed: seed)
    let result = RiverNetwork.build(terrain)
    let paths: [[String: Any]] = result.reaches.map { reach in
        ["id": reach.id, "upstream": reach.upstream, "downstream": reach.downstream ?? -1,
         "source": reach.isSource, "mouth": reach.isMouth,
         "firstCell": reach.firstCell, "lastCell": reach.lastCell,
         "incomingAreaCells": reach.incomingArea,
         "sourceWidthFactors": reach.samples.map { $0.sourceWidthFactor },
         "drawnRows": reach.samples.map { sample in
             let direction = sample.junctionTangent ?? sample.tangent
             return [sample.position.x,sample.position.y,RiverGraph.channelHalfWidth(sample),direction.x,direction.y,RiverGraph.waterLevel(sample)]
         },
         "samples": reach.samples.map { sample in
             [sample.position.x, sample.position.y, sample.bed, sample.width,
              sample.channelWidth, sample.waterOverride]
         }]
    }
    do {
        let data = try JSONSerialization.data(withJSONObject: paths, options: [.sortedKeys])
        try data.write(to: URL(fileURLWithPath: arguments[2]))
        print(result.diagnostics.summary)
    } catch { fail("rivertrace failed — \(error)") }

case "riverterrainfixtures":
    if !RiverTerrainFixtures.run() { exit(1) }

case "riverfixtures":
    if !RiverReviewView.fixtures() { exit(1) }
    if !ReviewPlaybackCheck.run() { exit(1) }
    if !RiverMeshValidation.fixtures() { exit(1) }
    if !RiverContinuationRegression.run() { exit(1) }

case "plan":
    let year = arguments.count >= 3 ? Float(arguments[2]) ?? 1200 : 1200
    let seed: UInt64 = arguments.count >= 4 ? UInt64(arguments[3]) ?? 1 : 1
    let terrain = WorldGen.generate(seed: seed)
    var simulation = Simulation(seed: seed, terrain: terrain)
    simulation.advance(to: year)
    let resources = ResourceMap(terrain: terrain, seed: seed)
    let style = CityBuilder.Style.forEra(simulation.era)
    let planner = CityBuilder.planner(for: simulation.era)
    print("year \(year), era \(simulation.era.name)")
    for settlement in simulation.settlements where settlement.isAlive {
        let plan = planner.plan(settlement: settlement,
                                resources: resources,
                                terrain: terrain,
                                seed: seed,
                                style: style)
        var histogram: [String: Int] = [:]
        for plot in plan.plots {
            histogram[plot.district.name, default: 0] += 1
        }
        let districts = histogram.sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: " ")
        print(String(format: "  #%d (%+.3f,%+.3f) pop %5.0f  plots %3d  roads %3d  water %2d  wall %2d  %@",
                     settlement.id, settlement.x, settlement.z, settlement.population,
                     plan.plots.count, plan.roads.count,
                     plan.water?.count ?? 0, plan.wall?.count ?? 0,
                     districts as NSString))
        for landmark in plan.landmarks {
            print(String(format: "      %@ at %+.3f,%+.3f scale %.4f",
                         "\(landmark.kind)" as NSString,
                         landmark.center.x, landmark.center.y, landmark.scale))
        }
        if let water = plan.water, let first = water.first, let last = water.last {
            print(String(format: "      water %+.3f,%+.3f -> %+.3f,%+.3f",
                         first.x, first.y, last.x, last.y))
        }
    }
    let ruins = simulation.settlements.filter { !$0.isAlive }
    if !ruins.isEmpty {
        print("ruins:\(ruins.count)")
        for ruin in ruins.prefix(8) {
            print(String(format: "  ruin #%d (%+.3f,%+.3f) abandoned %.0f",
                         ruin.id, ruin.x, ruin.z, ruin.abandoned))
        }
    }

case "determinism":
    let year = arguments.count >= 3 ? Float(arguments[2]) ?? 4200 : 4200
    let seed: UInt64 = arguments.count >= 4 ? UInt64(arguments[3]) ?? 1 : 1
    let terrain = WorldGen.generate(seed: seed)
    var first = Simulation(seed: seed, terrain: terrain)
    first.advance(to: year)
    var second = Simulation(seed: seed, terrain: terrain)
    second.advance(to: year)

    func hash(_ geometry: CityBuilder.Geometry) -> UInt64 {
        var h: UInt64 = 0xCBF2_9CE4_8422_2325
        func mix(_ h: inout UInt64, _ list: [InstanceData]) {
            h = (h ^ UInt64(list.count)) &* 0x0000_0100_0000_01B3
            for instance in list {
                var copy = instance
                withUnsafeBytes(of: &copy) { raw in
                    for byte in raw {
                        h = (h ^ UInt64(byte)) &* 0x0000_0100_0000_01B3
                    }
                }
            }
        }
        mix(&h, geometry.boxes)
        mix(&h, geometry.cones)
        mix(&h, geometry.gables)
        mix(&h, geometry.fields)
        mix(&h, geometry.streetLines.map {
            InstanceData(model: matrix_identity_float4x4,
                         color: SIMD4($0.points.first?.x ?? 0,
                                      $0.points.first?.y ?? 0,
                                      Float($0.points.count), $0.width))
        })
        for patch in geometry.bronzeLayout.patches {
            h = (h ^ UInt64(patch.outline.count)) &* 0x0000_0100_0000_01B3
            for point in patch.outline {
                h = (h ^ UInt64(point.x.bitPattern)) &* 0x0000_0100_0000_01B3
                h = (h ^ UInt64(point.y.bitPattern)) &* 0x0000_0100_0000_01B3
            }
        }
        for key in geometry.buildings.keys.sorted() {
            for byte in key.utf8 { h = (h ^ UInt64(byte)) &* 0x0000_0100_0000_01B3 }
            mix(&h, geometry.buildings[key] ?? [])
        }
        mix(&h, geometry.smoke.map {
            InstanceData(model: matrix_identity_float4x4,
                         color: SIMD4($0.x, $0.y, $0.z, 0))
        })
        return h
    }

    let network = RiverNetwork.build(terrain).reaches
    let field = RiverChannel.Field(terrain: terrain, network: network)
    let placementTerrain = RiverChannel.carvedTerrain(terrain, field: field,
                                                      supportRadius: RiverChannel.terrainSupportRadius(terrain))
    let a = CityBuilder.build(settlements: first.settlements,
                              era: first.era,
                              year: first.year,
                              terrain: placementTerrain,
                              seed: seed,
                              riverField: field)
    let b = CityBuilder.build(settlements: second.settlements,
                              era: second.era,
                              year: second.year,
                              terrain: placementTerrain,
                              seed: seed,
                              riverField: field)
    let ha = hash(a), hb = hash(b)
    print("year \(year), seed \(seed), era \(first.era.name)")
    print("settlements \(first.settlements.count), buildings \(a.buildings.values.reduce(0) { $0 + $1.count })")
    print(String(format: "geometry hash %016llx / %016llx", ha, hb))
    if ha != hb {
        fail("determinism failed — geometry differs between identical runs")
    }
    func surfaceHash(_ mesh: RiverSurface.Geometry) -> UInt64 {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        func mix(_ bits: UInt32) {
            hash = (hash ^ UInt64(bits)) &* 0x0000_0100_0000_01B3
        }
        for vertex in mesh.vertices {
            for value in [vertex.position.x, vertex.position.y, vertex.position.z,
                          vertex.normal.x, vertex.normal.y, vertex.normal.z,
                          vertex.color.x, vertex.color.y, vertex.color.z, vertex.color.w,
                          vertex.uv.x, vertex.uv.y] { mix(value.bitPattern) }
        }
        for index in mesh.indices { mix(index) }
        return hash
    }
    let riverA = surfaceHash(field.mesh)
    let riverB = surfaceHash(RiverSurface.build(terrain, network: RiverNetwork.build(terrain).reaches))
    print(String(format: "river mesh hash %016llx / %016llx", riverA, riverB))
    if riverA != riverB { fail("determinism failed — river mesh differs") }
    let fieldB = RiverChannel.Field(terrain: terrain, network: RiverNetwork.build(terrain).reaches)
    let carvedA = RiverChannel.carvedTerrain(terrain, field: field)
    let carvedB = RiverChannel.carvedTerrain(terrain, field: fieldB)
    let supportedA = RiverChannel.supportedTerrain(carvedA, field: field, radius: RiverChannel.terrainSupportRadius(terrain))
    let supportedB = RiverChannel.supportedTerrain(carvedB, field: fieldB, radius: RiverChannel.terrainSupportRadius(terrain))
    let terrainA = WorldScene.terrainVertices(carvedA, detail: 2, riverField: field, coarseSupport: supportedA)
    let terrainB = WorldScene.terrainVertices(carvedB, detail: 2, riverField: fieldB, coarseSupport: supportedB)
    let indices = WorldScene.terrainIndices(terrain, detail: 2)
    let terrainHashA = surfaceHash(RiverSurface.Geometry(vertices: terrainA, indices: indices, junctions: [], ribbonWidths: []))
    let terrainHashB = surfaceHash(RiverSurface.Geometry(vertices: terrainB, indices: indices, junctions: [], ribbonWidths: []))
    print(String(format: "submitted terrain hash %016llx / %016llx", terrainHashA, terrainHashB))
    if terrainHashA != terrainHashB { fail("determinism failed — submitted terrain differs") }
    print("deterministic: OK")

case "resources":
    let seed = arguments.count >= 3 ? UInt64(arguments[2]) ?? 1 : 1
    let terrain = WorldGen.generate(seed: seed)
    let map = ResourceMap(terrain: terrain, seed: seed)

    var totals = [Float](repeating: 0, count: 8)
    var maximums = [Float](repeating: 0, count: 8)
    var landSamples = 0
    let steps = 96
    for j in 0..<steps {
        for i in 0..<steps {
            let x = Float(i) / Float(steps - 1) * 2 - 1
            let z = Float(j) / Float(steps - 1) * 2 - 1
            guard terrain.heightAt(x: x, z: z) > 0.004 else { continue }
            let r = map.sample(x: x, z: z)
            let values = [r.fertility, r.freshWater, r.timber, r.stone,
                          r.ore, r.coast, r.buildability, r.routeAccess]
            for k in 0..<values.count {
                totals[k] += values[k]
                maximums[k] = max(maximums[k], values[k])
            }
            landSamples += 1
        }
    }

    let names = ["fertility", "water", "timber", "stone",
                 "ore", "coast", "buildable", "route"]
    print("seed \(seed), \(landSamples) land samples")
    for k in 0..<names.count {
        let mean = landSamples > 0 ? totals[k] / Float(landSamples) : 0
        print(String(format: "  %-10@ mean %.2f  max %.2f",
                     names[k] as NSString, mean, maximums[k]))
    }

    // Best site per era on a coarse candidate grid, to check that the same
    // island offers different centres to different eras.
    var candidates: [SIMD2<Float>] = []
    for j in 0..<64 {
        for i in 0..<64 {
            let x = Float(i) / 63 * 2 - 1
            let z = Float(j) / 63 * 2 - 1
            if terrain.heightAt(x: x, z: z) > 0.006 {
                candidates.append(SIMD2(x, z))
            }
        }
    }
    print("best site per era:")
    for era in Era.allCases {
        guard let site = map.bestSite(among: candidates, era: era) else { continue }
        let score = map.sample(site).score(for: era)
        print(String(format: "  %-12@ %+0.3f, %+0.3f  score %.2f",
                     era.name as NSString, site.x, site.y, score))
    }

case "map":
    guard arguments.count >= 3 else { usage() }
    let out = URL(fileURLWithPath: arguments[2])
    let seed = arguments.count >= 4 ? UInt64(arguments[3]) ?? 1 : 1
    do {
        let terrain = WorldGen.generate(seed: seed)
        try MapImage.write(terrain, seed: seed, to: out)
        var landCells = 0, riverCells = 0
        for i in 0..<terrain.height.count {
            if terrain.height[i] > 0 { landCells += 1 }
            if terrain.river[i] > 0 { riverCells += 1 }
        }
        let total = terrain.height.count
        print("wrote \(out.path)")
        print("grid \(terrain.size)x\(terrain.size), max height \(terrain.maxHeight)")
        print("land \(String(format: "%.1f", Double(landCells) / Double(total) * 100))%, river cells \(riverCells)")
    } catch {
        fail("map failed — \(error)")
    }

case "sim":
    guard arguments.count >= 3 else { usage() }
    let out = URL(fileURLWithPath: arguments[2])
    let simYear = arguments.count >= 4 ? Float(arguments[3]) ?? 0 : 0
    let hour = arguments.count >= 5 ? Float(arguments[4]) ?? 10 : 10
    let seed: UInt64 = arguments.count >= 6 ? UInt64(arguments[5]) ?? 1 : 1
    let seconds = arguments.count >= 7 ? Float(arguments[6]) ?? 0 : 0

    do {
        let context = try MetalContext()
        let terrain = WorldGen.generate(seed: seed)
        var simulation = Simulation(seed: seed, terrain: terrain)

        let started = Date()
        simulation.advance(to: simYear)
        let elapsed = Date().timeIntervalSince(started)

        let sceneStarted = Date()
        let renderer = try Renderer(context: context,
                                    terrain: terrain,
                                    colorPixelFormat: .bgra8Unorm_srgb,
                                    depthPixelFormat: .depth32Float)
        renderer.hourOverride = hour
        applySeasonOverride(renderer)
        applyWeatherOverride(renderer)
        applyCameraMode(renderer)
        applyCameraOverride(renderer)
        renderer.updateScene(simulation)

        let sceneBuildMilliseconds = Date().timeIntervalSince(sceneStarted) * 1000
        let env = ProcessInfo.processInfo.environment
        let width = Int(env["EVOLVING_WIDTH"] ?? "") ?? 1600
        let height = Int(env["EVOLVING_HEIGHT"] ?? "") ?? 1000
        let url = try Snapshot.write(renderer: renderer,
                                     width: width, height: height, time: seconds, to: out)

        print(String(format: "  scene build/update %.1f ms", sceneBuildMilliseconds))
        print("wrote \(url.path)")
        print("  year \(Int(simulation.year)) · \(simulation.era.name)")
        print("  population \(Int(simulation.totalPopulation)) in \(simulation.settlements.count) settlements")
        print("  boxes \(renderer.boxBatch.count) · roofs/trees \(renderer.coneBatch.count)")
        print(String(format: "  replay took %.1f ms", elapsed * 1000))
        if let largest = simulation.largestSettlement() {
            print(String(format: "  largest: %@ (%d) at %.4f, %.4f",
                         largest.name, Int(largest.population), largest.x, largest.z))
        }
        if let last = simulation.latestChronicle() {
            print("  latest: year \(Int(last.year)) — \(last.text)")
        }
    } catch {
        fail("sim failed — \(error)")
    }

case "riverlakefixture":
    guard arguments.count >= 3 else { usage() }
    do { try RiverReview.lakeFixture(URL(fileURLWithPath: arguments[2])) }
    catch { fail("river lake fixture failed — \(error)") }

case "riverreviewmatrix":
    guard arguments.count >= 3 else { usage() }
    do { try RiverReview.matrix(URL(fileURLWithPath: arguments[2])) }
    catch { fail("river review matrix failed — \(error)") }

case "rivermaterialcheck":
    guard arguments.count >= 3 else { usage() }
    do { try RiverMaterialCheck.run(URL(fileURLWithPath: arguments[2])) }
    catch { fail("rivermaterialcheck failed — \(error)") }

case "riverreview":
    guard arguments.count >= 4 else { usage() }
    do {
        let record = try RiverReviewView.read(URL(fileURLWithPath: arguments[2]))
        try RiverReview.replay(record, directory: URL(fileURLWithPath: arguments[3]),
                               allPasses: arguments.count >= 5 && arguments[4] == "all",
                               includeIDs: !arguments.contains("--no-ids"),
                               classicalReference: arguments.contains("--classical-reference"))
    } catch { fail("riverreview failed — \(error)") }

case "cameracheck":
    guard arguments.count >= 3 else { usage() }
    do { try CameraCheck.run(directory: URL(fileURLWithPath: arguments[2])) }
    catch { fail("cameracheck failed — \(error)") }

case "cameraautocheck":
    guard arguments.count >= 5, let seed = UInt64(arguments[3]), let year = Float(arguments[4]) else { usage() }
    do {
        try CameraCheck.automatic(directory: URL(fileURLWithPath: arguments[2]), seed: seed, year: year,
                                  render: arguments.contains("--render"))
    } catch { fail("cameraautocheck failed — \(error)") }

case "bridgecheck":
    guard arguments.count >= 5, let seed = UInt64(arguments[3]), let year = Float(arguments[4]) else { usage() }
    do { try BridgeCheck.run(directory: URL(fileURLWithPath: arguments[2]), seed: seed, year: year) }
    catch { fail("bridgecheck failed — \(error)") }

case "bridgefixtures":
    do { try BridgeCheck.fixtures() }
    catch { fail("bridgefixtures failed — \(error)") }

case "farmcheck":
    guard arguments.count >= 5, let seed = UInt64(arguments[3]), let year = Float(arguments[4]) else { usage() }
    do { try FarmCheck.run(directory: URL(fileURLWithPath: arguments[2]), seed: seed, year: year) }
    catch { fail("farmcheck failed — \(error)") }

case "farmfixtures":
    do { try FarmCheck.fixtures() }
    catch { fail("farmfixtures failed — \(error)") }

case "bench":
    let simYear = arguments.count >= 3 ? Float(arguments[2]) ?? 3000 : 3000
    let width = arguments.count >= 4 ? Int(arguments[3]) ?? 6016 : 6016
    let height = arguments.count >= 5 ? Int(arguments[4]) ?? 3384 : 3384
    let frames = arguments.count >= 6 ? Int(arguments[5]) ?? 6 : 6
    let startup = Date()

    do {
        let context = try MetalContext()
        let terrain = WorldGen.generate(seed: 1)
        var simulation = Simulation(seed: 1, terrain: terrain)
        simulation.advance(to: simYear)
        let renderer = try Renderer(context: context,
                                    terrain: terrain,
                                    colorPixelFormat: .bgra8Unorm_srgb,
                                    depthPixelFormat: .depth32Float)
        renderer.hourOverride = 12
        applySeasonOverride(renderer)
        applyWeatherOverride(renderer)
        applyCameraMode(renderer)
        applyCameraOverride(renderer)
        renderer.updateScene(simulation)

        print(String(format: "startup generation/simulation/scene %.1f ms (excluded from frame timing)", Date().timeIntervalSince(startup) * 1000))
        let scale = renderer.renderScale(width: width, height: height)
        let ms = try Snapshot.measure(renderer: renderer,
                                      width: width, height: height,
                                      frames: frames, time: 40)
        print(String(format: "%.2f ms/frame at %dx%d (scene scale %.2f) -> %.1f fps",
                     ms, width, height, scale, 1000.0 / max(ms, 0.001)))
    } catch {
        fail("bench failed — \(error)")
    }

case "snapshot":
    guard arguments.count >= 3 else { usage() }
    let out = URL(fileURLWithPath: arguments[2])
    let width = arguments.count >= 4 ? Int(arguments[3]) ?? 1600 : 1600
    let height = arguments.count >= 5 ? Int(arguments[4]) ?? 1000 : 1000
    let seconds = arguments.count >= 6 ? Float(arguments[5]) ?? 0 : 0
    let hour = arguments.count >= 7 ? Float(arguments[6]) ?? 10 : 10

    do {
        let context = try MetalContext()
        let terrain = WorldGen.generate(seed: 1)
        let renderer = try Renderer(context: context,
                                    terrain: terrain,
                                    colorPixelFormat: .bgra8Unorm_srgb,
                                    depthPixelFormat: .depth32Float)
        renderer.hourOverride = hour
        applySeasonOverride(renderer)
        let url = try Snapshot.write(renderer: renderer,
                                     width: width,
                                     height: height,
                                     time: seconds,
                                     to: out)
        print("wrote \(url.path) (\(width)x\(height), hour \(hour)) on \(context.device.name)")
    } catch {
        fail("snapshot failed — \(error)")
    }

case "checkbundle":
    guard arguments.count >= 3 else { usage() }
    let path = arguments[2]
    let seconds = arguments.count >= 4 ? Double(arguments[3]) ?? 1.5 : 1.5
    let measurePresentation = ProcessInfo.processInfo.environment["EVOLVING_MEASURE_PRESENTATION"] == "1"

    guard let bundle = Bundle(path: path) else {
        fail("not a bundle: \(path)")
    }
    guard bundle.load() else {
        fail("bundle failed to load: \(path)")
    }
    print("loaded bundle: \(bundle.bundleIdentifier ?? "<no id>")")

    guard let principal = bundle.principalClass as? ScreenSaverView.Type else {
        fail("principal class is not a ScreenSaverView: \(String(describing: bundle.principalClass))")
    }
    print("principal class: \(principal)")

    let frame = NSRect(x: 0, y: 0, width: 1280, height: 800)
    guard let view = principal.init(frame: frame, isPreview: false) else {
        fail("principal class failed to initialise")
    }
    print("view created: \(type(of: view))")

    let window = NSWindow(contentRect: frame,
                          styleMask: [.borderless],
                          backing: .buffered,
                          defer: false)
    window.contentView = view
    window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    window.level = .screenSaver
    NSApp.setActivationPolicy(.accessory)
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
    window.orderFrontRegardless()

    view.startAnimation()
    if measurePresentation {
        guard view.responds(to: Selector(("firstFramePresentedTime"))) else {
            fail("the saver does not support Metal presentation timing")
        }
        let deadline = Date().addingTimeInterval(5)
        var presented = 0.0
        while presented == 0, Date() < deadline {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.005))
            presented = (view.value(forKey: "firstFramePresentedTime") as? Double) ?? 0
        }
        guard presented >= launchTime else { fail("Metal did not present a frame within five seconds of starting animation") }
        print(String(format: "first_presented_s=%.6f", presented - launchTime))
    }
    let presentedBefore = measurePresentation ? (view.value(forKey: "presentedFrameCount") as? Int ?? 0) : 0
    let measurementStarted = CACurrentMediaTime()
    let deadline = Date().addingTimeInterval(seconds)
    while Date() < deadline {
        RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05))
    }
    view.stopAnimation()

    let frames = (view.value(forKey: "framesDrawn") as? Int) ?? -1
    window.orderOut(nil)

    print("frames presented in \(seconds)s: \(frames)")
    if measurePresentation {
        let presented = (view.value(forKey: "presentedFrameCount") as? Int ?? 0) - presentedBefore
        let elapsed = CACurrentMediaTime() - measurementStarted
        print(String(format: "Metal presentations=%d elapsed=%.3f fps=%.3f", presented, elapsed, Double(presented) / elapsed))
    }
    if frames <= 0 {
        fail("the saver view did not present any frames")
    }
    guard view.responds(to: Selector(("riverReviewViewData"))),
          let data = view.perform(Selector(("riverReviewViewData")))?.takeUnretainedValue() as? Data,
          let record = try? JSONDecoder().decode(RiverReviewView.self, from: data).validated() else {
        fail("the saver did not export a valid displayed review view")
    }
    print("native displayed review record: seed \(record.seed), year \(record.year), \(record.width)x\(record.height): OK")
    print("OK")

case "hostshot":
    guard arguments.count >= 3 else { usage() }
    let out = URL(fileURLWithPath: arguments[2])
    let seconds = arguments.count >= 4 ? Double(arguments[3]) ?? 2.0 : 2.0

    guard let bundle = Bundle(path: "build/Evolving.saver"), bundle.load() else {
        fail("build the bundle first with Scripts/build.sh")
    }
    guard let principal = bundle.principalClass as? ScreenSaverView.Type,
          let view = principal.init(frame: NSRect(x: 0, y: 0, width: 1280, height: 800),
                                    isPreview: false) else {
        fail("could not create the saver view")
    }

    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 800),
                          styleMask: [.borderless],
                          backing: .buffered,
                          defer: false)
    window.contentView = view
    window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    window.level = .screenSaver
    NSApp.setActivationPolicy(.accessory)
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
    window.orderFrontRegardless()

    view.startAnimation()
    let deadline = Date().addingTimeInterval(seconds)
    while Date() < deadline {
        RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05))
    }
    view.stopAnimation()

    do {
        let url = try HostShot.capture(window: window, to: out)
        print("wrote \(url.path)")
        let frames = (view.value(forKey: "framesDrawn") as? Int) ?? -1
        print(String(format: "frames: %d (%.1f fps)", frames, Double(frames) / seconds))
    } catch {
        window.orderOut(nil)
        fail("hostshot failed — \(error)")
    }
    window.orderOut(nil)

case "sheet":
    guard arguments.count >= 3 else { usage() }
    let out = URL(fileURLWithPath: arguments[2])

    guard let bundle = Bundle(path: "build/Evolving.saver"), bundle.load() else {
        fail("build the bundle first with Scripts/build.sh")
    }
    guard let principal = bundle.principalClass as? ScreenSaverView.Type,
          let view = principal.init(frame: NSRect(x: 0, y: 0, width: 640, height: 400),
                                    isPreview: true) else {
        fail("could not create the saver view")
    }
    guard let sheet = view.configureSheet else {
        fail("the saver did not provide a configure sheet")
    }

    sheet.orderFrontRegardless()
    RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.5))

    do {
        let url = try HostShot.capture(window: sheet, to: out)
        print("wrote \(url.path)")
    } catch {
        sheet.orderOut(nil)
        fail("sheet capture failed — \(error)")
    }
    sheet.orderOut(nil)

default:
    usage()
}
