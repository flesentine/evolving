import simd

enum ModernPortCheck {
    static func checkOmitted(_ renderer: Renderer) throws {
        let actual = renderer.submittedModernPort()
        guard renderer.modernPort == nil, actual.hull == nil, actual.parts.isEmpty,
              renderer.scene.classicalLandingMesh == nil else {
            throw SnapshotError.write("MOD-12 unexpected landing, crane or vessel")
        }
        print("PASS MOD-12 omitted")
    }

    static func run(_ renderer: Renderer, time: Float) throws {
        guard let line = renderer.modernPort else { throw SnapshotError.write("MOD-12 no eligible site") }
        let p = line.port, scene = renderer.scene, s = p.survey
        let actual = renderer.submittedModernPort(), sample = line.sample(time)
        let wharf = renderer.submittedWaterfront(p)
        guard wharf.boxes.count == p.boxes.count, wharf.roof != nil,
              actual.hull?.model == sample.hull.model, actual.parts.count == sample.parts.count,
              zip(actual.parts,sample.parts).allSatisfy({ $0.model == $1.model && $0.color == $1.color })
        else { throw SnapshotError.write("MOD-12 submitted port mismatch") }
        struct Edge: Hashable {
            let a, b: SIMD3<Float>
        }
        var edges: [Edge: Int] = [:]
        for i in stride(from: 0, to: actual.vertices.count, by: 3) {
            let face = (0..<3).map { actual.vertices[i+$0].position }
            for j in 0..<3 {
                edges[Edge(a:face[j],b:face[(j+1)%3]),default:0] += 1
            }
        }
        guard !edges.isEmpty, edges.allSatisfy({ edge, count in
            count == 1 && edges[Edge(a:edge.b,b:edge.a)] == 1
        }) else { throw SnapshotError.write("MOD-12 open hull or inconsistent winding") }
        let bounds = RiverPlacement.bounds(actual.vertices)
        let m = ModernPort.m
        // Reversing the approach into the dry apron must reject shipping.
        let blocked = ClassicalWaterfront.Survey(shore: s.shore, root: s.root,
                                                 tip: s.root - s.shore.outward * (2 / m), deck: s.deck)
        guard !ModernPort.navigable(blocked, scene: scene) else {
            throw SnapshotError.write("MOD-12 accepted grounded vessel")
        }
        let deck = FieldSurface.Mask(mesh: scene.classicalLandingMesh)
        let paved = [FieldSurface.Mask(mesh: scene.classicalPavingMesh),FieldSurface.Mask(mesh: scene.streetMesh),scene.activityRoads]
        guard ClassicalPaving.connected(p.route, on: paved), ClassicalPaving.connected(p.doorway, on: paved),
              p.store.allSatisfy({ scene.renderedTerrainHeight(at: $0) > RiverGraph.seaLevel }),
              !scene.riverField.intersectsFootprint(p.route.outline, margin: 0.45 / m)
        else { throw SnapshotError.write("MOD-12 disconnected warehouse") }
        var minimum = Float.infinity
        let water = RiverGraph.seaLevel
        for i in 0...480 {
            let a = line.sample(Float(i) / 10)
            let corners = RiverPlacement.transformed(bounds,by: a.hull.model)
            guard !scene.riverField.intersectsFootprint(corners, margin: 1 / m),
                  !scene.riverBankFootprint.intersectsFootprint(corners),
                  !deck.intersectsFootprint(corners) else { throw SnapshotError.write("MOD-12 berth intrusion") }
            for point in BronzeHome.foundationSamples(corners) {
                minimum = min(minimum,(water - scene.renderedTerrainHeight(at: point)) * m - ModernPort.draft)
            }
            let cargo = a.cargo
            let held = abs(a.hook.y - cargo.y - 1.47) < 0.001 && abs(a.hook.z - cargo.z) < 0.001
            let aboard = abs(cargo.z - a.travel - 3.3) < 0.001 && abs(cargo.y - ModernPort.cargoFloor) < 0.001
            guard held || aboard, a.travel == 0 || aboard,
                  cargo.z > 0 || cargo.y >= line.deck - 0.001 else {
                throw SnapshotError.write("MOD-12 cargo support at tick \(i)")
            }
        }
        let foot = s.tip - s.shore.outward * (0.92 / m)
        guard let h = deck.height(at: foot), abs(h - s.deck) * m < 0.002, minimum >= 0.25,
              line.sample(0).hull.model == line.sample(48).hull.model,
              line.sample(24).travel == ModernPort.run else {
            throw SnapshotError.write("MOD-12 bad deck, under-keel clearance or cycle")
        }
        print("camera port",s.tip.x,s.tip.y,s.shore.outward.x,s.shore.outward.y,line.deck)
        print("PASS MOD-12 town",s.shore.town,"clearance",minimum,"m instances",actual.parts.count)
    }
}
