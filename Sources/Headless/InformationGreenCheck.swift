import simd

enum InformationGreenCheck {
    static func run(_ renderer: Renderer) throws {
        let layout = renderer.modernLayout
        let scene = renderer.scene
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        let surface = FieldSurface.Mask(mesh: scene.classicalPavingMesh)
        let trees = renderer.submittedGardenTrees()
        let woodland = renderer.submittedWoodland()
        guard trees.allSatisfy({ $0.material == SIMD4(0, 3, 0, 0) }),
              woodland.conifers.allSatisfy({ $0.material == SIMD4(0, 4, 0, 0) }),
              woodland.broadleaves.allSatisfy({ $0.material == SIMD4(0, 4, 0, 0) }) else {
            throw SnapshotError.write("INF-06 incorrect seasonal material in submitted tree batches")
        }
        print("INF-06 woodland", woodland.conifers.count, "conifers", woodland.broadleaves.count, "broadleaves")
        let small = layout.gardens.filter(\.compact).count
        print("INF-06 counts", small, layout.gardens.count - small, trees.count, layout.shortcuts.count)
        for garden in layout.gardens {
            let a = garden.walk.a, b = garden.walk.b
            print("GREEN", garden.compact, a.x, a.y, b.x, b.y, scene.renderedTerrainHeight(at: b))
        }
        for walk in layout.shortcuts {
            print("JOIN", walk.a.x, walk.a.y, walk.b.x, walk.b.y, scene.renderedTerrainHeight(at: walk.b))
        }
        guard small > 0, small < layout.gardens.count,
              trees.count == layout.gardens.count * 4 - small * 2 else {
            throw SnapshotError.write("INF-06 missing park sizes or planting")
        }
        try ModernNeighbourhoodCheck.checkFootways(layout.greenPaving, scene: scene)
        try ModernNeighbourhoodCheck.checkFootways(layout.pavement, scene: scene)
        let metres = InformationGreen.metres
        var blocked = FieldSurface.Mask()
        for outline in renderer.submittedStructureFootprints() { blocked.insertFootprint(outline) }
        for (path, instance) in renderer.submittedBuildings() {
            blocked.insertFootprint(RiverPlacement.transformed(RiverPlacement.authoredBounds(path), by: instance.model))
        }
        guard !layout.shortcuts.isEmpty, layout.benches.count == layout.gardens.count else {
            throw SnapshotError.write("INF-06 missing street joins or seating")
        }
        for (tree, planned) in zip(trees, layout.trees) {
            let root = tree.model.columns.3
            let p = SIMD2(root.x, root.z)
            guard root == planned.model.columns.3, surface.covers(p), !blocked.covers(p),
                  abs(root.y - scene.renderedTerrainHeight(at: p)) <= 0.002 / metres else {
                throw SnapshotError.write("INF-06 misplaced tree at \(p)")
            }
            let r: Float = 0.17 / metres
            blocked.insertFootprint([p + SIMD2(-r,-r), p + SIMD2(r,-r), p + SIMD2(r,r), p + SIMD2(-r,r)])
        }
        for garden in layout.gardens {
            guard surface.coversFootprint(garden.outline), !scene.riverBankFootprint.intersectsFootprint(garden.outline)
            else { throw SnapshotError.write("INF-06 missing or wet lawn at \(garden.walk.a)") }
        }
        for walk in layout.shortcuts {
            guard streets.covers(walk.b) else { throw SnapshotError.write("INF-06 unfinished shortcut") }
        }
        for walk in layout.gardens.map(\.walk) + layout.shortcuts {
            guard !blocked.intersectsFootprint(walk.outline) else { throw SnapshotError.write("INF-06 obstructed path at \(walk.a)") }
            guard InformationGreen.connected(walk, streets: streets, surface: surface) else {
                throw SnapshotError.write("INF-06 detached walk at \(walk.a)")
            }
        }
        print("PASS INF-06 connected gardens and footways")
    }
}
