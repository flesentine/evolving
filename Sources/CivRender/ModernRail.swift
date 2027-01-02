import simd

/// A double-ended diesel railcar on a straight local branch. Dimensions are
/// metres except for terrain positions, row heights and submitted transforms.
struct ModernRail {
    typealias Point = SIMD2<Float>
    typealias Row = IndustrialRail.Row
    static let metres = IndustrialRail.metres
    static let maxGrade: Float = 0.035
    static let dwell: Float = 4
    let rows: [Row]
    let stations: [[Point]]
    var boxes: [InstanceData]
    static let animalBounds = RiverPlacement.bounds(Geometry.animal())
    var reservation = FieldSurface.Mask()
    var access: [IndustrialAccess.Link] = []
    var commuter = false
    let track: IndustrialTrain
    var travel: Float { track.distances.last! - 18 }
    var run: Float { max(9, travel / 6) }
    var period: Float { 2 * (run + Self.dwell) }

    static func plan(streets: [CityBuilder.StreetLine], site: BronzeLayout.Site, scene: WorldScene, commuter: Bool = false) -> Self? {
        let paved = FieldSurface.Mask(mesh: scene.streetMesh)
        var reserved = site
        reserved.solid.insert(paved)
        return search(streets, site: reserved, commuter: commuter) { candidate in
            var line = candidate.connect(site: site, scene: scene, paved: paved)
            line.commuter = commuter
            if commuter && line.access.count == 2 { line.boxes += line.stationEquipment() }
            return line.access.count < (commuter ? 2 : 1) ? nil : line
        }
    }

    private func connect(site: BronzeLayout.Site, scene: WorldScene, paved: FieldSurface.Mask) -> Self {
        let metres = Self.metres
        var line = self
        var accessSite = site
        for outline in IndustrialRail.envelopes(line.rows) + line.stations {
            line.reservation.insertFootprint(outline)
        }
        for (i, area) in line.stations.enumerated() {
            let row = line.rows[i == 0 ? 9 : line.rows.count - 10]
            let side = simd_normalize((area[0] + area[2]) / 2 - row.point)
            let step = row.point + side * (3.9 / metres)
            let along = Point(row.side.y,-row.side.x)
            for end: Float in [-1,1] {
                let outward = along * end
                let start = step + outward * (7.4 / metres)
                if let link = IndustrialAccess.link(from: start, outward: outward, rangeMetres: 32,
                    scene: scene, site: accessSite, streets: paved, excluding: IndustrialRail.envelopes(line.rows)) {
                    line.access.append(link)
                    line.reservation.insertFootprint(link.walk.outline)
                    accessSite.solid.insertFootprint(link.walk.outline)
                    break
                }
            }
        }
        return line
    }

    private static func search(_ streets: [CityBuilder.StreetLine], site: BronzeLayout.Site,
                               commuter: Bool, accept: (Self) -> Self?) -> Self? {
        // Search outwards from actual street ends in stable planning order.
        // Bound the work even on saturated islands. Prefer longer runs.
        let passes: [(Float, [Float], Float)] = commuter ? [
            (84,[0],-68), (54,[0],-42), (54,[0],-22), (54,[0],8),
            (54,[-45,45,-90,90],8)
        ] : [
            (128,[0],8), (84,[0],8), (54,[0],8), (54,[-45,45,-90,90],8),
            (54,[0,-30,30,-60,60],19)
        ]
        for (length, angles, setback) in passes {
            // Include streets beyond the earliest settlements on dense islands.
            let limit = commuter ? 1100 : (angles.count == 1 ? 480 : 320)
            for line in streets.prefix(limit) {
                guard let a = line.points.first, let b = line.points.last,
                      simd_distance(a,b) * metres > 8 else { continue }
                let axis = simd_normalize(b - a)
                for sign: Float in [-1,1] {
                    let end = sign > 0 ? b : a
                    for degrees in angles {
                        let angle = degrees * Float.pi / 180
                        let forward = (axis * cos(angle) + Point(-axis.y,axis.x) * sin(angle)) * sign
                        let side = Point(-forward.y,forward.x)
                        for lateral: Float in [0, 10, -10] {
                            let start = end + (forward * setback + side * lateral) / metres
                            let last = start + forward * (length / metres)
                            guard site.dry(start), site.dry(last),
                                  abs(site.ground(last) - site.ground(start)) * metres <= length * maxGrade + 0.7 else { continue }
                            let strip = ModernStreet.rectangle((start + last) / 2, along: forward,
                                                               length: length + 1, width: 6)
                            guard site.clear(strip, margin: 0.35 / metres) else { continue }
                            let path = IndustrialRail.alignment(start: start, forward: forward, length: length, bend: 0)
                            if let candidate = fit(path, site: site), let line = accept(candidate) { return line }
                        }
                    }
                }
            }
        }
        return nil
    }

    static func fit(_ path: [Point], site: BronzeLayout.Site) -> Self? {
        guard path.count >= 55, let base = IndustrialRail.profile(path, site: site) else { return nil }
        // A constant grade keeps both bogies on the rails and platform edges
        // parallel to the coach floor. Lift only as far as the highest ridge.
        let length = simd_distance(path.first!, path.last!)
        let grade = min(maxGrade - 0.00001, max(-maxGrade + 0.00001, (base.last!.height - base[0].height) / length))
        let intercept = base.map { $0.height - simd_distance($0.point,path[0]) * grade }.max()!
        var rows: [Row] = []
        for row in base {
            let h = intercept + simd_distance(row.point,path[0]) * grade
            for offset: Float in [-1.8,-0.9,0,0.9,1.8] {
                let fill = h - site.ground(row.point + row.side * (offset / metres))
                guard fill >= 0, fill <= IndustrialRail.maximumFill else { return nil }
            }
            rows.append(Row(point: row.point, side: row.side, height: h))
        }
        guard let track = IndustrialTrain(rows) else { return nil }
        var boxes: [InstanceData] = []
        var stations: [[Point]] = []
        for i in [9, rows.count - 10] {
            let row = rows[i], along = Point(row.side.y,-row.side.x)
            var found = false
            for side: Float in [1,-1] {
                let centre = row.point - row.side * (3.1 * side / metres)
                let area = ModernStreet.rectangle(centre, along: along, length: 15, width: 3.2)
                guard site.clear(area, margin: 0.35 / metres) else { continue }
                let frame = track.bodyFrame(track.distances[i])
                let supported = (-7...7).allSatisfy { z in
                    [Float(1.5),3.1,4.7].allSatisfy { x in
                        let p = frame * SIMD4(x * side,0,Float(z),1)
                        let drop = (p.y - site.ground(Point(p.x,p.z))) * metres
                        return drop >= -0.2 && drop < 1.5
                    }
                }
                guard supported else { continue }
                stations.append(area)
                boxes += platform(frame, side, site)
                found = true
                break
            }
            if !found { return nil }
        }
        for d in [Float(0.5),track.distances.last! - 0.5] {
            let p = track.rail(d)
            boxes.append(InstanceData(model: translation(p) * rotationY(atan2(rows[0].side.y,-rows[0].side.x))
                * translation(SIMD3(0,0.42 / metres,0)) * scaleMatrix(SIMD3(2.5,0.9,0.4) / metres),
                color: SIMD4(0.68,0.12,0.05,0)))
        }
        return ModernRail(rows: rows, stations: stations, boxes: boxes, track: track)
    }

    private static let ink = SIMD3<Float>(0.055,0.09,0.13)
    private static let teal = SIMD3<Float>(0.035,0.28,0.32)
    private static let ivory = SIMD3<Float>(0.9,0.83,0.65)
    private static let amber = SIMD3<Float>(0.99,0.58,0.05)

    private static func platform(_ frame: simd_float4x4, _ side: Float, _ site: BronzeLayout.Site) -> [InstanceData] {
        var result: [InstanceData] = []
        func box(_ x: Float, _ y: Float, _ z: Float, _ w: Float, _ h: Float, _ d: Float, _ c: SIMD3<Float>) {
            let model = frame * translation(SIMD3(x * side,y,z)) * scaleMatrix(SIMD3(w,h,d))
            result.append(InstanceData(model: model, color: SIMD4(c,0)))
        }
        let stone = SIMD3<Float>(0.42,0.41,0.38)
        box(2.3,-0.42,0,1.6,2.46,15,stone)
        box(3.9,-0.42,0,1.6,2.46,9,stone)
        for end: Float in [-1,1] {
            let foot = frame * SIMD4(3.9 * side,0,7.5 * end,1)
            let rise = 0.81 + (foot.y - site.ground(Point(foot.x,foot.z))) * metres
            let count = max(4, Int(ceil(rise / 0.19)))
            let depth = 3 / Float(count)
            for i in 0..<count {
                let top = 0.81 - rise * Float(i + 1) / Float(count + 1)
                box(3.9,(top - 1.65)/2,end * (4.5 + depth * (Float(i) + 0.5)),
                    1.6,top + 1.65,depth,stone)
            }
            box(3.09,1.31,6 * end,0.07,1,0.07,ink)
            box(3.09,1.84,6 * end,0.08,0.08,2.96,teal)
        }
        box(1.68,0.82,0,0.14,0.025,14.95,amber)
        for z: Float in [-3,0,3] {
            box(4.25,2.2,z,0.14,2.8,0.14,teal)
            box(3.26,3.46,z,2.55,0.16,0.14,teal)
        }
        box(3.24,3.64,0,2.78,0.19,7.45,teal)
        box(3.24,3.78,0,2.68,0.09,7.36,ivory)
        for z: Float in [-1.45,1.45] {
            box(3.82,1.25,z,0.52,0.11,2.3,SIMD3(0.45,0.21,0.08))
            box(4.05,1.52,z,0.1,0.48,2.3,SIMD3(0.45,0.21,0.08))
            for dz: Float in [-0.85,0.85] { box(3.82,1.01,z+dz,0.35,0.42,0.1,ink) }
        }
        return result
    }

    func distance(_ time: Float) -> Float {
        let t = time - floor(time / period) * period
        let f = min(1,max(0,(min(t,period-t) - Self.dwell / 2) / run))
        return 9 + travel * f * f * (3 - 2 * f)
    }

    func sample(_ time: Float) -> (body: [InstanceData], axles: [InstanceData]) {
        let centre = distance(time)
        let frame = track.bodyFrame(centre)
        let radius = IndustrialTrain.wheelRadius
        let axles = [Float(-4.6),-3.2,3.2,4.6].map { dz -> InstanceData in
            let wheel = frame * translation(SIMD3(0,radius,dz)) * rotationX((centre - 9) / radius)
            return InstanceData(model: wheel, color: SIMD4(1,1,1,0), material: SIMD4(9,0,0,0))
        }
        return (commuter ? shuttle(frame, time: time) : diesel(frame), axles)
    }

    private func diesel(_ frame: simd_float4x4) -> [InstanceData] {
        var body: [InstanceData] = []
        func box(_ x: Float, _ y: Float, _ z: Float, _ w: Float, _ h: Float, _ d: Float, _ c: SIMD3<Float>) {
            let model = frame * translation(SIMD3(x,y,z)) * scaleMatrix(SIMD3(w,h,d))
            body.append(InstanceData(model: model, color: SIMD4(c,0)))
        }
        box(0,1.36,0,2.56,1.06,12,Self.teal)
        box(0,2.49,0,2.55,1.2,12,Self.ivory)
        box(0,3.19,0,2.59,0.2,12.08,Self.ink)
        box(0,3.35,0,1.98,0.15,11.72,SIMD3(0.34,0.39,0.4))
        // Roof cooling grille and the underfloor diesel pack.
        box(0,0.62,0,1.65,0.48,4,Self.ink)
        box(0,3.5,-1.3,1.54,0.2,2.6,Self.ink)
        for i in -4...4 {
            box(0,3.615,Float(i)*0.27 - 1.3,1.44,0.05,0.1,SIMD3(0.43,0.49,0.48))
        }
        for s: Float in [-1,1] {
            box(0,1.93,s*6.02,2.54,2.17,0.09,Self.amber)
            for k: Float in [-1,1] {
                box(k*0.58,2.49,s*6.08,1.02,0.81,0.06,Self.ink)
                box(k*0.87,1.46,s*6.09,0.28,0.23,0.08,Self.ivory)
                box(s*1.29,1.97,k*4.18,0.045,2.16,1.16,Self.amber)
                box(s*1.32,2.45,k*4.18,0.035,0.79,0.82,Self.ink)
            }
            for z: Float in [-5.34,-2.8,-1.4,0,1.4,2.8,5.34] {
                box(s*1.28,2.47,z,0.045,0.85,abs(z) > 5 ? 0.81 : 1.21,Self.ink)
            }
        }
        return body
    }
}
