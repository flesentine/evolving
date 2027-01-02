import simd

extension ModernHomeCheck {
    /// Check the actual colour draw ranges against the immutable instance buffers.
    static func checkTowerDraws(_ renderer: Renderer, eye: SIMD3<Float>) throws {
        let buildings = renderer.submittedBuildings()
        var nearCount = 0, farCount = 0
        for form in ModernFrontage.towers {
            let path = form.path
            let towers = buildings.filter { $0.path == path }
            let draws = renderer.towerDraws.filter { $0.path == path }
            let meshes = renderer.scene.buildingMeshes
            guard let near = meshes.first(where: { $0.path == path })?.mesh,
                  let far = meshes.first(where: { $0.path == path + "-far" })?.mesh,
                  far.indexCount > 0, far.indexCount < near.indexCount,
                  draws.flatMap({ Array($0.range) }) == Array(towers.indices) else {
                throw SnapshotError.write("INF-05 incomplete draw coverage or detail pair for \(path)")
            }
            // Compare the indexed vertices in metres, including the roof plant
            // and foundation. A changed origin would cause a jump on switching.
            func bounds(_ mesh: Mesh) throws -> (SIMD3<Float>, SIMD3<Float>) {
                guard let buffer = mesh.indexBuffer else { throw SnapshotError.write("INF-05 missing indices") }
                let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
                let indices = buffer.contents().assumingMemoryBound(to: UInt32.self)
                var low = SIMD3<Float>(repeating: .infinity)
                var high = -low
                for i in 0..<mesh.indexCount {
                    let index = Int(indices[i])
                    guard index < mesh.vertexCount else { throw SnapshotError.write("INF-05 invalid index") }
                    let p = vertices[index].position
                    low = simd_min(low, p)
                    high = simd_max(high, p)
                }
                return (low, high)
            }
            guard try bounds(near) == bounds(far) else {
                throw SnapshotError.write("INF-05 detail bounds disagree for \(path)")
            }
            for draw in draws {
                for index in draw.range {
                    let p = towers[index].instance.model.columns.3
                    let front = simd_normalize(NeolithicPeople.xz(towers[index].instance.model.columns.2))
                    print("SITE", form.rawValue, p.x, p.y, p.z, front.x, front.y)
                    let distant = simd_distance(SIMD3(p.x, p.y, p.z), eye) >= ModernFrontage.detailDistance
                    guard draw.mesh === (distant ? far : near) else {
                        throw SnapshotError.write("INF-05 incorrect detail for \(path) instance \(index)")
                    }
                    if distant { farCount += 1 } else { nearCount += 1 }
                }
            }
        }
        print("PASS INF-05 submitted meshes: \(nearCount) detailed, \(farCount) distant")
    }
}
