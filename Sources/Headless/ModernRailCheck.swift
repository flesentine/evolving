import simd

enum ModernRailCheck {
    static func run(_ renderer: Renderer, time: Float) throws {
        let scene = renderer.scene, m = ModernRail.metres
        guard let plan = renderer.modernRail, let mesh = scene.railMesh,
              let buffer = mesh.indexBuffer, mesh.vertexCount >= 6 * plan.rows.count,
              plan.stations.count == 2, !plan.access.isEmpty else { throw SnapshotError.write("MOD-11 no submitted branch") }
        let submitted = renderer.submittedModernRail(), expected = plan.sample(time)
        func matches(_ a: [InstanceData], _ b: [InstanceData]) -> Bool {
            a.count == b.count && zip(a,b).allSatisfy { $0.model == $1.model && $0.color == $1.color }
        }
        guard matches(submitted.body,expected.body), matches(submitted.axles,expected.axles),
              matches(submitted.station,plan.boxes) else { throw SnapshotError.write("MOD-11 instance mismatch") }
        let v = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let indices = buffer.contents().assumingMemoryBound(to: UInt32.self)
        let used = Set(UnsafeBufferPointer(start: indices, count: mesh.indexCount))
        var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        site.solid.insert(FieldSurface.Mask(mesh: scene.streetMesh))
        site.solid.insert(FieldSurface.Mask(mesh: scene.fieldMesh))
        guard (IndustrialRail.envelopes(plan.rows) + plan.stations).allSatisfy({
            site.clear($0, margin: 0.35 / m)
        }) else { throw SnapshotError.write("MOD-11 obstructed corridor") }
        let paving = FieldSurface.Mask(mesh: scene.classicalPavingMesh)
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        for link in plan.access {
            guard ClassicalPaving.connected(link.walk, on: [paving,streets]) else {
                throw SnapshotError.write("MOD-11 disconnected station access")
            }
        }
        print("station approaches",plan.access.count)
        var rails: [[SIMD3<Float>]] = [[],[]]
        var grade: Float = 0
        for side in 0...1 {
            for i in plan.rows.indices {
                let j = 2 * ((side + 1) * plan.rows.count + i)
                guard used.contains(UInt32(j)), used.contains(UInt32(j+1)) else {
                    throw SnapshotError.write("MOD-11 unindexed rail")
                }
                let p = (v[j].position + v[j+1].position) / 2
                if let q = rails[side].last {
                    let delta = p - q
                    grade = max(grade,abs(delta.y) / simd_length(SIMD2(delta.x,delta.z)))
                }
                guard p.y > site.ground(SIMD2(p.x,p.z)) else { throw SnapshotError.write("MOD-11 buried rail") }
                let row = plan.rows[i]
                let position = row.point + row.side * ((side == 0 ? -0.9 : 0.9) / m)
                guard simd_distance(p, SIMD3(position.x,row.height + IndustrialRail.railRise,position.y)) * m < 0.001 else {
                    throw SnapshotError.write("MOD-11 rail alignment error")
                }
                rails[side].append(p)
            }
        }
        guard grade <= ModernRail.maxGrade + 0.00002 else { throw SnapshotError.write("MOD-11 excessive grade") }
        var error: Float = 0
        for i in 0...240 {
            let t = plan.period * Float(i) / 240
            let sample = plan.sample(t)
            for axle in sample.axles {
                let centre = NeolithicPeople.xyz(axle.model.columns.3)
                for side in 0...1 {
                    let point = centre + NeolithicPeople.xyz(axle.model.columns.0) * (side == 0 ? 0.9 : -0.9)
                    let a = rails[side].first!, line = rails[side].last! - a
                    let u = simd_dot(point - a,line) / simd_length_squared(line)
                    guard u > 0 && u < 1 else { throw SnapshotError.write("MOD-11 axle beyond track") }
                    let index = min(Int(u * Float(plan.rows.count - 1)),plan.rows.count - 2)
                    let start = rails[side][index], segment = rails[side][index+1] - start
                    let f = min(1,max(0,simd_dot(point-start,segment) / simd_length_squared(segment)))
                    let radial = point - (start + segment * f)
                    error = max(error,abs(simd_length(radial) * m - IndustrialTrain.wheelRadius))
                }
            }
        }
        guard error < 0.002, plan.distance(0) == plan.distance(1.9),
              plan.distance(plan.period/2) == plan.distance(plan.period/2 - 1.9),
              plan.distance(0) == plan.distance(plan.period),
              plan.distance(plan.period/2) - plan.distance(0) > 35 else {
            throw SnapshotError.write("MOD-11 tread or dwell error \(error)")
        }
        site.solid.insertFootprint(IndustrialRail.envelopes(plan.rows)[5])
        guard ModernRail.fit(plan.rows.map(\.point), site: site) == nil else {
            throw SnapshotError.write("MOD-11 blocked track accepted")
        }
        for d in [Float(9),9 + plan.travel / 2,9 + plan.travel] {
            let p = plan.track.rail(d)
            print("camera railway", d,p.x,p.y,p.z)
        }
        for area in plan.stations {
            let p = (area[0] + area[2]) / 2
            print("platform", p.x,p.y)
        }
        print("PASS MOD-11",plan.track.distances.last!,"m grade",grade,"wheel error",error,"m period",plan.period)
    }
}
