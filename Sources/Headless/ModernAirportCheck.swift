import simd

enum ModernAirportCheck {
    static func run(_ renderer: Renderer, time: Float, expectEmpty: Bool, information: Bool = false) throws {
        let ticket = information ? "INF-13" : "MOD-13"
        let drawn = renderer.submittedAirfield()
        if expectEmpty {
            guard renderer.airport == nil, renderer.runwayShoulders == nil, drawn.isEmpty else {
                throw SnapshotError.write("\(ticket) stale or unexpected aircraft, terminal or strip")
            }
            print("PASS \(ticket) omitted")
            return
        }
        guard let field = renderer.airport, let fill = renderer.runwayShoulders,
              fill.vertexCount > 0, fill.vertexCount % 6 == 0 else {
            throw SnapshotError.write("\(ticket) missing site or shoulder geometry")
        }
        let m = ModernAirport.m, scene = renderer.scene
        func instances(_ t: Float) -> [InstanceData] {
            information ? field.informationInstances(time: t) : field.instances(time: t)
        }
        let planned = instances(time)
        guard drawn.count == planned.count,
              zip(drawn,planned).allSatisfy({ $0.model == $1.model && $0.color == $1.color }),
              !renderer.submittedAirfieldAnimals().contains(where: { field.excludes($0.model) }) else {
            throw SnapshotError.write("\(ticket) replay mismatch or animal on runway")
        }
        // Locate the actual strip and wheels from submitted box dimensions in metres.
        func size(_ item: InstanceData) -> SIMD3<Float> {
            let b = item.model.columns
            return SIMD3(simd_length(b.0),simd_length(b.1),simd_length(b.2)) * m
        }
        guard let strip = drawn.first(where: { abs(size($0).z - 106) < 0.001 }),
              abs(size(strip).x - 12) < 0.001 else { throw SnapshotError.write("\(ticket) missing runway") }
        let top = (strip.model * SIMD4(0,0.5,0,1)).y
        var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        site.solid.insert(FieldSurface.Mask(mesh: scene.streetMesh))
        site.solid.insert(FieldSurface.Mask(mesh: scene.fieldMesh))
        site.solid.insert(FieldSurface.Mask(mesh: scene.railMesh))
        for polygon in [field.outline,field.apron] {
            guard site.clear(polygon,margin:1 / m) else { throw SnapshotError.write("\(ticket) obstructed airfield") }
        }
        let vertices = fill.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        for i in stride(from: 0,to: fill.vertexCount,by: 6) {
            for j in 0..<6 {
                let v = vertices[i+j]
                let h = [0,1,4].contains(j) ? top : site.ground(SIMD2(v.position.x,v.position.z))
                guard abs(v.position.y - h)*m < 0.002, v.normal.y > 0 else {
                    throw SnapshotError.write("\(ticket) shoulder seam or reversed face")
                }
            }
        }
        let wheelIDs = drawn.indices.filter {
            let s = size(drawn[$0])
            return simd_distance(s,SIMD3(0.2,0.42,0.45)) < 0.001 || simd_distance(s,SIMD3(0.19,0.36,0.38)) < 0.001
        }
        var towers = FieldSurface.Mask()
        if information {
            // Fields, rail and paving occupy the ground, not 35 m of airspace.
            // Retain those masks in site for the runway and low flight checks.
            var buildings = FieldSurface.Mask()
            for (path, building) in renderer.submittedBuildings() {
                let area = RiverPlacement.transformed(RiverPlacement.authoredBounds(path), by: building.model)
                buildings.insertFootprint(area)
                if path.contains("information-tower-") { towers.insertFootprint(area) }
            }
            // Reject a tower in the middle of the banked turn, above the
            // ordinary low-altitude obstacle test. Reuse the actual field.
            let turn = field.flight(time:14.5 + ModernAirport.radius * .pi/32).columns.3
            let centre = SIMD2(turn.x,turn.z)
            var blocked = towers
            blocked.insertFootprint(ModernStreet.rectangle(centre, along:SIMD2(1,0), length:3, width:3))
            guard field.safe(site, obstacles: buildings, towers: towers) else {
                throw SnapshotError.write("INF-13 obstructed approach or circuit")
            }
            guard !field.safe(site, obstacles: buildings, towers: blocked) else {
                throw SnapshotError.write("INF-13 accepted a tower in a turn")
            }
            let start = instances(0), end = instances(ModernAirport.period)
            guard start.count == end.count, zip(start,end).allSatisfy({ $0.model == $1.model }) else {
                throw SnapshotError.write("INF-13 circuit replay failed")
            }
            let lights = drawn.filter { $0.color.w > 0 && abs(size($0).z - 0.22) < 0.001 }
            let terminal = drawn.first { simd_distance(size($0),SIMD3(5.5,0.8,17.8)) < 0.002 }
            guard lights.count == 26, let terminal,
                  abs((terminal.model * SIMD4(0,-0.5,0,1)).y - top)*m < 0.002 else {
                throw SnapshotError.write("INF-13 missing edge lighting or unsupported terminal")
            }
        }
        let period = ModernAirport.period
        guard wheelIDs.count == 3, field.flight(time:0) == field.flight(time:period) else {
            throw SnapshotError.write("\(ticket) gear or loop discontinuity")
        }
        var previous = field.flight(time:0)
        var peak: Float = 0
        for i in 0...1200 {
            let t = Float(i)*period/1200
            let pose = field.flight(time:t)
            let centre = pose.columns.3
            guard simd_distance(centre,previous.columns.3)*m < 1.1,
                  simd_dot(pose.columns.2,previous.columns.2)*m*m > 0.998 else {
                throw SnapshotError.write("\(ticket) flight discontinuity at \(t)")
            }
            if information {
                let p = SIMD2(centre.x,centre.z)
                let sweep = ModernStreet.rectangle(p, along: SIMD2(1,0), length:14, width:14)
                guard !towers.intersectsFootprint(sweep) else {
                    throw SnapshotError.write("INF-13 tower inside flight path")
                }
                for side: Float in [-1,1] {
                    let tip = pose * SIMD4(side*5.4,2.13,0.2,1)
                    guard tip.y > site.ground(SIMD2(tip.x,tip.z)) else {
                        throw SnapshotError.write("INF-13 wing collision")
                    }
                }
            }
            previous = pose
            peak = max(peak,(centre.y - top)*m)
            let items = instances(t)
            for j in wheelIDs {
                let p = items[j].model * SIMD4<Float>(0,-0.5,0,1)
                let local = simd_inverse(field.frame) * p
                if min(t,period-t) <= 7 {
                    guard abs(p.y-top)*m < 0.002, abs(local.x) < 6, abs(local.z) < 53 else {
                        throw SnapshotError.write("\(ticket) wheel off strip")
                    }
                } else if p.y < site.ground(SIMD2(p.x,p.z)) || (abs(local.z) < 53 && abs(local.x) < 6 && p.y < top) {
                    throw SnapshotError.write("\(ticket) gear collision")
                }
            }
        }
        let p = field.frame.columns.3, f = field.frame.columns.2 * m
        site.solid.insertFootprint(field.outline)
        guard peak > 37, ModernAirport.fit(SIMD2(p.x,p.z), axis:SIMD2(f.x,f.z), site:site, obstacles:site.solid) == nil else {
            throw SnapshotError.write("\(ticket) climb or blocked-strip test failed")
        }
        print("airfield",p.x,p.y,p.z,f.x,f.z)
        print("PASS \(ticket)",drawn.count,"instances",fill.vertexCount/3,"shoulder faces",peak,"m climb")
    }
}
