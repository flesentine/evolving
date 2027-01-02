import simd

enum InformationTrafficCheck {
    static func run(_ renderer: Renderer, time: Float) throws {
        // All seven offsets at 60 Hz for ten minutes, including phase wraps.
        for i in 0..<7 {
            let clock = InformationSignalClock(phase: Float(i) / 7, bias: 0.5)
            for tick in 0..<36000 {
                let arrival = Float(tick) / 60
                let departure = clock.departure(after: arrival)
                guard departure >= arrival, departure - arrival < 1.049,
                      clock.isGreen(at: departure), !clock.isGreen(at: arrival) || departure == arrival else {
                    throw SnapshotError.write("INF-09 clock at phase \(i), tick \(tick)")
                }
            }
        }
        let trips = renderer.informationTraffic.trips
        guard let mesh = renderer.scene.streetMesh, !trips.isEmpty else {
            throw SnapshotError.write("INF-09 missing street journeys")
        }
        let road = ModernTraffic.Surface(mesh, town: true)
        let m = RiverGraph.metresPerUnit
        var worst: Float = 0
        var stops = 0, turns = 0
        for kind in InformationVehicle.allCases {
            let drawn = renderer.submittedInformationMotors(kind)
            let expected = trips.filter { $0.kind == kind }.compactMap { $0.sample(time) }
            guard drawn.count == expected.count,
                  zip(drawn, expected).allSatisfy({ $0.model == $1.model }),
                  let asset = renderer.scene.buildingMeshes.first(where: { $0.path == kind.path })?.mesh else {
                throw SnapshotError.write("INF-09 submitted mismatch for \(kind)")
            }
            let buffer = asset.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
            let contacts = (0..<asset.vertexCount).map { buffer[$0].position }.filter { abs($0.y) < 0.001 }
            guard !contacts.isEmpty else { throw SnapshotError.write("INF-09 missing tyres") }
            for trip in trips where trip.kind == kind {
                let index = trip.stop?.index ?? trip.midpoint
                let focus = trip.poses[index]
                let p = focus.centre, heading = focus.model.columns.2 * m
                print("DRIVE", kind, trip.stop?.crossing ?? (trip.turns ? -1 : -2), p.x,p.y,p.z,heading.x,heading.z,
                      trip.start,trip.period,index,trip.poses.count)
                if let stop = trip.stop {
                    stops += 1
                    let arrival = trip.start + trip.period + Float(index) / 10 + 0.4
                    let release = stop.clock.departure(after: arrival)
                    let zebra = renderer.informationStreet.crossings[stop.crossing]
                    let nose = RiverPlacement.transformed(RiverPlacement.authoredBounds(kind.path), by: focus.model)
                    let forward = SIMD2(heading.x,heading.z)
                    guard !stop.clock.isGreen(at: arrival), stop.clock.isGreen(at: release),
                          nose.allSatisfy({ simd_dot(zebra.centre - $0, forward) * m > 1.3 }),
                          let waiting = trip.sample(release - 0.1), let moving = trip.sample(release + 0.6),
                          simd_distance(waiting.centre,p) * m < 0.001,
                          simd_distance(moving.centre,p) * m > 1 else {
                        throw SnapshotError.write("INF-09 stop or departure at crossing \(stop.crossing)")
                    }
                } else {
                    // Compare yaw in the street plane. Pitch changes along a
                    // straight hill are independent of the intended turn.
                    func horizontal(_ v: SIMD3<Float>) -> SIMD2<Float> {
                        simd_normalize(SIMD2(v.x, v.z))
                    }
                    let last = trip.poses.count - 1
                    let a = trip.poses[0], b = trip.poses[last]
                    let incoming = horizontal(trip.poses[1].centre - a.centre)
                    let outgoing = horizontal(b.centre - trip.poses[last - 1].centre)
                    let front = SIMD3<Float>(0, 0, 1)
                    guard simd_dot(horizontal(a.rotation.act(front)), incoming) > 0.99,
                          simd_dot(horizontal(b.rotation.act(front)), outgoing) > 0.99,
                          abs(simd_dot(incoming, outgoing) - (trip.turns ? 0 : 1)) < 0.01 else {
                        throw SnapshotError.write("INF-09 incomplete turn or misaligned heading")
                    }
                    if trip.turns { turns += 1 }
                }
                // Include intermediate rendered orientations between planning rows.
                for i in 0...((trip.poses.count - 1) * 4) {
                    let model = trip.pose(at: Float(i) / 4).model
                    for point in contacts {
                        let tyre = model * SIMD4(point,1)
                        guard let h = road.height(at: SIMD2(tyre.x,tyre.z)) else {
                            throw SnapshotError.write("INF-09 unsupported tyre \(kind), row \(i)")
                        }
                        worst = max(worst, abs(h - tyre.y) * m)
                    }
                }
            }
        }
        guard worst <= 0.045 else { throw SnapshotError.write("INF-09 tyre gap \(worst) m") }
        print("PASS INF-09", stops, "stops", turns, "turns", trips.count - stops - turns, "straight", worst, "m")
    }
}
