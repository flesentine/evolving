import Foundation
import simd

enum RenaissanceMillCheck {
    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    static func run(directory: URL, seed: UInt64, year: Float) throws {
        guard RenaissanceMill.years.contains(year) else { throw Failure("Select year 5950 to 6199") }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let terrain = WorldGen.generate(seed: seed)
        let context = try MetalContext()
        var simulation = Simulation(seed: seed, terrain: terrain)
        let renderer = try Renderer(context: context, terrain: terrain,
            colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        simulation.advance(to: year)
        renderer.updateScene(simulation)
        guard let mill = renderer.renaissanceMill, let yardMesh = renderer.scene.yardMesh else {
            throw Failure("No working mill for seed \(seed) at year \(year)")
        }
        let scene = renderer.scene
        let metres = RiverGraph.metresPerUnit
        let yard = FieldSurface.Mask(mesh: yardMesh)
        guard yard.coversFootprint(mill.yard),
              [mill.building, mill.yard].allSatisfy({ area in
                  !scene.riverField.intersectsFootprint(area) && !scene.riverBankFootprint.intersectsFootprint(area)
                      && !scene.activityRoads.intersectsFootprint(area)
              }) else { throw Failure("The working yard or building conflicts with the bank or road") }

        guard mill.bearings.count == 2, mill.bearings.allSatisfy({ part in
            let footprint = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: part.model)
            let base = part.model.columns.3.y - part.model.columns.1.y * 0.5
            let crown = part.model.columns.3.y + part.model.columns.1.y * 0.5
            return !scene.riverField.intersectsFootprint(footprint)
                && !scene.activityRoads.intersectsFootprint(footprint)
                && BronzeHome.foundationSamples(footprint).allSatisfy { location in
                    let grade = scene.renderedTerrainHeight(at: location)
                    return base < grade && grade < crown
                }
        }) else { throw Failure("The axle bearing is wet, unsupported or buried") }

        let wheel = Geometry.waterwheel().map(\.position)
        for step in 0..<32 {
            let angle = Float(step) * .pi / 16
            let model = mill.wheelBase * rotationX(angle)
            var immersed = false
            for v in wheel {
                let w = model * SIMD4(v, 1)
                let p = SIMD2(w.x, w.z)
                guard w.y >= scene.renderedTerrainHeight(at: p) + 0.025 / metres else {
                    throw Failure("The rotating wheel hits the submitted terrain")
                }
                if let water = scene.riverField.waterLevel(at: p), w.y < water - 0.03 / metres {
                    immersed = true
                }
            }
            guard immersed else { throw Failure("The wheel loses contact with the river during rotation") }
        }

        var blocked = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        blocked.solid.insertFootprint([SIMD2(-1, -1), SIMD2(1, -1), SIMD2(1, 1), SIMD2(-1, 1)])
        guard RenaissanceMill.place(year: year, scene: scene, site: blocked, towns: simulation.settlements) == nil
        else { throw Failure("An obstructed site accepted a mill") }
        let empty = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        for outside: Float in [5949, 6200] {
            guard RenaissanceMill.place(year: outside, scene: scene, site: empty, towns: simulation.settlements) == nil
            else { throw Failure("The mill appeared outside its era window") }
        }

        let replay = try Renderer(context: context, terrain: terrain,
            colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        var earlier = Simulation(seed: seed, terrain: terrain)
        earlier.advance(to: year - 1)
        replay.updateScene(earlier)
        replay.updateScene(simulation)
        guard replay.renaissanceMill?.wheelBase == mill.wheelBase,
              replay.renaissanceMill?.yard == mill.yard,
              replay.renaissanceMill?.boxes.map(\.model) == mill.boxes.map(\.model) else { throw Failure("Mill moved on scrub") }

        var submitted = CityBuilder.Geometry()
        _ = renderer.readSubmittedStaticInstances(into: &submitted)
        guard mill.boxes.allSatisfy({ part in submitted.boxes.contains { $0.model == part.model } }),
              submitted.gables.contains(where: { $0.model == mill.roof.model })
        else { throw Failure("The millhouse did not reach the draw buffers") }
        let centre = NeolithicPeople.xz(mill.wheelBase.columns.3)
        let bank = simd_normalize(NeolithicPeople.xz(mill.wheelBase.columns.0))
        let along = SIMD2(-bank.y, bank.x)
        let eye = centre + (along * 12 - bank * 10) / metres
        let target = (centre + (mill.yard[0] + mill.yard[2]) * 0.5) * 0.5
        var previous: simd_float4x4?
        let yardCentre = (mill.yard[0] + mill.yard[2]) * 0.5
        let yardEye = yardCentre + (bank * 9 + along * 10) / metres
        for (name, time, camera, focus): (String, Float, SIMD2<Float>, SIMD2<Float>) in [
            ("mill", 2, eye, target), ("mill-motion", 4, eye, target),
            ("yard", 5, yardEye, yardCentre - bank * (1.7 / metres))
        ] {
            let view = RiverReviewView(seed: seed, year: year, hour: 13.1, season: 0.67, precipitation: 0,
                snow: false, animationTime: time, eye: [camera.x, mill.water + 10 / metres, camera.y],
                target: [focus.x, mill.water + 1.65 / metres, focus.y], fov: 49, width: 1440, height: 900,
                provenance: "REN-11 working mill on reach \(mill.reach)")
            try view.write(to: directory.appendingPathComponent(name + ".json"))
            for (tested, suffix) in [(renderer, ""), (replay, "-scrub")] {
                NeolithicReference.apply(view, to: tested)
                try Snapshot.write(renderer: tested, width: view.width, height: view.height, time: time,
                    to: directory.appendingPathComponent(name + suffix + ".png"))
                guard tested.submittedRenaissanceWheel().map(\.model) == [mill.wheel(at: time).model]
                else { throw Failure("Incorrect submitted wheel or duplicate mills") }
            }
            let pose = mill.wheel(at: time).model
            guard previous != pose else { throw Failure("Wheel rotation did not advance") }
            previous = pose
        }
        print("PASS seed \(seed), year \(Int(year)), reach \(mill.reach): one working mill, blocked site and out-of-era rejection")
        print("PASS dry submitted yard, wheel immersion and clearance, animated draw and scrub parity")
    }
}
