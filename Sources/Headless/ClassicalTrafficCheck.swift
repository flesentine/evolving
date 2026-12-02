import Foundation
import simd

enum ClassicalTrafficCheck {
    private static let metres = RiverGraph.metresPerUnit

    private struct Failure: LocalizedError {
        var errorDescription: String?
        init(_ reason: String) { errorDescription = reason }
    }

    static func run(directory: URL, seed: UInt64, year: Float) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let context = try MetalContext(), terrain = WorldGen.generate(seed: seed)
        func makeRenderer() throws -> Renderer {
            try Renderer(context: context, terrain: terrain,
                colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
        }
        let renderer = try makeRenderer()
        var sim = Simulation(seed: seed, terrain: terrain)
        sim.advance(to: year)
        renderer.updateScene(sim)
        let scene = renderer.scene
        let traffic = renderer.classicalTraffic
        let herds = traffic.herds
        let species = Set(herds.map(\.species))
        guard species == [.sheep, .cattle] else { throw Failure("Expected both sheep and cattle at dry town edges") }
        var occupied = FieldSurface.Mask()
        let plants = FieldSurface.Mask(mesh: scene.fieldMesh)
        for route in herds {
            guard !scene.riverField.intersectsFootprint(route.outline),
                  !scene.riverBankFootprint.intersectsFootprint(route.outline),
                  !scene.activityStreets.intersectsFootprint(route.outline),
                  !scene.activityRoads.intersectsFootprint(route.outline),
                  !plants.intersectsFootprint(route.outline), !occupied.intersectsFootprint(route.outline)
            else { throw Failure("Livestock occupy a road, crop, wet footprint, or another animal's route") }
            occupied.insertFootprint(route.outline)
            for step in 0...160 {
                let state = route.placement(at: route.period * Float(step) / 160, in: scene)
                guard NeolithicLivestock.hoovesSupported(state.pose, by: state.instance.model, in: scene) else {
                    throw Failure("A \(route.species.name) hoof leaves terrain support")
                }
            }
        }
        print("PASS \(herds.count) dry sheep and cattle routes, 161 poses each")

        let cart = traffic.cart
        if let cart, let port = renderer.classicalPort {
            let obstacles = renderer.classicalMarket.flatMap(\.items).map(\.outline)
                + renderer.classicalPeople.map(\.clearance)
            var mask = FieldSurface.Mask()
            for outline in obstacles { mask.insertFootprint(outline) }
            let count = Int(ceil(cart.length * metres / 0.037))
            for step in 0...count {
                guard let model = cart.pose(distance: cart.length * Float(step) / Float(count)) else {
                    throw Failure("Missing wheel or ox support on submitted pavement")
                }
                let footprint = ClassicalTraffic.footprint(model)
                guard !scene.riverField.intersectsFootprint(footprint), !mask.intersectsFootprint(footprint),
                      !scene.riverBankFootprint.intersectsFootprint(footprint), !plants.intersectsFootprint(footprint),
                      !occupied.intersectsFootprint(footprint)
                else { throw Failure("Cart leaves the safe footprint between route samples") }
            }
            let end = cart.points.last!
            guard simd_distance(end, port.doorway.a) * metres < 2.6 else {
                throw Failure("Cart never approaches the store")
            }
            var blocked = FieldSurface.Mask()
            let p = port.route.a
            let r: Float = 6 / metres
            blocked.insertFootprint([p + SIMD2(-r, -r), p + SIMD2(r, -r), p + SIMD2(r, r), p + SIMD2(-r, r)])
            guard ClassicalTraffic.cart(at: port, scene: scene, surfaces: [scene.activityStreets, scene.activityRoads, port.deck.mask],
                   fields: plants, reserved: blocked, seed: seed) == nil else {
                throw Failure("A blocked loading apron still receives a cart")
            }
            print("PASS cart, \(count + 1) support/clearance poses through the loading turn and blocked-apron rejection")
        } else {
            print("SUPPRESSED cart, seed \(seed), year \(Int(year)), port \(renderer.classicalPort != nil)")
        }

        let scrub = try makeRenderer()
        var earlier = Simulation(seed: seed, terrain: terrain)
        earlier.advance(to: year - 1)
        scrub.updateScene(earlier)
        earlier.advance(to: year)
        scrub.updateScene(earlier)
        guard herds.map(\.start) == scrub.classicalTraffic.herds.map(\.start),
              herds.map(\.end) == scrub.classicalTraffic.herds.map(\.end),
              herds.map(\.phase) == scrub.classicalTraffic.herds.map(\.phase),
              cart?.points == scrub.classicalTraffic.cart?.points
        else { throw Failure("Traffic placement changes after scrubbing") }

        func capture(name: String, p: SIMD2<Float>, facing: SIMD2<Float>, time: Float,
                     height: Float, distance: Float) throws {
            let side = SIMD2(facing.y, -facing.x)
            let eye = p + (side * distance + facing * (distance * 0.44)) / metres
            let grade = scene.renderedTerrainHeight(at: p)
            let view = RiverReviewView(seed: seed, year: year, hour: 14.2, season: 0.67,
                precipitation: 0, snow: false, animationTime: time,
                eye: [eye.x, max(grade, scene.renderedTerrainHeight(at: eye)) + height / metres, eye.y],
                target: [p.x, grade + 0.6 / metres, p.y], fov: 43, width: 1280, height: 800,
                provenance: "CLA-11 \(name)")
            try view.write(to: directory.appendingPathComponent(name + ".json"))
            for (render, filename) in [(renderer, name), (scrub, name + "-scrub")] {
                NeolithicReference.apply(view, to: render)
                try Snapshot.write(renderer: render, width: view.width, height: view.height,
                    time: time, to: directory.appendingPathComponent(filename + ".png"))
            }
            for pose in NeolithicLivestock.poses {
                let actual = renderer.submittedLivestock(pose).map(\.model)
                let ox = cart?.ox(at: time)
                let pasture = herds.map { $0.placement(at: time, in: scene) }
                let accepted = (pasture + (ox.map { [$0] } ?? [])).filter { $0.pose == pose }.map { $0.instance.model }
                guard actual == accepted, actual == scrub.submittedLivestock(pose).map(\.model) else {
                    throw Failure("Submitted herd poses disagree with the planned terrain support or replay")
                }
            }
            let expected = cart?.pose(at: time).map { [$0] } ?? []
            guard renderer.submittedClassicalCart().map(\.model) == expected,
                  scrub.submittedClassicalCart().map(\.model) == expected
            else { throw Failure("An unapproved cart was submitted or cart replay differs") }
        }
        for route in [herds.first { $0.species == .sheep }!, herds.first { $0.species == .cattle }!] {
            try capture(name: route.species.name, p: route.end, facing: route.direction,
                        time: route.leg + 0.6 - route.phase + 2 * route.period, height: 3.3, distance: 6.4)
        }
        if let cart, let port = renderer.classicalPort {
            let seconds = cart.length * metres / 0.72
            let time = seconds * 0.56 - cart.phase + 2 * (2.45 * seconds + 3.4)
            if let model = cart.pose(at: time) {
                try capture(name: "cart", p: NeolithicPeople.xz(model.columns.3),
                            facing: port.survey.shore.outward, time: time, height: 4.4, distance: 7.7)
            }
        }
        print("PASS exact submitted traffic replay and at most one cart")
    }
}
