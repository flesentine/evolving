import Foundation
import simd

enum IndustrialCartCheck {
    typealias Part = IndustrialCart.Part
    static let metres = IndustrialCart.metres
    struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ message: String) { description = message }
    }

    static func run(directory: URL, seed: UInt64, year: Float) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let terrain = WorldGen.generate(seed: seed)
        let context = try MetalContext()
        func open(scrub: Bool) throws -> Renderer {
            let renderer = try Renderer(context: context, terrain: terrain,
                colorPixelFormat: .bgra8Unorm_srgb, depthPixelFormat: .depth32Float)
            var sim = Simulation(seed: seed, terrain: terrain)
            if scrub {
                sim.advance(to: year - 1)
                renderer.updateScene(sim)
            }
            sim.advance(to: year)
            renderer.updateScene(sim)
            return renderer
        }
        let direct = try open(scrub: false)
        guard let route = direct.industrialCart, let port = direct.industrialWharf else {
            throw Failure("No eligible loop. Wharf present: \(direct.industrialWharf != nil)")
        }
        let scene = direct.scene
        print("IND-10 start \(route.start), side \(route.sign)")
        var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        site.solid.insert(FieldSurface.Mask(mesh: scene.fieldMesh))
        site.solid.insert(FieldSurface.Mask(mesh: scene.railMesh))
        for area in direct.submittedStructureFootprints() { site.solid.insertFootprint(area) }
        for building in direct.submittedBuildings() {
            site.solid.insertFootprint(RiverPlacement.transformed(RiverPlacement.authoredBounds(building.path),
                                                                  by: building.instance.model))
        }
        for worker in direct.industrialPeople { site.solid.insertFootprint(worker.clearance) }
        guard site.clear(route.clearance, margin: 0.35 / metres) else {
            throw Failure("Swept court intersects a submitted obstacle or water")
        }
        site.solid.insertFootprint(port.route.outline)
        guard IndustrialCart.plan(port: port, scene: scene, site: site, seed: seed) == nil else {
            throw Failure("Blocked wharf still admits a cart")
        }
        try sweep(route, scene: scene)
        let replay = try open(scrub: true)
        guard replay.industrialCart == route else { throw Failure("Different route after scrub") }
        let period = IndustrialCart.period
        for (label, seconds) in [("stop", Float(2)), ("travel", 9), ("turn", 19), ("overhead", 26)] {
            let time = period - route.phase + seconds
            let pose = route.pose(route.distance(time))
            let wide = label == "overhead"
            let forward = wide ? route.axis : pose.forward
            let right = SIMD2(forward.y, -forward.x)
            let mid = route.start + (route.axis * (IndustrialCart.straight / 2)
                + right * (route.sign * IndustrialCart.radius)) / metres
            let p = wide ? mid : pose.point + forward * (1.36 / metres)
            let eye = p + (right * (wide ? 4 : 10) + forward * (wide ? 0 : 3.5)) / metres
            let y = IndustrialCart.ground(p, scene)
            let high = max(y, scene.renderedTerrainHeight(at: eye)) + (wide ? 28 : 3.6) / metres
            let view = RiverReviewView(seed: seed, year: year, hour: 14.2, season: 0.67,
                precipitation: 0, snow: false, animationTime: time, eye: [eye.x, high, eye.y],
                target: [p.x, y + 1 / metres, p.y], fov: wide ? 42 : 25,
                width: 1440, height: 900, provenance: "IND-10 \(label)")
            try view.write(to: directory.appendingPathComponent(label + ".json"))
            let expected = IndustrialCart.sample(route, time: time, scene: scene)
            for (renderer, name) in [(direct, label), (replay, label + "-scrub")] {
                NeolithicReference.apply(view, to: renderer)
                try Snapshot.write(renderer: renderer, width: view.width, height: view.height, time: time,
                                   to: directory.appendingPathComponent(name + ".png"))
                for part in Part.allCases {
                    let actual = renderer.submittedDray(part)
                    guard !actual.isEmpty, actual.map(\.model) == expected[part]?.map(\.model) else {
                        throw Failure("Submitted \(part) mismatch at \(name)")
                    }
                }
            }
        }
        print("PASS IND-10 submitted direct/scrub replay, dry route and blocked wharf suppression")
    }

    static func sweep(_ route: IndustrialCart.Route, scene: WorldScene) throws {
        let origin = route.clearance[0]
        let along = route.clearance[1] - origin
        let across = route.clearance[3] - origin
        let start = IndustrialCart.period - route.phase
        let meshes = Dictionary(uniqueKeysWithValues: Part.allCases.map { part in
            (part, Array(Set(RiverPlacement.authoredVertices(part.path).map(\.position))))
        })
        var maxGap: Float = 0
        var moved = false
        let parked = IndustrialCart.sample(route, time: start + 1, scene: scene)
        for i in 0...440 {
            let time = start + Float(i) / 10
            let frame = IndustrialCart.sample(route, time: time, scene: scene)
            var grounded = 0
            for part in Part.allCases {
                guard let models = frame[part], let mesh = meshes[part], !mesh.isEmpty else {
                    throw Failure("Missing \(part)")
                }
                if (1..<40).contains(i), models.map(\.model) != parked[part]?.map(\.model) {
                    throw Failure("Motion during stop")
                }
                if part == .wheel, models[0].model.columns.1 != parked[part]![0].model.columns.1 { moved = true }
                for item in models {
                    for v in mesh {
                        let delta = NeolithicPeople.xz(item.model * SIMD4(v, 1)) - origin
                        let u = simd_dot(delta, along) / simd_length_squared(along)
                        let w = simd_dot(delta, across) / simd_length_squared(across)
                        guard (0...1).contains(u), (0...1).contains(w) else {
                            throw Failure("\(part) left reserved area at \(i)")
                        }
                    }
                    let p = NeolithicPeople.xz(item.model.columns.3)
                    let gap = (item.model.columns.3.y - IndustrialCart.ground(p, scene)) * metres
                    if part == .wheel {
                        var lowest: Float = .infinity
                        for v in mesh where v.y * v.y + v.z * v.z > 0.48 * 0.48 {
                            let rim = item.model * SIMD4(v, 1)
                            guard rim.y < item.model.columns.3.y - 0.39 / metres else { continue }
                            let ground = IndustrialCart.ground(NeolithicPeople.xz(rim), scene)
                            lowest = min(lowest, (rim.y - ground) * metres)
                        }
                        maxGap = max(maxGap, abs(lowest))
                    }
                    if part == .hoof, abs(gap) < 0.002 { grounded += 1 }
                }
            }
            guard grounded >= 2, i > 39 || grounded == 4 else { throw Failure("Hoof contact at \(i)") }
        }
        guard moved, maxGap < 0.035 else { throw Failure("Wheel motion or contact error \(maxGap) m") }
        print("PASS 441 poses including stop and both turns, max rim contact error \(maxGap) m")
    }
}
