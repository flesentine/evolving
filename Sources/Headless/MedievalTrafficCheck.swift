import Foundation
import simd

enum MedievalTrafficCheck {
    private static let metres = RiverGraph.metresPerUnit

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    static func run(directory: URL, seed: UInt64, year: Float) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let terrain = WorldGen.generate(seed: seed)
        let context = try MetalContext()
        func open(scrub: Bool) throws -> Renderer {
            let renderer = try Renderer(context: context, terrain: terrain, colorPixelFormat: .bgra8Unorm_srgb,
                                        depthPixelFormat: .depth32Float)
            var simulation = Simulation(seed: seed, terrain: terrain)
            if scrub {
                simulation.advance(to: year - 1)
                renderer.updateScene(simulation)
            }
            simulation.advance(to: year)
            renderer.updateScene(simulation)
            return renderer
        }
        let direct = try open(scrub: false), scrub = try open(scrub: true)
        let scene = direct.scene
        let traffic = direct.medievalTraffic, replay = scrub.medievalTraffic
        guard traffic.herds.map(\.start) == replay.herds.map(\.start),
              traffic.herds.map(\.end) == replay.herds.map(\.end),
              traffic.herds.map(\.species) == replay.herds.map(\.species),
              traffic.herds.map(\.phase) == replay.herds.map(\.phase),
              traffic.herds.map(\.outline) == replay.herds.map(\.outline),
              traffic.cart?.points == replay.cart?.points, traffic.cart?.phase == replay.cart?.phase,
              traffic.cart?.swept == replay.cart?.swept
        else { throw Failure("Traffic changed after scrubbing") }

        var occupied = FieldSurface.Mask()
        for item in direct.medievalProps { occupied.insertFootprint(item.outline) }
        for worker in direct.medievalPeople { occupied.insertFootprint(worker.clearance) }
        for holding in direct.medievalFarms { occupied.insertFootprint(holding.foundation) }
        for gate in direct.medievalGates {
            for piece in gate.boxes + gate.foundations {
                occupied.insertFootprint(RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: piece.model))
            }
        }
        func clear(_ outline: [SIMD2<Float>]) -> Bool {
            !occupied.intersectsFootprint(outline) && !scene.activityFields.intersectsFootprint(outline)
                && !scene.riverField.intersectsFootprint(outline) && !scene.riverBankFootprint.intersectsFootprint(outline)
        }
        for route in traffic.herds {
            guard clear(route.outline), !scene.activityStreets.intersectsFootprint(route.outline),
                  !scene.activityRoads.intersectsFootprint(route.outline)
            else { throw Failure("A \(route.species.name) corridor overlaps a built, planted or wet footprint") }
            occupied.insertFootprint(route.outline)
            for step in 0...240 {
                let placement = route.placement(at: route.period * Float(step) / 240, in: scene)
                guard NeolithicLivestock.hoovesSupported(placement.pose, by: placement.instance.model, in: scene)
                else { throw Failure("A moving \(route.species.name) lost support") }
            }
        }

        guard let cart = traffic.cart else { throw Failure("Expected a fitted cart in seed \(seed), year \(Int(year))") }
        guard cart.swept.count == 1, let corridor = cart.swept.first, clear(corridor),
              scene.activityStreets.coversFootprint(corridor)
        else { throw Failure("The full cart corridor is obstructed or leaves submitted pavement") }
        let count = Int(ceil(cart.length * metres / 0.007))
        for step in 0...count {
            guard let model = cart.pose(distance: cart.length * Float(step) / Float(count))
            else { throw Failure("Cart wheels or draft hooves left the submitted surface") }
            let shape = ClassicalTraffic.draftFootprint(model)
            guard clear(shape), BronzeHome.foundationSamples(shape).allSatisfy(scene.activityStreets.covers)
            else { throw Failure("Cart encroached on an obstacle or left the loading lane") }
        }
        let site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        let lane = BronzeLayout.Walk(a: cart.points[0] - simd_normalize(cart.points[1] - cart.points[0]) * (1.2 / metres),
                                     b: cart.points[1] + simd_normalize(cart.points[1] - cart.points[0]) * (2.2 / metres))
        var closed = FieldSurface.Mask()
        for shape in cart.swept { closed.insertFootprint(shape) }
        guard MedievalTraffic.loadingCart(lanes: [lane], scene: scene, site: site,
                                           reserved: closed, seed: seed) == nil,
              MedievalTraffic.loadingCart(lanes: [], scene: scene, site: site,
                                           reserved: occupied, seed: seed) == nil
        else { throw Failure("Traffic placed a cart on a closed or missing route") }
        print("PASS cart wheels, ox and full clearance at \(count + 1) poses, plus closed and missing lane rejection")

        func capture(_ label: String, point: SIMD2<Float>, facing: SIMD2<Float>, time: Float, cart closeCart: Bool) throws {
            let side = SIMD2(facing.y, -facing.x)
            let eye = point + (side * (closeCart ? 5.4 : 3.8) + facing * 2.75) / metres
            let ground = scene.renderedTerrainHeight(at: point)
            let elevation = max(ground, scene.renderedTerrainHeight(at: eye))
            let view = RiverReviewView(seed: seed, year: year, hour: 13.7, season: 0.64,
                precipitation: 0, snow: false, animationTime: time,
                eye: [eye.x, elevation + 2.6 / metres, eye.y],
                target: [point.x, ground + 0.53 / metres, point.y],
                fov: 40, width: 1280, height: 800, provenance: "MED-11 \(label)")
            try view.write(to: directory.appendingPathComponent(label + ".json"))
            for (renderer, name) in [(direct, label), (scrub, label + "-scrub")] {
                NeolithicReference.apply(view, to: renderer)
                try Snapshot.write(renderer: renderer, width: view.width, height: view.height,
                                   time: time, to: directory.appendingPathComponent(name + ".png"))
            }
            let animals = traffic.herds.map { $0.placement(at: time, in: scene) }
            let ox = cart.ox(at: time)
            let expected = animals + (ox.map { [$0] } ?? [])
            for pose in NeolithicLivestock.poses {
                let positions = expected.filter { $0.pose == pose }.map(\.instance.model)
                guard direct.submittedLivestock(pose).map(\.model) == positions,
                      scrub.submittedLivestock(pose).map(\.model) == positions
                else { throw Failure("Submitted livestock poses differ from the fitted and replayed poses") }
            }
            let model = cart.pose(at: time).map { [$0] } ?? []
            guard direct.submittedMedievalCart().map(\.model) == model,
                  scrub.submittedMedievalCart().map(\.model) == model
            else { throw Failure("Submitted cart pose differed on replay") }
        }

        for species in NeolithicLivestock.Species.allCases {
            guard let route = traffic.herds.first(where: { $0.species == species })
            else { throw Failure("No \(species.name) at a fitted farm in the review world") }
            try capture(species.name, point: route.end, facing: route.direction,
                        time: route.period + route.leg + 0.45 - route.phase, cart: false)
        }
        let seconds = cart.length * metres / 0.72
        let time = (2.45 * seconds + 3.4) + seconds * 0.58 - cart.phase
        guard let model = cart.pose(at: time) else { throw Failure("Missing cart at capture time") }
        let facing = simd_normalize(NeolithicPeople.xz(model.columns.2))
        try capture("cart", point: NeolithicPeople.xz(model.columns.3) + facing * (0.70 / metres),
                    facing: facing, time: time, cart: true)
        print("PASS \(traffic.herds.count) farm routes, 241 poses each, and exact submitted route replay")
    }
}
