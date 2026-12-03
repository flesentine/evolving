import simd

/// Carry in-place roundhouses forward from the submitted last Bronze layout.
enum BronzeInheritance {
    static let boundaryYear = Era.classical.startYear - 1
    private static let metres = RiverGraph.metresPerUnit

    struct Home {
        let settlement: Int32
        let path: String
        let instance: InstanceData
        let footprint: [SIMD2<Float>]

        var clearance: [SIMD2<Float>] {
            let x = simd_normalize(footprint[1] - footprint[0]) * (0.35 / metres)
            let z = simd_normalize(footprint[3] - footprint[0]) * (0.35 / metres)
            return [footprint[0] - x - z, footprint[1] + x - z,
                    footprint[2] + x + z, footprint[3] - x + z]
        }
    }

    /// Reconstruct the same natural and road reservations used by the live
    /// Bronze renderer. This does not replace the current era's road mesh.
    static func boundaryHomes(for simulation: Simulation, in scene: WorldScene,
                              neolithicHomes: [NeolithicInheritance.Home]) -> [Home] {
        var replay = Simulation(seed: simulation.seed, terrain: simulation.terrain)
        replay.advance(to: boundaryYear)
        let trees = CityBuilder.trees(terrain: scene.terrain, settlements: replay.settlements,
                                      seed: replay.seed, riverField: scene.riverField)
        let origins = (trees.conifers + trees.broadleaves).map { $0.model.columns.3 }
        let site = BronzeLayout.Site.rendered(in: scene, roads: scene.bronzeRoadFootprint(for: replay),
                                              treeOrigins: origins)
        return CityBuilder.build(settlements: replay.settlements, era: replay.era, year: replay.year,
            terrain: scene.terrain, seed: replay.seed, riverField: scene.riverField,
            renderedGround: scene.renderedTerrainHeight(at:), renderedTint: scene.renderedTerrainTint(at:),
            bronzeSite: site, inheritedHomes: neolithicHomes).bronzeHomes
    }

    static func select(_ homes: [Home], settlements: [Settlement], site: BronzeLayout.Site) -> [Home] {
        let byTown = Dictionary(grouping: homes, by: \.settlement)
        var site = site
        return settlements.filter(\.isAlive).flatMap { town in
            let centre = SIMD2(town.x, town.z)
            let candidates = byTown[town.id, default: []].enumerated().sorted { a, b in
                let da = simd_distance_squared(centre, NeolithicPeople.xz(a.element.instance.model.columns.3))
                let db = simd_distance_squared(centre, NeolithicPeople.xz(b.element.instance.model.columns.3))
                return da == db ? a.offset < b.offset : da < db
            }
            var accepted: [Home] = []
            for (_, home) in candidates {
                let clearance = home.clearance
                guard site.clear(clearance, margin: 2 / metres) else { continue }
                site.solid.insertFootprint(clearance)
                accepted.append(home)
                if accepted.count == 2 { break }
            }
            return accepted
        }
    }

    static func reserveCivicWorks(_ geometry: CityBuilder.Geometry, in site: inout BronzeLayout.Site) {
        for path in geometry.buildings.keys.sorted() where path.hasPrefix("__") {
            let bounds = RiverPlacement.authoredBounds(path)
            for instance in geometry.buildings[path, default: []] {
                site.solid.insertFootprint(RiverPlacement.transformed(bounds, by: instance.model))
            }
        }
        let arch = RiverPlacement.bounds(Geometry.arch())
        for instance in geometry.arches {
            site.solid.insertFootprint(RiverPlacement.transformed(arch, by: instance.model))
        }
    }

    /// Apply the only Classical layout changes after the ordinary builder
    /// runs. Existing random draws and all unconstrained transforms survive.
    static func retain(_ homes: [Home], in geometry: inout CityBuilder.Geometry) -> FieldSurface.Mask {
        var mask = FieldSurface.Mask()
        guard !homes.isEmpty else { return mask }
        for home in homes { mask.insertFootprint(home.clearance) }
        clear(mask, from: &geometry)
        for home in homes { geometry.buildings[home.path, default: []].append(home.instance) }
        return mask
    }

    /// Remove only instances whose authored footprint intersects the reservation.
    static func clear(_ mask: FieldSurface.Mask, from geometry: inout CityBuilder.Geometry) {
        func clear(_ item: InstanceData, bounds: [SIMD2<Float>]) -> Bool {
            !mask.intersectsFootprint(RiverPlacement.transformed(bounds, by: item.model))
        }
        for path in geometry.buildings.keys.sorted() {
            let bounds = RiverPlacement.authoredBounds(path)
            geometry.buildings[path] = geometry.buildings[path]?.filter { clear($0, bounds: bounds) }
        }
        let box = RiverPlacement.unitBoxBounds
        let cones = RiverPlacement.bounds(Geometry.cone())
        let gables = RiverPlacement.bounds(Geometry.gable())
        let arches = RiverPlacement.bounds(Geometry.arch())
        geometry.boxes = geometry.boxes.filter { clear($0, bounds: box) }
        geometry.fields = geometry.fields.filter { clear($0, bounds: box) }
        geometry.cones = geometry.cones.filter { clear($0, bounds: cones) }
        geometry.gables = geometry.gables.filter { clear($0, bounds: gables) }
        geometry.arches = geometry.arches.filter { clear($0, bounds: arches) }
    }
}
