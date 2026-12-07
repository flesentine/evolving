import Foundation
import simd

enum RenaissanceTrafficCheck {
    private static let metres = RiverGraph.metresPerUnit

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    static func run(directory: URL, seed: UInt64, year: Float) throws {
        guard Era.at(year) == .renaissance else { throw Failure("Select a Renaissance year") }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let terrain = WorldGen.generate(seed: seed)
        let context = try MetalContext()
        func open(scrub: Bool) throws -> Renderer {
            let renderer = try Renderer(context: context, terrain: terrain,
                colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
            var simulation = Simulation(seed: seed, terrain: terrain)
            if scrub {
                simulation.advance(to: year - 1)
                renderer.updateScene(simulation)
            }
            simulation.advance(to: year)
            renderer.updateScene(simulation)
            return renderer
        }
        let direct = try open(scrub: false)
        let scene = direct.scene
        let traffic = direct.renaissanceTraffic
        print("REN-07 seed \(seed), year \(Int(year)): port \(direct.renaissancePort != nil), boat \(traffic.boat != nil), cart \(traffic.cart != nil)")
        guard let port = direct.renaissancePort, let boat = traffic.boat, let cart = traffic.cart
        else { throw Failure("Expected a supported boat and cart in the harbour fixture") }

        var geometry = CityBuilder.Geometry()
        _ = direct.readSubmittedStaticInstances(into: &geometry)
        var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        ClassicalPaving.reserve(geometry, in: &site)
        let streets = scene.activityStreets
        guard let lane = cart.swept.first, streets.coversFootprint(lane),
              site.clear(lane, margin: 0.24 / metres), !scene.activityFields.intersectsFootprint(lane)
        else { throw Failure("Submitted loading corridor overlaps an obstacle or leaves pavement") }
        let steps = Int(ceil(cart.length * metres / 0.007))
        for step in 0...steps {
            guard let model = cart.pose(distance: cart.length * Float(step) / Float(steps)),
                  BronzeHome.foundationSamples(ClassicalTraffic.draftFootprint(model)).allSatisfy(streets.covers)
            else { throw Failure("An intermediate cart or draft pose loses pavement support") }
        }
        var closed = FieldSurface.Mask()
        closed.insertFootprint(lane)
        let direction = simd_normalize(cart.points[1] - cart.points[0])
        let sameRun = BronzeLayout.Walk(a: cart.points[0] - direction * (1.24 / metres),
                                        b: cart.points[1] + direction * (2.24 / metres))
        guard MedievalTraffic.loadingCart(lanes: [sameRun], scene: scene, site: site,
                                           reserved: closed, seed: seed) == nil,
              MedievalTraffic.loadingCart(lanes: [], scene: scene, site: site,
                                           reserved: site.solid, seed: seed) == nil
        else { throw Failure("Cart placed despite a closed or missing lane") }
        print("PASS axle, four draft gaits and dry corridor at \(steps + 1) poses; blocked and missing lanes rejected")

        let hull = Geometry.boatHull().map(\.position)
        let side = port.survey.shore.side
        let alongBounds = boat.envelope.map { simd_dot($0 - boat.start, boat.forward) }
        let acrossBounds = boat.envelope.map { simd_dot($0 - boat.start, side) }
        let alongRange = alongBounds.min()!...alongBounds.max()!
        let acrossRange = acrossBounds.min()!...acrossBounds.max()!
        let shore = port.survey.shore.point - boat.forward * (4 / metres)
        let edge = side * (0.8 / metres), span = boat.forward * (0.8 / metres)
        guard let depth = RenaissanceTraffic.shallowestBed(in: boat.envelope, scene: scene),
              depth <= RiverGraph.seaLevel - RenaissanceTraffic.minimumDepth,
              let shallow = RenaissanceTraffic.shallowestBed(in: [shore - span - edge, shore + span - edge,
                  shore + span + edge, shore - span + edge], scene: scene),
              shallow > RiverGraph.seaLevel - RenaissanceTraffic.minimumDepth,
              RenaissanceTraffic.sailingRoute(port: nil, scene: scene, seed: seed) == nil
        else { throw Failure("Full-turn terrain clearance or unsuitable-water fixture failed") }
        for step in 0...480 {
            let model = boat.model(at: boat.period * Float(step) / 480)
            guard hull.allSatisfy({ vertex in
                let offset = NeolithicPeople.xz(model * SIMD4(vertex, 1)) - boat.start
                return alongRange.contains(simd_dot(offset, boat.forward))
                    && acrossRange.contains(simd_dot(offset, side))
            }) else { throw Failure("A hull left the validated turning envelope") }
        }
        print("PASS 481 hull poses inside the fully cleared turning envelope; dry shore and missing berth rejected")

        let replay = try open(scrub: true)
        guard replay.renaissanceTraffic.boat == boat, let replayCart = replay.renaissanceTraffic.cart,
              replayCart.points == cart.points, replayCart.phase == cart.phase, replayCart.swept == cart.swept
        else { throw Failure("Traffic routes differ after scrubbing") }

        func capture(_ label: String, point: SIMD2<Float>, facing: SIMD2<Float>, time: Float, afloat: Bool) throws {
            let side = SIMD2(facing.y, -facing.x)
            let eye = point + (side * (afloat ? 9 : 5.8) + facing * (afloat ? 6 : 2.7)) / metres
            let ground = afloat ? RiverGraph.seaLevel : scene.renderedTerrainHeight(at: point)
            let altitude = max(ground, scene.renderedTerrainHeight(at: eye)) + (afloat ? 6 : 3.0) / metres
            let view = RiverReviewView(seed: seed, year: year, hour: 13.7, season: 0.64, precipitation: 0,
                snow: false, animationTime: time, eye: [eye.x, altitude, eye.y],
                target: [point.x, ground + 0.65 / metres, point.y], fov: 45, width: 1440, height: 900,
                provenance: "REN-07 \(label)")
            try view.write(to: directory.appendingPathComponent(label + ".json"))
            for (renderer, suffix) in [(direct, ""), (replay, "-scrub")] {
                NeolithicReference.apply(view, to: renderer)
                try Snapshot.write(renderer: renderer, width: view.width, height: view.height, time: time,
                    to: directory.appendingPathComponent(label + suffix + ".png"))
                let items = renderer.submittedRenaissanceTraffic()
                guard items.hulls.map(\.model) == [boat.model(at: time)],
                      items.sails.map(\.model) == [boat.model(at: time)],
                      items.cart.map(\.model) == cart.pose(at: time).map({ [$0] }),
                      let ox = cart.ox(at: time)
                else { throw Failure("Submitted traffic differs from the planned or replayed poses") }
                let pasture = renderer.renaissanceHerds.map { $0.placement(at: time, in: renderer.scene) }
                let expected = pasture.filter { $0.pose == ox.pose }.map(\.instance.model) + [ox.instance.model]
                guard renderer.submittedLivestock(ox.pose).map(\.model) == expected else {
                    throw Failure("The cart ox and pasture cattle differ from the submitted livestock batch")
                }
            }
        }
        let boatTime = boat.period - boat.phase + 0.85
        let boatModel = boat.model(at: boatTime)
        let boatPoint = (NeolithicPeople.xz(boatModel.columns.3) + port.survey.tip) * 0.5
        try capture("boat", point: boatPoint, facing: boat.forward, time: boatTime, afloat: true)
        let seconds = cart.length * metres / 0.72
        let cartTime = seconds * 3.03 + 3.4 - cart.phase
        guard let pose = cart.pose(at: cartTime) else { throw Failure("Missing review cart pose") }
        let facing = simd_normalize(NeolithicPeople.xz(pose.columns.2))
        try capture("cart", point: NeolithicPeople.xz(pose.columns.3) + facing * (0.65 / metres),
                    facing: facing, time: cartTime, afloat: false)
        print("PASS native boat, cart and ox buffers match direct-open and scrub")
    }
}
