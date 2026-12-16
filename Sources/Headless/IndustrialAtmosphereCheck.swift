import simd

/// Check the full plumes in the IND-11 saved cameras, outside near-eye culling.
enum IndustrialAtmosphereCheck {
    static func run(_ renderer: Renderer, time: Float, rain: Float) throws {
        let metres = RiverGraph.metresPerUnit
        let smoke = renderer.submittedIndustrialSmoke()
        let buildings = renderer.submittedBuildings()
        let works = renderer.industrialWorks
        let engine = renderer.submittedFreight(.shunter).first
        let count = works.count + (engine == nil ? 0 : 1)
        guard count > 0, smoke.count == count * 16 else {
            throw SnapshotError.write("IND-11 expected \(count * 16) puffs, received \(smoke.count)")
        }
        for i in 0..<count {
            let steam = i == works.count
            let lifetime: Float = steam ? 1.6 : 5
            let origin: (Float) -> SIMD3<Float>
            if steam {
                guard let train = renderer.freight, let engine,
                      train.funnel(at: time) == NeolithicPeople.xyz(engine.model * SIMD4(0, 3.515, 1.83, 1))
                else { throw SnapshotError.write("IND-11 detached funnel") }
                origin = { train.funnel(at: time - $0) }
            } else {
                let path = works[i].kind.path
                guard let model = buildings.first(where: { $0.path == path })?.instance.model,
                      let mesh = renderer.scene.buildingMeshes.first(where: { $0.path == path })?.mesh
                else { throw SnapshotError.write("IND-11 missing \(path)") }
                // Measure the top face of the actual submitted stack in local metres.
                let buffer = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
                let points = UnsafeBufferPointer(start: buffer, count: mesh.vertexCount).map(\.position)
                guard let top = points.map(\.y).max() else { throw SnapshotError.write("IND-11 empty stack") }
                let cap = points.filter { $0.y == top }
                let centre = (cap.reduce(cap[0], simd_min) + cap.reduce(cap[0], simd_max)) * 0.5
                let stack = NeolithicPeople.xyz(model * SIMD4(centre, 1))
                origin = { _ in stack }
            }
            var ages: [Float] = []
            for puff in smoke[(i * 16)..<((i + 1) * 16)] {
                // Recover age from the uploaded sphere diameter, independently of phase order.
                let radius = puff.model.columns.0.x * metres * 0.5
                let age = (radius - (steam ? 0.22 : 0.4)) / 0.38
                let delta = (NeolithicPeople.xyz(puff.model.columns.3) - origin(age)) * metres
                let drift = age * age / lifetime * (1 + rain)
                let expected = SIMD3(drift, age * (1.65 - 0.55 * rain), drift * 0.4)
                let alpha = puff.color.w
                guard age >= -0.0001, age < lifetime, simd_distance(delta, expected) < 0.002,
                      alpha >= 0, alpha <= 0.23 * (1 - rain * 0.45) else {
                    throw SnapshotError.write("IND-11 plume \(i) age \(age)s offset \(delta)m expected \(expected)m alpha \(alpha)")
                }
                ages.append(age)
            }
            ages.sort()
            guard ages[0] < lifetime / 16 + 0.0001,
                  zip(ages, ages.dropFirst()).allSatisfy({ abs($1 - $0 - lifetime / 16) < 0.0001 }),
                  smoke[(i * 16)..<((i + 1) * 16)].contains(where: { $0.color.w > 0.05 }) else {
                throw SnapshotError.write("IND-11 missing emission or invisible plume \(i)")
            }
        }
        print("PASS IND-11 \(smoke.count) submitted puffs, \(works.count) stacks, train \(engine != nil), rain \(rain)")
    }
}
