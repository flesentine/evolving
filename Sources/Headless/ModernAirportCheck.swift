import simd

enum ModernAirportCheck {
    static func run(_ renderer: Renderer, time: Float, expectEmpty: Bool) throws {
        let drawn = renderer.submittedAirfield()
        if expectEmpty {
            guard renderer.airport == nil, renderer.runwayShoulders == nil, drawn.isEmpty else {
                throw SnapshotError.write("MOD-13 stale or unexpected aircraft, terminal or strip")
            }
            print("PASS MOD-13 omitted")
            return
        }
        guard let field = renderer.airport, let fill = renderer.runwayShoulders,
              fill.vertexCount > 0, fill.vertexCount % 6 == 0 else {
            throw SnapshotError.write("MOD-13 missing site or shoulder geometry")
        }
        let m = ModernAirport.m, scene = renderer.scene
        let planned = field.instances(time: time)
        guard drawn.count == planned.count,
              zip(drawn,planned).allSatisfy({ $0.model == $1.model && $0.color == $1.color }),
              !renderer.submittedAirfieldAnimals().contains(where: { field.excludes($0.model) }) else {
            throw SnapshotError.write("MOD-13 replay mismatch or animal on runway")
        }
        // Locate the actual strip and wheels from submitted box dimensions in metres.
        func size(_ item: InstanceData) -> SIMD3<Float> {
            let b = item.model.columns
            return SIMD3(simd_length(b.0),simd_length(b.1),simd_length(b.2)) * m
        }
        guard let strip = drawn.first(where: { abs(size($0).z - 106) < 0.001 }),
              abs(size(strip).x - 12) < 0.001 else { throw SnapshotError.write("MOD-13 missing runway") }
        let top = (strip.model * SIMD4(0,0.5,0,1)).y
        var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        site.solid.insert(FieldSurface.Mask(mesh: scene.streetMesh))
        site.solid.insert(FieldSurface.Mask(mesh: scene.fieldMesh))
        site.solid.insert(FieldSurface.Mask(mesh: scene.railMesh))
        for polygon in [field.outline,field.apron] {
            guard site.clear(polygon,margin:1 / m) else { throw SnapshotError.write("MOD-13 obstructed airfield") }
        }
        let vertices = fill.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        for i in stride(from: 0,to: fill.vertexCount,by: 6) {
            for j in 0..<6 {
                let v = vertices[i+j]
                let h = [0,1,4].contains(j) ? top : site.ground(SIMD2(v.position.x,v.position.z))
                guard abs(v.position.y - h)*m < 0.002, v.normal.y > 0 else {
                    throw SnapshotError.write("MOD-13 shoulder seam or reversed face")
                }
            }
        }
        let wheelIDs = drawn.indices.filter {
            let s = size(drawn[$0])
            return simd_distance(s,SIMD3(0.2,0.42,0.45)) < 0.001 || simd_distance(s,SIMD3(0.19,0.36,0.38)) < 0.001
        }
        let period = ModernAirport.period
        guard wheelIDs.count == 3, field.flight(time:0) == field.flight(time:period) else {
            throw SnapshotError.write("MOD-13 gear or loop discontinuity")
        }
        var previous = field.flight(time:0)
        var peak: Float = 0
        for i in 0...1200 {
            let t = Float(i)*period/1200
            let pose = field.flight(time:t)
            let centre = pose.columns.3
            guard simd_distance(centre,previous.columns.3)*m < 1.1,
                  simd_dot(pose.columns.2,previous.columns.2)*m*m > 0.998 else {
                throw SnapshotError.write("MOD-13 flight discontinuity at \(t)")
            }
            previous = pose
            peak = max(peak,(centre.y - top)*m)
            let items = field.instances(time:t)
            for j in wheelIDs {
                let p = items[j].model * SIMD4<Float>(0,-0.5,0,1)
                let local = simd_inverse(field.frame) * p
                if min(t,period-t) <= 7 {
                    guard abs(p.y-top)*m < 0.002, abs(local.x) < 6, abs(local.z) < 53 else {
                        throw SnapshotError.write("MOD-13 wheel off strip")
                    }
                } else if p.y < site.ground(SIMD2(p.x,p.z)) || (abs(local.z) < 53 && abs(local.x) < 6 && p.y < top) {
                    throw SnapshotError.write("MOD-13 gear collision")
                }
            }
        }
        let p = field.frame.columns.3, f = field.frame.columns.2 * m
        site.solid.insertFootprint(field.outline)
        guard peak > 37, ModernAirport.fit(SIMD2(p.x,p.z), axis:SIMD2(f.x,f.z), site:site, obstacles:site.solid) == nil else {
            throw SnapshotError.write("MOD-13 climb or blocked-strip test failed")
        }
        print("airfield",p.x,p.y,p.z,f.x,f.z)
        print("PASS MOD-13",drawn.count,"instances",fill.vertexCount/3,"shoulder faces",peak,"m climb")
    }
}
