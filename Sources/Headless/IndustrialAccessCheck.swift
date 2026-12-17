import simd

enum IndustrialAccessCheck {
    private static let metres = RiverGraph.metresPerUnit

    static func run(_ renderer: Renderer) throws {
        let scene = renderer.scene
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        let paving = FieldSurface.Mask(mesh: scene.classicalPavingMesh)
        let yard = FieldSurface.Mask(mesh: scene.yardMesh)
        let doors = renderer.submittedBuildings().reduce(0) { count, building in
            count + (IndustrialHome.allCases.first { $0.path == building.path }?.entrances.count ?? 0)
        }
        guard doors > 0, doors == renderer.industrialAccess.count else {
            throw SnapshotError.write("IND-04 expected one submitted approach per door, got \(renderer.industrialAccess.count) for \(doors)")
        }

        var links = renderer.industrialAccess
        if renderer.industrialRenaissanceLandmark?.mill != nil {
            guard let link = renderer.industrialMillAccess, yard.covers(link.walk.a) else {
                throw SnapshotError.write("IND-04 inherited mill yard has no submitted street approach")
            }
            links.append(link)
        }
        for link in links {
            let walk = link.walk
            let forward = simd_normalize(walk.b - walk.a)
            let across = SIMD2(forward.y, -forward.x)
            let target = link.joinsRoad ? scene.activityRoads : streets
            let masks = [target, paving, yard]
            guard target.covers(walk.b), !scene.riverField.intersectsFootprint(walk.outline),
                  !scene.riverBankFootprint.intersectsFootprint(walk.outline),
                  [Float(-0.25), 0, 0.25].allSatisfy({ offset in
                      let shift = across * (offset / metres)
                      return ClassicalPaving.connected(.init(a: walk.a + shift, b: walk.b + shift), on: masks)
                  }) else { throw SnapshotError.write("IND-04 disconnected or wet approach at \(walk.a)") }
        }

        let ramps = [renderer.industrialMillAccess, renderer.industrialRail?.depotAccess]
            .compactMap { $0 }.filter(\.joinsRoad).map { $0.paving.mask }
        for mesh in [scene.streetMesh, scene.classicalPavingMesh].compactMap({ $0 }) {
            guard let indexBuffer = mesh.indexBuffer else { continue }
            let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
            let indices = indexBuffer.contents().assumingMemoryBound(to: UInt32.self)
            for offset in stride(from: 0, to: mesh.indexCount, by: 3) {
                let triangle = (0..<3).map { vertices[Int(indices[offset + $0])].position }
                let outline = triangle.map { SIMD2($0.x, $0.z) }
                guard !scene.riverField.intersectsFootprint(outline), triangle.allSatisfy({ point in
                    let ground = scene.renderedTerrainHeight(at: SIMD2(point.x, point.z))
                    let xz = SIMD2(point.x, point.z)
                    return abs(point.y - ground - FieldSurface.cropLift) <= 0.025 / metres
                        || ramps.contains { mask in
                            mask.height(at: xz).map { abs($0 - point.y) <= 0.002 / metres } == true
                        }
                }) else { throw SnapshotError.write("IND-04 raised or wet submitted paving triangle at \(outline[0])") }
            }
        }
        print("PASS IND-04 \(doors) connected doors, dry paving, and terrain-supported streets")
    }
}
