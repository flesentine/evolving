import Dispatch
import Foundation
import simd
import Metal

/// Stylised palette. Keeping it in one place makes the era shifts easy to tune.
enum Palette {
    static let deepWater  = SIMD3<Float>(0.055, 0.165, 0.255)
    static let shallow    = SIMD3<Float>(0.180, 0.410, 0.455)
    static let beach      = SIMD3<Float>(0.720, 0.655, 0.480)
    static let grass      = SIMD3<Float>(0.360, 0.500, 0.240)
    static let grassDry   = SIMD3<Float>(0.485, 0.520, 0.270)
    static let forest     = SIMD3<Float>(0.180, 0.310, 0.160)
    static let rock       = SIMD3<Float>(0.400, 0.380, 0.355)
    static let snow       = SIMD3<Float>(0.870, 0.905, 0.930)
    static let wetSand    = SIMD3<Float>(0.470, 0.415, 0.325)
    static let river      = SIMD3<Float>(0.040, 0.150, 0.270)
    static let seabed     = SIMD3<Float>(0.155, 0.205, 0.180)
}

/// Builds and owns every mesh derived from the terrain and the simulation.
final class WorldScene {

    let terrain: Terrain

    let terrainMesh: Mesh
    let waterMesh: Mesh
    let riverMesh: Mesh?
    let coastalRiverMesh: Mesh?
    let riverBankMesh: Mesh?
    private(set) lazy var riverBankFootprint = FieldSurface.Mask(mesh: riverBankMesh)
    /// Water polygons used to keep trees and houses out of the channel.
    let riverField: RiverChannel.Field
    let cubeMesh: Mesh
    let coneMesh: Mesh
    let smokeMesh: Mesh
    let birdMesh: Mesh
    let treeMesh: Mesh
    let treeBroadleafMesh: Mesh
    let gardenTreeMesh: Mesh
    let gableMesh: Mesh
    let archMesh: Mesh
    let signPlateMesh: Mesh
    let crestMesh: Mesh
    let personBodyMesh: Mesh
    let personHeadMesh: Mesh
    let personHeadBrimMesh: Mesh
    let personLegMesh: Mesh
    let personArmMesh: Mesh
    let animalMesh: Mesh
    let cartMesh: Mesh
    let carMesh: Mesh
    let boatHullMesh: Mesh
    let boatSailMesh: Mesh
    let buildingMeshes: [(path: String, mesh: Mesh)]

    /// Height field uploaded for the water shader, so shallow water and foam
    /// can be evaluated per pixel instead of per coarse water vertex.
    let heightTexture: MTLTexture
    let submittedHeightTexture: MTLTexture

    /// Rebuilt whenever the road network changes; nil until then.
    private(set) var roadMesh: Mesh?
    private(set) var streetMesh: Mesh?
    private(set) var yardMesh: Mesh?
    private(set) var bronzeEnclosureMesh: Mesh?
    private(set) var bronzeAccessMesh: Mesh?
    private(set) var bronzePens: [BronzeEnclosures.Pen] = []
    private(set) var bronzeCommunal: (plan: BronzeCommunal.Plan, banks: Mesh, ground: Mesh)?
    private(set) var neolithicYards = NeolithicYards.Layout()
    private(set) var fieldMesh: Mesh?
    private(set) var cerealMesh: Mesh?
    private var roadFieldMask: FieldSurface.Mask?
    private(set) var activityStreets = FieldSurface.Mask()
    private(set) var classicalArena: (plan: ClassicalAmphitheatre.Plan, banks: Mesh, ground: Mesh)?
    private(set) var classicalPavingMesh: Mesh?
    private(set) var classicalApproachMesh: Mesh?
    private(set) var classicalAqueductMesh: Mesh?
    private(set) var classicalLandingMesh: Mesh?
    private(set) var activityFields = FieldSurface.Mask()
    private(set) var roadBridges: [RoadBridge.Crossing] = []
    private(set) var unbridgedRoadPoints: [SIMD2<Float>] = []
    private(set) var motorRoads: [ModernTraffic.Road] = []
    private(set) var bridgeDrivePaths: [Int: RoadBridge.DrivePath] = [:]

    let device: MTLDevice

    private(set) var instances: [InstanceData]

    init(context: MetalContext, terrain: Terrain) throws {
        self.device = context.device

        let heightDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r32Float,
                                                                 width: terrain.size,
                                                                 height: terrain.size,
                                                                 mipmapped: false)
        heightDesc.usage = [.shaderRead]
        heightDesc.storageMode = .shared
        guard let heightTexture = context.device.makeTexture(descriptor: heightDesc) else {
            throw MetalSetupError.pipeline("terrain height texture")
        }
        self.heightTexture = heightTexture

        // The river graph must exist before the terrain mesh: its channel is
        // cut into the render surface (the simulation grid is left alone) so
        // the bed can never poke through the opaque water sheet.
        let network = RiverNetwork.build(terrain).reaches
        let field = RiverChannel.Field(terrain: terrain, network: network)
        riverField = field

        // The displayed terrain, banks and water are carved without support.
        // The render vertices add a supported carve so interpolated triangles
        // stay under the water sheet between grid samples. Placements and the
        // height texture must use that same supported surface, otherwise they
        // sit above the terrain that is actually drawn near banks/junctions.
        let carved = RiverChannel.carvedTerrain(terrain, field: field)
        let supportRadius = RiverChannel.terrainSupportRadius(terrain, detail: 2)
        let placementTerrain = RiverChannel.supportedTerrain(carved, field: field, radius: supportRadius)
        self.terrain = placementTerrain

        placementTerrain.height.withUnsafeBytes { raw in
            heightTexture.replace(region: MTLRegionMake2D(0, 0, placementTerrain.size,
                                                          placementTerrain.size),
                                  mipmapLevel: 0,
                                  withBytes: raw.baseAddress!,
                                  bytesPerRow: placementTerrain.size
                                    * MemoryLayout<Float>.stride)
        }

        let renderTerrain = WorldScene.terrainVertices(carved, detail: 2, riverField: field, coarseSupport: placementTerrain)
        let submittedSize = (terrain.size - 1) * 2 + 1
        let submittedDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r32Float,
            width: submittedSize, height: submittedSize, mipmapped: false)
        submittedDesc.usage = [.shaderRead]; submittedDesc.storageMode = .shared
        guard let submitted = context.device.makeTexture(descriptor: submittedDesc) else {
            throw MetalSetupError.pipeline("submitted terrain heights")
        }
        submittedHeightTexture = submitted
        renderTerrain.map { $0.position.y }.withUnsafeBytes { raw in
            submitted.replace(region: MTLRegionMake2D(0, 0, submittedSize, submittedSize), mipmapLevel: 0,
                withBytes: raw.baseAddress!, bytesPerRow: submittedSize * MemoryLayout<Float>.stride)
        }
        terrainMesh = try Mesh(device: context.device, vertices: renderTerrain,
                               indices: WorldScene.terrainIndices(carved, detail: 2))

        let water = WorldScene.waterGeometry(carved, excludingRiver: field.mesh)
        waterMesh = try Mesh(device: context.device, vertices: water.vertices, indices: water.indices)
        let rivers = WorldScene.riverGeometry(carved, field: field, terrainVertices: renderTerrain)
        var inland: [UInt32] = [], coastal: [UInt32] = []
        for i in stride(from:0,to:rivers.indices.count,by:3) {
            let face = Array(rivers.indices[i..<(i+3)])
            if face.allSatisfy({ rivers.vertices[Int($0)].position.y == RiverGraph.seaLevel }) { coastal.append(contentsOf:face) }
            else { inland.append(contentsOf:face) }
        }
        riverMesh = inland.isEmpty ? nil : try Mesh(device:context.device,vertices:rivers.vertices,indices:inland)
        // Sea-level river faces are part of the ocean surface, not dark caps
        // pasted over it. Keep their exact geometry and use the ocean pipeline.
        coastalRiverMesh = coastal.isEmpty ? nil : try Mesh(device:context.device,vertices:rivers.vertices,indices:coastal)
        let banks = WorldScene.riverBankGeometry(carved, network: network,
                                                     field: field, terrainVertices: renderTerrain)
        riverBankMesh = banks.indices.isEmpty ? nil : try Mesh(device:context.device,
            vertices:banks.vertices,indices:banks.indices)

        cubeMesh = try Mesh(device: context.device, vertices: Geometry.cube())
        coneMesh = try Mesh(device: context.device, vertices: Geometry.cone(radius: 0.5, height: 1, segments: 6))
        smokeMesh = try Mesh(device: context.device,
                             vertices: Geometry.sphere(radius: 0.5, rings: 5, segments: 8))
        birdMesh = try Mesh(device: context.device, vertices: Geometry.bird())
        treeMesh = try Mesh(device: context.device, vertices: Geometry.tree())
        gardenTreeMesh = try Mesh(device: device, vertices: Geometry.treeBroadleaf(rgb: SIMD3(0.23, 0.42, 0.12), slender: true))
        treeBroadleafMesh = try Mesh(device: context.device, vertices: Geometry.treeBroadleaf())
        gableMesh = try Mesh(device: context.device, vertices: Geometry.gable())
        archMesh = try Mesh(device: context.device, vertices: Geometry.arch())
        signPlateMesh = try Mesh(device: context.device, vertices: Geometry.signPlate())
        crestMesh = try Mesh(device: context.device, vertices: Geometry.crest())
        personBodyMesh = try Mesh(device: context.device, vertices: Geometry.personBody())
        personHeadMesh = try Mesh(device: context.device, vertices: Geometry.personHead())
        personHeadBrimMesh = try Mesh(device: context.device, vertices: Geometry.personHeadBrim())
        personLegMesh = try Mesh(device: context.device, vertices: Geometry.personLeg())
        personArmMesh = try Mesh(device: context.device, vertices: Geometry.personArm())
        animalMesh = try Mesh(device: context.device, vertices: Geometry.animal())
        cartMesh = try Mesh(device: context.device, vertices: Geometry.cart())
        carMesh = try Mesh(device: context.device, vertices: Geometry.car())
        boatHullMesh = try Mesh(device: context.device, vertices: Geometry.boatHull())
        boatSailMesh = try Mesh(device: context.device, vertices: Geometry.boatSail())

        var loaded: [(path: String, mesh: Mesh)] = []
        let medievalGoods = MedievalProps.Kind.allCases.map(\.path)
        let medievalProps = [Renderer.medievalGatePath, MedievalFarm.path, MedievalManor.path] + MedievalQuay.paths + medievalGoods
        let medievalPaths = MedievalHome.allCases.map(\.path) + MedievalParish.paths + medievalProps
        var referencePaths = NeolithicReference.paths + ClassicalReference.paths + [RenaissanceReference.shopPath]
        if IndustrialReference.enabled { referencePaths.append(IndustrialReference.path) }
        if InformationReference.enabled { referencePaths.append(InformationReference.path) }
        if ModernReference.enabled { referencePaths.append(ModernReference.path) }
        let renaissancePaths = RenaissanceHome.allCases.map(\.path) + RenaissanceProps.Kind.allCases.map(\.path)
        let industrialPaths = IndustrialHome.allCases.map(\.path) + IndustrialWorks.allCases.map(\.path)
        referencePaths += InformationVehicle.allCases.map(\.path)
        referencePaths += ModernVehicle.allCases.map(\.path)
        referencePaths += ModernFrontage.allCases.map(\.path)
        referencePaths += ModernFrontage.towers.map { $0.path + "-far" }
        for path in BuildingCatalog.allPaths + referencePaths + medievalPaths + renaissancePaths + industrialPaths {
            guard let asset = try? CivMesh.load(named: path + ".civmesh"),
                  let mesh = try? Mesh(device: context.device,
                                       vertices: asset.vertices,
                                       indices: asset.indices) else { continue }
            loaded.append((path, mesh))
        }

        // Procedural landmarks share the building draw path but keep material
        // 0, so they show their authored vertex colours instead of the atlas.
        if let temple = try? Mesh(device: context.device, vertices: Geometry.temple()) {
            loaded.append(("__temple", temple))
        }
        if let church = try? Mesh(device: context.device, vertices: Geometry.church()) {
            loaded.append(("__church", church))
        }
        if let cathedral = try? Mesh(device: context.device,
                                     vertices: Geometry.cathedral()) {
            loaded.append(("__cathedral", cathedral))
        }
        if let glass = try? Mesh(device: context.device,
                                 vertices: Geometry.cathedralGlass()) {
            loaded.append(("__cathedral_glass", glass))
        }
        if let dome = try? Mesh(device: context.device, vertices: Geometry.dome()) {
            loaded.append(("__dome", dome))
        }
        if let dock = try? Mesh(device: context.device, vertices: Geometry.dock()) {
            loaded.append(("__dock", dock))
        }
        buildingMeshes = loaded

        // Instance 0 is always the terrain (identity transform).
        instances = [InstanceData(model: matrix_identity_float4x4,
                                  color: SIMD4<Float>(1, 1, 1, 0),
                                  material: SIMD4<Float>(8, 0, 0, 0))]
    }

    // MARK: - Terrain mesh

    /// Terrain mesh, upsampled above the simulation grid. Sampling the
    /// bilinear height field on a finer grid gives the sea-level contour more
    /// segments to follow, which is what removes the visible stair-steps.
    static func terrainVertices(_ t: Terrain, detail: Int = 1,
                                riverField: RiverChannel.Field? = nil,
                                coarseSupport: Terrain? = nil) -> [Vertex] {
        let n = t.size
        let step = max(detail, 1)
        let rn = (n - 1) * step + 1
        var verts = [Vertex]()
        verts.reserveCapacity(rn * rn)

        let cell = t.cellSize
        let spacing = cell / Float(step)
        // Compute each submitted height once. Normals follow neighbouring
        // mesh vertices; re-querying the continuous carve four more times per
        // vertex made complete global valley queries unnecessarily expensive.
        let supportRadius = RiverChannel.terrainSupportRadius(t, detail: step)
        let heights = RiverChannel.sampleHeights(size: rn) { i, j in
            if let coarseSupport, i % step == 0 && j % step == 0 {
                return coarseSupport.height[coarseSupport.index(i / step, j / step)]
            }
            let x = -1 + Float(i) / Float(step) * cell
            let z = -1 + Float(j) / Float(step) * cell
            let raw = t.interpolatedHeight(x: x, z: z)
            return riverField.map {
                RiverChannel.carvedHeight(raw, field: $0, x: x, z: z, supportRadius: supportRadius)
            } ?? raw
        }
        let colours = (0..<(n * n)).map { coarseColour(t, i: $0 % n, j: $0 / n) }
        for rj in 0..<rn {
            let fj = Float(rj) / Float(step)
            let z = -1 + fj * cell
            for ri in 0..<rn {
                let fi = Float(ri) / Float(step)
                let x = -1 + fi * cell
                let h = heights[rj * rn + ri]
                let left = max(ri - 1, 0), right = min(ri + 1, rn - 1)
                let bottomRow = max(rj - 1, 0), topRow = min(rj + 1, rn - 1)
                let hx = (heights[rj * rn + right] - heights[rj * rn + left]) / (Float(right - left) * spacing)
                let hz = (heights[topRow * rn + ri] - heights[bottomRow * rn + ri]) / (Float(topRow - bottomRow) * spacing)
                let normal = simd_normalize(SIMD3<Float>(-hx, 1, -hz))

                let i0 = min(max(Int(floor(fi)), 0), n - 2)
                let j0 = min(max(Int(floor(fj)), 0), n - 2)
                let u = min(max(fi - Float(i0), 0), 1)
                let v = min(max(fj - Float(j0), 0), 1)

                let c00 = colours[t.index(i0, j0)]
                let c10 = colours[t.index(i0 + 1, j0)]
                let c01 = colours[t.index(i0, j0 + 1)]
                let c11 = colours[t.index(i0 + 1, j0 + 1)]

                let top = c00 + (c10 - c00) * u
                let bottom = c01 + (c11 - c01) * u
                var colour = top + (bottom - top) * v

                if h < 0 {
                    // Ease into the seabed colour instead of switching per
                    // vertex; the hard switch showed up as a toothed shoreline.
                    let submerged = clamp01(-h / 0.006)
                    colour = simd_mix(colour, Palette.seabed, SIMD3(repeating: submerged))
                }

                // Alpha carries a "wet" flag so rivers can take a specular
                // sheen in the shader without a separate water mesh.
                let onRiver = riverField?.waterLevel(at: SIMD2(x, z)) != nil
                if onRiver { colour = simd_mix(colour, Palette.river, SIMD3(repeating: 0.20)) }
                let wet: Float = onRiver ? 0.35 : 1.0
                verts.append(Vertex(position: SIMD3(x, h, z),
                                    normal: normal,
                                    color: SIMD4(colour, wet)))
            }
        }
        return verts
    }

    /// Colour of one simulation-grid vertex, before interpolation.
    private static func coarseColour(_ t: Terrain, i: Int, j: Int) -> SIMD3<Float> {
        let idx = t.index(i, j)
        let h = t.height[idx]
        let biome = Terrain.Biome(rawValue: t.biome[idx]) ?? .grass

        var colour: SIMD3<Float>
        switch biome {
        case .deepWater, .shallow: colour = Palette.seabed
        case .beach:               colour = Palette.beach
        case .grass:
            let dryness = clamp01((t.moisture[idx] - 0.42) * 1.8)
            colour = simd_mix(Palette.grass, Palette.grassDry, SIMD3(repeating: dryness))
        case .forest:              colour = Palette.forest
        case .rock:                colour = Palette.rock
        case .snow:                colour = Palette.snow
        }

        // Wet sand just above the waterline: a darker rim keeps the beach from
        // reading as one uniform pale band.
        if biome == .beach {
            let wet = 1 - clamp01(h / 0.006)
            colour = simd_mix(colour, Palette.wetSand, SIMD3(repeating: wet * 0.8))
        }

        let slope = t.slope[idx]
        let shade = clamp01(1.0 - slope * 0.28)
        let variation = 0.94 + t.fertility[idx] * 0.10
        colour *= shade * variation * t.ao[idx]

        if h < 0 { colour = Palette.seabed }
        return colour
    }

    static func terrainIndices(_ t: Terrain, detail: Int = 1) -> [UInt32] {
        let step = max(detail, 1)
        let rn = (t.size - 1) * step + 1
        var indices = [UInt32]()
        indices.reserveCapacity((rn - 1) * (rn - 1) * 6)
        for j in 0..<(rn - 1) {
            for i in 0..<(rn - 1) {
                let a = UInt32(j * rn + i)
                let b = UInt32(j * rn + i + 1)
                let c = UInt32((j + 1) * rn + i + 1)
                let d = UInt32((j + 1) * rn + i)
                indices.append(contentsOf: [a, c, b, a, d, c])
            }
        }
        return indices
    }

    // MARK: - Water mesh


    /// One continuous water surface: a depth-shaded grid over the island's
    /// coastal shelf, plus a large flat frame that carries the ocean out to the
    /// horizon. Being a single mesh means there is no seam for the eye to find.
    /// A thin water surface following the Phase 1 river network. Five
    /// vertices across give the surface enough shape for depth shading and
    /// shoreline foam, and weld exactly to the bank waterline.
    /// Height of the submitted detail-2 terrain triangles, not a bilinear
    /// approximation or a reconstructed nominal bed.
    static func renderedTerrainHeight(_ p: SIMD2<Float>, terrain: Terrain, vertices: [Vertex]) -> Float {
        renderedTerrainHeight(p, terrain: terrain) { vertices[$0].position.y }
    }

    func renderedTerrainHeight(at p: SIMD2<Float>) -> Float {
        let vertices = terrainMesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        return WorldScene.renderedTerrainHeight(p, terrain: terrain) { vertices[$0].position.y }
    }

    /// The ground albedo at the nearest submitted terrain vertex.
    func renderedTerrainTint(at p: SIMD2<Float>) -> SIMD3<Float> {
        let detail = 2
        let side = (terrain.size - 1) * detail + 1
        let spacing = terrain.cellSize / Float(detail)
        let x = Int(min(max(((p.x + 1) / spacing).rounded(), 0), Float(side - 1)))
        let z = Int(min(max(((p.y + 1) / spacing).rounded(), 0), Float(side - 1)))
        let vertices = terrainMesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let c = vertices[z * side + x].color
        return SIMD3(c.x, c.y, c.z)
    }

    private static func renderedTerrainHeight(_ p: SIMD2<Float>, terrain: Terrain,
                                              heightAtIndex: (Int) -> Float) -> Float {
        let n = (terrain.size - 1) * 2 + 1, spacing = terrain.cellSize / 2
        let x = min(max((p.x + 1) / spacing, 0), Float(n - 1) - 0.0001)
        let z = min(max((p.y + 1) / spacing, 0), Float(n - 1) - 0.0001)
        let i = Int(floor(x)), j = Int(floor(z)), u = x - Float(i), v = z - Float(j)
        let a = heightAtIndex(j * n + i), b = heightAtIndex(j * n + i + 1)
        let c = heightAtIndex((j + 1) * n + i + 1), d = heightAtIndex((j + 1) * n + i)
        return u >= v ? a * (1 - u) + b * (u - v) + c * v
            : a * (1 - v) + c * u + d * (v - u)
    }

    static func riverGeometry(_ t: Terrain, field: RiverChannel.Field,
                              terrainVertices: [Vertex]) -> (vertices: [Vertex], indices: [UInt32]) {
        // Depth is a property of the submitted water and terrain. Assigning
        // zero depth to all polygon perimeter vertices made a different
        // triangulation appear as pale triangular water patches.
        let vertices = field.mesh.vertices.map { vertex -> Vertex in
            var vertex = vertex
            let p = SIMD2(vertex.position.x, vertex.position.z)
            let bed = renderedTerrainHeight(p, terrain: t, vertices: terrainVertices)
            vertex.color.w = min(max((vertex.position.y - bed) / (1.25 / RiverChannel.metresPerUnit), 0), 1)
            return vertex
        }
        return (vertices, field.mesh.indices)
    }

    /// Sloped banks either side of the river    /// Sloped banks either side of the river: waterline, damp margin,
    /// mid-slope, crest and outer apron. The waterline vertices share the
    /// water mesh's position exactly, so there is no seam to see through.
    static func riverBankGeometry(_ t: Terrain,
                                  network input: [RiverReach],
                                  field: RiverChannel.Field, terrainVertices: [Vertex]? = nil) -> (vertices: [Vertex], indices: [UInt32]) {
        let network = field.network
        var verts: [Vertex] = []
        var indices: [UInt32] = []
        let acrossCount = 9
        let trims = RiverSurface.ranges(network)
        for reach in network {
            let samples = reach.samples
            guard samples.count >= 2 else { continue }
            let lift: Float = 0

            for sideSign in [Float(-1), Float(1)] {
                let base = UInt32(verts.count)
                for sample in samples {
                    let side = RiverChannel.sideVector(sample) * sideSign
                    let profile = RiverChannel.bankProfile(t, sample,
                                                           sideSign: sideSign,
                                                           lift: lift,
                                                           field: field)
                    for (pointIndex, point) in profile.enumerated() {
                        let p = sample.position + side * point.offset
                        // Sink the waterline vertex a few millimetres below
                        // the sheet. Coplanar bank and water edges z-fight,
                        // and the bank triangles win in alternating pixels,
                        // which reads as a sawtooth of land inside the water.
                        var y = pointIndex == 0
                            ? point.y - (0.004 / RiverChannel.metresPerUnit) : point.y
                        if pointIndex == acrossCount - 1, let submitted = terrainVertices {
                            y = renderedTerrainHeight(p, terrain: t, vertices: submitted) + RiverChannel.seam
                        }
                        verts.append(Vertex(position: SIMD3(p.x, y, p.y),
                                            normal: point.normal,
                                            color: SIMD4(point.color,
                                                         1 - point.wetness),
                                            uv: SIMD2(0, pointIndex == acrossCount - 1 ? 1 : 0)))
                    }
                }
                for i in 0..<(samples.count - 1) {
                    if i < trims.first[reach.id] || i + 1 > trims.last[reach.id] { continue }
                    for k in 0..<(acrossCount - 1) {
                        let a = base + UInt32(i * acrossCount + k)
                        let b = a + 1
                        let c = a + UInt32(acrossCount)
                        let d = c + 1
                        indices.append(contentsOf: [a, c, b, b, c, d])
                        indices.append(contentsOf: [a, b, c, b, d, c])
                    }
                }
            }
        }

        RiverSpringBanks.append(field: field, terrain: t, submitted: terrainVertices,
                                vertices: &verts, indices: &indices)
        RiverJunctionShore.append(field: field, terrain: t, submitted: terrainVertices,
                                  vertices: &verts, indices: &indices)
        RiverLakeShore.append(field: field, terrain: t, submitted: terrainVertices,
                              vertices: &verts, indices: &indices)
        // Clip the actual bank triangles against the canonical wet union.
        // Trimming rows alone cannot exclude the other arms of an acute Y.
        // Clip the exact canonical footprint. Expanding triangle edge planes
        // erodes pointed inner banks, leaving millimetre-long corner gaps.
        let faceCount = indices.count / 3
        let blockCount = min(faceCount, ProcessInfo.processInfo.activeProcessorCount)
        let lock = NSLock()
        let sourceVertices = verts, sourceIndices = indices
        var blocks = (0..<blockCount).map { _ in (vertices: [Vertex](), indices: [UInt32]()) }
        DispatchQueue.concurrentPerform(iterations: blockCount) { block in
            var clipped: [Vertex] = [], faces: [UInt32] = []
            for face in (block * faceCount / blockCount)..<((block + 1) * faceCount / blockCount) {
                let start = face * 3
                let triangle = (0..<3).map { sourceVertices[Int(sourceIndices[start + $0])] }
                // The source has both windings. Only the upward face adds coverage.
                guard RiverPolygon.area(triangle) < -RiverPolygon.areaEpsilon else { continue }
                var pieces = [triangle]
                for water in field.nearbyTriangles(triangle, overlappingOnly: true) {
                    pieces = pieces.flatMap { RiverPolygon.subtract($0, water) }
                    if pieces.isEmpty { break }
                }
                pieces = RiverCoastalBanks.clip(pieces, near: triangle, terrain: field.originalTerrain)
                for piece in pieces {
                    RiverPolygon.append(piece, vertices: &clipped, indices: &faces)
                }
            }
            for i in clipped.indices {
                let p = clipped[i].position
                let xz = SIMD2(p.x, p.z)
                // Ground newly clipped toe vertices on the submitted terrain.
                if clipped[i].uv.y >= 1 - 1e-6, let submitted = terrainVertices {
                    clipped[i].position.y = renderedTerrainHeight(xz, terrain: t, vertices: submitted) + RiverChannel.seam
                }
                // Match water elevation where a cut creates a new shoreline.
                if let shore = field.shorelineReference(at: xz),
                   abs(shore.distance) <= Float(RiverPolygon.epsilon) {
                    clipped[i].position.y = shore.water - 0.004 / RiverChannel.metresPerUnit // 4 mm submerged soil seam
                }
            }
            lock.lock()
            blocks[block] = (clipped, faces)
            lock.unlock()
        }
        // Join blocks in original face order, independent of scheduling.
        var clippedVertices: [Vertex] = [], clippedIndices: [UInt32] = []
        for block in blocks {
            let base = UInt32(clippedVertices.count)
            clippedVertices.append(contentsOf: block.vertices)
            clippedIndices.append(contentsOf: block.indices.map { base + $0 })
        }
        return (clippedVertices, clippedIndices)
    }

    static func waterGeometry(_ t: Terrain, excludingRiver: RiverSurface.Geometry? = nil) -> (vertices: [Vertex], indices: [UInt32]) {
        let n = t.size
        // Match coastal river boundary conditions at true sea level.
        let waterLevel = RiverGraph.seaLevel
        var verts: [Vertex] = []
        var indices: [UInt32] = []
        var lookup = [Int: UInt32](minimumCapacity: n * n / 2)

        func vertex(_ i: Int, _ j: Int) -> UInt32 {
            if let existing = lookup[t.index(i, j)] { return existing }
            let idx = t.index(i, j)
            let depth = clamp01(-t.height[idx] / 0.075)
            let id = UInt32(verts.count)
            verts.append(Vertex(position: SIMD3(t.worldX(i), waterLevel, t.worldZ(j)),
                                normal: SIMD3(0, 1, 0),
                                color: SIMD4(depth, depth, depth, 1)))
            lookup[idx] = id
            return id
        }

        for j in 0..<(n - 1) {
            for i in 0..<(n - 1) {
                let h00 = t.height[t.index(i, j)]
                let h10 = t.height[t.index(i + 1, j)]
                let h01 = t.height[t.index(i, j + 1)]
                let h11 = t.height[t.index(i + 1, j + 1)]
                guard min(h00, h10, h01, h11) < waterLevel else { continue }

                let a = vertex(i, j)
                let b = vertex(i + 1, j)
                let c = vertex(i + 1, j + 1)
                let d = vertex(i, j + 1)
                indices.append(contentsOf: [a, c, b, a, d, c])
            }
        }

        let coastalIndexCount = indices.count
        // Open ocean frame, out to the horizon. Depth 1 = fully deep water.
        let inner: Float = 1.0
        let outer: Float = 40.0
        let deep = SIMD4<Float>(1, 1, 1, 1)

        func frameVertex(_ x: Float, _ z: Float) -> UInt32 {
            let id = UInt32(verts.count)
            verts.append(Vertex(position: SIMD3(x, waterLevel, z),
                                normal: SIMD3(0, 1, 0), color: deep))
            return id
        }

        // Each strip is drawn as two triangles, wound so the surface faces up.
        func quad(_ x0: Float, _ x1: Float, _ z0: Float, _ z1: Float) {
            let v0 = frameVertex(x0, z0)
            let v1 = frameVertex(x1, z0)
            let v2 = frameVertex(x1, z1)
            let v3 = frameVertex(x0, z1)
            indices.append(contentsOf: [v0, v2, v1, v0, v3, v2])
        }

        // South, north, west and east bands around the island grid.
        quad(-outer,  outer, -outer, -inner)
        quad(-outer,  outer,  inner,  outer)
        quad(-outer, -inner, -inner,  inner)
        quad( inner,  outer, -inner,  inner)

        if let river = excludingRiver {
            let zeroFaces = stride(from: 0, to: river.indices.count, by: 3).compactMap { i -> [Vertex]? in
                let tri = (0..<3).map { river.vertices[Int(river.indices[i + $0])] }
                return tri.allSatisfy { $0.position.y == waterLevel } ? tri : nil
            }
            if !zeroFaces.isEmpty {
                // River mouths and sea share one footprint at zero elevation.
                // Keep the river faces and cut their exact coverage out of the
                // ocean, avoiding coplanar sheets and material z-fighting.
                let cuts = RiverTriangleBuckets(zeroFaces), original = indices
                indices = []
                for i in stride(from: 0, to: original.count, by: 3) {
                    let ids = Array(original[i..<(i + 3)])
                    if i >= coastalIndexCount { indices.append(contentsOf: ids); continue }
                    let tri = ids.map { verts[Int($0)] }
                    let nearby = cuts.near(tri).filter { RiverPolygon.overlaps(tri, $0) }
                    if nearby.isEmpty { indices.append(contentsOf: ids); continue }
                    var polygons = [tri]
                    for cut in nearby { polygons = polygons.flatMap { RiverPolygon.subtract($0, cut) } }
                    for polygon in polygons { RiverPolygon.append(polygon, vertices: &verts, indices: &indices) }
                }
            }
        }
        return (verts, indices)
    }

    // MARK: - Roads

    /// Lays a ribbon mesh along the road network. Each segment is resampled and
    /// split into a left/right pair of vertices that follow the terrain, which
    /// is what makes the roads hug hillsides instead of cutting through them.
    func rebuildRoads(_ segments: [RoadBuilder.Segment],
                      color: SIMD3<Float>,
                      bridgeColor: SIMD3<Float>,
                      marking: SIMD3<Float>?,
                      width: Float,
                      surface: RoadSurface,
                      bridge: BridgeStyle) throws {
        let roads = roadGeometry(segments, color: color, bridgeColor: bridgeColor,
                                 marking: marking, width: width, surface: surface, bridge: bridge)
        roadMesh = roads.indices.isEmpty ? nil : try Mesh(device: device, vertices: roads.vertices, indices: roads.indices)
        roadFieldMask = nil
        roadBridges = roads.crossings
        unbridgedRoadPoints = roads.unbridged
        bridgeDrivePaths = roads.drivePaths
        motorRoads = roads.motorRoads
    }

    func bronzeRoadFootprint(for simulation: Simulation) -> FieldSurface.Mask {
        let style = Renderer.roadStyle(for: .bronze)
        let segments = RoadBuilder.segments(for: simulation, terrain: terrain)
        let roads = roadGeometry(segments, color: style.color, bridgeColor: style.bridge, marking: style.marking,
                                 width: style.width, surface: .forRoad(.bronze), bridge: .forEra(.bronze))
        return FieldSurface.Mask(vertices: roads.vertices, indices: roads.indices)
    }

    private func roadGeometry(_ segments: [RoadBuilder.Segment], color: SIMD3<Float>, bridgeColor: SIMD3<Float>,
                              marking: SIMD3<Float>?, width: Float, surface: RoadSurface, bridge: BridgeStyle)
        -> (vertices: [Vertex], indices: [UInt32], crossings: [RoadBridge.Crossing],
            unbridged: [SIMD2<Float>], drivePaths: [Int: RoadBridge.DrivePath], motorRoads: [ModernTraffic.Road]) {
        var vertices: [Vertex] = []
        var indices: [UInt32] = []
        var crossings: [RoadBridge.Crossing] = []
        var unbridged: [SIMD2<Float>] = []
        var drivePaths: [Int: RoadBridge.DrivePath] = [:]
        var motorRoads: [ModernTraffic.Road] = []

        for (segmentID, segment) in segments.enumerated() {
            var path = resample(segment)
            guard path.count >= 2 else { continue }
            let segmentWidth = max(width * segment.widthScale, 0.0008)
            let half = segmentWidth * 0.5
            var plan = bridge.isRaised ? RoadBridge.plan(path, half: half, scene: self) : nil
            if let initial = plan, initial.needsLeadingApproach || initial.needsTrailingApproach {
                var extended = segment
                if initial.needsLeadingApproach {
                    let approach = RoadBridge.retainedApproach(Array(segment.leadingApproach.reversed()),
                        from: segment.points[0], half: half, field: riverField)
                    extended.points.insert(contentsOf: approach.reversed(), at: 0)
                }
                if initial.needsTrailingApproach {
                    extended.points += RoadBridge.retainedApproach(segment.trailingApproach,
                        from: segment.points.last!, half: half, field: riverField)
                }
                if extended.points.count != segment.points.count {
                    path = resample(extended)
                    plan = RoadBridge.plan(path, half: half, scene: self)
                }
            }
            let roadBase = vertices.count

            if surface == .dirt && !bridge.isRaised {
                appendRibbon(path, half: half * 0.52, lateral: -half * 1.20,
                             lift: 0.0017, camber: half * 0.10,
                             color: color, surface: surface, skipPattern: 0,
                             into: &vertices, indices: &indices)
                appendRibbon(path, half: half * 0.46, lateral: half * 1.10,
                             lift: 0.0016, camber: half * 0.09,
                             color: color * 0.96, surface: surface, skipPattern: 1,
                             into: &vertices, indices: &indices)
            } else {
                appendRibbon(path, half: half, lateral: 0,
                             lift: 0.0019, camber: half * 0.12,
                             color: color, surface: surface, skipPattern: 0,
                             minimumHeights: plan?.minimumHeights,
                             into: &vertices, indices: &indices)
            }

            if surface == .dirt || surface == .gravel {
                // Steeper ground gets taller banks, reading as a hollow way.
                let slope = terrain.grade(from: path.first!, to: path.last!)
                let bankLift = 0.0014 + min(slope, 1.0) * 0.0025
                for side in [Float(-1), Float(1)] {
                    appendRibbon(path, half: half * 0.34,
                                 lateral: side * half * 1.38,
                                 lift: bankLift, camber: 0,
                                 color: SIMD3(0.32, 0.27, 0.19),
                                 surface: .dirt, skipPattern: 0,
                                 blockedStrips: plan?.blockedStrips ?? [],
                                 into: &vertices, indices: &indices)
                }
            }

            if let marking {
                appendMarkings(path, color: marking, width: segmentWidth,
                               blockedStrips: plan?.blockedStrips ?? [],
                               into: &vertices, indices: &indices)
            }

            if let plan {
                if !plan.spans.isEmpty {
                    drivePaths[segmentID] = RoadBridge.drivePath(plan, roadBase: roadBase, vertices: vertices)
                }
                crossings += RoadBridge.append(plan, roadBase: roadBase, half: half, style: bridge,
                                               color: bridgeColor, scene: self, vertices: &vertices, indices: &indices)
                let gaps = plan.wetStrips.filter { i in
                    !plan.spans.contains { $0.rows.contains(i) && $0.rows.contains(i + 1) }
                }
                unbridged += gaps.map { (path[$0] + path[$0 + 1]) * 0.5 }
                if surface == .asphalt && gaps.isEmpty {
                    let metres = RiverGraph.metresPerUnit
                    let decks = plan.spans.map { span in
                        (plan.rows[span.rows.lowerBound].distance * metres)...(plan.rows[span.rows.upperBound].distance * metres)
                    }
                    let key = UInt64(UInt32(bitPattern: segment.from)) << 32 | UInt64(UInt32(bitPattern: segment.to))
                    motorRoads.append(.init(key: key, rows: plan.rows, halfWidth: half * metres, decks: decks))
                }
            } else {
                appendFords(path, color: bridgeColor, halfWidth: half, into: &vertices, indices: &indices)
            }
        }

        return indices.isEmpty ? ([], [], [], [], [:], []) : (vertices, indices, crossings, unbridged, drivePaths, motorRoads)
    }

    /// A cambered five-vertex ribbon: shoulders, wheel tracks and a raised
    /// crown. `skipPattern` punches gaps into braided dirt tracks.
    private func appendRibbon(_ path: [SIMD2<Float>],
                              half: Float,
                              lateral: Float,
                              lift: Float,
                              camber: Float,
                              color: SIMD3<Float>,
                              surface: RoadSurface,
                              skipPattern: Int,
                              minimumHeights: [Float]? = nil,
                              blockedStrips: Set<Int> = [],
                              into vertices: inout [Vertex],
                              indices: inout [UInt32]) {
        let up = SIMD3<Float>(0, 1, 0)
        let across: [Float] = [1, 0.62, 0, -0.62, -1]
        let surfaceValue = Float(surface.rawValue)
        let base = UInt32(vertices.count)
        var travelled: Float = 0

        for i in 0..<path.count {
            if i > 0 { travelled += simd_distance(path[i], path[i - 1]) }
            let row = RoadBridge.row(path, at: i)
            let side = row.side
            let centre = row.edge(lateral)

            var highest = terrain.interpolatedHeight(x: centre.x, z: centre.y)
            for t in across {
                let p = centre + side * (t * half)
                highest = max(highest, terrain.interpolatedHeight(x: p.x, z: p.y))
            }

            let grainRaw = sin(centre.x * 12.9898 + centre.y * 78.233) * 43_758.547
            let grain = grainRaw - floor(grainRaw)
            let shade = 0.91 + 0.16 * grain

            for t in across {
                let p = centre + side * (t * half)
                let crown = 1 - pow(abs(t), 1.6)
                let y = max(highest + lift, minimumHeights?[i] ?? -.infinity) + camber * crown
                vertices.append(Vertex(position: SIMD3(p.x, y, p.y),
                                       normal: up,
                                       color: SIMD4(color * shade, surfaceValue),
                                       uv: SIMD2((1 - t) * 0.5,
                                                 travelled / max(half * 2, 0.0008))))
            }

            if i == 0 { continue }
            if blockedStrips.contains(i - 1) { continue }
            if skipPattern > 0 && (i / 5) % 3 == skipPattern - 1 { continue }
            for k in 0..<4 {
                let a = base + UInt32((i - 1) * 5 + k)
                let b = a + 1
                let c = a + 5
                let d = c + 1
                indices.append(contentsOf: [a, c, b, b, c, d])
            }
        }
    }

    func rebuildStreets(_ lines: [CityBuilder.StreetLine],
                        color: SIMD3<Float>,
                        surface: RoadSurface,
                        clearance: FieldSurface.Mask = FieldSurface.Mask(),
                        draped: Bool = false,
                        drapedLineIndices: Set<Int> = []) throws {
        var vertices: [Vertex] = []
        var indices: [UInt32] = []
        for (lineIndex, line) in lines.enumerated() where !draped && !drapedLineIndices.contains(lineIndex) {
            let path = line.points
            guard path.count >= 2 else { continue }
            let half = max(line.width, 0.0008) * 0.5
            let lift: Float = 0.0014 + Float(lineIndex % 6) * 0.000025

            appendRibbon(path, half: half, lateral: 0,
                         lift: lift, camber: half * 0.10,
                         color: color, surface: surface, skipPattern: 0,
                         into: &vertices, indices: &indices)

            // Kerbs and gutters from the classical era on.
            if surface != .dirt && surface != .asphalt {
                for side in [Float(-1), Float(1)] {
                    appendRibbon(path, half: max(half * 0.10, 0.00014),
                                 lateral: side * half * 1.16,
                                 lift: lift + 0.00055, camber: 0.00015,
                                 color: SIMD3(0.38, 0.37, 0.34),
                                 surface: .romanStone, skipPattern: 0,
                                 into: &vertices, indices: &indices)
                }
            }
        }

        if !draped { FieldSurface.exclude(clearance, from: &vertices, indices: &indices) }
        if draped || !drapedLineIndices.isEmpty {
            let grounded = draped ? lines : lines.enumerated().compactMap {
                drapedLineIndices.contains($0.offset) ? $0.element : nil
            }
            var reserved = clearance
            reserved.insert(riverBankFootprint)
            let mesh = ClassicalPaving.streets(grounded, colour: color, scene: self,
                                              reserved: reserved, material: surface)
            let indexOffset = UInt32(vertices.count)
            vertices.append(contentsOf: mesh.vertices)
            indices.append(contentsOf: mesh.indices.map { $0 + indexOffset })
        }
        activityStreets = FieldSurface.Mask()
        guard vertices.count >= 3, indices.count >= 3 else {
            streetMesh = nil
            return
        }
        streetMesh = nil
        streetMesh = try Mesh(device: device, vertices: vertices, indices: indices)
        activityStreets = FieldSurface.Mask(mesh: streetMesh)
    }

    func rebuildClassicalPaving(_ paving: ClassicalPaving.MeshData) throws {
        classicalPavingMesh = nil
        guard !paving.indices.isEmpty else { return }
        classicalPavingMesh = try Mesh(device: device, vertices: paving.vertices, indices: paving.indices)
        activityStreets.insert(vertices: paving.vertices, indices: paving.indices)
    }

    func cutStreets(around buildings: FieldSurface.Mask, inlay: SIMD4<Float>? = nil) throws {
        guard let mesh = streetMesh, let buffer = mesh.indexBuffer else { return }
        let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        let indices = buffer.contents().assumingMemoryBound(to: UInt32.self)
        var clippedVertices = Array(UnsafeBufferPointer(start: vertices, count: mesh.vertexCount))
        var clippedIndices = Array(UnsafeBufferPointer(start: indices, count: mesh.indexCount))
        FieldSurface.exclude(buildings, from: &clippedVertices, indices: &clippedIndices, inlay: inlay)
        streetMesh = clippedIndices.isEmpty ? nil : try Mesh(device: device, vertices: clippedVertices,
                                                             indices: clippedIndices)
        activityStreets = FieldSurface.Mask(mesh: streetMesh)
        activityStreets.insert(FieldSurface.Mask(mesh: yardMesh))
    }

    func rebuildClassicalArena(_ plan: ClassicalAmphitheatre.Plan?) throws {
        classicalArena = nil
        guard let plan else { return }
        let banks = try Mesh(device: device, vertices: plan.banks)
        let ground = try Mesh(device: device, vertices: plan.ground.vertices, indices: plan.ground.indices)
        classicalArena = (plan, banks, ground)
        activityStreets.insert(vertices: plan.ground.vertices, indices: plan.ground.indices)
    }

    func rebuildClassicalApproaches(_ paving: ClassicalPaving.MeshData) throws {
        classicalApproachMesh = nil
        guard !paving.indices.isEmpty else { return }
        classicalApproachMesh = try Mesh(device: device, vertices: paving.vertices, indices: paving.indices)
        activityStreets.insert(vertices: paving.vertices, indices: paving.indices)
    }

    func rebuildClassicalAqueducts(_ supplies: [ClassicalAqueduct.Supply]) throws {
        classicalAqueductMesh = nil
        let vertices = supplies.flatMap(\.channel)
        if !vertices.isEmpty { classicalAqueductMesh = try Mesh(device: device, vertices: vertices) }
    }

    func rebuildClassicalLanding(_ port: ClassicalWaterfront.Port?) throws {
        classicalLandingMesh = nil
        guard let deck = port?.deck else { return }
        classicalLandingMesh = try Mesh(device: device, vertices: deck.vertices, indices: deck.indices)
    }

    func rebuildNeolithicYards(_ entrances: [NeolithicYards.Entrance], boxes: [InstanceData]) throws {
        yardMesh = nil
        neolithicYards = NeolithicYards.build(entrances, boxes: boxes, scene: self)
        try submitCourtyardGround(neolithicYards.surfaces)
    }

    func rebuildBronzeCourts(_ patches: [FieldSurface.GroundPatch]) throws {
        try submitCourtyardGround(patches)
    }

    private func submitCourtyardGround(_ patches: [FieldSurface.GroundPatch]) throws {
        guard !patches.isEmpty else { return }
        let mesh = FieldSurface.drape(patches, scene: self,
                                     roads: activityRoads, streets: activityStreets)
        guard !mesh.indices.isEmpty else { return }
        yardMesh = try Mesh(device: device, vertices: mesh.vertices, indices: mesh.indices)
        activityStreets = FieldSurface.Mask(mesh: yardMesh)
    }

    func submitRenaissanceYards(_ ground: ClassicalPaving.MeshData) throws {
        guard !ground.indices.isEmpty else { return }
        yardMesh = try Mesh(device: device, vertices: ground.vertices, indices: ground.indices)
        activityStreets.insert(vertices: ground.vertices, indices: ground.indices)
    }

    func rebuildBronzeEnclosures(_ geometry: CityBuilder.Geometry, seed: UInt64,
                                  site: BronzeLayout.Site?) throws {
        bronzeEnclosureMesh = nil
        bronzeAccessMesh = nil
        bronzePens = []
        guard var site, !geometry.bronzeLayout.courts.isEmpty else { return }
        for path in geometry.buildings.keys.sorted() {
            let bounds = RiverPlacement.authoredBounds(path)
            for instance in geometry.buildings[path, default: []] {
                site.solid.insertFootprint(RiverPlacement.transformed(bounds, by: instance.model))
            }
        }
        for box in geometry.boxes {
            site.solid.insertFootprint(RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: box.model))
        }
        let gable = RiverPlacement.bounds(Geometry.gable())
        for ruin in geometry.gables {
            site.solid.insertFootprint(RiverPlacement.transformed(gable, by: ruin.model))
        }
        let ground = BronzeEnclosures.Site(ground: site, crops: FieldSurface.Mask(mesh: fieldMesh),
                                           paths: activityStreets)
        let roads = activityRoads
        let streets = activityStreets
        var accessVertices: [Vertex] = []
        var accessIndices: [UInt32] = []
        let pens = BronzeEnclosures.plan(courts: geometry.bronzeLayout.courts, seed: seed, site: ground) { pen in
            let access = FieldSurface.drape(BronzeEnclosures.accessPatches(pen), scene: self,
                                            roads: roads, streets: streets)
            guard !access.indices.isEmpty else { return false }
            let mask = FieldSurface.Mask(vertices: access.vertices, indices: access.indices)
            // A clipped approach must still reach the inside of its gate.
            guard pen.access.allSatisfy({ walk in
                walk.samples(step: 0.20 / RiverGraph.metresPerUnit).allSatisfy {
                    streets.covers($0) || mask.covers($0)
                }
            }) else { return false }
            let base = UInt32(accessVertices.count)
            accessVertices.append(contentsOf: access.vertices)
            accessIndices.append(contentsOf: access.indices.map { base + $0 })
            return true
        }
        guard !pens.isEmpty else { return }
        let vertices = BronzeEnclosures.mesh(pens, seed: seed, ground: renderedTerrainHeight(at:))
        let banks = try Mesh(device: device, vertices: vertices)
        let access = try Mesh(device: device, vertices: accessVertices, indices: accessIndices)
        bronzeEnclosureMesh = banks
        bronzeAccessMesh = access
        bronzePens = pens
    }

    var activityRoads: FieldSurface.Mask { roadFieldMask ?? FieldSurface.Mask(mesh: roadMesh) }

    func rebuildBronzeCommunal(_ geometry: CityBuilder.Geometry, year: Float, seed: UInt64,
                               site: BronzeLayout.Site?, people: [BronzePeople.Routine],
                               harvest: [BronzeHarvest.Station], herds: [BronzeHerds.Group]) throws {
        bronzeCommunal = nil
        guard year >= 1700 && year < 2000, var site else { return }
        let fields = FieldSurface.Mask(mesh: fieldMesh)
        let cereals = FieldSurface.Mask(mesh: cerealMesh)
        for path in geometry.buildings.keys.sorted() {
            let bounds = RiverPlacement.authoredBounds(path)
            for instance in geometry.buildings[path, default: []] {
                site.solid.insertFootprint(RiverPlacement.transformed(bounds, by: instance.model))
            }
        }
        for box in geometry.boxes {
            site.solid.insertFootprint(RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: box.model))
        }
        let gable = RiverPlacement.bounds(Geometry.gable())
        for ruin in geometry.gables {
            site.solid.insertFootprint(RiverPlacement.transformed(gable, by: ruin.model))
        }
        for pen in bronzePens {
            for polygon in BronzeEnclosures.footprints(pen) { site.solid.insertFootprint(polygon) }
            for walk in pen.access { site.solid.insertFootprint(walk.outline) }
        }
        for routine in people { site.solid.insertFootprint(routine.clearance) }
        let bundles = RiverPlacement.authoredBounds(NeolithicHarvest.Part.sheaves.path)
        for station in harvest {
            site.solid.insertFootprint(RiverPlacement.transformed(bundles, by: station.bundles.model))
        }
        for group in herds {
            site.solid.insertFootprint(group.outline)
            for route in group.routes.compactMap({ $0 }) { site.solid.insertFootprint(route.outline) }
        }
        let paths = activityStreets
        let roads = activityRoads
        var submittedGround: (vertices: [Vertex], indices: [UInt32]) = ([], [])
        let plan = BronzeCommunal.plan(year: year, seed: seed, courts: geometry.bronzeLayout.courts,
                                       site: site, paths: paths) { candidate in
            let used = [candidate.reserve] + candidate.access.map(\.outline)
            guard !used.contains(where: { fields.intersectsFootprint($0) || cereals.intersectsFootprint($0) })
            else { return false }
            let ground = FieldSurface.drape(candidate.groundPatches, scene: self, roads: roads, streets: paths)
            let mask = FieldSurface.Mask(vertices: ground.vertices, indices: ground.indices)
            let courtSamples = candidate.court.map { candidate.centre + ($0 - candidate.centre) * 0.91 }
            guard mask.covers(candidate.centre), courtSamples.allSatisfy(mask.covers),
                  candidate.access.allSatisfy({ walk in
                      walk.samples().allSatisfy { mask.covers($0) || paths.covers($0) }
                  }) else { return false }
            submittedGround = ground
            return true
        }
        guard let plan else { return }
        let banks = BronzeEnclosures.mesh(boundaries: [(plan.origin.town, [plan.boundary])],
            seed: seed, scale: BronzeCommunal.bankScale, ground: renderedTerrainHeight(at:))
        bronzeCommunal = (plan, try Mesh(device: device, vertices: banks),
                          try Mesh(device: device, vertices: submittedGround.vertices, indices: submittedGround.indices))
    }

    func rebuildFields(_ plots: [InstanceData], recordFootprint: Bool = false,
                       reservedPad: [SIMD2<Float>]? = nil) throws {
        // A previous field mesh might cross a road rebuilt this frame.
        fieldMesh = nil
        activityFields = FieldSurface.Mask()
        guard !plots.isEmpty else { return }
        let roads = roadFieldMask ?? FieldSurface.Mask(mesh: roadMesh)
        roadFieldMask = roads
        var exclusion = activityStreets
        if let reservedPad { exclusion.insertFootprint(reservedPad) }
        let fields = FieldSurface.build(plots, scene: self, roads: roads,
                                        streets: exclusion)
        fieldMesh = fields.indices.isEmpty ? nil : try Mesh(device: device, vertices: fields.vertices,
                                                           indices: fields.indices)
        if recordFootprint { activityFields = FieldSurface.Mask(mesh: fieldMesh) }
    }

    func rebuildMedievalFields(_ fields: ClassicalPaving.MeshData) throws {
        fieldMesh = nil
        activityFields = FieldSurface.Mask()
        guard !fields.indices.isEmpty else { return }
        let mesh = try Mesh(device: device, vertices: fields.vertices, indices: fields.indices)
        fieldMesh = mesh
        activityFields = FieldSurface.Mask(mesh: mesh)
    }

    func rebuildCerealBeds(_ plots: [NeolithicHarvest.Plot]) throws {
        cerealMesh = nil
        guard !plots.isEmpty else { return }
        let fields = FieldSurface.drape(plots.map(\.soil), scene: self, roads: activityRoads,
                                       streets: activityStreets)
        if !fields.indices.isEmpty {
            cerealMesh = try Mesh(device: device, vertices: fields.vertices, indices: fields.indices)
        }
    }

    /// Dashed centre line for modern roads.
    private func appendMarkings(_ path: [SIMD2<Float>],
                                color: SIMD3<Float>,
                                width: Float,
                                blockedStrips: Set<Int>,
                                into vertices: inout [Vertex],
                                indices: inout [UInt32]) {
        let lift: Float = 0.0024
        let half = max(width, 0.0003) * 0.5
        let up = SIMD3<Float>(0, 1, 0)
        let dash: Float = 0.005
        let gap: Float = 0.008

        var distanceToNext: Float = 0.003

        for i in 0..<(path.count - 1) {
            let a = path[i]
            let b = path[i + 1]
            let d = simd_distance(a, b)
            guard d > 1e-6 else { continue }
            let dir = (b - a) / d
            let side = SIMD2<Float>(-dir.y, dir.x)

            var t: Float = 0
            while t + distanceToNext <= d {
                t += distanceToNext
                distanceToNext = dash + gap
                if blockedStrips.contains(i) || (t + dash > d && blockedStrips.contains(i + 1)) { continue }

                let p = a + dir * t
                let y = terrain.interpolatedHeight(x: p.x, z: p.y) + lift
                let l = p + side * half
                let r = p - side * half
                let l2 = l + dir * dash
                let r2 = r + dir * dash

                let base = UInt32(vertices.count)
                let paint = Float(RoadSurface.paint.rawValue)
                vertices.append(Vertex(position: SIMD3(l.x, y, l.y), normal: up, color: SIMD4(color, paint)))
                vertices.append(Vertex(position: SIMD3(r.x, y, r.y), normal: up, color: SIMD4(color, paint)))
                vertices.append(Vertex(position: SIMD3(r2.x, y, r2.y), normal: up, color: SIMD4(color, paint)))
                vertices.append(Vertex(position: SIMD3(l2.x, y, l2.y), normal: up, color: SIMD4(color, paint)))
                indices.append(contentsOf: [base, base + 2, base + 1,
                                            base, base + 3, base + 2])
            }
            distanceToNext -= (d - t)
        }
    }

    private func resample(_ segment: RoadBuilder.Segment) -> [SIMD2<Float>] {
        Self.roadPath(segment, field: riverField)
    }

    static func roadPath(_ segment: RoadBuilder.Segment, field: RiverChannel.Field) -> [SIMD2<Float>] {
        var path: [SIMD2<Float>] = []
        for i in 0..<(segment.points.count - 1) {
            let a = segment.points[i]
            let b = segment.points[i + 1]
            let d = simd_distance(a, b)
            let roadSpacing = 6 / RiverChannel.metresPerUnit // 6 m regular road rows
            let steps = max(Int((d / roadSpacing).rounded(.up)), 1)
            var stops = (0..<steps).map { Float($0) / Float(steps) }
            for interval in field.wetIntervals(from: a, to: b) {
                stops.append(contentsOf: [interval.lowerBound, (interval.lowerBound + interval.upperBound) * 0.5, interval.upperBound])
            }
            stops.sort()
            var previous: Float = -.infinity
            for t in stops where t < 1 && (t - previous) * d > 0.0001 / RiverChannel.metresPerUnit {
                path.append(a + (b - a) * t)
                previous = t
            }
        }
        if let last = segment.points.last { path.append(last) }
        return path
    }

    /// Gravel fans keep early-era fords distinct from raised bridges.
    private func appendFords(_ path: [SIMD2<Float>],
                             color: SIMD3<Float>,
                             halfWidth: Float,
                             into vertices: inout [Vertex],
                             indices: inout [UInt32]) {
        let lift: Float = 0.0018
        let up = SIMD3<Float>(0, 1, 0)
        var i = 0

        // Cross the rendered water surface, not the narrower raster mask.
        // The smoothed channel can reach several metres beyond the D8 cells;
        // a deck keyed to the raster stops at the waterline and leaves the
        // road running under the sheet.
        func inChannel(_ p: SIMD2<Float>) -> Bool {
            guard let surface = riverField.surface(at: p) else { return false }
            return surface.distance < 2.0 / RiverChannel.metresPerUnit
        }

        func waterAt(_ p: SIMD2<Float>) -> Float {
            riverField.nearbyLevel(at: p, margin: 2 / RiverChannel.metresPerUnit) ?? -Float.greatestFiniteMagnitude
        }

        while i < path.count {
            if !inChannel(path[i]) {
                i += 1
                continue
            }

            var j = i
            while j < path.count && inChannel(path[j]) {
                j += 1
            }

            let start = max(i - 1, 0)
            let end = min(j, path.count - 1)
            let count = end - start + 1
            guard count >= 2 else { i = j; continue }

            // A road running parallel to the river inside the same margin is
            // not a crossing. Reject spans far longer than any bridge and
            // leave the road to follow the bank.
            var span: Float = 0
            for k in start..<end {
                span += simd_distance(path[k], path[k + 1])
            }
            guard span < 120 / RiverChannel.metresPerUnit else { i = j; continue }

            // Ford: a wide, flat gravel fan across the water.
            let base = UInt32(vertices.count)
            let fordHalf = halfWidth * 2.0
            for k in 0..<count {
                let idx = start + k
                let p = path[idx]
                let prev = path[max(idx - 1, start)]
                let next = path[min(idx + 1, end)]
                var dir = next - prev
                let len = simd_length(dir)
                if len < 1e-6 { dir = SIMD2(1, 0) } else { dir /= len }
                let side = SIMD2(-dir.y, dir.x)
                let y = max(terrain.interpolatedHeight(x: p.x, z: p.y),
                            waterAt(p)) + lift * 0.10
                let l = p + side * fordHalf
                let r = p - side * fordHalf
                let value = Float(RoadSurface.gravel.rawValue)
                vertices.append(Vertex(position: SIMD3(l.x, y, l.y),
                                       normal: up, color: SIMD4(color * 0.92, value),
                                       uv: SIMD2(0, Float(k) * 0.5)))
                vertices.append(Vertex(position: SIMD3(r.x, y, r.y),
                                       normal: up, color: SIMD4(color * 0.92, value),
                                       uv: SIMD2(1, Float(k) * 0.5)))
            }
            for k in 0..<(count - 1) {
                let a = base + UInt32(k * 2)
                let b = a + 1
                let c = a + 2
                let d = a + 3
                indices.append(contentsOf: [a, c, b, b, c, d])
            }
            i = j
        }
    }

    // MARK: - Rail

    private(set) var railMesh: Mesh?

    /// Ballast, two steel rails and sleepers along a path. The train itself is
    /// instanced by the renderer and moves along the same path.
    func rebuildRail(_ path: [SIMD2<Float>], color: SIMD3<Float>,
                     industrial: [IndustrialRail.Row]? = nil) throws {
        guard path.count >= 2 else {
            railMesh = nil
            return
        }

        var vertices: [Vertex] = []
        var indices: [UInt32] = []

        let lift: Float = 0.0012
        let up = SIMD3<Float>(0, 1, 0)
        let half: Float = 0.0018
        let gauge: Float = 0.0009
        let railWidth: Float = 0.00030
        let steel = SIMD3<Float>(0.62, 0.62, 0.66)
        let sleeperColour = SIMD3<Float>(0.28, 0.22, 0.16)

        func direction(_ i: Int) -> SIMD2<Float> {
            let prev = path[max(i - 1, 0)]
            let next = path[min(i + 1, path.count - 1)]
            var dir = next - prev
            let len = simd_length(dir)
            return len < 1e-6 ? SIMD2(1, 0) : dir / len
        }

        func surface(_ p: SIMD2<Float>, _ side: SIMD2<Float>, _ halfWidth: Float) -> Float {
            let l = p + side * halfWidth
            let r = p - side * halfWidth
            return max(terrain.interpolatedHeight(x: l.x, z: l.y),
                       max(terrain.interpolatedHeight(x: r.x, z: r.y),
                           terrain.interpolatedHeight(x: p.x, z: p.y)))
        }

        // Ballast.
        let base = UInt32(vertices.count)
        for i in 0..<path.count {
            let dir = direction(i)
            let side = SIMD2<Float>(-dir.y, dir.x)
            let p = path[i]
            let y = industrial?[i].height ?? surface(p, side, half) + lift
            let l = p + side * half
            let r = p - side * half
            vertices.append(Vertex(position: SIMD3(l.x, y, l.y), normal: up, color: SIMD4(color, 1)))
            vertices.append(Vertex(position: SIMD3(r.x, y, r.y), normal: up, color: SIMD4(color, 1)))
        }
        for i in 0..<(path.count - 1) {
            let a = base + UInt32(i * 2)
            let b = a + 1
            let c = a + 2
            let d = a + 3
            indices.append(contentsOf: [a, c, b, b, c, d])
        }

        // Rails.
        for sideSign in [Float(-1), Float(1)] {
            let railBase = UInt32(vertices.count)
            for i in 0..<path.count {
                let dir = direction(i)
                let side = SIMD2<Float>(-dir.y, dir.x)
                let centre = path[i] + side * (gauge * sideSign)
                let y = industrial.map { $0[i].height + IndustrialRail.railRise }
                    ?? surface(centre, side, railWidth) + lift + 0.0005
                let l = centre + side * (railWidth * 0.5)
                let r = centre - side * (railWidth * 0.5)
                vertices.append(Vertex(position: SIMD3(l.x, y, l.y), normal: up, color: SIMD4(steel, 1)))
                vertices.append(Vertex(position: SIMD3(r.x, y, r.y), normal: up, color: SIMD4(steel, 1)))
            }
            for i in 0..<(path.count - 1) {
                let a = railBase + UInt32(i * 2)
                let b = a + 1
                let c = a + 2
                let d = a + 3
                indices.append(contentsOf: [a, c, b, b, c, d])
            }
        }

        // Sleepers.
        var travelled: Float = 0
        var nextSleeper: Float = industrial == nil ? 0.003 : 0.7 / IndustrialRail.metres
        let sleeperLength: Float = 0.0007

        for i in 0..<(path.count - 1) {
            let a = path[i]
            let b = path[i + 1]
            let d = simd_distance(a, b)
            guard d > 1e-6 else { continue }
            let dir = (b - a) / d
            let side = SIMD2<Float>(-dir.y, dir.x)

            while nextSleeper <= travelled + d {
                let t = (nextSleeper - travelled) / d
                let p = a + (b - a) * t
                let y = industrial.map { rows in
                    rows[i].height + (rows[i + 1].height - rows[i].height) * t + 0.09 / IndustrialRail.metres
                } ?? surface(p, side, half) + lift + 0.0002
                let l = p + side * (half * 0.95)
                let r = p - side * (half * 0.95)
                let bl = l - dir * (sleeperLength * 0.5)
                let br = r - dir * (sleeperLength * 0.5)
                let fl = l + dir * (sleeperLength * 0.5)
                let fr = r + dir * (sleeperLength * 0.5)
                let sb = UInt32(vertices.count)
                vertices.append(Vertex(position: SIMD3(bl.x, y, bl.y), normal: up, color: SIMD4(sleeperColour, 1)))
                vertices.append(Vertex(position: SIMD3(br.x, y, br.y), normal: up, color: SIMD4(sleeperColour, 1)))
                vertices.append(Vertex(position: SIMD3(fr.x, y, fr.y), normal: up, color: SIMD4(sleeperColour, 1)))
                vertices.append(Vertex(position: SIMD3(fl.x, y, fl.y), normal: up, color: SIMD4(sleeperColour, 1)))
                indices.append(contentsOf: [sb, sb + 2, sb + 1, sb, sb + 3, sb + 2])
                nextSleeper += industrial == nil ? 0.006 : 1.4 / IndustrialRail.metres
            }
            travelled += d
        }

        if let industrial {
            for sign: Float in [-1, 1] {
                let base = UInt32(vertices.count)
                for row in industrial {
                    let top = row.point + row.side * (IndustrialRail.halfWidth * sign)
                    let foot = row.point + row.side * (IndustrialRail.shoulder * sign)
                    let bottom = renderedTerrainHeight(at: foot)
                    let topVertex = Vertex(position: SIMD3(top.x, row.height, top.y), normal: up, color: SIMD4(color, 1))
                    let footVertex = Vertex(position: SIMD3(foot.x, bottom, foot.y), normal: up, color: SIMD4(color * 0.82, 1))
                    vertices.append(sign > 0 ? footVertex : topVertex)
                    vertices.append(sign > 0 ? topVertex : footVertex)
                }
                for i in 0..<(industrial.count - 1) {
                    let a = base + UInt32(i * 2), b = a + 1, c = a + 2, d = a + 3
                    indices += [a, c, b, b, c, d]
                }
            }
        }

        railMesh = try Mesh(device: device, vertices: vertices, indices: indices)
    }

}
