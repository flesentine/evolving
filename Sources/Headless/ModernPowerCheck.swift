import simd

enum ModernPowerCheck {
    static func run(_ renderer: Renderer, expectEmpty: Bool) throws {
        let parts = renderer.submittedPower()
        if expectEmpty {
            guard renderer.powerLine == nil && parts.isEmpty else { throw SnapshotError.write("MOD-15 stale line") }
            print("PASS MOD-15 omitted")
            return
        }
        guard let line = renderer.powerLine, parts.count == line.boxes.count,
              zip(parts,line.boxes).allSatisfy({ $0.model == $1.model && $0.color == $1.color }),
              !renderer.submittedAirfieldAnimals().contains(where: { line.excludes($0.model) })
              else { throw SnapshotError.write("MOD-15 missing line, upload mismatch or animal intrusion") }
        let scene = renderer.scene
        let site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
        let m = ModernPower.m
        guard site.clear(line.corridor,margin:1/m) else { throw SnapshotError.write("MOD-15 blocked corridor") }
        typealias V = SIMD3<Float>
        var feet = [V](), pins = [V](), spans = [(V,V)]()
        var minimum = Float.infinity
        for item in parts {
            let model = item.model
            let width = simd_length(model.columns.0)*m
            func point(_ t: Float) -> V {
                let q = model * SIMD4<Float>(0,0,t,1)
                return V(q.x,q.y,q.z)
            }
            func clearance(_ p: V) -> Float { (p.y-site.ground(SIMD2(p.x,p.z)))*m }
            if abs(width-0.46) < 0.001 {
                guard clearance(point(-0.5)) <= 0, clearance(point(0.5)) > 0 else {
                    throw SnapshotError.write("MOD-15 footing misses terrain")
                }
                feet.append(point(-0.5))
            } else if abs(width-0.22) < 0.001 && abs(simd_length(model.columns.2)*m-0.5) < 0.001 {
                pins.append(point(0.5))
            } else if abs(width-0.075) < 0.001 {
                spans.append((point(-0.5),point(0.5)))
                for i in 0...12 { minimum = min(minimum,clearance(point(Float(i)/12-0.5))-width/2) }
            }
        }
        guard feet.count == 8, pins.count == 12, spans.count == 72, minimum >= 6 else {
            throw SnapshotError.write("MOD-15 invalid footing, insulator or wire count or clearance")
        }
        // Three phases per span, each eight straight sections. Check the two
        // ends against actual insulator tops and all interior joints to 1 mm.
        for i in 0..<9 {
            var previous = pins[i]
            for j in 0..<8 {
                let section = spans[8*i+j]
                guard simd_distance(previous,section.0)*m <= 0.001 else {
                    throw SnapshotError.write("MOD-15 cable gap")
                }
                previous = section.1
            }
            guard simd_distance(previous,pins[i+3])*m <= 0.001 else {
                throw SnapshotError.write("MOD-15 cable misses next pylon")
            }
        }
        let a = (feet[0]+feet[1])/2, b = (feet[6]+feet[7])/2
        print("power",a.x,a.y,a.z,b.x,b.y,b.z)
        print("PASS MOD-15",parts.count,"instances, minimum clearance",minimum,"m")
    }
}
