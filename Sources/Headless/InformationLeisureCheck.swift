import simd

enum InformationLeisureCheck {
    static func run(_ renderer: Renderer, time: Float, empty: Bool) throws {
        let actual = renderer.submittedGardenLife()
        let sites = renderer.gardenLife
        if empty {
            guard actual.isEmpty, sites.isEmpty else { throw SnapshotError.write("INF-19 stale gardens") }
            print("PASS INF-19 omitted")
            return
        }
        let scene = renderer.scene, m = InformationLeisure.m
        let paving = FieldSurface.Mask(mesh:scene.classicalPavingMesh)
        for animal in renderer.submittedAirfieldAnimals() {
            let footprint = RiverPlacement.transformed(ModernAirport.animalBounds,by:animal.model)
            guard !renderer.modernLayout.gardens.contains(where: {
                RiverPlacement.rectanglesOverlap(footprint,$0.outline)
            }) else { throw SnapshotError.write("INF-19 livestock inside garden") }
        }
        let replay = sites.flatMap { $0.instances(time,scene:scene) }
        guard actual.count == replay.count,
              zip(actual,replay).allSatisfy({ $0.model == $1.model && $0.color == $1.color }) else {
            throw SnapshotError.write("INF-19 submitted pose differs from replay")
        }
        var geometry = CityBuilder.Geometry()
        _ = renderer.readSubmittedStaticInstances(into:&geometry)
        let seats = geometry.boxes.filter {
            let model = $0.model
            return abs(simd_length(model.columns.0)*m-1.64) < 0.001
                && abs(simd_length(model.columns.1)*m-0.11) < 0.001
                && abs(simd_length(model.columns.2)*m-0.48) < 0.001
        }
        func gap(_ q: SIMD4<Float>) throws -> Float {
            let p = SIMD2(q.x,q.z)
            guard let y = paving.height(at:p), scene.riverField.waterLevel(at:p) == nil else {
                throw SnapshotError.write("INF-19 outside dry paving")
            }
            return (q.y-y)*m
        }
        var offset = 0, readers = 0, pigeons = 0
        for site in sites {
            let seat = site.seat.columns.3, z = site.seat.columns.2
            print("gardenLife",site.reading,site.foraging,seat.x,seat.y,seat.z,z.x*m,z.z*m,
                  site.centre.x,site.centre.y,site.axis.x,site.axis.y,site.phase)
            if site.reading {
                readers += 1
                let base = actual[offset].model * SIMD4<Float>(0,-0.5,0,1)
                guard seats.contains(where: {
                    // Require the hips over the plank and within 5 mm of its top.
                    let local = simd_inverse($0.model) * base
                    return abs(local.x) < 0.35 && abs(local.z) < 0.2 &&
                        abs(local.y-0.5)*0.11 < 0.005
                }) else { throw SnapshotError.write("INF-19 unsupported reader") }
                for i in [8,15] {
                    let sole = actual[offset+i].model * SIMD4<Float>(0,-0.5,0,1)
                    guard abs(try gap(sole)) < 0.001 else { throw SnapshotError.write("INF-19 shoe gap") }
                }
                let before = ModernLeisure.reader(site.seat,time:4.5,scene:scene,shoeCentre:0.56)
                let after = ModernLeisure.reader(site.seat,time:5.7,scene:scene,shoeCentre:0.56)
                guard let a = before.last, let b = after.last,
                      simd_distance(a.model.columns.3,b.model.columns.3)*m > 0.20 else {
                    throw SnapshotError.write("INF-19 page did not turn")
                }
                offset += before.count
            }
            if site.foraging {
                pigeons += 1
                guard let garden = renderer.modernLayout.gardens.first(where: {
                    simd_distance($0.walk.b,site.centre)*m < 3.1
                }) else { throw SnapshotError.write("INF-19 missing garden") }
                func check(_ bird: ArraySlice<InstanceData>) throws {
                    guard bird.count == 19 else { throw SnapshotError.write("INF-19 incomplete pigeon") }
                    let body = bird[bird.startIndex].model.columns.3
                    let p = SIMD2(body.x,body.z)
                    guard abs(simd_dot(p-garden.walk.b,site.axis))*m > 1.1 else {
                        throw SnapshotError.write("INF-19 pedestrian lane intrusion")
                    }
                    var planted = false
                    for i in [6,11] {
                        let foot = bird[bird.startIndex+i].model * SIMD4<Float>(0,-0.5,0,1)
                        let lift = try gap(foot)
                        guard lift >= -0.001, lift < 0.028 else { throw SnapshotError.write("INF-19 foot clearance") }
                        planted = planted || abs(lift) < 0.001
                    }
                    guard planted else { throw SnapshotError.write("INF-19 both feet airborne") }
                }
                guard offset+19 <= actual.count else { throw SnapshotError.write("INF-19 absent pigeon") }
                try check(actual[offset..<(offset+19)])
                for i in 0...192 {
                    let bird = site.pigeon(Float(i)/16,scene:scene)
                    try check(bird[...])
                    if i == 52 || i == 148 {
                        let tip = bird[18].model * SIMD4<Float>(0,0,0.5,1)
                        guard abs(try gap(tip)) < 0.014 else { throw SnapshotError.write("INF-19 peck height") }
                    }
                }
                offset += 19
            }
        }
        guard readers > 0, pigeons > 0, offset == actual.count else {
            throw SnapshotError.write("INF-19 missing garden activity")
        }
        print("PASS INF-19",readers,"readers",pigeons,"pigeons",actual.count,"parts")
    }
}
