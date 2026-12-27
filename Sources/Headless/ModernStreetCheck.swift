import simd

enum ModernStreetCheck {
    static func run(_ renderer: Renderer, near focus: SIMD2<Float>) throws {
        try checkPaintPartition()
        let scene = renderer.scene
        let layout = renderer.modernStreet
        let m = RiverGraph.metresPerUnit
        let streets = FieldSurface.Mask(mesh: scene.streetMesh)
        let paths = FieldSurface.Mask(mesh: scene.classicalPavingMesh)
        print("MOD-07 counts: \(layout.crossings.count) crossings, \(layout.dashes.count) dashes, \(layout.lamps.count) lights")
        guard !layout.crossings.isEmpty, !layout.dashes.isEmpty, !layout.lamps.isEmpty else {
            throw SnapshotError.write("MOD-07 missing road markings, lamps or crossings")
        }
        try checkPaint(scene, marks: layout.dashes + layout.crossings.flatMap(\.stripes), ticket: "MOD-07")
        for crossing in layout.crossings {
            guard paths.covers(crossing.walk.a), paths.covers(crossing.walk.b),
                  ModernStreet.continuous(crossing.walk, along: crossing.along, masks: [paths, streets]) else {
                throw SnapshotError.write("MOD-07 incomplete crossing at \(crossing.centre)")
            }
        }
        var submitted = CityBuilder.Geometry()
        _ = renderer.readSubmittedStaticInstances(into: &submitted)
        for lamp in layout.lamps {
            guard lamp.parts.allSatisfy({ part in
                submitted.boxes.contains { $0.model == part.model && $0.color == part.color }
            }), let foot = lamp.parts.first, let head = lamp.parts.last, head.color.w > 1.5 else {
                throw SnapshotError.write("MOD-07 missing lamp part at \(lamp.base)")
            }
            let outline = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: foot.model)
            let bottom = (foot.model * SIMD4(0, -0.5, 0, 1)).y
            guard !streets.intersectsFootprint(outline), !paths.intersectsFootprint(outline),
                  !scene.riverField.intersectsFootprint(outline), !scene.riverBankFootprint.intersectsFootprint(outline),
                  outline.allSatisfy({ scene.renderedTerrainHeight(at: $0) >= bottom }) else {
                throw SnapshotError.write("MOD-07 obstructed or unsupported lamp at \(lamp.base)")
            }
        }
        let ordered = layout.crossings.sorted { simd_distance($0.centre, focus) < simd_distance($1.centre, focus) }
        for crossing in ordered.prefix(8) {
            let p = crossing.centre
            let v = crossing.along
            let nearby = layout.lamps.contains { simd_distance($0.base, p) < 7 / m }
            print("MOD-07 crossing \(p.x) \(scene.renderedTerrainHeight(at: p)) \(p.y) \(v.x) \(v.y) \(nearby)")
        }
        for dash in layout.dashes.prefix(6) {
            let p = (dash[0] + dash[2]) * 0.5
            let v = simd_normalize(dash[1] - dash[0])
            print("MOD-07 avenue \(p.x) \(scene.renderedTerrainHeight(at: p)) \(p.y) \(v.x) \(v.y)")
        }
        print("PASS MOD-07 submitted paint, crossing continuity and grounded emissive lamps")
    }

    static func checkPaint(_ scene: WorldScene, marks: [[SIMD2<Float>]], ticket: String) throws {
        guard let mesh = scene.streetMesh, let buffer = mesh.indexBuffer else {
            throw SnapshotError.write("\(ticket) missing street mesh")
        }
        let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let indices = buffer.contents().assumingMemoryBound(to: UInt32.self)
        var painted: [UInt32] = []
        var actual: Double = 0
        for i in stride(from: 0, to: mesh.indexCount, by: 3) {
            let ids = [indices[i], indices[i + 1], indices[i + 2]]
            let triangle = ids.map { vertices[Int($0)] }
            guard triangle.contains(where: { $0.color == ModernStreet.paint }) else { continue }
            guard triangle.allSatisfy({ $0.color == ModernStreet.paint }),
                  RiverPolygon.area(triangle) <= 0 else {
                throw SnapshotError.write("\(ticket) mixed or inverted street paint")
            }
            painted += ids
            actual += abs(RiverPolygon.area(triangle))
        }
        let paint = FieldSurface.Mask(vertices: Array(UnsafeBufferPointer(start: vertices, count: mesh.vertexCount)),
                                      indices: painted)
        var expected: Double = 0
        for mark in marks {
            let centre = (mark[0] + mark[2]) * 0.5
            expected += Double(simd_distance(mark[0], mark[1]) * simd_distance(mark[1], mark[2]))
            guard paint.coversFootprint(mark.map { centre + ($0 - centre) * 0.94 }),
                  !scene.riverField.intersectsFootprint(mark), !scene.riverBankFootprint.intersectsFootprint(mark) else {
                throw SnapshotError.write("\(ticket) missing or wet paint at \(centre)")
            }
        }
        guard abs(actual - expected) <= expected * 0.001 else {
            throw SnapshotError.write("\(ticket) paint area mismatch: \(actual) vs \(expected) world units squared")
        }
    }

    // A pair of 10 cm stripes leaves a 1 cm asphalt gap. Its 0.01 m² area
    // is below the crop cutoff but it must survive a street paint cut.
    private static func checkPaintPartition() throws {
        let m = RiverGraph.metresPerUnit
        let axis = SIMD2<Float>(1, 0)
        let square = ModernStreet.rectangle(.zero, along: axis, length: 1, width: 1)
        var vertices = square.map {
            Vertex(position: SIMD3($0.x, $0.x * 0.1, $0.y), normal: SIMD3(0, 1, 0), rgb: .zero)
        }
        var indices: [UInt32] = [0, 2, 1, 0, 3, 2]
        var stripes = FieldSurface.Mask()
        for sign: Float in [-1, 1] {
            stripes.insertFootprint(ModernStreet.rectangle(axis * (sign * 0.055 / m),
                                                          along: axis, length: 0.1, width: 1))
        }
        FieldSurface.exclude(stripes, from: &vertices, indices: &indices, inlay: ModernStreet.paint)
        var area: Double = 0
        var asphalt: [UInt32] = []
        for i in stride(from: 0, to: indices.count, by: 3) {
            let face = Array(indices[i...i + 2])
            let triangle = face.map { vertices[Int($0)] }
            area += abs(RiverPolygon.area(triangle))
            if triangle[0].color != ModernStreet.paint { asphalt += face }
        }
        let bare = FieldSurface.Mask(vertices: vertices, indices: asphalt)
        guard abs(area * Double(m * m) - 1) < 0.0001,
              bare.covers(SIMD2(0, 0.25 / m)), !bare.covers(SIMD2(0.05 / m, 0.25 / m)) else {
            throw SnapshotError.write("MOD-07 paint changed the street area or removed the asphalt gap")
        }
    }
}

extension ModernStreetCheck {
    static func lights(_ renderer: Renderer, empty: Bool, information: Bool = false) throws {
        let ticket = information ? "INF-20" : "MOD-20"
        let buffer = information ? renderer.informationLampGrid : renderer.lampGrid
        let lamps = information ? renderer.informationLamps : renderer.modernStreet.lamps
        if empty {
            guard lamps.isEmpty, buffer == nil else {
                throw SnapshotError.write("\(ticket) lighting leaked across era boundary")
            }
            print("PASS \(ticket) omitted")
            return
        }
        guard let grid = buffer, !lamps.isEmpty else {
            throw SnapshotError.write("\(ticket) missing lamps")
        }
        let side = Renderer.lampGridSide
        let cells = UnsafeBufferPointer(start: grid.contents().assumingMemoryBound(to: SIMD4<Float>.self),
                                        count: side * side)
        var geometry = CityBuilder.Geometry()
        if information {
            geometry.boxes = renderer.submittedLamps()
            let expected = lamps.flatMap(\.parts)
            guard geometry.boxes.count == expected.count,
                  zip(geometry.boxes,expected).allSatisfy({ $0.model == $1.model && $0.color == $1.color })
            else { throw SnapshotError.write("INF-20 stale or incomplete lamp batch") }
            let scene = renderer.scene
            var site = BronzeLayout.Site.rendered(in:scene,roads:scene.activityRoads,treeOrigins:[])
            for mesh in [scene.streetMesh,scene.classicalPavingMesh,scene.fieldMesh,scene.railMesh] {
                site.solid.insert(FieldSurface.Mask(mesh:mesh))
            }
            for (path,instance) in renderer.submittedBuildings() {
                site.solid.insertFootprint(RiverPlacement.transformed(RiverPlacement.authoredBounds(path),by:instance.model))
            }
            let m = RiverGraph.metresPerUnit
            for (i,lamp) in lamps.enumerated() {
                let base = geometry.boxes[i*5].model
                let footprint = RiverPlacement.transformed(RiverPlacement.unitBoxBounds,by:base)
                let ground = site.ground(lamp.base)
                guard site.clear(footprint,margin:0.4/m),
                      footprint.allSatisfy({site.ground($0) > (base * SIMD4(0,-0.5,0,1)).y}),
                      lamp.parts.filter({ $0.color.w > 1.5 }).count == 1,
                      let bulb = lamp.parts.last, abs((bulb.model.columns.3.y-ground)*m-4.82) < 0.002
                else { throw SnapshotError.write("INF-20 ungrounded or obstructed lamp") }
                let p = bulb.model.columns.3
                if i < 8 { print("bulb",p.x,p.y,p.z,lamp.base.x,lamp.base.y) }
            }
        } else {
            _ = renderer.readSubmittedStaticInstances(into: &geometry)
        }
        let positions = Set(geometry.boxes.filter { $0.color.w > 1.5 }.map { $0.model.columns.3 })
        guard cells.filter({ $0.w != 0 }).count == lamps.count else {
            throw SnapshotError.write("\(ticket) duplicate or missing lamp cell")
        }
        for lamp in lamps {
            guard let bulb = lamp.parts.first(where: { $0.color.w > 1.5 }) else {
                throw SnapshotError.write("\(ticket) missing bulb")
            }
            let p = bulb.model.columns.3
            let x = Int(floor(p.x * RiverChannel.metresPerUnit / Renderer.lampCellMetres)) + side/2
            let z = Int(floor(p.z * RiverChannel.metresPerUnit / Renderer.lampCellMetres)) + side/2
            guard (0..<side).contains(x), (0..<side).contains(z),
                  cells[z * side + x] == p, positions.contains(p) else {
                throw SnapshotError.write("\(ticket) lamp grid disagrees with submitted bulb")
            }
        }
        print("PASS \(ticket)", lamps.count, "submitted lamps")
    }
}
