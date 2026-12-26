import simd

/// A side-loading, double-ended water bus. Map points are world units.
/// Local x runs along the service, z points offshore. Dimensions are metres.
struct InformationFerry {
    typealias Point = SIMD2<Float>
    static let m = RiverGraph.metresPerUnit
    static let deck: Float = 1.1
    static let draft: Float = 0.55

    struct Stop {
        let shore: ClassicalWaterfront.Shore
        let walk: BronzeLayout.Walk
        let paving: ClassicalPaving.MeshData
        let height: Float
        var root: Point { walk.b }
    }

    let stops: [Stop]
    let out: Point
    let length: Float
    let pier: Float
    var axis: Point { Point(out.y, -out.x) }
    var offset: Float { pier + 2.15 }
    func point(_ x: Float, _ z: Float) -> Point {
        stops[0].root + (axis*x + out*z) / Self.m
    }

    static func plan(towns: [Settlement], lines: [CityBuilder.StreetLine], scene: WorldScene,
                     site: BronzeLayout.Site) -> Self? {
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        var options = [Stop]()
        for town in towns.sorted(by: { $0.id < $1.id }) {
            for shore in ClassicalWaterfront.shores(for: town, scene: scene) {
                guard !options.contains(where: { simd_distance($0.root,shore.point)*m < 14 }),
                      !scene.riverField.network.contains(where: {
                          $0.endpoint == .coastalMouth && $0.samples.last.map {
                              simd_distance($0.position, shore.point)*m < 28
                          } == true
                      }) else { continue }
                guard let stop = landing(shore, lines, scene, site, streets) else { continue }
                for other in options {
                    let delta = stop.root - other.root
                    let distance = simd_length(delta) * m
                    guard distance >= 55, distance <= 480 else { continue }
                    let n = simd_normalize(Point(-delta.y,delta.x))
                    let out = simd_dot(n,shore.outward) > 0 ? n : -n
                    guard simd_dot(out,shore.outward) > 0.67,
                          simd_dot(out,other.shore.outward) > 0.67 else { continue }
                    let pair = out == n ? [other, stop] : [stop, other]
                    var lanes = FieldSurface.Mask()
                    lanes.insertFootprint(stop.walk.outline)
                    guard !lanes.intersectsFootprint(other.walk.outline) else { continue }
                    for depth: Float in [19,27,36] {
                        let service = Self(stops: pair, out: out, length: distance, pier: depth)
                        if service.clear(site, scene, streets) { return service }
                    }
                }
                options.append(stop)
            }
        }
        return nil
    }

    private static func landing(_ shore: ClassicalWaterfront.Shore, _ lines: [CityBuilder.StreetLine],
                                _ scene: WorldScene, _ site: BronzeLayout.Site, _ streets: FieldSurface.Mask) -> Stop? {
        let targets = lines.compactMap { line -> Point? in
            guard let a = line.points.first, let b = line.points.last else { return nil }
            let d = b-a
            let span = simd_length(d)*m
            guard span > 3 else { return nil }
            let inset = 1.2 / span
            let t = min(1-inset,max(inset,simd_dot(shore.point-a,d)/simd_length_squared(d)))
            let q = a + d*t
            guard simd_distance(q,shore.point)*m < 150, simd_dot(shore.point-q,shore.outward)*m > 10 else { return nil }
            return q
        }.enumerated().sorted {
            let a = simd_distance_squared($0.element,shore.point)
            let b = simd_distance_squared($1.element,shore.point)
            return a == b ? $0.offset < $1.offset : a < b
        }
        guard !targets.isEmpty else { return nil }
        for inset: Float in [4,6,8] {
            let root = shore.point - shore.outward * (inset/m)
            let h = site.ground(root)*m
            guard h > 0.5, h < 2.9, site.dry(root) else { continue }
            for target in targets.prefix(8) {
                let walk = BronzeLayout.Walk(a: target.element, b: root)
                guard simd_dot(simd_normalize(root-walk.a),shore.outward) > 0.55,
                      streets.covers(walk.a), site.walkable(walk) else { continue }
                let mesh = ClassicalPaving.drape([ClassicalPaving.path(walk)], scene: scene, streets: streets)
                let surface = mesh.mask
                guard InformationGreen.connected(walk, streets: streets, surface: surface),
                      let ground = surface.height(at: root) else { continue }
                return Stop(shore: shore, walk: walk, paving: mesh, height: ground*m + 0.14)
            }
        }
        return nil
    }

    func footprint(_ i: Int) -> [Point] {
        ModernStreet.rectangle(point(i == 0 ? 0 : length, pier/2), along: out, length: pier, width: 6)
    }

    func height(_ i: Int, _ z: Float) -> Float {
        let f = min(1,z/(pier-4))
        return stops[i].height*(1-f) + Self.deck*f
    }

    func clear(_ site: BronzeLayout.Site, _ scene: WorldScene, _ streets: FieldSurface.Mask) -> Bool {
        let m = Self.m
        for i in stops.indices {
            let area = footprint(i)
            guard !site.solid.intersectsFootprint(area), !site.roads.intersectsFootprint(area),
                  !streets.intersectsFootprint(area), !site.banks.intersectsFootprint(area),
                  !scene.riverField.intersectsFootprint(area, margin: 1/m),
                  abs(stops[i].height-Self.deck) <= (pier-4)*0.13 else { return false }
            for step in 0...Int(pier*2) {
                let z = Float(step)/2
                let width = z < pier-4 ? 2 : 6
                for j in -width...width {
                    let q = point((i == 0 ? 0 : length) + Float(j)/2,z)
                    let ground = site.ground(q)*m
                    guard ground < height(i,z) - (step == 0 ? 0 : 0.1),
                          z < pier-4 || ground < -0.5 else { return false }
                }
            }
        }
        // Cover the full excursion including both ends of the 12 m hull.
        let swept = ModernStreet.rectangle(point(length/2,offset), along: axis, length: length+13, width: 4)
        guard !site.solid.intersectsFootprint(swept), !site.roads.intersectsFootprint(swept),
              !site.banks.intersectsFootprint(swept),
              !scene.riverField.intersectsFootprint(swept, margin: 1/m) else { return false }
        for step in -13...Int(ceil(length*2))+13 {
            for j in -4...4 {
                let q = point(Float(step)/2,offset + Float(j)/2)
                guard site.ground(q)*m < -(Self.draft+0.35),
                      scene.riverField.originalTerrain.originalTriangleHeight(at: q) < RiverGraph.seaLevel else { return false }
            }
        }
        return true
    }
}
