import simd

/// A public lookout on dry land. Position vectors are world units. All local
/// dimensions, offsets and furniture coordinates are metres.
struct InformationWaterfront {
    typealias Point = SIMD2<Float>
    static let m = RiverGraph.metresPerUnit
    let shore: ClassicalWaterfront.Shore
    let centre: Point
    let half: Float
    let outline: [Point]
    let walk: BronzeLayout.Walk
    let paving: ClassicalPaving.MeshData
    let deck: Float // metres above sea level
    var boxes = [InstanceData]()
    var feet = [Int]()

    func point(_ x: Float, _ z: Float) -> Point {
        centre + (shore.side * x + shore.outward * z) / Self.m
    }

    static func plan(towns: [Settlement], lines: [CityBuilder.StreetLine], scene: WorldScene,
                     site: BronzeLayout.Site) -> Self? {
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        let runs = lines.compactMap { line -> (Point, Point)? in
            guard let a = line.points.first, let b = line.points.last, simd_distance(a,b) * m > 3 else { return nil }
            return (a,b)
        }
        for town in towns.sorted(by: { $0.id < $1.id }) {
            for shore in ClassicalWaterfront.shores(for: town, scene: scene) {
                let out = shore.outward, side = shore.side
                // Require a real sea view, away from river mouths and narrow inlets.
                guard [-6,0,6].allSatisfy({ x in
                    [8,16,24].allSatisfy { z in
                        let q = shore.point + (out * Float(z) + side * Float(x)) / m
                        return site.ground(q) < RiverGraph.seaLevel &&
                            scene.riverField.originalTerrain.originalTriangleHeight(at: q) < RiverGraph.seaLevel
                    }
                }), !scene.riverField.network.contains(where: {
                    $0.endpoint == .coastalMouth && $0.samples.last.map {
                        simd_distance($0.position, shore.point) * m < 28
                    } == true
                }) else { continue }

                // Keep the closest point on each nearby street. Ties follow
                // submitted street order, never dictionary iteration.
                let targets = runs.compactMap { a,b -> Point? in
                    let d = b-a
                    let inset = 1.2 / (simd_length(d)*m)
                    let f = min(1-inset,max(inset,simd_dot(shore.point-a,d)/simd_length_squared(d)))
                    let p = a + d * f
                    guard simd_distance(p,shore.point) * m < 240,
                          simd_dot(shore.point-p,out) * m > 9 else { return nil }
                    return p
                }.enumerated().sorted {
                    let a = simd_distance_squared($0.element,shore.point)
                    let b = simd_distance_squared($1.element,shore.point)
                    return a == b ? $0.offset < $1.offset : a < b
                }
                guard !targets.isEmpty else { continue }
                for offset: Float in [6,9,12] {
                    let p = shore.point - out * (offset / m)
                    guard site.dry(p), site.ground(p) * m <= 4.5 else { continue }
                    for half: Float in [9,6] {
                        let area = ModernStreet.rectangle(p, along: side, length: 2*half, width: 4)
                        guard !streets.intersectsFootprint(area) else { continue }
                        guard let deck = level(p, shore: shore, half: half, area: area, site: site) else { continue }
                        for target in targets.prefix(16) {
                            let a = target.element
                            let b = p - out * (1.8 / m)
                            guard simd_dot(simd_normalize(b-a),out) > 0.55 else { continue }
                            let walk = BronzeLayout.Walk(a: a, b: b)
                            guard streets.covers(a), site.walkable(walk) else { continue }
                            let mesh = ClassicalPaving.drape([ClassicalPaving.path(walk)], scene: scene, streets: streets)
                            let surface = mesh.mask
                            guard InformationGreen.connected(walk, streets: streets, surface: surface) else { continue }
                            var front = Self(shore: shore, centre: p, half: half, outline: area, walk: walk, paving: mesh, deck: deck)
                            if front.furnish(site, surface) { return front }
                        }
                    }
                }
            }
        }
        return nil
    }

    static func level(_ centre: Point, shore: ClassicalWaterfront.Shore, half: Float,
                      area: [Point], site: BronzeLayout.Site) -> Float? {
        guard site.clear(area, margin: 0.6 / m) else { return nil }
        var high: Float = 0
        var low: Float = .greatestFiniteMagnitude
        for z in stride(from: Float(-2), through: 2, by: 0.5) {
            for x in stride(from: -half, through: half, by: 0.5) {
                let p = centre + (shore.side * x + shore.outward * z) / m
                let h = site.ground(p) * m
                guard site.dry(p), h >= 0.5, h <= 6 else { return nil }
                high = max(high,h)
                low = min(low,h)
            }
        }
        guard high - low < 2.1 else { return nil }
        return high + 0.14
    }

    private mutating func furnish(_ site: BronzeLayout.Site, _ surface: FieldSurface.Mask) -> Bool {
        let m = Self.m
        let frame = translation(SIMD3(centre.x, 0, centre.y))
            * rotationY(atan2(shore.outward.x, shore.outward.y)) * scaleMatrix(SIMD3(repeating: 1/m))
        let steel = SIMD3<Float>(0.055,0.14,0.18)
        let wood = SIMD3<Float>(0.64,0.33,0.15)
        let cream = SIMD3<Float>(0.96,0.92,0.76)
        var parts = [InstanceData](), supports = [Int]()
        func box(_ x: Float, _ y: Float, _ z: Float, _ size: SIMD3<Float>, _ c: SIMD3<Float>,
                 angle: Float = 0, foot: Bool = false, light: Float = 0) {
            let model = frame * translation(SIMD3(x,y,z)) * rotationZ(angle) * scaleMatrix(size)
            if foot { supports.append(parts.count) }
            parts.append(InstanceData(model: model, color: SIMD4(c,light)))
        }
        // Continuous structural slab and individual transverse planks.
        box(0,deck-0.10,0,SIMD3(2*half,0.08,4),steel)
        for i in 0..<Int(half * 8) {
            let x = -half + 0.125 + Float(i)*0.25
            let timber = SIMD3<Float>(0.67,0.48,0.31) * (0.9 + 0.04 * Float(i % 4))
            box(x,deck-0.03,0,SIMD3(0.248,0.06,4),timber)
        }
        for i in 0...Int(half) {
            let x = (half-0.23) * (2 * Float(i) / half - 1)
            for z: Float in [-1.76,1.76] {
                let ground = site.ground(point(x,z))*m
                let top = deck-0.12
                guard top > ground else { return false }
                box(x,(ground+top)/2,z,SIMD3(0.25,top-ground,0.25),steel,foot: true)
            }
        }
        // Start at the landward edge, 20 cm beyond the end of the paving.
        // Follow the path centre as it approaches at an angle. Keep risers
        // below 19 cm and reject approaches too steep for three treads.
        let direction = simd_normalize(walk.a - walk.b)
        let slope = simd_dot(direction, shore.side) / simd_dot(direction, -shore.outward)
        guard abs(slope) <= 0.7 else { return false }
        for k in 0...3 {
            let run = Float(k) * 0.32
            let x = slope * (run + 0.2)
            guard let h = surface.height(at: point(x, -2-run)) else { return false }
            let rise = deck - Float(k)*0.16 - h*m
            if abs(rise) < 0.19 { break }
            guard k < 3, rise > 0 else { return false }
            let top = deck - Float(k+1)*0.16
            let mid = x + slope*0.16
            let base = min(h*m, site.ground(point(mid, -2.16-run))*m)
            box(mid,(base+top)/2,-2.16-run,SIMD3(1.46,top-base,0.32),wood)
        }
        // The seaward railing leaves the centre lane open.
        let count = Int(half)
        let pitch = 2 * (half - 0.25) / Float(count)
        for i in 0...count {
            let x = Float(i) * pitch - half + 0.25
            let y = deck
            box(x,y+0.55,1.8,SIMD3(0.085,1.1,0.085),steel,foot: true)
            if i > 0 {
                for level: Float in [0.32,0.68,1.09] {
                    let top = level > 1
                    let width: Float = top ? 0.09 : 0.041
                    box(x-pitch/2,y+level,1.8,SIMD3(pitch,width,width),top ? wood : steel)
                }
            }
            if i == count/2 + 1 {
                // Twelve short sections form a life ring on the landward face.
                for k in 0..<12 {
                    let angle = Float(k) * .pi / 6
                    let colour = k % 3 == 0 ? cream : SIMD3<Float>(1,0.18,0.03)
                    box(x-0.34*sin(angle),y+0.65+0.34*cos(angle),1.66,
                        SIMD3(0.19,0.125,0.13),colour,angle: angle)
                }
            }
        }
        for sign: Float in [-1,1] {
            let x = sign * half * 0.55
            let seat = deck + 0.43
            for end: Float in [-1,1] {
                let leg = deck
                box(x+end*0.86,(leg+seat)/2,-1.32,SIMD3(0.14,seat-leg,0.46),steel,foot: true)
                box(x+end*0.86,seat+0.22,-1.6,SIMD3(0.1,0.54,0.09),steel)
            }
            for j in -1...1 {
                box(x,seat+0.035,-1.32+Float(j)*0.17,SIMD3(2.2,0.07,0.15),wood)
                box(x,seat+0.33+Float(j)*0.13,-1.54,SIMD3(2.2,0.105,0.055),wood)
            }
            let pole = sign * (half-0.38)
            let ground = deck
            box(pole,ground+1.6,-1.5,SIMD3(0.11,3.2,0.11),steel,foot: true)
            box(pole,ground+3.35,-1.5,SIMD3(0.28,0.3,0.28),cream,light: 2)
            box(pole,ground+3.54,-1.5,SIMD3(0.43,0.08,0.43),steel)
        }
        boxes = parts
        feet = supports
        return true
    }
}
