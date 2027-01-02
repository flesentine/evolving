import Foundation
import Metal
import MetalKit
import QuartzCore

/// A mesh plus the instance buffer that feeds it.
final class InstanceBatch {
    let mesh: Mesh
    private(set) var buffer: MTLBuffer
    private(set) var count: Int = 0

    init(mesh: Mesh, device: MTLDevice, capacity: Int = 64) {
        self.mesh = mesh
        self.buffer = device.makeBuffer(length: MemoryLayout<InstanceData>.stride * max(capacity, 1),
                                        options: .storageModeShared)!
    }

    func update(_ instances: [InstanceData], device: MTLDevice) {
        let stride = MemoryLayout<InstanceData>.stride
        let needed = stride * instances.count

        if needed > buffer.length {
            let capacity = max(needed * 3 / 2, stride * 256)
            guard let bigger = device.makeBuffer(length: capacity, options: .storageModeShared) else { return }
            buffer = bigger
        }

        if !instances.isEmpty {
            instances.withUnsafeBytes { raw in
                buffer.contents().copyMemory(from: raw.baseAddress!, byteCount: needed)
            }
        }
        count = instances.count
    }
}

/// Owns the render pipelines and the scene, and can draw either into an
/// `MTKView` (screen saver) or into an offscreen texture (snapshot tooling).
final class Renderer: NSObject, MTKViewDelegate {
    /// Opt-in timing from Metal's presentation callback. Callbacks can run
    /// off the main thread and Metal reports zero for a dropped presentation.
    private final class FramePresentations {
        private let lock = NSLock()
        private var count = 0
        private var first: CFTimeInterval = 0

        func record(_ time: CFTimeInterval) {
            guard time > 0 else { return }
            lock.withLock {
                if first == 0 || time < first { first = time }
                count += 1
            }
        }

        var presentedCount: Int { lock.withLock { count } }
        var firstPresentedTime: CFTimeInterval { lock.withLock { first } }
    }

    private let presentations = ProcessInfo.processInfo.environment["EVOLVING_MEASURE_PRESENTATION"] == "1"
        ? FramePresentations() : nil

    var presentedFrameCount: Int { presentations?.presentedCount ?? 0 }
    var firstFramePresentedTime: CFTimeInterval { presentations?.firstPresentedTime ?? 0 }

    /// Must stay byte-identical to `struct FrameUniforms` in Shaders.metal.
    struct FrameUniforms {
        var viewProjection: simd_float4x4
        var lightViewProjection: simd_float4x4
        var inverseViewProjection: simd_float4x4
        var cameraAndTime: SIMD4<Float>
        var sunAndPad: SIMD4<Float>
        var night: SIMD4<Float>
        var shadow: SIMD4<Float>
        var closeLightViewProjection: simd_float4x4
        var closeShadow: SIMD4<Float>
        var twilight: SIMD4<Float> // dawn, dusk, lamp grid side, liquid precipitation
        var atmosphere = SIMD4<Float>.zero // Information Age, snow intensity, occupied rooms, reserved
    }

    /// Must stay byte-identical to `struct PostUniforms` in Shaders.metal.
    struct PostUniforms {
        var params: SIMD4<Float>   // focusY, band, feather, maxBlurPixels
        var extra: SIMD4<Float>    // time, vignette, bloom, unused
        var view: SIMD4<Float>     // sceneScale, grain, unused, unused
        var grade: SIMD4<Float>    // warmth, contrast, saturation, unused
    }

    struct Camera {
        var eye: SIMD3<Float>
        var target: SIMD3<Float>
        var fov: Float
    }

    private struct CarPath {
        var start: SIMD2<Float>
        var end: SIMD2<Float>
        var length: Float
        var speed: Float
        var phase: Float
        var colour: SIMD3<Float>
        var isCart: Bool
        var bridgeRoute: RoadBridge.DrivePath?
    }

    private struct BoatPath {
        var radius: Float
        var speed: Float
        var phase: Float
    }

    let context: MetalContext
    let scene: WorldScene

    let boxBatch: InstanceBatch
    let coneBatch: InstanceBatch
    private let identityBatch: InstanceBatch
    private var roadIdentityBuffer: MTLBuffer?
    private var yardIdentityBuffer: MTLBuffer?
    private var enclosureIdentityBuffer: MTLBuffer?
    private var streetIdentityBuffer: MTLBuffer?
    private lazy var landingIdentityBuffer = Renderer.makeIdentityBuffer(device: context.device, material: 0)
    private var fieldIdentityBuffer: MTLBuffer?
    private var cerealIdentityBuffer: MTLBuffer?
    private var railIdentityBuffer: MTLBuffer?
    private var riverIdentityBuffer: MTLBuffer?
    private var bankIdentityBuffer: MTLBuffer?
    private var distantTowers: [String: Mesh] = [:]
    private(set) var towerDraws: [(path: String, range: Range<Int>, mesh: Mesh)] = []
    private var buildingBatches: [(path: String, batch: InstanceBatch)] = []
    private var nearbyBuildings: Set<String> = []
    private var dynamicScale: Float = 1.0
    private var smoothedFrameMS: Double = 16
    private var frameSamples: Int = 0
    private var buildingAtlas: MTLTexture?
    private var signAtlas: MTLTexture?
    private var townSignTexture: MTLTexture?
    private var townSignCells: [Int32: Int] = [:]
    private var signalTemplate: [InstanceData] = []
    private var signalBaseBias: [Float] = []
    private var signalLearnedBias: [Float] = []
    private var buildingNormal: MTLTexture?
    private var buildingRoughness: MTLTexture?
    private var groundAlbedo: MTLTexture?
    private var groundFine: MTLTexture?
    private var groundFineNormal: MTLTexture?
    private var groundNormal: MTLTexture?
    private var rockAlbedo: MTLTexture?
    private var rockNormal: MTLTexture?

    /// Local hour used to place the sun. `nil` follows the real clock.
    var hourOverride: Float?

    /// Season 0 (midsummer) … 1 (midwinter). `nil` follows the real month.
    var seasonOverride: Float?

    /// 0…1 precipitation override for stills; `nil` follows the real weather.
    var weatherOverride: Float?
    var referenceAnimationTime: Float?
    var showsNeolithicReference = false
    private(set) var neolithicReferenceStage: NeolithicReference.Stage?
    var showsClassicalReference = false
    private(set) var classicalReferenceStage: ClassicalReference.Stage?
    static let medievalGatePath = "variants/medieval-gate-vault"
    private(set) var medievalGates: [ClassicalFortification.Gate] = []
    private(set) var medievalParishes: [MedievalParish.Placement] = []
    private(set) var medievalManor: MedievalManor.Placement?
    private(set) var medievalTraffic = ClassicalTraffic.Plan()
    private(set) var medievalPeople: [MedievalPeople.Routine] = []
    private(set) var medievalProps: [MedievalProps.Item] = []
    private(set) var medievalQuay: MedievalQuay.Landing?
    private(set) var medievalFarms: [MedievalFarm.Holding] = []
    private(set) var medievalAccess: [MedievalPublicSpace.Access] = []
    private(set) var renaissanceReferenceStage: MedievalReference.Stage?
    private(set) var industrialReferenceStage: MedievalReference.Stage?
    // 7 m cells cover the 2 km island. The diagonal is shorter than the
    // 13 m minimum post spacing less two 1.18 m outreach arms. A cell thus
    // holds at most one bulb, and a 3x3 lookup covers the 7 m light radius.
    static let lampGridSide = 288
    static let lampCellMetres: Float = 7
    private(set) var lampGrid: MTLBuffer?
    private(set) var informationLampGrid: MTLBuffer?

    private(set) var informationLamps = [ModernStreet.Lamp]()
    func submittedLamps() -> [InstanceData] { readInstances(lampBatch) }

    private func makeLampGrid(_ lamps: [ModernStreet.Lamp]) -> MTLBuffer? {
        let side = Self.lampGridSide
        guard let grid = context.device.makeBuffer(length: side * side * MemoryLayout<SIMD4<Float>>.stride,
                                                   options: .storageModeShared) else { return nil }
        let cells = grid.contents().bindMemory(to: SIMD4<Float>.self, capacity: side * side)
        cells.initialize(repeating: .zero, count: side * side)
        for lamp in lamps {
            guard let bulb = lamp.parts.first(where: { $0.color.w > 1.5 }) else { continue }
            let p = bulb.model.columns.3
            let metres = SIMD2(p.x, p.z) * RiverChannel.metresPerUnit
            let x = Int(floor(metres.x / Self.lampCellMetres)) + side / 2
            let z = Int(floor(metres.y / Self.lampCellMetres)) + side / 2
            guard (0..<side).contains(x), (0..<side).contains(z) else { continue }
            cells[z * side + x] = p
        }
        return grid
    }

    private(set) var informationTraffic = InformationTraffic()
    private(set) var informationStreet = InformationStreet.Layout()
    private(set) var modernStreet = ModernStreet.Layout()
    private(set) var modernLayout = ModernNeighbourhood.Layout()
    private(set) var industrialAccess: [IndustrialAccess.Link] = []
    private(set) var industrialMillAccess: IndustrialAccess.Link?
    private(set) var industrialRail: IndustrialRail.Plan? {
        didSet { freight = industrialRail.flatMap { IndustrialTrain($0.rows) } }
    }
    private(set) var runwayShoulders: Mesh?
    private(set) var services: [ModernServices] = []
    private(set) var powerLine: ModernPower?
    private(set) var factory: ModernFactory?
    private(set) var facilities = [InformationCivic]()
    private(set) var energy: InformationEnergy?
    private(set) var relay: InformationTelecom?
    private(set) var airport: ModernAirport?
    private(set) var modernPort: ModernPort?
    private(set) var ferry: InformationFerry?
    private(set) var waterfront: InformationWaterfront?
    private(set) var modernRail: ModernRail?
    private(set) var freight: IndustrialTrain?
    private(set) var industrialCart: IndustrialCart.Route?
    private(set) var industrialPeople: [IndustrialPeople.Routine] = []
    private(set) var industrialWharf: ClassicalWaterfront.Port?
    private(set) var industrialStation: IndustrialStation.Placement?
    private(set) var informationReference: InformationReference?
    private(set) var modernReferenceStage: MedievalReference.Stage?
    private(set) var modernIndustrial: IndustrialInheritance.Retained?
    private var observatoryBoundary: (seed: UInt64, pad: LandmarkPad?)?
    private(set) var observatory: LandmarkPad?
    private lazy var domePanels = InstanceBatch(mesh: scene.cubeMesh, device: context.device, capacity: 240)
    private lazy var domeDrums: InstanceBatch? = towerTank.map {
        InstanceBatch(mesh: $0.mesh, device: context.device, capacity: 16)
    }
    func submittedObservatory() -> [InstanceData] {
        readInstances(domePanels) + (domeDrums.map(readInstances) ?? [])
    }
    private var towerBoundary: (seed: UInt64, tower: LandmarkPad?)?
    private(set) var waterTower: LandmarkPad?
    private lazy var towerFrame = InstanceBatch(mesh: scene.cubeMesh, device: context.device, capacity: 100)
    private lazy var towerTank: InstanceBatch? = {
        guard let mesh = factoryWheels?.mesh else { return nil }
        return InstanceBatch(mesh: mesh, device: context.device, capacity: 16)
    }()
    func submittedTower() -> [InstanceData] {
        readInstances(towerFrame) + (towerTank.map(readInstances) ?? [])
    }
    private var industrialBoundary: (seed: UInt64, buildings: [IndustrialInheritance.Landmark])?
    private(set) var industrialWorks: [IndustrialWorks.Placement] = []
    private(set) var renaissanceSquares: [RenaissanceSquare.Placement] = []
    private(set) var renaissanceGates: [ClassicalFortification.Gate] = []
    private(set) var renaissanceApproaches: [ClassicalApproach.Link] = []
    private(set) var renaissancePort: ClassicalWaterfront.Port?
    private(set) var renaissanceTraffic = RenaissanceTraffic.Plan()
    private(set) var renaissanceProps: [RenaissanceProps.Item] = []
    private(set) var industrialInheritanceRejections: [RenaissanceInheritance.Rejection: Int] = [:]
    private(set) var industrialRenaissanceLandmark: RenaissanceInheritance.Landmark?
    private(set) var renaissanceMill: RenaissanceMill.Placement?
    private(set) var renaissanceYards = RenaissanceYards.Layout()
    private(set) var renaissanceHerds: [BronzeHerdMotion.Route] = []
    private(set) var renaissancePeople: [RenaissancePeople.Routine] = []
    private(set) var medievalReferenceStage: MedievalReference.Stage?
    var snowOverride: Bool?

    /// `auto` cycles the shots; the others pin one framing.
    var cameraMode: CameraMode = .auto

    /// Explicit choice from the options sheet, or auto-detected from the region.
    var southernHemisphere: Bool = Renderer.detectSouthernHemisphere()

    static func detectSouthernHemisphere() -> Bool {
        if let text = ProcessInfo.processInfo.environment["EVOLVING_HEMISPHERE"]?.lowercased() {
            return text == "south" || text == "southern"
        }
        let southern: Set<String> = [
            "AU", "NZ", "ZA", "AR", "CL", "UY", "PY", "BO", "PE", "BR",
            "EC", "ID", "PG", "FJ", "MG", "NA", "BW", "ZW", "MZ", "AO",
            "TZ", "ZM", "MW", "LS", "SZ", "TL"
        ]
        if let region = Locale.current.region?.identifier, southern.contains(region) {
            return true
        }
        return false
    }

    /// Camera override used by the snapshot tool.
    var cameraOverride: Camera?

    private struct FreeOrbit {
        var yaw: Float
        var pitch: Float
        var distance: Float
        var target: SIMD3<Float>
        var fov: Float = 48 // degrees
    }
    private var freeOrbit: FreeOrbit?
    private var lastRenderedCamera: Camera?
    private(set) var lastReviewView: RiverReviewView?
    private var reviewSeed: UInt64 = 1
    private var reviewYear: Float = 0
    var riverReviewMode: String?
    /// Controlled shader-regression fixture only; normal rendering leaves both unset.
    var validationWaterMesh: Mesh?
    var validationLegacyWaterDepth = false
    private var reviewViewport = (width: 1600, height: 1000)


    /// Take over the visible shot without jumping to a different town or FOV.
    /// Idempotent, so later gestures preserve the user's current view.
    func beginFreeCamera() {
        if freeOrbit != nil { return }
        if let current = cameraOverride ?? lastRenderedCamera {
            let offset = current.eye - current.target
            let distance = simd_length(offset)
            if distance > 0 {
                freeOrbit = FreeOrbit(yaw: atan2(offset.z, offset.x),
                    pitch: asin(min(max(offset.y / distance, -1), 1)),
                    distance: distance, target: current.target, fov: current.fov)
                applyFreeCamera()
                return
            }
        }
        let ground = scene.terrain.interpolatedHeight(x: focusPoint.x, z: focusPoint.z)
        let target = SIMD3<Float>(focusPoint.x, ground + 6 / RiverNetwork.metresPerUnit, focusPoint.z)
        let distance = max(focusRadius * 5.0, 55 / RiverNetwork.metresPerUnit)
        freeOrbit = FreeOrbit(yaw: squareAngle + 0.6, pitch: 0.55,
                              distance: distance, target: target)
        applyFreeCamera()
    }

    func orbitCamera(dx: Float, dy: Float) {
        if freeOrbit == nil { beginFreeCamera() }
        guard var orbit = freeOrbit else { return }
        orbit.yaw += dx
        // An automatic shot can start outside the manual range. Let a
        // vertical drag bring it back gradually, and keep horizontal drags level.
        let lower = min(orbit.pitch, 0.10)
        let upper = max(orbit.pitch, 1.35)
        orbit.pitch = min(max(orbit.pitch + dy, lower), upper)
        freeOrbit = orbit
        applyFreeCamera()
    }

    func zoomCamera(_ factor: Float) {
        if freeOrbit == nil { beginFreeCamera() }
        guard var orbit = freeOrbit else { return }
        orbit.distance = min(max(orbit.distance * factor, 8 / RiverNetwork.metresPerUnit), 4000 / RiverNetwork.metresPerUnit)
        freeOrbit = orbit
        applyFreeCamera()
    }

    func panCamera(dx: Float, dy: Float) {
        if freeOrbit == nil { beginFreeCamera() }
        guard var orbit = freeOrbit else { return }
        // dx/dy are fractions of viewport height. Grab the ground plane:
        // right/up pointer motion moves the world right/up on screen.
        let right = SIMD3<Float>(sin(orbit.yaw), 0, -cos(orbit.yaw))
        let backward = SIMD3<Float>(cos(orbit.yaw), 0, sin(orbit.yaw))
        let span = 2 * tan(degreesToRadians(orbit.fov) * 0.5) * orbit.distance
        let sine = sin(orbit.pitch)
        let groundProjection = abs(sine) < 0.1 ? (sine < 0 ? Float(-0.1) : 0.1) : sine
        orbit.target += -right * (dx * span)
            + backward * (dy * span / groundProjection)
        freeOrbit = orbit
        applyFreeCamera()
    }

    func restoreTimelineCamera(_ camera: Camera) {
        freeOrbit = nil
        cameraOverride = camera
    }

    func endFreeCamera() {
        freeOrbit = nil
        cameraOverride = nil
    }

    private func applyFreeCamera() {
        guard let orbit = freeOrbit else { return }
        let horizontal = cos(orbit.pitch) * orbit.distance
        let eye = orbit.target + SIMD3<Float>(cos(orbit.yaw) * horizontal,
                                              sin(orbit.pitch) * orbit.distance,
                                              sin(orbit.yaw) * horizontal)
        cameraOverride = Camera(eye: eye, target: orbit.target, fov: orbit.fov)
    }

    /// Where the close-up shot looks, damped so it drifts rather than jumps.
    private var focusPoint = SIMD3<Float>(0, 0, 0)
    private var autoFocusTransition: (point: SIMD3<Float>, radius: Float, time: Float)?
    private var lastCameraTime: Float?

    private let meshPipeline: MTLRenderPipelineState
    private let waterPipeline: MTLRenderPipelineState
    private let skyPipeline: MTLRenderPipelineState
    private let postPipeline: MTLRenderPipelineState
    private let smokePipeline: MTLRenderPipelineState
    private let weatherPipeline: MTLRenderPipelineState
    private let shadowPipeline: MTLRenderPipelineState
    private let blitPipeline: MTLRenderPipelineState
    private let depthWriting: MTLDepthStencilState
    private let depthDisabled: MTLDepthStencilState
    private let waterDepthState: MTLDepthStencilState

    /// Offscreen scene target, reused every frame. The post pass reads it.
    private var sceneColor: MTLTexture?
    private var msaaColor: MTLTexture?
    private var msaaDepth: MTLTexture?
    private var sceneWidth = 0
    private var sceneHeight = 0
    private var postColor: MTLTexture?
    private var postWidth = 0
    private var postHeight = 0
    private var currentNight: Float = 0
    private var currentTwilight: SIMD2<Float> = .zero
    private var closeAzimuth: Float = 0
    private var livingSettlements: [Settlement] = []
    private var focusRadius: Float = 0.05
    private var streetGrids: [CityBuilder.StreetGrid] = []
    private var squareAngle: Float = 0
    private var hasFocus = false
    private(set) var harvestMesh: Mesh?
    private(set) var modernFarm: ModernFarm?
    private lazy var farmBoxes = InstanceBatch(mesh: scene.cubeMesh, device: context.device, capacity: 48)
    private lazy var farmRounds: InstanceBatch? = {
        guard let mesh = factoryWheels?.mesh else { return nil }
        return InstanceBatch(mesh: mesh, device: context.device, capacity: 48)
    }()
    func submittedFarm() -> ([InstanceData],[InstanceData]) {
        (readInstances(farmBoxes),farmRounds.map(readInstances) ?? [])
    }
    private var gardenExclusion = FieldSurface.Mask()
    private(set) var gardenLife = [InformationLeisure]()
    private lazy var gardenLifeBatch = InstanceBatch(mesh: scene.cubeMesh, device: context.device, capacity: 768)
    func submittedGardenLife() -> [InstanceData] { readInstances(gardenLifeBatch) }
    private(set) var cycleLoop: ModernLeisure.Circuit?
    private lazy var leisureBatch = InstanceBatch(mesh: scene.cubeMesh, device: context.device, capacity: 512)
    func submittedLeisure() -> [InstanceData] { readInstances(leisureBatch) }
    private(set) var informationWalkers: [ModernPeople.Route] = []
    private lazy var informationWalkerBatch = InstanceBatch(mesh: scene.cubeMesh, device: context.device, capacity: 2048)
    func submittedInformationWalkers() -> [InstanceData] { readInstances(informationWalkerBatch) }
    private(set) var modernWalkers: [ModernPeople.Route] = []
    private lazy var modernWalkerBatch = InstanceBatch(mesh: scene.cubeMesh, device: context.device, capacity: 2048)
    func submittedModernWalkers() -> [InstanceData] { readInstances(modernWalkerBatch) }
    func legacyWalkerCount() -> Int { personBatch.count }
    private(set) var townActivities: [TownActivity] = []
    private(set) var neolithicPeople: [NeolithicPeople.Routine] = []
    private(set) var bronzePeople: [BronzePeople.Routine] = []
    private var bronzeAmbientWalks: [Int32: [BronzeLayout.Walk]] = [:]
    private(set) var neolithicHarvest = NeolithicHarvest.Layout()
    private(set) var bronzeHarvest: [BronzeHarvest.Station] = []
    private(set) var bronzeWalks: [Int32: [BronzeLayout.Walk]] = [:]
    private(set) var bronzeCourts: [SIMD2<Float>] = []
    private var neolithicHomesAtBronzeBoundary: (seed: UInt64, homes: [NeolithicInheritance.Home])?
    private var bronzeHomesAtClassicalBoundary: (seed: UInt64, homes: [BronzeInheritance.Home])?
    private var gatesAtMedievalBoundary: (seed: UInt64, gates: [ClassicalFortification.Gate])?
    private var landmarksAtIndustrialBoundary: (seed: UInt64, landmarks: [RenaissanceInheritance.Landmark])?
    private var landmarksAtRenaissanceBoundary: (seed: UInt64, landmarks: [MedievalInheritance.Landmark])?
    private(set) var renaissanceMedievalLandmark: MedievalInheritance.Landmark?
    private(set) var medievalClassicalFragment: ClassicalInheritance.Fragment?
    private(set) var classicalBronzeHomes: [BronzeInheritance.Home] = []
    private(set) var classicalForums: [ClassicalForum.Plaza] = []
    private(set) var classicalEntrances: [ClassicalHome.Entrance] = []
    private(set) var classicalGates: [ClassicalFortification.Gate] = []
    private(set) var classicalApproaches: [ClassicalApproach.Link] = []
    private(set) var classicalWaterSupplies: [ClassicalAqueduct.Supply] = []
    private(set) var classicalPort: ClassicalWaterfront.Port?
    private(set) var classicalTraffic = ClassicalTraffic.Plan()
    private(set) var classicalPeople: [ClassicalPeople.Routine] = []
    private(set) var classicalMarket: [ClassicalMarket.Display] = []
    private(set) var classicalBaths: [ClassicalBaths.Bath] = []
    private var civicRoadSegments: [RoadBuilder.Segment] = []
    private var classicalHomeClearance = FieldSurface.Mask()
    private(set) var neolithicBarrow: NeolithicBarrow.Placement?
    private(set) var neolithicHerds: [NeolithicHerds.Herd] = []
    private(set) var bronzeHerds: [BronzeHerds.Group] = []
    private(set) var neolithicHerdClearance: NeolithicHerds.Clearance?
    private var hearthSources: [HearthEffects.Source] = []
    private(set) var submittedHearthLights: [SIMD4<Float>] = []
    private var submittedHearthPuffCount = 0
    private var industrialPuffRange = 0..<0
    private var submittedBathPuffCount = 0
    private(set) var modernTraffic = ModernTraffic()
    private var carPaths: [CarPath] = []
    private var boatPaths: [BoatPath] = []
    private var railPoints: [SIMD2<Float>] = []
    private var railCumulative: [Float] = []
    private var railLength: Float = 0
    private var smokeEmitters: [SIMD3<Float>] = []
    private var weatherIntensity: Float = 0
    private var weatherIsSnow = false
    private var shadowMap: MTLTexture?
    private var closeShadowMap: MTLTexture?
    private var currentLightVP = matrix_identity_float4x4
    private var currentCloseLightVP = matrix_identity_float4x4
    private let shadowSize = 4096
    private let closeShadowSize = 4096

    /// 4× MSAA smooths coastlines and building silhouettes; the post pass reads
    /// the resolved single-sample texture.
    static let msaaSampleCount = 2

    private var startTime: CFTimeInterval
    var pendingReviewStart: Float?

    @objc dynamic private(set) var framesDrawn: Int = 0

    init(context: MetalContext,
         terrain: Terrain,
         colorPixelFormat: MTLPixelFormat,
         depthPixelFormat: MTLPixelFormat) throws {
        self.context = context
        self.scene = try WorldScene(context: context, terrain: terrain)
        self.startTime = CACurrentMediaTime()

        let device = context.device

        func makePipeline(_ label: String,
                          _ vertex: String,
                          _ fragment: String,
                          blending: Bool) throws -> MTLRenderPipelineState {
            let desc = MTLRenderPipelineDescriptor()
            desc.label = label
            desc.vertexFunction = try context.makeFunction(vertex)
            desc.fragmentFunction = try context.makeFunction(fragment)
            desc.colorAttachments[0].pixelFormat = colorPixelFormat
            desc.depthAttachmentPixelFormat = depthPixelFormat
            desc.rasterSampleCount = Renderer.msaaSampleCount
            if blending {
                desc.colorAttachments[0].isBlendingEnabled = true
                desc.colorAttachments[0].rgbBlendOperation = .add
                desc.colorAttachments[0].alphaBlendOperation = .add
                desc.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
                desc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
                desc.colorAttachments[0].sourceAlphaBlendFactor = .one
                desc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            do {
                return try device.makeRenderPipelineState(descriptor: desc)
            } catch {
                throw MetalSetupError.pipeline(String(describing: error))
            }
        }

        meshPipeline  = try makePipeline("Evolving mesh",  "meshVertex",  "meshFragment",  blending: false)
        waterPipeline = try makePipeline("Evolving water", "meshVertex",  "waterFragment", blending: true)
        skyPipeline   = try makePipeline("Evolving sky",   "skyVertex",   "skyFragment",   blending: false)

        smokePipeline = try makePipeline("Evolving smoke", "meshVertex", "smokeFragment", blending: true)
        weatherPipeline = try makePipeline("Evolving weather", "meshVertex", "weatherFragment", blending: true)

        let shadowDesc = MTLRenderPipelineDescriptor()
        shadowDesc.label = "Evolving shadow"
        shadowDesc.vertexFunction = try context.makeFunction("meshVertex")
        shadowDesc.fragmentFunction = nil
        shadowDesc.colorAttachments[0].pixelFormat = .invalid
        shadowDesc.depthAttachmentPixelFormat = .depth32Float
        shadowDesc.rasterSampleCount = 1
        do {
            shadowPipeline = try device.makeRenderPipelineState(descriptor: shadowDesc)
        } catch {
            throw MetalSetupError.pipeline(String(describing: error))
        }

        let shadowMapDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float,
                                                                     width: shadowSize,
                                                                     height: shadowSize,
                                                                     mipmapped: false)
        shadowMapDesc.usage = [.renderTarget, .shaderRead]
        shadowMapDesc.storageMode = .private
        shadowMap = device.makeTexture(descriptor: shadowMapDesc)

        let closeDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float,
                                                                 width: closeShadowSize,
                                                                 height: closeShadowSize,
                                                                 mipmapped: false)
        closeDesc.usage = [.renderTarget, .shaderRead]
        closeDesc.storageMode = .private
        closeShadowMap = device.makeTexture(descriptor: closeDesc)

        let postDesc = MTLRenderPipelineDescriptor()
        postDesc.label = "Evolving post"
        postDesc.vertexFunction = try context.makeFunction("postVertex")
        postDesc.fragmentFunction = try context.makeFunction("postFragment")
        postDesc.colorAttachments[0].pixelFormat = colorPixelFormat
        postDesc.depthAttachmentPixelFormat = .invalid
        postDesc.rasterSampleCount = 1
        do {
            postPipeline = try device.makeRenderPipelineState(descriptor: postDesc)
        } catch {
            throw MetalSetupError.pipeline(String(describing: error))
        }

        let blitDesc = MTLRenderPipelineDescriptor()
        blitDesc.label = "Evolving blit"
        blitDesc.vertexFunction = try context.makeFunction("postVertex")
        blitDesc.fragmentFunction = try context.makeFunction("blitFragment")
        blitDesc.colorAttachments[0].pixelFormat = colorPixelFormat
        blitDesc.depthAttachmentPixelFormat = .invalid
        blitDesc.rasterSampleCount = 1
        do {
            blitPipeline = try device.makeRenderPipelineState(descriptor: blitDesc)
        } catch {
            throw MetalSetupError.pipeline(String(describing: error))
        }

        let writeDesc = MTLDepthStencilDescriptor()
        writeDesc.depthCompareFunction = .less
        writeDesc.isDepthWriteEnabled = true
        guard let writing = device.makeDepthStencilState(descriptor: writeDesc) else {
            throw MetalSetupError.pipeline("depth state")
        }
        depthWriting = writing

        let alwaysDesc = MTLDepthStencilDescriptor()
        alwaysDesc.depthCompareFunction = .always
        alwaysDesc.isDepthWriteEnabled = false
        guard let always = device.makeDepthStencilState(descriptor: alwaysDesc) else {
            throw MetalSetupError.pipeline("depth state")
        }
        depthDisabled = always

        let noWriteDesc = MTLDepthStencilDescriptor()
        noWriteDesc.depthCompareFunction = .less
        noWriteDesc.isDepthWriteEnabled = false
        guard let noWrite = device.makeDepthStencilState(descriptor: noWriteDesc) else {
            throw MetalSetupError.pipeline("depth state")
        }
        waterDepthState = noWrite

        identityBatch = InstanceBatch(mesh: scene.terrainMesh, device: device, capacity: 1)
        boxBatch = InstanceBatch(mesh: scene.cubeMesh, device: device, capacity: 512)
        coneBatch = InstanceBatch(mesh: scene.coneMesh, device: device, capacity: 512)

        super.init()

        identityBatch.update([InstanceData(model: matrix_identity_float4x4,
                                           color: SIMD4<Float>(1, 1, 1, 0),
                                           material: SIMD4<Float>(8, 0, 0, 0))],
                             device: device)
        roadIdentityBuffer = Renderer.makeIdentityBuffer(device: device, material: 11)
        yardIdentityBuffer = Renderer.makeIdentityBuffer(device: device, material: 19)
        enclosureIdentityBuffer = Renderer.makeIdentityBuffer(device: device, material: 2)
        streetIdentityBuffer = Renderer.makeIdentityBuffer(device: device, material: 12)
        fieldIdentityBuffer = Renderer.makeIdentityBuffer(device: device, material: 5)
        cerealIdentityBuffer = Renderer.makeIdentityBuffer(device: device, material: 21)
        railIdentityBuffer = Renderer.makeIdentityBuffer(device: device, material: 13)
        riverIdentityBuffer = Renderer.makeIdentityBuffer(device: device, material: 18)
        bankIdentityBuffer = Renderer.makeIdentityBuffer(device: device, material: 8)

        for (path, mesh) in scene.buildingMeshes {
            if path.hasPrefix("variants/information-tower-"), path.hasSuffix("-far") {
                distantTowers[String(path.dropLast(4))] = mesh
                continue
            }
            buildingBatches.append((path, InstanceBatch(mesh: mesh, device: device, capacity: 256)))
        }

        if let url = AssetStore.url(named: "buildings-atlas.png") {
            let loader = MTKTextureLoader(device: device)
            buildingAtlas = try? loader.newTexture(URL: url, options: [
                .SRGB: NSNumber(value: true),
                .generateMipmaps: NSNumber(value: true)
            ])
        }
        if let url = AssetStore.url(named: "sign-atlas.png") {
            let loader = MTKTextureLoader(device: device)
            signAtlas = try? loader.newTexture(URL: url, options: [
                .SRGB: NSNumber(value: true),
                .generateMipmaps: NSNumber(value: true)
            ])
        }
        if let url = AssetStore.url(named: "buildings-normal.png") {
            let loader = MTKTextureLoader(device: device)
            buildingNormal = try? loader.newTexture(URL: url, options: [
                .SRGB: NSNumber(value: false),
                .generateMipmaps: NSNumber(value: true)
            ])
        }
        if let url = AssetStore.url(named: "buildings-roughness.png") {
            let loader = MTKTextureLoader(device: device)
            buildingRoughness = try? loader.newTexture(URL: url, options: [
                .SRGB: NSNumber(value: false),
                .generateMipmaps: NSNumber(value: true)
            ])
        }
        if buildingRoughness == nil {
            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
            desc.usage = [.shaderRead]
            if let texture = device.makeTexture(descriptor: desc) {
                var pixel: [UInt8] = [200, 200, 200, 255]
                texture.replace(region: MTLRegionMake2D(0, 0, 1, 1),
                                mipmapLevel: 0, withBytes: &pixel,
                                bytesPerRow: 4)
                buildingRoughness = texture
            }
        }
        if let url = AssetStore.url(named: "Terrain/ground-albedo.png") {
            let loader = MTKTextureLoader(device: device)
            groundAlbedo = try? loader.newTexture(URL: url, options: [
                .SRGB: NSNumber(value: true),
                .generateMipmaps: NSNumber(value: true)
            ])
        }
        if let url = AssetStore.url(named: "Terrain/ground-normal.png") {
            let loader = MTKTextureLoader(device: device)
            groundNormal = try? loader.newTexture(URL: url, options: [
                .SRGB: NSNumber(value: false),
                .generateMipmaps: NSNumber(value: true)
            ])
        }
        if let url = AssetStore.url(named: "Terrain/ground-fine.png") {
            let loader = MTKTextureLoader(device: device)
            groundFine = try? loader.newTexture(URL: url, options: [
                .SRGB: NSNumber(value: true),
                .generateMipmaps: NSNumber(value: true)
            ])
        }
        if let url = AssetStore.url(named: "Terrain/ground-fine-normal.png") {
            let loader = MTKTextureLoader(device: device)
            groundFineNormal = try? loader.newTexture(URL: url, options: [
                .SRGB: NSNumber(value: false),
                .generateMipmaps: NSNumber(value: true)
            ])
        }
        if groundAlbedo == nil {
            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
            desc.usage = [.shaderRead]
            if let texture = device.makeTexture(descriptor: desc) {
                var pixel: [UInt8] = [220, 220, 220, 255]
                texture.replace(region: MTLRegionMake2D(0, 0, 1, 1),
                                mipmapLevel: 0, withBytes: &pixel,
                                bytesPerRow: 4)
                groundAlbedo = texture
            }
        }
        if let url = AssetStore.url(named: "Terrain/rock-albedo.png") {
            let loader = MTKTextureLoader(device: device)
            rockAlbedo = try? loader.newTexture(URL: url, options: [
                .SRGB: NSNumber(value: true),
                .generateMipmaps: NSNumber(value: true)
            ])
        }
        if let url = AssetStore.url(named: "Terrain/rock-normal.png") {
            let loader = MTKTextureLoader(device: device)
            rockNormal = try? loader.newTexture(URL: url, options: [
                .SRGB: NSNumber(value: false),
                .generateMipmaps: NSNumber(value: true)
            ])
        }
        if groundNormal == nil {
            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
            desc.usage = [.shaderRead]
            if let texture = device.makeTexture(descriptor: desc) {
                var pixel: [UInt8] = [128, 128, 255, 255]
                texture.replace(region: MTLRegionMake2D(0, 0, 1, 1),
                                mipmapLevel: 0, withBytes: &pixel,
                                bytesPerRow: 4)
                groundNormal = texture
            }
        }
        if buildingNormal == nil {
            // Flat normal fallback, so the shader always has something bound.
            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
            desc.usage = [.shaderRead]
            if let texture = device.makeTexture(descriptor: desc) {
                var pixel: [UInt8] = [128, 128, 255, 255]
                texture.replace(region: MTLRegionMake2D(0, 0, 1, 1),
                                mipmapLevel: 0, withBytes: &pixel,
                                bytesPerRow: 4)
                buildingNormal = texture
            }
        }
    }

    // MARK: - Scene updates

    /// Rebuilds every derived mesh from the simulation. Called once per sim year.
    func updateScene(_ simulation: Simulation, refreshRoads: Bool = false) {
        prepareInheritance(for: simulation)
        buildScene(simulation, refreshRoads: refreshRoads, recordingBoundary: false)
        if simulation.year == MedievalInheritance.boundaryYear {
            landmarksAtRenaissanceBoundary = (simulation.seed, MedievalInheritance.candidates(
                manor: medievalManor, parishes: medievalParishes))
        }
        if simulation.year == RenaissanceInheritance.boundaryYear {
            recordIndustrialBoundary(seed: simulation.seed, workshops: submittedRenaissanceWorkshops())
        }
    }

    func submittedRenaissanceWorkshops() -> [InstanceData] {
        guard buildingAtlas != nil,
              let batch = buildingBatches.first(where: { $0.path == RenaissanceHome.workshop.path })?.batch
        else { return [] }
        return readInstances(batch)
    }

    private func recordIndustrialBoundary(seed: UInt64, workshops: [InstanceData]) {
        landmarksAtIndustrialBoundary = (seed, RenaissanceInheritance.candidates(
            mill: renaissanceMill, port: renaissancePort, workshops: workshops,
            towns: livingSettlements))
    }

    private func prepareInheritance(for simulation: Simulation) {
        let era = simulation.era
        if (era == .medieval || era == .renaissance), gatesAtMedievalBoundary?.seed != simulation.seed {
            var boundary = Simulation(seed: simulation.seed, terrain: simulation.terrain)
            boundary.advance(to: ClassicalInheritance.boundaryYear)
            // Run the ordinary Classical placement through the gate stage.
            // The caller immediately builds the target year on the same scene,
            // so the boundary needs no extra terrain, pipelines, or frame.
            buildScene(boundary, refreshRoads: true, recordingBoundary: true)
            gatesAtMedievalBoundary = (simulation.seed, classicalGates)
        }
        if era == .renaissance, landmarksAtRenaissanceBoundary?.seed != simulation.seed {
            var boundary = Simulation(seed: simulation.seed, terrain: simulation.terrain)
            boundary.advance(to: MedievalInheritance.boundaryYear)
            buildScene(boundary, refreshRoads: true, recordingBoundary: true)
            landmarksAtRenaissanceBoundary = (simulation.seed, MedievalInheritance.candidates(
                manor: medievalManor, parishes: medievalParishes))
        }
        if era == .industrial, landmarksAtIndustrialBoundary?.seed != simulation.seed {
            var boundary = Simulation(seed: simulation.seed, terrain: simulation.terrain)
            boundary.advance(to: RenaissanceInheritance.boundaryYear)
            prepareInheritance(for: boundary)
            buildScene(boundary, refreshRoads: true, recordingBoundary: true)
        }
        if (era == .future || era == .information), observatoryBoundary?.seed != simulation.seed {
            // A shared survey fixes one site across years and scrub directions.
            // It reserves boundary road corridors without submitting an extra
            // scene or rebuilding the chain of earlier inherited landmarks.
            var boundary = Simulation(seed: simulation.seed, terrain: simulation.terrain)
            boundary.advance(to: LandmarkPad.observatoryYear)
            let pad = LandmarkPad.surveyObservatory(boundary, scene: scene)
            observatoryBoundary = (simulation.seed, pad)
        }
        if era == .information, towerBoundary?.seed != simulation.seed {
            var boundary = Simulation(seed: simulation.seed, terrain: simulation.terrain)
            // The tower now precedes the Industrial carry-over. Rebuild
            // the source streets and fields only, without a nested replay.
            boundary.advance(to: LandmarkPad.towerYear)
            buildScene(boundary, refreshRoads: true, recordingBoundary: true)
        }
        if era == .modern, industrialBoundary?.seed != simulation.seed {
            var boundary = Simulation(seed: simulation.seed, terrain: simulation.terrain)
            boundary.advance(to: IndustrialInheritance.boundaryYear)
            prepareInheritance(for: boundary)
            buildScene(boundary, refreshRoads: true, recordingBoundary: true)
        }
    }

    private func buildScene(_ simulation: Simulation, refreshRoads: Bool, recordingBoundary: Bool) {
        livingSettlements = simulation.settlements.filter { $0.isAlive }
        if !recordingBoundary {
            reviewSeed = simulation.seed
            reviewYear = simulation.year
            if let largest = simulation.largestSettlement() {
                let target = SIMD3<Float>(largest.x, 0, largest.z)
                let updatedPoint = hasFocus ? focusPoint + (target - focusPoint) * 0.25 : target
                let updatedRadius = CityBuilder.cityRadius(largest.population)
                if hasFocus, let time = lastCameraTime, (updatedPoint != focusPoint || updatedRadius != focusRadius) {
                    let prior = automaticFocus(at: time)
                    autoFocusTransition = (prior.point, prior.radius, time)
                }
                focusPoint = updatedPoint
                focusRadius = updatedRadius
                hasFocus = true
                updateCloseAzimuth()
                squareAngle = clearAngle(radius: focusRadius * 2.30 + 0.012)
            } else {
                hasFocus = false
                focusPoint = .zero
                autoFocusTransition = nil
            }
        }

        // Road trims and attachment choices depend on settlement populations,
        // not just the living count, so refresh whenever any routed input
        // changes. This keeps Bronze site reservations independent of whichever
        // year's roads happened to be cached last.
        let roadInputs = simulation.settlements.map(RoadInput.init)
        if refreshRoads || simulation.era != lastRoadEra || roadInputs != lastRoadInputs {
            lastRoadEra = simulation.era
            lastRoadInputs = roadInputs
            let segments = RoadBuilder.segments(for: simulation, terrain: scene.terrain)
            civicRoadSegments = (simulation.era == .classical || simulation.era == .medieval
                || simulation.era == .renaissance) ? segments : []
            let style = Renderer.roadStyle(for: simulation.era)
            do {
                // Modern inter-town ribbons are at most 4.68 m wide. Only
                // avenues of 5 m or more receive inlaid paint in ModernStreet.
                try scene.rebuildRoads(segments, color: style.color,
                                   bridgeColor: style.bridge,
                                   marking: simulation.era == .modern ? nil : style.marking, width: style.width,
                                   surface: RoadSurface.forRoad(simulation.era),
                                   bridge: BridgeStyle.forEra(simulation.era))
            } catch {
                NSLog("Evolving: road mesh failed — \(error)")
            }
            rebuildLamps(segments, era: simulation.era)
            let namedSettlements = simulation.settlements
                .filter { $0.isAlive }
                .map { (id: $0.id, name: $0.name) }
            let atlas = TownSignAtlas.make(device: context.device,
                                           settlements: namedSettlements)
            townSignTexture = atlas.texture
            townSignCells = atlas.cells
            rebuildTraffic(segments, era: simulation.era)
            if ProcessInfo.processInfo.environment["EVOLVING_ROAD_PROPS"] != "0" {
                rebuildRoadProps(segments, simulation: simulation)
            } else {
                roadPropBatch.update([], device: context.device)
                roadPropGableBatch.update([], device: context.device)
                catEyeBatch.update([], device: context.device)
                townSignBatch.update([], device: context.device)
                crestBatch.update([], device: context.device)
                emblemBatch.update([], device: context.device)
                signalTemplate = []
                signalBaseBias = []
                signalLearnedBias = []
                sprayBatch.update([], device: context.device)
            }
            rebuildRailPath(segments, era: simulation.era)
        }

        let bronze = simulation.era == .bronze
        let classical = simulation.era == .classical
        updateTrees(for: simulation)
        var bronzeSite: BronzeLayout.Site?
        var classicalSite: BronzeLayout.Site?
        var inheritedHomes: [NeolithicInheritance.Home] = []
        classicalBronzeHomes = []
        if bronze || classical {
            if neolithicHomesAtBronzeBoundary?.seed != simulation.seed {
                neolithicHomesAtBronzeBoundary = (simulation.seed,
                    NeolithicInheritance.boundaryHomes(for: simulation, in: scene))
            }
            inheritedHomes = neolithicHomesAtBronzeBoundary?.homes ?? []
            let trees = renderedTreeOrigins()
            var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads,
                                                   treeOrigins: trees.conifers + trees.broadleaves)
            if bronze {
                bronzeSite = site
            } else {
                if bronzeHomesAtClassicalBoundary?.seed != simulation.seed {
                    bronzeHomesAtClassicalBoundary = (simulation.seed,
                        BronzeInheritance.boundaryHomes(for: simulation, in: scene, neolithicHomes: inheritedHomes))
                }
                reserveRoadFurniture(in: &site)
                classicalSite = site
            }
        }
        var geometry = CityBuilder.build(settlements: simulation.settlements,
                                         era: simulation.era,
                                         year: simulation.year,
                                         terrain: scene.terrain,
                                         seed: simulation.seed,
                                         riverField: scene.riverField,
                                         renderedGround: scene.renderedTerrainHeight(at:),
                                         renderedTint: scene.renderedTerrainTint(at:),
                                         bronzeSite: bronzeSite, inheritedHomes: inheritedHomes)
        if var site = classicalSite {
            BronzeInheritance.reserveCivicWorks(geometry, in: &site)
            classicalBronzeHomes = BronzeInheritance.select(bronzeHomesAtClassicalBoundary?.homes ?? [],
                settlements: simulation.settlements, site: site)
        }
        classicalHomeClearance = BronzeInheritance.retain(classicalBronzeHomes, in: &geometry)
        medievalClassicalFragment = nil
        if simulation.era == .medieval, let cached = gatesAtMedievalBoundary {
            let trees = renderedTreeOrigins()
            var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads,
                                                   treeOrigins: trees.conifers + trees.broadleaves)
            reserveRoadFurniture(in: &site)
            BronzeInheritance.reserveCivicWorks(geometry, in: &site)
            medievalClassicalFragment = ClassicalInheritance.select(gates: cached.gates,
                towns: livingSettlements, site: site)
            if let fragment = medievalClassicalFragment {
                classicalHomeClearance = ClassicalInheritance.retain(fragment, in: &geometry)
            }
        }
        renaissanceMedievalLandmark = nil
        if simulation.era == .renaissance, let cached = landmarksAtRenaissanceBoundary {
            let trees = renderedTreeOrigins()
            var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads,
                                                   treeOrigins: trees.conifers + trees.broadleaves)
            reserveRoadFurniture(in: &site)
            BronzeInheritance.reserveCivicWorks(geometry, in: &site)
            renaissanceMedievalLandmark = MedievalInheritance.select(cached.landmarks,
                towns: livingSettlements, site: site)
            if let landmark = renaissanceMedievalLandmark {
                classicalHomeClearance = MedievalInheritance.retain(landmark, in: &geometry)
            }
        }
        industrialRenaissanceLandmark = nil
        industrialInheritanceRejections = [:]
        runwayShoulders = nil
        if powerLine != nil || energy != nil { powerBatch.update([], device: context.device) }
        facilities = []
        energy = nil
        powerLine = nil
        cycleLoop = nil
        modernFarm = nil
        waterTower = nil
        observatory = nil
        harvestMesh = nil
        if !services.isEmpty {
            serviceBatch.update([], device: context.device)
            serviceWheels?.update([], device: context.device)
            services = []
        }
        factory = nil
        airport = nil
        relay = nil
        modernPort = nil
        if ferry != nil { ferryBatch?.update([], device: context.device) }
        ferry = nil
        if terminalBatch.count > 0 { terminalBatch.update([], device: context.device) }
        waterfront = nil
        modernRail = nil
        industrialRail = nil
        industrialStation = nil
        if simulation.era == .industrial || simulation.era == .modern || simulation.era == .information {
            setRailPath([])
            try? scene.rebuildRail([], color: .zero)
        }
        if simulation.era == .industrial, let cached = landmarksAtIndustrialBoundary {
            let trees = renderedTreeOrigins()
            var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads,
                                                   treeOrigins: trees.conifers + trees.broadleaves)
            reserveRoadFurniture(in: &site)
            BronzeInheritance.reserveCivicWorks(geometry, in: &site)
            site.solid.insert(FieldSurface.Mask(mesh: scene.railMesh))
            if let landmark = RenaissanceInheritance.select(cached.landmarks, towns: livingSettlements, site: site,
                                                              rejections: &industrialInheritanceRejections) {
                industrialRenaissanceLandmark = landmark
                classicalHomeClearance = RenaissanceInheritance.retain(landmark, in: &geometry)
            }
        }
        neolithicReferenceStage = nil
        if showsNeolithicReference, simulation.seed == NeolithicReference.seed,
           simulation.year == NeolithicReference.year, let settlement = simulation.largestSettlement() {
            neolithicReferenceStage = NeolithicReference.stage(&geometry, scene: scene, settlement: settlement)
        }
        coneBatch.update(geometry.cones, device: context.device)
        smokeEmitters = geometry.smoke
        streetGrids = geometry.streets

        // The streets inside each town follow the same terrain-hugging ribbon
        // as the island roads, at town scale.
        let streetStyle = Renderer.roadStyle(for: simulation.era)
        let industrialReviewMill = IndustrialReference.enabled && simulation.seed == 1 && simulation.year == 6210
            ? industrialRenaissanceLandmark?.mill : nil
        let showCorner = InformationReference.applies(seed: simulation.seed, year: simulation.year)
        let referenceStreets = showCorner
            ? IndustrialReference.streetIndices(geometry.streetLines, near: InformationReference.location)
            : industrialReviewMill.map {
                IndustrialReference.streetIndices(geometry.streetLines, near: ($0.building[0] + $0.building[2]) * 0.5)
            } ?? []
        let industrialStreets = simulation.era == .industrial && industrialReviewMill == nil
        do {
            var clearance = classicalHomeClearance
            if industrialStreets { clearance.insert(FieldSurface.Mask(mesh: scene.railMesh)) }
            try scene.rebuildStreets(geometry.streetLines,
                                     color: streetStyle.color * 0.58,
                                     surface: RoadSurface.forStreet(simulation.era), clearance: clearance,
                                     draped: classical || simulation.era == .medieval
                                         || simulation.era == .renaissance || industrialStreets || simulation.era == .modern
                                         || (simulation.era == .information && !showCorner),
                                     drapedLineIndices: referenceStreets)
        } catch {
            NSLog("Evolving: street mesh failed — \(error)")
        }
        do {
            try scene.rebuildNeolithicYards(geometry.neolithicEntrances, boxes: geometry.boxes)
            geometry.boxes.append(contentsOf: scene.neolithicYards.fences)
            geometry.boxes.append(contentsOf: scene.neolithicYards.steps)
            if bronze { try scene.rebuildBronzeCourts(geometry.bronzeLayout.patches) }
            if let mill = industrialRenaissanceLandmark?.mill { try scene.submitRenaissanceYards(mill.ground) }
        } catch {
            NSLog("Evolving: yard mesh failed — \(error)")
        }
        bronzeCourts = geometry.bronzeLayout.courts.map(\.centre)
        let groundPaths = scene.activityStreets
        bronzeWalks = geometry.bronzeLayout.walks.mapValues { routes in
            routes.filter { $0.samples().allSatisfy(groundPaths.covers) }
        }
        // An inherited foundation predates new crop parcels. Keep the pad
        // only if roads, buildings and the rendered landscape still allow it.
        if simulation.era == .future || (simulation.era == .information && !showCorner) {
            var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
            reserveRoadFurniture(in: &site)
            site.solid.insert(scene.activityStreets)
            site.solid.insert(classicalHomeClearance)
            site.solid.insert(FieldSurface.Mask(mesh: scene.railMesh))
            ClassicalPaving.reserve(geometry, in: &site)
            if let pad = observatoryBoundary?.pad, pad.eligible(livingSettlements, site: site) {
                observatory = pad
                classicalHomeClearance.insertFootprint(pad.outline)
                // Later growth must not put a trunk through the foundation.
                let half = (7 + Float(0.55)) / RiverChannel.metresPerUnit // pad and trunk half-widths in metres
                for batch in [treeBatch, broadleafBatch] {
                    let kept = readInstances(batch).filter {
                        let p = $0.model.columns.3
                        return abs(p.x-pad.centre.x) > half || abs(p.z-pad.centre.y) > half
                    }
                    if kept.count != batch.count { batch.update(kept, device: context.device) }
                }
            }
        }
        do {
            try scene.rebuildFields(geometry.fields, recordFootprint: simulation.era == .neolithic,
                                    reservedPad: observatory?.outline)
        } catch {
            NSLog("Evolving: field mesh failed — \(error)")
        }
        var civicPaving = ClassicalPaving.MeshData()
        var approachPaving = ClassicalPaving.MeshData()
        classicalForums = []
        classicalEntrances = []
        classicalGates = []
        classicalApproaches = []
        classicalWaterSupplies = []
        classicalPort = nil
        classicalBaths = []
        classicalMarket = []
        var landingCart: ClassicalTraffic.Cart?
        if var site = classicalSite {
            ClassicalPaving.reserve(geometry, in: &site)
            classicalForums = ClassicalForum.place(in: &geometry, scene: scene, site: &site,
                                                    clearance: classicalHomeClearance, paving: &civicPaving)
            classicalEntrances = ClassicalHome.place(in: &geometry, scene: scene, site: &site,
                                                      clearance: &classicalHomeClearance, paving: &civicPaving)
            var reserved = classicalHomeClearance
            reserved.insert(civicPaving.mask)
            classicalGates = ClassicalFortification.place(towns: livingSettlements, segments: civicRoadSegments,
                                                          scene: scene, site: site, reserved: reserved)
            if recordingBoundary { return }
            geometry.boxes.append(contentsOf: classicalGates.flatMap(\.boxes))
            geometry.arches.append(contentsOf: classicalGates.map(\.arch))
            for gate in classicalGates {
                for support in gate.foundations {
                    classicalHomeClearance.insertFootprint(
                        RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: support.model))
                }
            }
            let approach = ClassicalApproach.place(gates: classicalGates, towns: livingSettlements,
                scene: scene, site: site, civic: civicPaving.mask, reserved: classicalHomeClearance)
            classicalApproaches = approach.links
            approachPaving = approach.paving
            var streets = scene.activityStreets
            streets.insert(civicPaving.mask)
            streets.insert(approachPaving.mask)
            classicalWaterSupplies = ClassicalAqueduct.place(towns: livingSettlements, scene: scene,
                site: site, streets: streets, reserved: classicalHomeClearance)
            let waterworks = classicalWaterSupplies.flatMap(\.boxes)
            for instance in waterworks {
                classicalHomeClearance.insertFootprint(
                    RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: instance.model))
            }
            geometry.boxes += waterworks
            geometry.arches += classicalWaterSupplies.flatMap(\.arches)
            var waterfrontClearance = classicalHomeClearance
            for supply in classicalWaterSupplies {
                for vertex in stride(from: 0, to: supply.channel.count, by: 3) {
                    let triangle = supply.channel[vertex..<(vertex + 3)].map {
                        SIMD2($0.position.x, $0.position.z)
                    }
                    waterfrontClearance.insertFootprint(triangle)
                }
            }
            classicalPort = ClassicalWaterfront.place(towns: livingSettlements, scene: scene,
                site: site, streets: streets, clearance: waterfrontClearance)
            if let port = classicalPort {
                classicalHomeClearance.insertFootprint(port.store)
                for box in port.boxes {
                    let footprint = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: box.model)
                    classicalHomeClearance.insertFootprint(footprint)
                    waterfrontClearance.insertFootprint(footprint)
                }
                waterfrontClearance.insertFootprint(port.store)
                geometry.boxes += port.boxes
                geometry.gables.append(port.roof)
                civicPaving.append(port.paving)
                streets.insert(port.paving.mask)
            }
            classicalBaths = ClassicalBaths.place(requests: geometry.classicalForums, supplies: classicalWaterSupplies,
                scene: scene, site: site, streets: streets, clearance: waterfrontClearance)
            for bath in classicalBaths {
                classicalHomeClearance.insertFootprint(bath.outline)
                geometry.buildings[ClassicalBaths.path, default: []].append(bath.model)
                geometry.boxes.append(bath.pool)
                geometry.boxes += bath.steps
                civicPaving.append(bath.paving)
                waterfrontClearance.insertFootprint(bath.outline)
                streets.insert(bath.paving.mask)
            }
            var marketClearance = waterfrontClearance
            if let port = classicalPort {
                var trafficObstacles = waterfrontClearance
                trafficObstacles.insert(site.solid)
                landingCart = ClassicalTraffic.cart(at: port, scene: scene,
                    surfaces: [streets, site.roads, port.deck.mask], fields: FieldSurface.Mask(mesh: scene.fieldMesh),
                    reserved: trafficObstacles, seed: simulation.seed)
                for area in landingCart?.swept ?? [] { marketClearance.insertFootprint(area) }
            }
            classicalMarket = ClassicalMarket.place(entrances: classicalEntrances, towns: livingSettlements,
                port: classicalPort, scene: scene, site: site, streets: streets, occupied: marketClearance)
            if landingCart != nil {
                let cargo = classicalMarket.first { $0.location == .landing }?.items ?? []
                if !cargo.contains(where: { $0.kind == .amphora }) || !cargo.contains(where: { $0.kind == .basket }) {
                    landingCart = nil
                    classicalMarket = ClassicalMarket.place(entrances: classicalEntrances, towns: livingSettlements,
                        port: classicalPort, scene: scene, site: site, streets: streets, occupied: waterfrontClearance)
                }
            }
            for item in classicalMarket.flatMap(\.items) {
                geometry.buildings[item.kind.path, default: []].append(item.instance)
                if item.kind == .stall { classicalHomeClearance.insertFootprint(item.outline) }
            }
        }
        medievalManor = nil
        medievalAccess = []
        medievalParishes = []
        medievalGates = []
        medievalFarms = []
        medievalQuay = nil
        medievalProps = []
        if simulation.era == .medieval {
            let trees = renderedTreeOrigins()
            var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads,
                                                   treeOrigins: trees.conifers + trees.broadleaves)
            reserveRoadFurniture(in: &site)
            ClassicalPaving.reserve(geometry, in: &site)
            medievalParishes = MedievalParish.place(geometry.medievalParishes, in: scene, site: &site,
                                                    occupied: &classicalHomeClearance)
            for parish in medievalParishes {
                geometry.buildings[MedievalParish.path, default: []].append(parish.church)
                geometry.buildings[MedievalParish.markerPath, default: []] += parish.stones
                geometry.buildings[MedievalParish.wallPath, default: []] += parish.walls
                civicPaving.append(parish.paving)
            }
            medievalGates = ClassicalFortification.place(towns: livingSettlements, segments: civicRoadSegments,
                scene: scene, site: site, reserved: classicalHomeClearance, era: .medieval)
            for gate in medievalGates {
                let masonry = gate.boxes.map(Self.medievalGateMasonry)
                geometry.buildings[MedievalParish.wallPath, default: []] += masonry
                geometry.buildings[Self.medievalGatePath, default: []].append(
                    InstanceData(model: gate.arch.model, color: SIMD4(1, 1, 1, 0), material: SIMD4(9, 0, 0, 0)))
                for piece in gate.foundations {
                    let outline = RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: piece.model)
                    site.solid.insertFootprint(outline)
                    classicalHomeClearance.insertFootprint(outline)
                }
                for (a, b) in zip(gate.route, gate.route.dropFirst()) {
                    site.communal.insertFootprint(BronzeLayout.Walk(a: a, b: b).outline)
                }
            }
            let publicSite = site
            let frontages = MedievalHome.place(in: &geometry, scene: scene, site: &site,
                                               occupied: &classicalHomeClearance)
            let publicSpace = MedievalPublicSpace.place(markets: geometry.medievalMarkets,
                                                        frontages: frontages, scene: scene, site: publicSite)
            medievalAccess = publicSpace.access
            civicPaving.append(publicSpace.paving)
            let farms = MedievalFarm.place(towns: livingSettlements, streetLines: geometry.streetLines,
                seed: simulation.seed, year: simulation.year, scene: scene, site: site,
                streets: scene.activityStreets, civic: civicPaving.mask)
            medievalFarms = farms.holdings
            geometry.buildings[MedievalFarm.path] = farms.holdings.map(\.barn)
            for farm in farms.holdings {
                let barn = RiverPlacement.transformed(RiverPlacement.authoredBounds(MedievalFarm.path), by: farm.barn.model)
                classicalHomeClearance.insertFootprint(barn)
            }
            civicPaving.append(farms.paths)
            do { try scene.rebuildMedievalFields(farms.fields) }
            catch { NSLog("Evolving: Medieval field mesh failed — \(error)") }
            var coastalStreets = scene.activityStreets
            coastalStreets.insert(civicPaving.mask)
            var coastalClearance = classicalHomeClearance
            coastalClearance.insert(site.communal)
            medievalQuay = MedievalQuay.place(towns: livingSettlements, scene: scene, site: site,
                                              streets: coastalStreets, reserved: coastalClearance)
            if let quay = medievalQuay {
                geometry.buildings[MedievalQuay.storePath, default: []].append(quay.storehouse)
                geometry.buildings[MedievalQuay.coasterPath, default: []].append(quay.coaster)
                geometry.boxes += quay.port.deckSupports + [quay.mooring]
                classicalHomeClearance.insertFootprint(quay.port.store)
                for cargo in quay.cargo {
                    classicalHomeClearance.insertFootprint(
                        RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: cargo.model))
                }
                civicPaving.append(quay.port.paving)
            }
            medievalProps = MedievalProps.place(frontages: frontages, access: medievalAccess,
                farms: farms.holdings, quay: medievalQuay, civic: civicPaving.mask, scene: scene,
                site: site, occupied: classicalHomeClearance)
            for item in medievalProps {
                geometry.buildings[item.kind.path, default: []].append(item.instance)
                classicalHomeClearance.insertFootprint(item.outline)
            }
            if simulation.year >= MedievalManor.firstYear {
                ClassicalPaving.reserve(geometry, in: &site)
                var streets = scene.activityStreets
                streets.insert(civicPaving.mask)
                medievalManor = MedievalManor.place(year: simulation.year, seed: simulation.seed,
                    towns: livingSettlements, lines: geometry.streetLines, scene: scene, site: site,
                    streets: streets, occupied: classicalHomeClearance)
                if let manor = medievalManor {
                    geometry.buildings[MedievalManor.path] = [manor.manor]
                    classicalHomeClearance.insertFootprint(manor.precinct)
                    civicPaving.append(manor.paving)
                }
            }
        }
        if recordingBoundary && simulation.era == .medieval { return }
        medievalReferenceStage = nil
        if MedievalReference.enabled, simulation.seed == 1, simulation.year == 3510,
           let town = livingSettlements.first(where: { $0.name == "Corewatch" }),
           let stage = MedievalReference.stage(&geometry, town: town, scene: scene) {
            medievalReferenceStage = stage
            civicPaving.append(stage.paving)
        }
        renaissanceReferenceStage = nil
        renaissanceSquares = []
        renaissanceGates = []
        renaissanceApproaches = []
        renaissancePort = nil
        if RenaissanceReference.enabled, simulation.seed == 1, simulation.year == 5010,
           let landmark = renaissanceMedievalLandmark,
           let town = livingSettlements.first(where: { $0.id == landmark.town && $0.name == "Pelorgate" }),
           let stage = MedievalReference.stage(&geometry, town: town, scene: scene,
               path: RenaissanceReference.shopPath, near: NeolithicPeople.xz(landmark.instance.model.columns.3)) {
            renaissanceReferenceStage = stage
            civicPaving.append(stage.paving)
        }
        if simulation.era == .renaissance {
            renaissanceSquares = RenaissanceSquare.place(in: &geometry, scene: scene,
                inherited: classicalHomeClearance, paving: &civicPaving)
            RenaissanceHome.place(in: &geometry, scene: scene, paving: civicPaving.mask)
            let trees = renderedTreeOrigins()
            var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads,
                                                   treeOrigins: trees.conifers + trees.broadleaves)
            reserveRoadFurniture(in: &site)
            ClassicalPaving.reserve(geometry, in: &site)
            let civic = civicPaving.mask
            site.communal = civic
            renaissanceGates = ClassicalFortification.place(towns: livingSettlements, segments: civicRoadSegments,
                scene: scene, site: site, reserved: classicalHomeClearance, era: .renaissance)
            geometry.boxes.append(contentsOf: renaissanceGates.flatMap(\.boxes))
            geometry.arches.append(contentsOf: renaissanceGates.map(\.arch))
            for gate in renaissanceGates {
                for foundation in gate.foundations {
                    classicalHomeClearance.insertFootprint(
                        RiverPlacement.transformed(RiverPlacement.unitBoxBounds, by: foundation.model))
                }
            }
            let approaches = ClassicalApproach.place(gates: renaissanceGates, towns: livingSettlements,
                scene: scene, site: site, civic: civic, reserved: classicalHomeClearance)
            renaissanceApproaches = approaches.links
            approachPaving = approaches.paving
            var coastalStreets = scene.activityStreets
            coastalStreets.insert(civic)
            coastalStreets.insert(approachPaving.mask)
            renaissancePort = ClassicalWaterfront.place(towns: livingSettlements, scene: scene, site: site,
                streets: coastalStreets, clearance: classicalHomeClearance, era: .renaissance)
            if let port = renaissancePort {
                geometry.boxes += port.boxes
                geometry.gables.append(port.roof)
                civicPaving.append(port.paving)
                classicalHomeClearance.insertFootprint(port.store)
            }
        }
        industrialReferenceStage = nil
        industrialAccess = []
        industrialMillAccess = nil
        industrialWharf = nil
        industrialWorks = []
        if industrialStreets {
            let trees = renderedTreeOrigins()
            var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads,
                                                   treeOrigins: trees.conifers + trees.broadleaves)
            reserveRoadFurniture(in: &site)
            site.solid.insert(classicalHomeClearance)
            industrialAccess = IndustrialHome.place(in: &geometry, scene: scene, site: &site)
            var occupied = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
            ClassicalPaving.reserve(geometry, in: &occupied)
            do { try scene.cutStreets(around: occupied.solid) }
            catch { NSLog("Evolving: Industrial street clearance failed — \(error)") }
            for link in industrialAccess { civicPaving.append(link.paving) }
            if let mill = industrialRenaissanceLandmark?.mill {
                occupied.solid.insert(FieldSurface.Mask(mesh: scene.railMesh))
                occupied.solid.insert(FieldSurface.Mask(mesh: scene.fieldMesh))
                for link in industrialAccess { occupied.solid.insertFootprint(link.walk.outline) }
                if let link = IndustrialAccess.mill(mill, scene: scene, site: occupied,
                                                   streets: FieldSurface.Mask(mesh: scene.streetMesh)) {
                    industrialMillAccess = link
                    civicPaving.append(link.paving)
                }
            }
        }
        if let mill = industrialReviewMill, let landmark = industrialRenaissanceLandmark,
           let town = livingSettlements.first(where: { $0.id == landmark.town && $0.name == "Zorenfell" }) {
            let trees = renderedTreeOrigins()
            if let stage = MedievalReference.stage(&geometry, town: town, scene: scene,
                path: IndustrialReference.path, near: (mill.building[0] + mill.building[2]) * 0.5,
                reservations: landmark.clearance, treeOrigins: trees.conifers + trees.broadleaves) {
                industrialReferenceStage = stage
                civicPaving.append(stage.paving)
            }
        }
        if industrialStreets {
            let trees = renderedTreeOrigins()
            var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads,
                                                   treeOrigins: trees.conifers + trees.broadleaves)
            reserveRoadFurniture(in: &site)
            ClassicalPaving.reserve(geometry, in: &site)
            site.solid.insert(classicalHomeClearance)
            site.solid.insert(FieldSurface.Mask(mesh: scene.fieldMesh))
            site.solid.insert(civicPaving.mask)
            let streets = FieldSurface.Mask(mesh: scene.streetMesh)
            let origins = geometry.industrialFreightOrigins.filter { origin in
                geometry.buildings[origin.path, default: []].contains { $0.model == origin.model }
            }
            if let plan = IndustrialRail.plan(origins: origins, scene: scene,
                                               site: site, streets: streets) {
                do {
                    try scene.rebuildRail(plan.rows.map(\.point), color: SIMD3(0.34, 0.31, 0.27),
                                          industrial: plan.rows)
                    setRailPath(plan.rows.map(\.point))
                    industrialRail = plan
                    geometry.boxes += plan.boxes
                    geometry.gables.append(plan.roof)
                    civicPaving.append(plan.loadingYard.paving)
                    civicPaving.append(plan.depot.paving)
                    if let access = plan.depotAccess { civicPaving.append(access.paving) }
                } catch { NSLog("Evolving: Industrial freight mesh failed — \(error)") }
            }
            if let rail = industrialRail {
                site.solid.insertFootprint(rail.loadingYard.outline)
                site.solid.insertFootprint(rail.depot.outline)
                if let access = rail.depotAccess { site.solid.insertFootprint(access.walk.outline) }
                if let station = IndustrialStation.place(year: simulation.year, rail: rail, scene: scene,
                                                         site: site, streets: streets) {
                    industrialStation = station
                    geometry.boxes += station.boxes
                    geometry.gables += station.roofs
                    civicPaving.append(station.paving)
                    civicPaving.append(station.access.paving)
                    for area in [station.outline, station.access.walk.outline] {
                        site.solid.insertFootprint(area)
                        classicalHomeClearance.insertFootprint(area)
                    }
                }
            }
            site.solid.insert(FieldSurface.Mask(mesh: scene.railMesh))
            industrialWorks = IndustrialWorks.place(lines: geometry.streetLines, seed: simulation.seed,
                                                   scene: scene, site: &site, streets: streets)
            for work in industrialWorks {
                geometry.buildings[work.kind.path, default: []].append(work.instance)
                civicPaving.append(work.paving)
            }
            if simulation.year == IndustrialInheritance.boundaryYear {
                industrialBoundary = (simulation.seed, IndustrialInheritance.candidates(geometry, towns: livingSettlements))
                if recordingBoundary { return }
            }
            industrialWharf = ClassicalWaterfront.place(towns: livingSettlements, scene: scene,
                site: site, streets: streets, clearance: classicalHomeClearance, era: .industrial)
            if let wharf = industrialWharf {
                geometry.boxes += wharf.boxes
                geometry.gables.append(wharf.roof)
                civicPaving.append(wharf.paving)
            }
        }
        informationTraffic = InformationTraffic()
        informationStreet = InformationStreet.Layout()
        modernStreet = ModernStreet.Layout()
        lampGrid = nil
        informationLampGrid = nil
        informationLamps = []
        if simulation.era == .information { lampBatch.update([], device: context.device) }
        modernLayout = ModernNeighbourhood.Layout()
        modernReferenceStage = nil
        modernIndustrial = nil
        // Water supply gets a permanent reservation before infill and
        // transport. Direct entry and timeline replay use the same inputs.
        if simulation.era == .modern {
            let trees = renderedTreeOrigins()
            var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads,
                treeOrigins: trees.conifers + trees.broadleaves)
            reserveRoadFurniture(in: &site)
            ClassicalPaving.reserve(geometry, in: &site)
            site.solid.insert(scene.activityStreets)
            site.solid.insert(FieldSurface.Mask(mesh: scene.fieldMesh))
            waterTower = LandmarkPad.plan(livingSettlements, site: site, era: .modern)
            if simulation.year == LandmarkPad.towerYear {
                towerBoundary = (simulation.seed, waterTower)
                if recordingBoundary { return }
            }
            if let waterTower { classicalHomeClearance.insertFootprint(waterTower.outline) }
        }
        if simulation.era == .modern, let boundary = industrialBoundary {
            let trees = renderedTreeOrigins()
            var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads,
                                                   treeOrigins: trees.conifers + trees.broadleaves)
            reserveRoadFurniture(in: &site)
            ClassicalPaving.reserve(geometry, in: &site)
            site.solid.insert(FieldSurface.Mask(mesh: scene.railMesh))
            site.solid.insert(FieldSurface.Mask(mesh: scene.fieldMesh))
            site.solid.insert(classicalHomeClearance)
            if let retained = IndustrialInheritance.select(boundary.buildings, towns: livingSettlements,
                                                            site: site, scene: scene) {
                modernIndustrial = retained
                let building = retained.building
                geometry.buildings[building.path, default: []].append(building.instance)
                civicPaving.append(retained.paving)
                for area in [building.footprint, retained.landing, retained.apron] {
                    classicalHomeClearance.insertFootprint(area)
                }
                if ModernReference.applies(seed: simulation.seed, year: simulation.year),
                   let town = livingSettlements.first(where: { $0.id == building.town && $0.name == "Coranwick" }),
                   let stage = MedievalReference.stage(&geometry, town: town, scene: scene,
                       path: ModernReference.path, near: (building.footprint[0] + building.footprint[2]) * 0.5,
                       reservations: [building.footprint, retained.landing, retained.apron, retained.walk.outline],
                       treeOrigins: trees.conifers + trees.broadleaves) {
                    modernReferenceStage = stage
                    civicPaving.append(stage.paving)
                    classicalHomeClearance.insertFootprint(RiverPlacement.transformed(
                        RiverPlacement.authoredBounds(ModernReference.path), by: stage.shop.model))
                    classicalHomeClearance.insertFootprint(stage.approach.outline)
                }
            }
        }
        if simulation.era == .modern && !ModernReference.applies(seed: simulation.seed, year: simulation.year) {
            let trees = renderedTreeOrigins()
            var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads,
                                                   treeOrigins: trees.conifers + trees.broadleaves)
            reserveRoadFurniture(in: &site)
            site.solid.insert(classicalHomeClearance)
            if let retained = modernIndustrial { site.solid.insertFootprint(retained.walk.outline) }
            ModernFrontage.place(in: &geometry, scene: scene, site: &site, clearance: &classicalHomeClearance,
                                 layout: &modernLayout)
            for link in modernLayout.links { civicPaving.append(link.paving) }
            var occupied = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads, treeOrigins: [])
            ClassicalPaving.reserve(geometry, in: &occupied)
            do { try scene.cutStreets(around: occupied.solid) }
            catch { NSLog("Evolving: Modern street clearance failed — \(error)") }
            site.solid.insert(occupied.solid)
            ModernNeighbourhood.roadside(&geometry, scene: scene, site: &site, layout: &modernLayout,
                                         clearance: &classicalHomeClearance, paving: &civicPaving)
            modernStreet = ModernStreet.plan(&geometry, scene: scene, site: &site,
                                              clearance: &classicalHomeClearance, paving: civicPaving)
            reserveRoadFurniture(in: &occupied)
            lampGrid = makeLampGrid(modernStreet.lamps)
            do { try scene.cutStreets(around: modernStreet.markings, inlay: ModernStreet.paint) }
            catch { NSLog("Evolving: Modern street markings failed — \(error)") }
            for lamp in modernStreet.lamps {
                occupied.solid.insertFootprint(ModernStreet.rectangle(lamp.base, along: SIMD2(1, 0), length: 0.58, width: 0.58))
            }
            for bay in modernLayout.bays { occupied.solid.insertFootprint(bay.outline) }
            modernTraffic = ModernTraffic.plan(roads: scene.motorRoads, mesh: scene.roadMesh,
                streets: geometry.streetLines, streetMesh: scene.streetMesh, pavement: modernLayout.pavement.mask,
                seed: simulation.seed, obstacles: occupied.solid)
        }
        if simulation.era == .modern {
            let trees = renderedTreeOrigins()
            var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads,
                treeOrigins: trees.conifers + trees.broadleaves)
            reserveRoadFurniture(in: &site)
            ClassicalPaving.reserve(geometry, in: &site)
            site.solid.insert(classicalHomeClearance)
            let airObstacles = site.solid
            site.solid.insert(civicPaving.mask)
            site.solid.insert(FieldSurface.Mask(mesh: scene.fieldMesh))
            if let plan = ModernRail.plan(streets: geometry.streetLines, site: site, scene: scene) {
                do {
                    try scene.rebuildRail(plan.rows.map(\.point), color: SIMD3(0.37,0.36,0.34), industrial: plan.rows)
                    modernRail = plan
                    geometry.boxes += plan.boxes
                    for link in plan.access { civicPaving.append(link.paving) }
                    classicalHomeClearance.insert(plan.reservation)
                } catch { NSLog("Evolving: Modern railway failed — \(error)") }
            }
            if let port = ClassicalWaterfront.place(towns: livingSettlements, scene: scene, site: site,
                streets: FieldSurface.Mask(mesh: scene.streetMesh), clearance: classicalHomeClearance, era: .modern) {
                modernPort = ModernPort(port)
                geometry.boxes += port.boxes
                geometry.gables.append(port.roof)
                civicPaving.append(port.paving)
                for area in [port.store, port.apron, port.route.outline, port.doorway.outline] {
                    classicalHomeClearance.insertFootprint(area)
                }
            }
            site.solid.insert(classicalHomeClearance)
            site.solid.insert(FieldSurface.Mask(mesh: scene.streetMesh))
            var towerExclusion = FieldSurface.Mask()
            if let waterTower { towerExclusion.insertFootprint(waterTower.outline) }
            airport = ModernAirport.plan(towns: livingSettlements, site: site, obstacles: airObstacles,
                                         towers: towerExclusion)
            if let airport {
                runwayShoulders = try? Mesh(device: context.device, vertices: airport.shoulders(scene))
                classicalHomeClearance.insertFootprint(airport.outline)
                classicalHomeClearance.insertFootprint(airport.apron)
                site.solid.insertFootprint(airport.outline)
                site.solid.insertFootprint(airport.apron)
            }
            // Reserve permanent infrastructure before secondary uses such as
            // power corridors, recreation and harvest plots can occupy it.
            site.solid.insert(civicPaving.mask)
            factory = ModernFactory.plan(scene: scene, site: site, airport: airport)
            if let factory {
                classicalHomeClearance.insertFootprint(factory.yard)
                classicalHomeClearance.insertFootprint(factory.drive)
                site.solid.insertFootprint(factory.yard)
                site.solid.insertFootprint(factory.drive)
            }
            powerLine = ModernPower.plan(towns: livingSettlements, site: site, airport: airport)
            if let powerLine {
                classicalHomeClearance.insertFootprint(powerLine.corridor)
                powerBatch.update(powerLine.boxes, device: context.device)
                site.solid.insertFootprint(powerLine.corridor)
            }
            services = ModernServices.plan(geometry.streetLines, scene: scene, site: site, airport: airport)
            for plot in services {
                classicalHomeClearance.insertFootprint(plot.yard)
                classicalHomeClearance.insertFootprint(plot.access)
                site.solid.insertFootprint(plot.yard)
                site.solid.insertFootprint(plot.access)
            }
            cycleLoop = ModernLeisure.plan(layout: modernLayout, towns: livingSettlements, site: site, scene: scene)
            if let cycleLoop {
                classicalHomeClearance.insertFootprint(cycleLoop.outline)
                civicPaving.append(cycleLoop.paving)
                site.solid.insertFootprint(cycleLoop.outline)
            }
            if let farm = ModernFarm.plan(livingSettlements,site:site,scene:scene,airport:airport),
               let mesh = try? Mesh(device:context.device, vertices:farm.soil.vertices, indices:farm.soil.indices) {
                modernFarm = farm
                harvestMesh = mesh
                classicalHomeClearance.insertFootprint(farm.outline)
                site.solid.insertFootprint(farm.outline)
            }
            if !services.isEmpty {
                serviceBatch.update(services.flatMap { $0.instances() }, device: context.device)
                serviceWheels?.update(services.flatMap { $0.wheels() }, device: context.device)
            }
        }
        informationReference = nil
        if simulation.era == .information, let tower = towerBoundary?.tower {
            let trees = renderedTreeOrigins()
            var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads,
                treeOrigins: trees.conifers + trees.broadleaves)
            reserveRoadFurniture(in: &site)
            site.solid.insert(scene.activityStreets)
            site.solid.insert(civicPaving.mask)
            site.solid.insert(FieldSurface.Mask(mesh: scene.railMesh))
            site.solid.insert(FieldSurface.Mask(mesh: scene.fieldMesh))
            if let observatory { site.solid.insertFootprint(observatory.outline) }
            let referenceSite = showCorner ? site : nil
            ClassicalPaving.reserve(geometry, in: &site)
            if tower.eligible(livingSettlements, site: site) {
                waterTower = tower
                if var referenceSite {
                    referenceSite.solid.insertFootprint(tower.outline)
                    if let corner = InformationReference.plan(site: referenceSite, streets: scene.activityStreets,
                                                               geometry: &geometry) {
                        informationReference = corner
                        geometry.boxes += corner.parts
                        classicalHomeClearance.insertFootprint(corner.footprint)
                    }
                }
            }
        }
        if let waterTower {
            classicalHomeClearance.insertFootprint(waterTower.outline)
            let (frame,tank) = waterTower.towerParts()
            towerFrame.update(frame,device:context.device)
            towerTank?.update(tank,device:context.device)
        } else if towerFrame.count > 0 {
            towerFrame.update([],device:context.device)
            towerTank?.update([],device:context.device)
        }
        if simulation.era == .information && !showCorner {
            let trees = renderedTreeOrigins()
            var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads,
                treeOrigins: trees.conifers + trees.broadleaves)
            reserveRoadFurniture(in: &site)
            site.solid.insert(classicalHomeClearance)
            site.solid.insert(civicPaving.mask)
            ModernFrontage.place(in: &geometry, scene: scene, site: &site, clearance: &classicalHomeClearance,
                                 layout: &modernLayout, information: true)
            // Restore the fallback lots removed during the frontage search.
            ClassicalPaving.reserve(geometry, in: &site)
            InformationGreen.plan(&geometry, scene: scene, site: &site, layout: &modernLayout,
                                  clearance: &classicalHomeClearance, paving: &civicPaving)
            for link in modernLayout.towerLinks { civicPaving.append(link.paving) }
            for link in modernLayout.links { civicPaving.append(link.paving) }
            // Snapshot solids before the crossing planner reserves the zebra
            // itself. Keep trees, furniture and fallback buildings in the test.
            var trafficObstacles = site.solid
            informationStreet = InformationStreet.plan(&geometry, scene: scene, site: &site,
                layout: modernLayout, clearance: &classicalHomeClearance, paving: &civicPaving)
            InformationVehicle.park(in: &geometry, scene: scene, site: &site, layout: &modernLayout,
                                    clearance: &classicalHomeClearance, paving: &civicPaving)
            do { try scene.cutStreets(around: informationStreet.markings, inlay: ModernStreet.paint) }
            catch { NSLog("Evolving: Information street crossings failed — \(error)") }
            trafficObstacles.insert(classicalHomeClearance)
            informationTraffic = InformationTraffic.plan(geometry.streetLines, scene: scene,
                layout: informationStreet, obstacles: trafficObstacles)
            site.solid.insert(FieldSurface.Mask(mesh: scene.fieldMesh))
            if let plan = ModernRail.plan(streets: geometry.streetLines, site: site, scene: scene, commuter: true) {
                do {
                    try scene.rebuildRail(plan.rows.map(\.point), color: SIMD3(0.37,0.36,0.34), industrial: plan.rows)
                    modernRail = plan
                    geometry.boxes += plan.boxes
                    for link in plan.access { civicPaving.append(link.paving) }
                    classicalHomeClearance.insert(plan.reservation)
                } catch { NSLog("Evolving: Commuter rail failed — \(error)") }
            }
            if let rail = modernRail { site.solid.insert(rail.reservation) }
            if let front = InformationWaterfront.plan(towns: livingSettlements, lines: geometry.streetLines,
                                                      scene: scene, site: site) {
                waterfront = front
                civicPaving.append(front.paving)
                classicalHomeClearance.insertFootprint(front.outline)
                classicalHomeClearance.insertFootprint(front.walk.outline)
                geometry.boxes.insert(contentsOf: front.boxes, at: geometry.boxes.count - (modernRail?.boxes.count ?? 0))
            }
            site.solid.insert(classicalHomeClearance)
            if let service = InformationFerry.plan(towns: livingSettlements, lines: geometry.streetLines,
                                                   scene: scene, site: site) {
                ferry = service
                terminalBatch.update(service.terminals(scene).boxes, device: context.device)
                for (i, stop) in service.stops.enumerated() {
                    civicPaving.append(stop.paving)
                    for polygon in [service.footprint(i), stop.walk.outline] {
                        classicalHomeClearance.insertFootprint(polygon)
                        site.solid.insertFootprint(polygon)
                    }
                }
            }
            site.solid.insert(FieldSurface.Mask(mesh: scene.streetMesh))
            var towers = FieldSurface.Mask()
            if let observatory { towers.insertFootprint(observatory.outline) }
            if let waterTower { towers.insertFootprint(waterTower.outline) }
            for form in ModernFrontage.towers {
                for building in geometry.buildings[form.path] ?? [] {
                    towers.insertFootprint(RiverPlacement.transformed(RiverPlacement.authoredBounds(form.path), by: building.model))
                }
            }
            if let field = ModernAirport.plan(towns: livingSettlements, site: site,
                                              obstacles: trafficObstacles, towers: towers),
               let fill = try? Mesh(device: context.device, vertices: field.shoulders(scene)) {
                airport = field
                runwayShoulders = fill
                classicalHomeClearance.insertFootprint(field.outline)
                classicalHomeClearance.insertFootprint(field.apron)
            }
            if let station = InformationTelecom.plan(livingSettlements, site: site, airport: airport) {
                relay = station
                classicalHomeClearance.insertFootprint(station.outline)
                let reserved = (modernRail?.boxes.count ?? 0) + (waterfront?.boxes.count ?? 0)
                geometry.boxes.insert(contentsOf: station.boxes, at: geometry.boxes.count - reserved)
            }
            if let relay { site.solid.insertFootprint(relay.outline) }
            energy = InformationEnergy.plan(livingSettlements, site:site, airport:airport)
            if let energy {
                classicalHomeClearance.insertFootprint(energy.outline)
                site.solid.insertFootprint(energy.outline)
            }
            facilities = InformationCivic.plan(geometry.streetLines, scene:scene, site:&site, airport:airport)
            let tail = (modernRail?.boxes.count ?? 0) + (waterfront?.boxes.count ?? 0) + (relay?.boxes.count ?? 0)
            for facility in facilities {
                classicalHomeClearance.insertFootprint(facility.plot)
                civicPaving.append(facility.paving)
                geometry.boxes.insert(contentsOf:facility.boxes, at:geometry.boxes.count-tail)
            }
            // Fit lights last so no earlier road, facility or garden is displaced.
            site.solid.insert(classicalHomeClearance)
            informationLamps = ModernStreet.lighting(geometry.streetLines, crossings:informationStreet.crossings,
                scene:scene, streets:FieldSurface.Mask(mesh:scene.streetMesh), paths:civicPaving.mask,
                site:&site, clearance:&classicalHomeClearance)
            lampBatch.update(informationLamps.flatMap(\.parts),device:context.device)
            informationLampGrid = makeLampGrid(informationLamps)
        }
        if let observatory {
            let (panels,drums) = observatory.observatoryParts()
            domePanels.update(panels,device:context.device)
            domeDrums?.update(drums,device:context.device)
        } else if domePanels.count > 0 {
            domePanels.update([],device:context.device)
            domeDrums?.update([],device:context.device)
        }
        neighbourhoodTrees.update(modernLayout.trees, device: context.device)
        do { try scene.rebuildClassicalPaving(civicPaving) }
        catch { NSLog("Evolving: Classical paving failed — \(error)") }
        do { try scene.rebuildClassicalApproaches(approachPaving) }
        catch { NSLog("Evolving: Classical approach paving failed — \(error)") }
        do { try scene.rebuildClassicalAqueducts(classicalWaterSupplies) }
        catch { NSLog("Evolving: Classical aqueducts failed — \(error)") }
        do { try scene.rebuildClassicalLanding(classicalPort ?? medievalQuay?.port ?? renaissancePort ?? industrialWharf ?? modernPort?.port) }
        catch { NSLog("Evolving: Classical landing failed — \(error)") }
        industrialCart = nil
        industrialPeople = []
        if industrialStreets {
            let trees = renderedTreeOrigins()
            var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads,
                treeOrigins: trees.conifers + trees.broadleaves)
            ClassicalPaving.reserve(geometry, in: &site)
            site.solid.insert(classicalHomeClearance)
            site.solid.insert(FieldSurface.Mask(mesh: scene.fieldMesh))
            site.solid.insert(FieldSurface.Mask(mesh: scene.railMesh))
            reserveRoadFurniture(in: &site)
            industrialPeople = IndustrialPeople.plan(port: industrialWharf, works: industrialWorks,
                site: site, scene: scene, seed: simulation.seed)
            for worker in industrialPeople {
                classicalHomeClearance.insertFootprint(worker.clearance)
                site.solid.insertFootprint(worker.clearance)
            }
            industrialCart = IndustrialCart.plan(port: industrialWharf, scene: scene,
                                                 site: site, seed: simulation.seed)
            if let cart = industrialCart { classicalHomeClearance.insertFootprint(cart.clearance) }
        }
        boxBatch.update(geometry.boxes, device: context.device)
        gableBatch.update(geometry.gables, device: context.device)
        archBatch.update(geometry.arches, device: context.device)
        classicalReferenceStage = nil
        if showsClassicalReference, simulation.seed == ClassicalReference.seed,
           simulation.year == ClassicalReference.year, let site = classicalSite,
           let town = livingSettlements.first(where: { $0.name == ClassicalReference.town }) {
            classicalReferenceStage = ClassicalReference.stage(&geometry, scene: scene, settlement: town, site: site)
            if let stage = classicalReferenceStage { classicalHomeClearance.insertFootprint(stage.footprint) }
        }
        for area in landingCart?.swept ?? [] { classicalHomeClearance.insertFootprint(area) }
        classicalPeople = ClassicalPeople.plan(displays: classicalMarket, port: classicalPort,
            entrances: classicalEntrances, baths: classicalBaths, scene: scene,
            seed: simulation.seed, occupied: classicalHomeClearance)
        for worker in classicalPeople { classicalHomeClearance.insertFootprint(worker.clearance) }
        medievalPeople = []
        medievalTraffic = ClassicalTraffic.Plan()
        if simulation.era == .medieval {
            let trees = renderedTreeOrigins()
            var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads,
                                                   treeOrigins: trees.conifers + trees.broadleaves)
            reserveRoadFurniture(in: &site)
            ClassicalPaving.reserve(geometry, in: &site)
            medievalPeople = MedievalPeople.plan(props: medievalProps, farms: medievalFarms,
                quay: medievalQuay, scene: scene, site: site, seed: simulation.seed,
                occupied: classicalHomeClearance)
            for worker in medievalPeople { classicalHomeClearance.insertFootprint(worker.clearance) }
            medievalTraffic = MedievalTraffic.plan(farms: medievalFarms, access: medievalAccess, quay: medievalQuay,
                scene: scene, site: site, seed: simulation.seed, occupied: classicalHomeClearance)
            for outline in medievalTraffic.cart?.swept ?? [] { classicalHomeClearance.insertFootprint(outline) }
        }
        renaissanceTraffic = RenaissanceTraffic.Plan()
        renaissanceProps = []
        renaissancePeople = []
        renaissanceYards = RenaissanceYards.Layout()
        renaissanceMill = nil
        renaissanceHerds = []
        if simulation.era == .renaissance {
            let trees = renderedTreeOrigins()
            var site = BronzeLayout.Site.rendered(in: scene, roads: scene.activityRoads,
                                                   treeOrigins: trees.conifers + trees.broadleaves)
            site.solid.insert(classicalHomeClearance)
            reserveRoadFurniture(in: &site)
            ClassicalPaving.reserve(geometry, in: &site)
            renaissanceTraffic = RenaissanceTraffic.plan(port: renaissancePort, squares: renaissanceSquares,
                scene: scene, site: site, seed: simulation.seed)
            for outline in renaissanceTraffic.cart?.swept ?? [] { classicalHomeClearance.insertFootprint(outline) }
            renaissanceProps = RenaissanceProps.place(in: geometry, port: renaissancePort,
                                                       cart: renaissanceTraffic.cart, scene: scene)
            for prop in renaissanceProps {
                geometry.buildings[prop.kind.path, default: []].append(prop.instance)
                if prop.location == .quay { classicalHomeClearance.insertFootprint(prop.outline) }
            }
            renaissancePeople = RenaissancePeople.plan(props: renaissanceProps, port: renaissancePort,
                cart: renaissanceTraffic.cart, scene: scene, site: site, seed: simulation.seed)
            for worker in renaissancePeople {
                classicalHomeClearance.insertFootprint(worker.clearance)
            }
            site.solid.insert(classicalHomeClearance)
            renaissanceYards = RenaissanceYards.place(in: geometry, scene: scene, site: site, seed: simulation.seed)
            let yardMask = renaissanceYards.ground.mask
            site.solid.insert(yardMask)
            let mill = RenaissanceMill.place(year: simulation.year, scene: scene, site: site, towns: livingSettlements)
            if recordingBoundary {
                // Everything that can move a candidate has been placed. Skip
                // the source year's livestock, animations, and draw uploads.
                renaissanceMill = mill
                let workshops = buildingAtlas == nil ? [] : geometry.buildings[RenaissanceHome.workshop.path, default: []]
                recordIndustrialBoundary(seed: simulation.seed, workshops: workshops)
                return
            }
            var ground = renaissanceYards.ground
            if let mill { ground.append(mill.ground) }
            do {
                try scene.submitRenaissanceYards(ground)
                renaissancePeople += renaissanceYards.yards.map(\.worker)
                classicalHomeClearance.insert(yardMask)
                geometry.boxes += renaissanceYards.boxes
                renaissanceMill = mill
                if let mill {
                    for footprint in [mill.building, mill.yard, mill.wheelArea, mill.shaftArea] {
                        classicalHomeClearance.insertFootprint(footprint)
                    }
                    geometry.boxes += mill.boxes
                    geometry.gables.append(mill.roof)
                    gableBatch.update(geometry.gables, device: context.device)
                }
                boxBatch.update(geometry.boxes, device: context.device)
            } catch {
                renaissanceYards = RenaissanceYards.Layout()
                NSLog("Evolving: Renaissance yards failed — \(error)")
            }
            site.solid.insert(classicalHomeClearance)
            renaissanceHerds = ClassicalTraffic.plan(towns: livingSettlements, cart: renaissanceTraffic.cart,
                scene: scene, seed: simulation.seed, occupied: site.solid).herds
            for herd in renaissanceHerds { classicalHomeClearance.insertFootprint(herd.outline) }
        }
        classicalTraffic = ClassicalTraffic.Plan()
        var arena: ClassicalAmphitheatre.Plan?
        if let site = classicalSite {
            var occupied = classicalHomeClearance
            occupied.insert(site.solid)
            for path in geometry.buildings.keys.sorted() {
                let bounds = RiverPlacement.authoredBounds(path)
                for instance in geometry.buildings[path, default: []] {
                    occupied.insertFootprint(RiverPlacement.transformed(bounds, by: instance.model))
                }
            }
            for item in classicalMarket.flatMap(\.items) { occupied.insertFootprint(item.outline) }
            for entrance in classicalEntrances { occupied.insertFootprint(entrance.walk.outline) }
            if simulation.year >= 3200 && simulation.year < 3500 {
                var arenaSite = site
                ClassicalPaving.reserve(geometry, in: &arenaSite)
                for piece in landingCart?.swept ?? [] { occupied.insertFootprint(piece) }
                arena = ClassicalAmphitheatre.place(year: simulation.year, seed: simulation.seed,
                    towns: geometry.classicalForums, lines: geometry.streetLines, scene: scene,
                    site: arenaSite, occupied: occupied)
                if let arena {
                    occupied.insertFootprint(arena.outline)
                    classicalHomeClearance.insertFootprint(arena.outline)
                    for entrance in arena.entrances {
                        occupied.insertFootprint(entrance.outline)
                        classicalHomeClearance.insertFootprint(entrance.outline)
                    }
                }
            }
            classicalTraffic = ClassicalTraffic.plan(towns: livingSettlements, cart: landingCart, scene: scene,
                                                     seed: simulation.seed, occupied: occupied)
        }
        do { try scene.rebuildClassicalArena(arena) }
        catch { NSLog("Evolving: Classical arena mesh failed — \(error)") }
        do {
            try scene.rebuildBronzeEnclosures(geometry, seed: simulation.seed, site: bronzeSite)
        } catch {
            NSLog("Evolving: enclosure mesh failed — \(error)")
        }
        bronzePeople = []
        bronzeHarvest = []
        if let bronzeSite {
            let craft = BronzeCraft.place(in: scene, geometry: geometry, seed: simulation.seed, site: bronzeSite)
            for path in craft.props.keys.sorted() { geometry.buildings[path] = craft.props[path] }
            bronzePeople = BronzePeople.plan(in: scene, geometry: geometry, workshops: craft.workshops,
                                            seed: simulation.seed, site: bronzeSite)
            bronzeHarvest = BronzeHarvest.plan(in: scene, geometry: geometry, site: bronzeSite,
                                               routines: bronzePeople, seed: simulation.seed)
            geometry.buildings[BronzeHarvest.hearthPath] = bronzeHarvest.map(\.hearth)
            geometry.buildings[BronzeHarvest.potPath] = bronzeHarvest.map(\.pot)
        }
        var workClearance = FieldSurface.Mask()
        for routine in bronzePeople { workClearance.insertFootprint(routine.clearance) }
        bronzeAmbientWalks = bronzeWalks.mapValues { walks in
            walks.filter { !workClearance.intersectsFootprint($0.outline) }
        }
        for entry in buildingBatches where !NeolithicProps.paths.contains(entry.path) {
            entry.batch.update(geometry.buildings[entry.path] ?? [], device: context.device)
        }

        // Only houses near the camera's town need to cast shadows; distant
        // towns are outside the visible frame and would cost 30-50 extra draws.
        var nearby = Set<String>()
        for (path, list) in geometry.buildings {
            for instance in list {
                let p = instance.model.columns.3
                if simd_distance(SIMD3(p.x, p.y, p.z), focusPoint) < 0.65 {
                    nearby.insert(path)
                    break
                }
            }
        }
        nearbyBuildings = nearby
        let neolithic = simulation.era == .neolithic
        var householdProps = neolithic ? NeolithicProps.place(in: scene, geometry: geometry) : [:]
        if neolithic {
            let people = NeolithicPeople.plan(in: scene, geometry: geometry, props: householdProps,
                settlements: livingSettlements, seed: simulation.seed, reference: neolithicReferenceStage)
            neolithicPeople = people.routines
            let quern = NeolithicProps.paths[0]
            let querns = householdProps[quern, default: []]
            householdProps[NeolithicPeople.Part.quernBed.path] = querns.enumerated()
                .filter { people.workedQuerns.contains($0.offset) }.map(\.element)
            householdProps[quern] = querns.enumerated()
                .filter { !people.workedQuerns.contains($0.offset) }.map(\.element)
        } else {
            neolithicPeople = []
        }
        for entry in buildingBatches
            where NeolithicProps.paths.contains(entry.path) || entry.path == NeolithicPeople.Part.quernBed.path {
            let instances = householdProps[entry.path, default: []]
            entry.batch.update(instances, device: context.device)
            if !instances.isEmpty {
                geometry.buildings[entry.path] = instances
                nearbyBuildings.insert(entry.path)
            }
        }
        let townActivityClearance = simulation.era == .renaissance || industrialRenaissanceLandmark != nil || !industrialPeople.isEmpty || industrialCart != nil || industrialStation != nil || simulation.era == .modern || waterTower != nil || observatory != nil
            ? classicalHomeClearance : FieldSurface.Mask()
        townActivities = TownActivity.choose(geometry.activityCandidates, geometry: geometry, scene: scene,
                                             reserved: townActivityClearance)
        gardenExclusion = FieldSurface.Mask()
        if simulation.era == .information {
            for garden in modernLayout.gardens { gardenExclusion.insertFootprint(garden.outline) }
        }
        gardenLife = simulation.era == .information && informationReference == nil
            ? InformationLeisure.plan(modernLayout, seed: simulation.seed, scene: scene) : []
        informationWalkers = simulation.era == .information && informationReference == nil
            ? ModernPeople.plan(layout: modernLayout, services: [], activities: townActivities,
                                seed: simulation.seed, scene: scene,
                                publicWalks: facilities.map(\.walk) + modernLayout.gardens.map(\.walk)) : []
        modernWalkers = simulation.era == .modern
            ? ModernPeople.plan(layout: modernLayout, services: services, activities: townActivities,
                                seed: simulation.seed, scene: scene) : []
        hearthSources = bronze ? bronzeHarvest.map(\.smoke) : HearthEffects.sources(neolithicPeople)
        neolithicHarvest = neolithic
            ? NeolithicHarvest.plan(in: scene, geometry: geometry, routines: neolithicPeople,
                trees: readInstances(treeBatch) + readInstances(broadleafBatch), seed: simulation.seed,
                reference: neolithicReferenceStage) : NeolithicHarvest.Layout()
        var harvest = neolithicHarvest
        if bronze {
            harvest = NeolithicHarvest.Layout(plots: bronzeHarvest.flatMap(\.plots),
                props: [.sheaves: bronzeHarvest.map(\.bundles)])
        }
        do {
            try scene.rebuildCerealBeds(harvest.plots)
            let soil = FieldSurface.Mask(mesh: scene.cerealMesh)
            NeolithicHarvest.plant(harvest.plots, on: soil, into: &harvest)
        } catch {
            NSLog("Evolving: cereal beds failed — \(error)")
        }
        if neolithic || bronze {
            for (part, batch) in cerealBatches {
                batch.update(harvest.props[part, default: []], device: context.device)
            }
        }
        bronzeHerds = bronzeSite.map { site in
            BronzeHerds.plan(in: scene, geometry: geometry, routines: bronzePeople,
                             harvest: bronzeHarvest, site: site, seed: simulation.seed)
        } ?? []
        do {
            try scene.rebuildBronzeCommunal(geometry, year: simulation.year, seed: simulation.seed,
                site: bronzeSite, people: bronzePeople, harvest: bronzeHarvest, herds: bronzeHerds)
        } catch {
            NSLog("Evolving: communal enclosure mesh failed — \(error)")
        }
        neolithicBarrow = nil
        if neolithic {
            neolithicHarvest = harvest
            let clearance = NeolithicHerds.clearance(in: scene, geometry: geometry,
                routines: neolithicPeople, harvest: neolithicHarvest,
                trees: readInstances(treeBatch) + readInstances(broadleafBatch))
            neolithicHerdClearance = clearance
            neolithicHerds = NeolithicHerds.plan(in: scene, settlements: livingSettlements, seed: simulation.seed,
                                                clearance: clearance, reference: neolithicReferenceStage)
            if let entry = buildingBatches.first(where: { $0.path == NeolithicBarrow.path }),
               let barrow = NeolithicBarrow.place(year: simulation.year, in: scene, settlements: livingSettlements,
                                                  clearance: clearance, herds: neolithicHerds) {
                neolithicBarrow = barrow
                entry.batch.update([barrow.instance], device: context.device)
                nearbyBuildings.insert(entry.path)
            }
        } else {
            neolithicHerdClearance = nil
            neolithicHerds = []
        }
    }

    private func reserveRoadFurniture(in site: inout BronzeLayout.Site) {
        for (batch, mesh) in [(roadPropBatch, scene.cubeMesh), (roadPropGableBatch, scene.gableMesh),
                              (crestBatch, scene.crestMesh), (townSignBatch, scene.signPlateMesh)] {
            let buffer = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
            let bounds = RiverPlacement.bounds(Array(UnsafeBufferPointer(start: buffer, count: mesh.vertexCount)))
            for item in readInstances(batch) {
                site.solid.insertFootprint(RiverPlacement.transformed(bounds, by: item.model))
            }
        }
    }

    func submittedClassicalFragment(_ fragment: ClassicalInheritance.Fragment) -> [InstanceData] {
        let boxes = readInstances(boxBatch)
        return fragment.pieces.compactMap { expected in boxes.first { $0.model == expected.model } }
    }

    func submittedBuildings() -> [(path: String, instance: InstanceData)] {
        guard buildingAtlas != nil else { return [] }
        return buildingBatches.flatMap { entry in
            readInstances(entry.batch).map { (entry.path, $0) }
        }
    }

    /// Replace the planning arrays with instances read from the draw buffers.
    /// Waterfront piles can stand in the sea. Keep them in the box array so
    /// the river footprint check still rejects a pile placed in a river mouth.
    func readSubmittedStaticInstances(into geometry: inout CityBuilder.Geometry) -> Int {
        geometry.buildings = Dictionary(grouping: submittedBuildings(), by: \.path)
            .mapValues { $0.map(\.instance) }
        geometry.boxes = readInstances(boxBatch)
        geometry.cones = readInstances(coneBatch)
        geometry.arches = readInstances(archBatch)
        geometry.gables = readInstances(gableBatch)
        let existing = classicalPort ?? medievalQuay?.port ?? renaissancePort ?? industrialWharf
        let piles = existing?.piles ?? modernPort?.port.piles ?? []
        return piles.filter { pile in geometry.boxes.contains { $0.model == pile.model } }.count
    }

    func submittedPersonOrigins() -> [SIMD2<Float>] {
        readInstances(personBatch).map { NeolithicPeople.xz($0.model.columns.3) }
    }

    func submittedStructureFootprints() -> [[SIMD2<Float>]] {
        [(boxBatch, RiverPlacement.unitBoxBounds), (coneBatch, RiverPlacement.bounds(Geometry.cone())),
         (gableBatch, RiverPlacement.bounds(Geometry.gable())), (archBatch, RiverPlacement.bounds(Geometry.arch()))]
            .flatMap { batch, bounds in
                readInstances(batch).map { RiverPlacement.transformed(bounds, by: $0.model) }
            }
    }

    static func medievalGateMasonry(_ piece: InstanceData) -> InstanceData {
        // The repeating ashlar's length lies on its local X axis.
        // Swap X and Z without changing the validated foundation rectangle.
        let columns = piece.model.columns
        let model = simd_float4x4(columns: (columns.2, columns.1, -columns.0, columns.3))
        return InstanceData(model: model, color: SIMD4(1, 1, 1, 0), material: SIMD4(9, 0, 0, 0))
    }

    func submittedGate(_ gate: ClassicalFortification.Gate) -> (boxes: [InstanceData], arch: InstanceData?) {
        let boxes = readInstances(boxBatch)
        let supports = gate.boxes.compactMap { expected in boxes.first { $0.model == expected.model } }
        return (supports, readInstances(archBatch).first { $0.model == gate.arch.model })
    }

    func submittedWaterworks(_ supply: ClassicalAqueduct.Supply) -> (boxes: [InstanceData], arches: [InstanceData]) {
        let boxes = readInstances(boxBatch), arches = readInstances(archBatch)
        return (supply.boxes.compactMap { expected in boxes.first { $0.model == expected.model } },
                supply.arches.compactMap { expected in arches.first { $0.model == expected.model } })
    }

    func submittedWaterfront(_ port: ClassicalWaterfront.Port) -> (boxes: [InstanceData], roof: InstanceData?) {
        let boxes = readInstances(boxBatch)
        return (port.boxes.compactMap { expected in boxes.first { $0.model == expected.model } },
                readInstances(gableBatch).first { $0.model == port.roof.model })
    }

    func submittedBarrow() -> (instances: [InstanceData], vertices: [Vertex]) {
        guard buildingAtlas != nil,
              let entry = buildingBatches.first(where: { $0.path == NeolithicBarrow.path }),
              entry.batch.count > 0 else { return ([], []) }
        let mesh = entry.batch.mesh
        let vertices = mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        return (readInstances(entry.batch), Array(UnsafeBufferPointer(start: vertices, count: mesh.vertexCount)))
    }

    /// Read the same instance buffers that the building pass draws.
    func submittedHouseholdProps(_ path: String) -> [InstanceData] {
        guard buildingAtlas != nil else { return [] }
        let beds = NeolithicPeople.Part.quernBed.path
        return buildingBatches.filter { $0.path == path || (path == NeolithicProps.paths[0] && $0.path == beds) }
            .flatMap { readInstances($0.batch) }
    }

    private func readInstances(_ batch: InstanceBatch) -> [InstanceData] {
        let data = batch.buffer.contents().assumingMemoryBound(to: InstanceData.self)
        return Array(UnsafeBufferPointer(start: data, count: batch.count))
    }

    func submittedNeolithicPeople(_ part: NeolithicPeople.Part) -> [InstanceData] {
        guard Era.at(reviewYear) == .neolithic, buildingAtlas != nil,
              let batch = neolithicPeopleBatches.first(where: { $0.0 == part })?.1 else { return [] }
        return readInstances(batch)
    }

    func submittedBronzePeople(_ part: BronzePeople.Part) -> [InstanceData] {
        guard Era.at(reviewYear) == .bronze, buildingAtlas != nil,
              let batch = bronzePeopleBatches.first(where: { $0.0 == part })?.1 else { return [] }
        return readInstances(batch)
    }

    func submittedClassicalPeople(_ part: ClassicalPeople.Part) -> [InstanceData] {
        guard Era.at(reviewYear) == .classical, buildingAtlas != nil,
              let batch = classicalPeopleBatches.first(where: { $0.0 == part })?.1 else { return [] }
        return readInstances(batch)
    }

    func submittedMedievalPeople(_ part: MedievalPeople.Part) -> [InstanceData] {
        guard Era.at(reviewYear) == .medieval, buildingAtlas != nil,
              let batch = medievalPeopleBatches.first(where: { $0.0 == part })?.1 else { return [] }
        return readInstances(batch)
    }

    func submittedHarvest(_ part: NeolithicHarvest.Part) -> [InstanceData] {
        let era = Era.at(reviewYear)
        guard era == .neolithic || era == .bronze, buildingAtlas != nil,
              let batch = cerealBatches.first(where: { $0.0 == part })?.1 else { return [] }
        return readInstances(batch)
    }

    func submittedIndustrialSmoke() -> [InstanceData] {
        let uploaded = readInstances(smokeBatch)
        guard industrialPuffRange.upperBound <= uploaded.count else { return [] }
        return Array(uploaded[industrialPuffRange])
    }

    func submittedHearthSmoke() -> [InstanceData] {
        guard submittedHearthPuffCount > 0 else { return [] }
        return Array(readInstances(smokeBatch).suffix(submittedHearthPuffCount))
    }

    func submittedBathSteam() -> [InstanceData] {
        guard submittedBathPuffCount > 0 else { return [] }
        let puffs = readInstances(smokeBatch).dropLast(submittedHearthPuffCount)
        return Array(puffs.suffix(submittedBathPuffCount))
    }

    func submittedBathStoneAndWater(_ bath: ClassicalBaths.Bath) -> [InstanceData] {
        let submitted = readInstances(boxBatch)
        return ([bath.pool] + bath.steps).compactMap { item in submitted.first { $0.model == item.model } }
    }

    private func updateNeolithicPeople(time: Float) {
        var instances = Array(repeating: [InstanceData](), count: NeolithicPeople.Part.allCases.count)
        for routine in neolithicPeople {
            NeolithicPeople.sample(routine, time: time, scene: scene) { part, model in
                instances[part.rawValue].append(InstanceData(model: model, color: SIMD4(1, 1, 1, 0),
                    material: SIMD4(part == .hearth ? 20 : 9, 0, 0, 0)))
            }
        }
        for (part, batch) in neolithicPeopleBatches {
            batch.update(instances[part.rawValue], device: context.device)
        }
    }

    private func updateBronzePeople(time: Float) {
        var instances = Array(repeating: [InstanceData](), count: BronzePeople.Part.allCases.count)
        for routine in bronzePeople {
            BronzePeople.sample(routine, time: time, scene: scene) { part, model in
                instances[part.rawValue].append(InstanceData(model: model, color: SIMD4(1, 1, 1, 0),
                    material: SIMD4(9, 0, 0, 0)))
            }
        }
        for (part, batch) in bronzePeopleBatches {
            batch.update(instances[part.rawValue], device: context.device)
        }
    }

    private func updateClassicalPeople(time: Float) {
        var instances = Array(repeating: [InstanceData](), count: ClassicalPeople.Part.allCases.count)
        for routine in classicalPeople {
            ClassicalPeople.sample(routine, time: time, scene: scene) { part, model in
                instances[part.rawValue].append(InstanceData(model: model, color: SIMD4(1, 1, 1, 0),
                    material: SIMD4(9, 0, 0, 0)))
            }
        }
        for (part, batch) in classicalPeopleBatches {
            batch.update(instances[part.rawValue], device: context.device)
        }
    }

    private func updateRenaissancePeople(time: Float) {
        var instances = Array(repeating: [InstanceData](), count: RenaissancePeople.Part.allCases.count)
        for routine in renaissancePeople {
            RenaissancePeople.sample(routine, time: time, scene: scene) { part, instance in
                instances[part.rawValue].append(instance)
            }
        }
        for (part, batch) in renaissancePeopleBatches {
            batch.update(instances[part.rawValue], device: context.device)
        }
    }

    func submittedRenaissancePeople(_ part: RenaissancePeople.Part) -> [InstanceData] {
        guard Era.at(reviewYear) == .renaissance, buildingAtlas != nil,
              let batch = renaissancePeopleBatches.first(where: { $0.0 == part })?.1 else { return [] }
        return readInstances(batch)
    }

    private func updateMedievalPeople(time: Float) {
        var instances = Array(repeating: [InstanceData](), count: MedievalPeople.Part.allCases.count)
        for routine in medievalPeople {
            MedievalPeople.sample(routine, time: time, scene: scene) { part, model in
                instances[part.rawValue].append(InstanceData(model: model, color: SIMD4(1, 1, 1, 0),
                    material: SIMD4(9, 0, 0, 0)))
            }
        }
        for (part, batch) in medievalPeopleBatches {
            batch.update(instances[part.rawValue], device: context.device)
        }
    }

    /// Milestones, signposts, tollhouses, cairns, ford posts and cat's eyes.
    /// Slowly adapt signal green bias to the queue waiting at each junction.
    private func updateSignalQueues(_ carPositions: [SIMD2<Float>]) {
        guard !signalTemplate.isEmpty else { return }
        var updated = signalTemplate
        var index = 0
        var group = 0
        while index + 2 < updated.count {
            let p = updated[index].model.columns.3
            let centre = SIMD2<Float>(p.x, p.z)
            var queue = 0
            for car in carPositions
                where simd_distance(car, centre) < 0.020 { queue += 1 }
            let target = min(1.0, max(0.05,
                                     signalBaseBias[min(group, signalBaseBias.count - 1)]
                                     * 0.40 + Float(queue) * 0.10))
            let learned = signalLearnedBias[min(group, signalLearnedBias.count - 1)]
            let next = learned + (target - learned) * 0.02
            signalLearnedBias[group] = next
            for k in 0..<3 {
                updated[index + k].material.z = next
            }
            index += 3
            group += 1
        }
        trafficLightBatch.update(updated, device: context.device)
    }

    private func rebuildRoadProps(_ segments: [RoadBuilder.Segment],
                                  simulation: Simulation) {
        let era = simulation.era
        var props: [InstanceData] = []
        var roofs: [InstanceData] = []
        var eyes: [InstanceData] = []
        var plates: [InstanceData] = []
        var signals: [InstanceData] = []
        var townPlates: [InstanceData] = []
        var crests: [InstanceData] = []
        var signalBase: [Float] = []
        var emblems: [InstanceData] = []

        let baseWidth = Renderer.roadStyle(for: era).width
        let speeds = carPaths.filter { !$0.isCart }.map { $0.speed }
        let averageSpeed = speeds.isEmpty
            ? 0.0025
            : speeds.reduce(0, +) / Float(speeds.count)
        let wavelength = min(max(0.035 * (averageSpeed / 0.0025), 0.020), 0.060)
        let stone = era.rawValue >= Era.industrial.rawValue
            ? SIMD3<Float>(0.46, 0.45, 0.42)
            : SIMD3<Float>(0.62, 0.60, 0.55)
        let wood = SIMD3<Float>(0.32, 0.24, 0.16)
        let roofColour = SIMD3<Float>(0.34, 0.28, 0.26)
        let eyeColour = SIMD3<Float>(0.95, 0.93, 0.78)

        for segment in segments {
            let path = segment.points
            guard path.count >= 2 else { continue }
            let segmentWidth = max(baseWidth * segment.widthScale, 0.0008)
            let half = segmentWidth * 0.5

            var travelled: Float = 0
            var nextMilestone: Float = 0.030
            var nextCairn: Float = 0.034
            var nextTollhouse: Float = 0.055
            var nextEye: Float = 0.005
            var nextSignal: Float = 0.020
            var wasRiver = false

            func point(_ t: Float, _ lateral: Float) -> SIMD2<Float> {
                let a = path[min(max(Int(t), 0), path.count - 2)]
                let b = path[min(Int(t) + 1, path.count - 1)]
                let d = max(simd_distance(a, b), 1e-6)
                let dir = (b - a) / d
                let side = SIMD2(-dir.y, dir.x)
                let p = a + (b - a) * (t - floor(t))
                return p + side * lateral
            }

            for i in 0..<(path.count - 1) {
                let a = path[i], b = path[i + 1]
                let d = simd_distance(a, b)
                guard d > 1e-6 else { continue }
                let dir = (b - a) / d
                let side = SIMD2(-dir.y, dir.x)
                let heading = atan2(dir.x, dir.y)
                let river = scene.terrain.riverAt(x: a.x, z: a.y) > 0

                // Ford/bridge marker posts at the water's edge.
                if river && !wasRiver {
                    for s in [Float(-1), Float(1)] {
                        let p = a + side * (s * (half + 0.0006))
                        let g = scene.terrain.interpolatedHeight(x: p.x, z: p.y)
                        guard g > 0.004 else { continue }
                        let model = translation(SIMD3(p.x, g + 0.0009, p.y))
                            * scaleMatrix(SIMD3(0.00010, 0.00050, 0.00010))
                        props.append(InstanceData(model: model,
                                                  color: SIMD4(stone, 0)))
                    }
                }
                wasRiver = river

                // Cat's eyes and road markings era.
                if era.rawValue >= Era.modern.rawValue {
                    while nextEye <= travelled + d {
                        let t = Float(i) + (nextEye - travelled) / d
                        let p = point(t, 0)
                        let g = scene.terrain.interpolatedHeight(x: p.x, z: p.y)
                        if g > 0.004 && eyes.count < 900 {
                            let model = translation(SIMD3(p.x, g + 0.0012, p.y))
                                * scaleMatrix(SIMD3(0.00006, 0.00004, 0.00006))
                            eyes.append(InstanceData(model: model,
                                                     color: SIMD4(eyeColour, 1.6)))
                        }
                        nextEye += 0.0040
                    }
                }

                // Roman and later milestones.
                if era.rawValue >= Era.classical.rawValue {
                    while nextMilestone <= travelled + d {
                        let t = Float(i) + (nextMilestone - travelled) / d
                        let p = point(t, half + baseWidth * 0.30)
                        let g = scene.terrain.interpolatedHeight(x: p.x, z: p.y)
                        if g > 0.004 {
                            let model = translation(SIMD3(p.x, g + 0.0007, p.y))
                                * rotationY(heading)
                                * scaleMatrix(SIMD3(0.00010, 0.00032, 0.00010))
                            props.append(InstanceData(model: model,
                                                      color: SIMD4(stone, 0)))

                            // Atlas sign plate facing the road.
                            let facing = atan2(-side.x, -side.y)
                            let plateIndex: Float = era == .classical ? 0 : 1
                            let plate = translation(SIMD3(p.x - side.x * 0.00007,
                                                          g + 0.00062,
                                                          p.y - side.y * 0.00007))
                                * rotationY(facing)
                                * scaleMatrix(SIMD3(0.00028, 0.00015, 1))
                            plates.append(InstanceData(
                                model: plate,
                                color: SIMD4(SIMD3(repeating: 1), 0),
                                material: SIMD4(16, plateIndex, 0, 0)))
                        }
                        nextMilestone += 0.100
                    }
                }

                // Ridge cairns on prehistoric high ground.
                if era.rawValue <= Era.bronze.rawValue {
                    while nextCairn <= travelled + d {
                        let t = Float(i) + (nextCairn - travelled) / d
                        let p = point(t, half + 0.0005)
                        let g = scene.terrain.interpolatedHeight(x: p.x, z: p.y)
                        if g > 0.050 {
                            for s in [Float(-1), Float(1)] {
                                let q = p + side * (s * 0.0005)
                                let gq = scene.terrain.interpolatedHeight(x: q.x, z: q.y)
                                guard gq > 0.004 else { continue }
                                let model = translation(SIMD3(q.x, gq + 0.0005, q.y))
                                    * scaleMatrix(SIMD3(0.00012, 0.00030, 0.00012))
                                props.append(InstanceData(model: model,
                                                          color: SIMD4(stone * 0.92, 0)))
                            }
                        }
                        nextCairn += 0.036
                    }
                }

                // Turnpike tollhouses.
                if era == .industrial && segment.widthScale > 1.05 {
                    while nextTollhouse <= travelled + d {
                        let t = Float(i) + (nextTollhouse - travelled) / d
                        let p = point(t, half + 0.0032)
                        let g = scene.terrain.interpolatedHeight(x: p.x, z: p.y)
                        if g > 0.004 {
                            let walls = translation(SIMD3(p.x, g + 0.0008, p.y))
                                * rotationY(heading)
                                * scaleMatrix(SIMD3(0.00070, 0.00046, 0.00090))
                            props.append(InstanceData(model: walls,
                                                      color: SIMD4(SIMD3(0.70, 0.66, 0.56), 0)))
                            let roof = translation(SIMD3(p.x, g + 0.0017, p.y))
                                * rotationY(heading)
                                * scaleMatrix(SIMD3(0.00082, 0.00030, 0.00102))
                            roofs.append(InstanceData(model: roof,
                                                      color: SIMD4(roofColour, 0)))

                            // Two warm windows facing the road.
                            for offset in [Float(-0.00022), 0.00022] {
                                let wp = p - side * 0.00036 + dir * offset
                                let wg = scene.terrain.interpolatedHeight(x: wp.x, z: wp.y)
                                guard wg > 0.004 else { continue }
                                let windowModel = translation(
                                    SIMD3(wp.x, g + 0.00058, wp.y))
                                    * rotationY(heading)
                                    * scaleMatrix(SIMD3(0.00012, 0.00013, 0.00002))
                                eyes.append(InstanceData(
                                    model: windowModel,
                                    color: SIMD4(SIMD3(1.0, 0.78, 0.46), 1.6)))
                            }

                            // Toll plate above the door.
                            let tollFacing = atan2(-side.x, -side.y)
                            let tollPlate = translation(
                                SIMD3(p.x - side.x * 0.00037, g + 0.00098,
                                      p.y - side.y * 0.00037))
                                * rotationY(tollFacing)
                                * scaleMatrix(SIMD3(0.00030, 0.00010, 1))
                            plates.append(InstanceData(
                                model: tollPlate,
                                color: SIMD4(SIMD3(repeating: 1), 0),
                                material: SIMD4(16, 3, 0, 0)))
                        }
                        nextTollhouse += 0.120
                    }
                }

                if era.rawValue >= Era.modern.rawValue {
                    while nextSignal <= travelled + d {
                        let t = Float(i) + (nextSignal - travelled) / d
                        let p = point(t, half + 0.0009)
                        let g = scene.terrain.interpolatedHeight(x: p.x, z: p.y)
                        if g > 0.004 {
                            let post = translation(SIMD3(p.x, g + 0.00035, p.y))
                                * rotationY(heading)
                                * scaleMatrix(SIMD3(0.00008, 0.00070, 0.00008))
                            props.append(InstanceData(
                                model: post, color: SIMD4(SIMD3(0.22, 0.22, 0.22), 0)))
                            let lampColours: [SIMD3<Float>] = [
                                SIMD3(1.0, 0.12, 0.08),
                                SIMD3(1.0, 0.55, 0.10),
                                SIMD3(0.12, 0.90, 0.30)
                            ]
                            // Signals at the same junction share a phase, and
                            // cross-directions run half a cycle apart.
                            let qx = (p.x * 100).rounded() / 100
                            let qz = (p.y * 100).rounded() / 100
                            let raw = sin(qx * 127.1 + qz * 311.7) * 43_758.5453
                            let junctionHash = raw - floor(raw)
                            let axisOffset: Float = abs(dir.x) > abs(dir.y) ? 0 : 0.5
                            // A green wave runs along each corridor direction,
                            // its spacing derived from measured car speeds.
                            let waveRaw = (p.x * dir.x + p.y * dir.y) / wavelength
                            let wave = waveRaw - floor(waveRaw)
                            let phase = (junctionHash * 0.20 + axisOffset + wave)
                                .truncatingRemainder(dividingBy: 1.0)

                            // Longer green for busier segments, using the same
                            // vehicle density rule as the traffic system.
                            var length: Float = 0
                            for k in 1..<path.count {
                                length += simd_distance(path[k - 1], path[k])
                            }
                            let vehicleCount: Float = era.rawValue >= Era.modern.rawValue
                                ? Float(min(max(Int(length / 0.045), 1), 3))
                                : Float(min(max(Int(length / 0.090), 1), 2))
                            let maxCount: Float = era.rawValue >= Era.modern.rawValue ? 3 : 2
                            let bias = vehicleCount / maxCount

                            signalBase.append(bias)
                            for (index, colour) in lampColours.enumerated() {
                                let lamp = translation(
                                    SIMD3(p.x, g + 0.00048 + Float(index) * 0.00012, p.y))
                                    * rotationY(heading)
                                    * scaleMatrix(SIMD3(0.000075, 0.000075, 0.000075))
                                signals.append(InstanceData(
                                    model: lamp,
                                    color: SIMD4(colour, 0),
                                    material: SIMD4(15, phase, bias, 0)))
                            }
                        }
                        nextSignal += 0.035
                    }
                }

                travelled += d
            }

            // Signposts at the town ends of medieval-and-later roads.
            if era.rawValue >= Era.medieval.rawValue {
                for (p, flip) in [(path.first!, Float(1)), (path.last!, Float(-1))] {
                    let g = scene.terrain.interpolatedHeight(x: p.x, z: p.y)
                    guard g > 0.004 else { continue }
                    let prev = flip > 0 ? path[1] : path[path.count - 2]
                    let dir = simd_normalize(p - prev)
                    let side = SIMD2(-dir.y, dir.x)
                    let base = p + side * (half + 0.0008)
                    let post = translation(SIMD3(base.x, g + 0.0010, base.y))
                        * scaleMatrix(SIMD3(0.00008, 0.00048, 0.00008))
                    props.append(InstanceData(model: post, color: SIMD4(wood, 0)))
                    let arm = translation(SIMD3(base.x, g + 0.0018, base.y))
                        * rotationY(atan2(dir.x, dir.y))
                        * scaleMatrix(SIMD3(0.00032, 0.00007, 0.00008))
                    props.append(InstanceData(model: arm,
                                              color: SIMD4(SIMD3(0.62, 0.52, 0.34), 0)))

                    // Atlas plate on the post, facing the road.
                    let facing = atan2(-side.x, -side.y)
                    let plate = translation(SIMD3(base.x, g + 0.00182, base.y))
                        * rotationY(facing)
                        * scaleMatrix(SIMD3(0.00032, 0.00011, 1))
                    plates.append(InstanceData(
                        model: plate,
                        color: SIMD4(SIMD3(repeating: 1), 0),
                        material: SIMD4(16, 2, 0, 0)))
                }
            }
        }

        // One town-name gateway sign per settlement at its first road end.
        var named: Set<Int32> = []
        for segment in segments {
            let ends: [(Int32, SIMD2<Float>, Int)] = [
                (segment.from, segment.points.first!, 1),
                (segment.to, segment.points.last!, segment.points.count - 2)
            ]
            for (id, p, neighbourIndex) in ends where !named.contains(id) {
                guard let settlement = simulation.settlements.first(where: { $0.id == id }),
                      let cell = townSignCells[id] else { continue }
                let centre = SIMD2(settlement.x, settlement.z)
                if simd_distance(centre, p) > SettlementMetrics.cityRadius(settlement.population) * 2.2 {
                    continue
                }
                let neighbour = segment.points[min(max(neighbourIndex, 0),
                                                   segment.points.count - 1)]
                var dir = p - neighbour
                let len = simd_length(dir)
                guard len > 1e-6 else { continue }
                dir /= len
                let facing = atan2(-dir.x, -dir.y)
                let g = scene.terrain.interpolatedHeight(x: p.x, z: p.y)
                if g > 0.004 {
                    let seed = abs(Int(id))
                    let plateWidth = 0.00096 + Float(seed % 3) * 0.00009
                    let plateHeight = 0.00027 + Float((seed / 3) % 3) * 0.00004
                    let outward = SIMD2<Float>(sin(facing), cos(facing))

                    // Dark backing frame.
                    let frame = translation(SIMD3(p.x, g + 0.00055, p.y))
                        * rotationY(facing)
                        * scaleMatrix(SIMD3(plateWidth * 1.10,
                                            plateHeight * 1.28, 0.00002))
                    props.append(InstanceData(
                        model: frame,
                        color: SIMD4(SIMD3(0.20, 0.17, 0.13), 0)))

                    let plate = translation(
                        SIMD3(p.x + outward.x * 0.000025,
                              g + 0.00055,
                              p.y + outward.y * 0.000025))
                        * rotationY(facing)
                        * scaleMatrix(SIMD3(plateWidth, plateHeight, 1))
                    townPlates.append(InstanceData(
                        model: plate,
                        color: SIMD4(SIMD3(repeating: 1), 0),
                        material: SIMD4(17, Float(cell), 0, 0)))

                    // Per-town crest: shape and metal vary by settlement id.
                    let shapes: [SIMD2<Float>] = [SIMD2(0.00013, 0.00019),
                                                  SIMD2(0.00017, 0.00014),
                                                  SIMD2(0.00020, 0.00010)]
                    let metals: [SIMD3<Float>] = [SIMD3(0.86, 0.70, 0.32),
                                                  SIMD3(0.78, 0.80, 0.82),
                                                  SIMD3(0.74, 0.46, 0.26),
                                                  SIMD3(0.38, 0.62, 0.40)]
                    let crestSize = shapes[seed % shapes.count]
                    let crest = translation(
                        SIMD3(p.x + outward.x * 0.00003,
                              g + 0.00084,
                              p.y + outward.y * 0.00003))
                        * rotationY(facing)
                        * scaleMatrix(SIMD3(crestSize.x, crestSize.y, 1))
                    let metal = metals[(seed / 5) % metals.count]
                    crests.append(InstanceData(model: crest,
                                               color: SIMD4(metal, 0)))

                    // Era-specific emblem on the shield.
                    let emblemCentre = SIMD3(p.x + outward.x * 0.00005,
                                             g + 0.00084,
                                             p.y + outward.y * 0.00005)
                    let ink = SIMD4(metal * 0.55, 0)
                    func emblem(_ offset: SIMD3<Float>, _ size: SIMD3<Float>,
                                _ spin: Float = 0) {
                        let model = translation(emblemCentre + offset)
                            * rotationY(facing)
                            * rotationZ(spin)
                            * scaleMatrix(size)
                        emblems.append(InstanceData(model: model, color: ink))
                    }
                    let variant = abs(seed / 11)
                    switch era {
                    case .neolithic, .bronze:
                        // One to three standing stones.
                        let stones = 1 + variant % 3
                        for k in 0..<stones {
                            let offset = Float(k) - Float(stones - 1) * 0.5
                            emblem(SIMD3(offset * 0.00006, 0, 0),
                                   SIMD3(0.000030, 0.000080 + Float(k % 2) * 0.00003,
                                         0.000014))
                        }
                    case .classical, .renaissance:
                        // Laurel ring with 5–7 leaves, rotated per town.
                        let leaves = 5 + variant % 3
                        for k in 0..<leaves {
                            let a = Float(k) / Float(leaves) * 2 * Float.pi
                                + Float(variant % 5) * 0.12
                            emblem(SIMD3(cos(a) * 0.000055, sin(a) * 0.000055, 0),
                                   SIMD3(0.000022, 0.000022, 0.000012), a)
                        }
                    case .medieval:
                        // Cross with a small optional chevron.
                        let arm = 0.000070 + Float(variant % 3) * 0.000010
                        emblem(SIMD3(0, 0, 0), SIMD3(arm, 0.000022, 0.000012))
                        emblem(SIMD3(0, 0.000015, 0), SIMD3(0.000022,
                                                             0.000065 + Float(variant % 2) * 0.000010,
                                                             0.000012))
                        if variant % 2 == 1 {
                            emblem(SIMD3(0, -0.000045, 0),
                                   SIMD3(0.000050, 0.000016, 0.000012), 0.6)
                        }
                    case .industrial:
                        // Two to four gear bars.
                        let bars = 2 + variant % 3
                        for k in 0..<bars {
                            let offset = (Float(k) - Float(bars - 1) * 0.5) * 0.000045
                            emblem(SIMD3(offset, 0, 0),
                                   SIMD3(0.000018,
                                         0.000065 + Float((k + variant) % 2) * 0.000015,
                                         0.000012))
                        }
                    case .modern, .information, .future:
                        // Four-point star, or an eight-point star per town.
                        emblem(SIMD3(0, 0, 0), SIMD3(0.000090, 0.000022, 0.000012))
                        emblem(SIMD3(0, 0, 0), SIMD3(0.000022, 0.000090, 0.000012))
                        if variant % 2 == 1 {
                            emblem(SIMD3(0, 0, 0), SIMD3(0.000064, 0.000016, 0.000012), 0.785)
                            emblem(SIMD3(0, 0, 0), SIMD3(0.000016, 0.000064, 0.000012), 0.785)
                        }
                    }
                }
                named.insert(id)
            }
        }

        roadPropBatch.update(props, device: context.device)
        roadPropGableBatch.update(roofs, device: context.device)
        catEyeBatch.update(eyes, device: context.device)
        signPlateBatch.update(plates, device: context.device)
        trafficLightBatch.update(signals, device: context.device)
        townSignBatch.update(townPlates, device: context.device)
        crestBatch.update(crests, device: context.device)
        emblemBatch.update(emblems, device: context.device)
        signalTemplate = signals
        signalBaseBias = signalBase
        signalLearnedBias = signalBase
    }

    /// Places warm street lamps along the road network from the industrial era
    /// on. At night they turn the road graph into a web of light; by day they
    /// are barely-visible posts.
    private func rebuildLamps(_ segments: [RoadBuilder.Segment], era: Era) {
        // Modern approach lamps are fitted after buildings and footways.
        guard era.rawValue >= Era.industrial.rawValue, era != .modern, era != .information else {
            lampBatch.update([], device: context.device)
            return
        }

        let spacing: Float = 0.012
        let sideOffset: Float = 0.0032
        let poleHeight: Float = 0.0044
        let warm = SIMD3<Float>(1.00, 0.74, 0.38)

        var lamps: [InstanceData] = []
        lamps.reserveCapacity(512)

        for segment in segments {
            guard segment.points.count >= 2 else { continue }
            var distanceToNext = spacing * 0.5
            var sideSign: Float = 1

            for i in 0..<(segment.points.count - 1) {
                let a = segment.points[i]
                let b = segment.points[i + 1]
                let d = simd_distance(a, b)
                guard d > 1e-5 else { continue }
                let dir = (b - a) / d
                let side = SIMD2<Float>(-dir.y, dir.x)

                var travelled: Float = 0
                while travelled + distanceToNext <= d {
                    travelled += distanceToNext
                    distanceToNext = spacing

                    let p = a + dir * travelled + side * (sideOffset * sideSign)
                    sideSign = -sideSign

                    let h = scene.terrain.interpolatedHeight(x: p.x, z: p.y)
                    guard h > 0.005, !scene.terrain.isWater(x: p.x, z: p.y) else { continue }

                    let model = translation(SIMD3(p.x, h + poleHeight * 0.5, p.y))
                        * scaleMatrix(SIMD3(0.0018, poleHeight, 0.0018))
                    lamps.append(InstanceData(model: model, color: SIMD4(warm, 2.0)))
                }
                distanceToNext -= (d - travelled)
            }
        }

        lampBatch.update(lamps, device: context.device)
    }

    /// Cars run along the road graph from the modern era on; a handful of
    /// boats circle the island from the classical era on. Paths are static and
    /// only the positions change, so the CPU work is a few hundred instances.
    private func rebuildTraffic(_ segments: [RoadBuilder.Segment], era: Era) {
        carPaths.removeAll(keepingCapacity: true)
        boatPaths.removeAll(keepingCapacity: true)

        modernTraffic = ModernTraffic()
        if era.rawValue > Era.modern.rawValue || ModernReference.applies(seed: reviewSeed, year: reviewYear) {
            var candidates: [(SIMD2<Float>, SIMD2<Float>, Float, RoadBridge.DrivePath?)] = []
            for (segmentID, segment) in segments.enumerated() {
                guard segment.points.count >= 2,
                      let first = segment.points.first,
                      let last = segment.points.last else { continue }
                var length: Float = 0
                for i in 1..<segment.points.count {
                    length += simd_distance(segment.points[i - 1], segment.points[i])
                }
                guard length > 0.02 else { continue }
                let count = min(max(Int(length / 0.045), 1), 3)
                for _ in 0..<count {
                    let route = scene.bridgeDrivePaths[segmentID]
                    candidates.append((first, last, route?.length ?? length, route))
                }
            }

            let stride = max(candidates.count / 90, 1)
            let palette: [SIMD3<Float>] = [
                SIMD3(0.78, 0.78, 0.80),
                SIMD3(0.20, 0.22, 0.26),
                SIMD3(0.55, 0.12, 0.10),
                SIMD3(0.20, 0.30, 0.45),
                SIMD3(0.62, 0.54, 0.30)
            ]
            for (i, candidate) in candidates.enumerated() where i % stride == 0 {
                carPaths.append(CarPath(start: candidate.0,
                                        end: candidate.1,
                                        length: candidate.2,
                                        speed: 0.0020 + Float(i % 5) * 0.0004,
                                        phase: Float((i * 37) % 100) / 100,
                                        colour: palette[i % palette.count],
                                        isCart: false,
                                        bridgeRoute: candidate.3))
            }
        } else if era == .bronze || era == .industrial {
            var candidates: [(SIMD2<Float>, SIMD2<Float>, Float, RoadBridge.DrivePath?)] = []
            for (segmentID, segment) in segments.enumerated() {
                guard segment.points.count >= 2,
                      let first = segment.points.first,
                      let last = segment.points.last else { continue }
                var length: Float = 0
                for i in 1..<segment.points.count {
                    length += simd_distance(segment.points[i - 1], segment.points[i])
                }
                guard length > 0.03 else { continue }
                let count = min(max(Int(length / 0.09), 1), 2)
                for _ in 0..<count {
                    let route = scene.bridgeDrivePaths[segmentID]
                    candidates.append((first, last, route?.length ?? length, route))
                }
            }

            let stride = max(candidates.count / 34, 1)
            let brown = SIMD3<Float>(0.42, 0.31, 0.20)
            for (i, candidate) in candidates.enumerated() where i % stride == 0 {
                carPaths.append(CarPath(start: candidate.0,
                                        end: candidate.1,
                                        length: candidate.2,
                                        speed: 0.0011 + Float(i % 4) * 0.0002,
                                        phase: Float((i * 53) % 100) / 100,
                                        colour: brown,
                                        isCart: true,
                                        bridgeRoute: candidate.3))
            }
        }

        if era.rawValue >= Era.classical.rawValue && era != .renaissance {
            for i in 0..<8 {
                boatPaths.append(BoatPath(radius: 1.00 + Float(i) * 0.042,
                                          speed: 0.010 + Float(i) * 0.002,
                                          phase: Float(i) * 0.785))
            }
        }
    }

    private func updateModernMotors(time: Float) {
        let vehicles = modernTraffic.sample(time: time)
        var motors: [ModernVehicle: [InstanceData]] = [:]
        var lights: [InstanceData] = []
        modernSpray.removeAll(keepingCapacity: true)
        for (kind, pose) in vehicles {
            let model = pose.model
            motors[kind, default: []].append(InstanceData(model: model, color: SIMD4(1, 1, 1, 0),
                                                         material: SIMD4(9, 0, 0, 0)))
            // Local dimensions in metres, matching the authored lamp housings.
            let front: Float = kind == .minibus ? 2.67 : kind == .estate ? 2.29 : (kind == .lorry ? 2.56 : 2.09)
            for sign: Float in [-1, 1] {
                let lamp = model * translation(SIMD3(sign * (kind == .lorry ? 0.745 : 0.65), 0.675, front))
                    * scaleMatrix(SIMD3(0.25, 0.16, 0.048))
                lights.append(InstanceData(model: lamp, color: SIMD4(1, 0.91, 0.74, 2)))
                if weatherIntensity > 0.14 && !(kind == .minibus && modernTraffic.stops.contains(where: {
                    modernTraffic.lanes[$0.lane].poses[$0.arrival].centre == pose.centre
                })) {
                    let mist = model * translation(SIMD3(sign * kind.axles.x, 0.23, -kind.axles.y - 0.45))
                        * scaleMatrix(SIMD3(0.42, 0.3, 0.72))
                    modernSpray.append(InstanceData(model: mist, color: SIMD4(0.74, 0.77, 0.8, weatherIntensity * 0.15)))
                }
            }
        }
        busFurniture.update(modernTraffic.furniture(time: time), device: context.device)
        motorLights.update(lights, device: context.device)
        for (kind, batch) in motorBatches {
            batch.update(motors[kind, default: []], device: context.device)
        }
        // A reserved approach clears its signals. Derive the colour from
        // this frame alone so scrubbing never depends on a previous queue.
        var signals = signalTemplate
        for i in stride(from: 0, to: signals.count, by: 3) {
            let pole = NeolithicPeople.xz(signals[i].model.columns.3)
            var slot = 0
            for (_, pose) in vehicles {
                let delta = (pole - SIMD2(pose.centre.x, pose.centre.z)) * RiverGraph.metresPerUnit
                guard simd_length_squared(delta) < 12 * 12 else { continue }
                let forward = simd_normalize(NeolithicPeople.xz(pose.model.columns.2))
                guard abs(simd_dot(delta, SIMD2(forward.y, -forward.x))) < 4 else { continue }
                let ahead = simd_dot(delta, forward)
                if ahead >= -3 { slot = 2; break }
                if ahead > -6 { slot = 1 }
            }
            for k in 0..<3 {
                signals[i + k].material = .zero
                if k != slot { signals[i + k].color *= 0.14 }
                signals[i + k].color.w = k == slot ? 2 : 0
            }
        }
        trafficLightBatch.update(signals, device: context.device)
    }

    private func updateTraffic(time: Float, camera: Camera, sunElevation: Float) {
        var cars: [InstanceData] = []
        var carts: [InstanceData] = []
        var spray: [InstanceData] = []
        var carPositions: [SIMD2<Float>] = []
        cars.reserveCapacity(carPaths.count * 2)
        carPositions.reserveCapacity(carPaths.count)
        spray.reserveCapacity(carPaths.count * 2)

        for path in carPaths {
            let period = max(path.length / max(path.speed, 1e-5), 1)
            let raw = path.phase + time / period
            let v = raw - floor(raw)
            let outbound = v < 0.5
            let u = outbound ? v * 2 : (1 - v) * 2

            let p: SIMD2<Float>, h: Float, dir: SIMD2<Float>
            if let route = path.bridgeRoute {
                let pose = route.pose(progress: u, forward: outbound)
                p = SIMD2(pose.position.x, pose.position.z)
                h = pose.position.y
                dir = pose.direction
            } else {
                let heading = simd_normalize(path.end - path.start)
                dir = outbound ? heading : -heading
                let side = SIMD2<Float>(-dir.y, dir.x) * 0.0014
                p = path.start + (path.end - path.start) * u + side
                h = scene.terrain.interpolatedHeight(x: p.x, z: p.y)
                guard h > 0.006, !scene.terrain.isWater(x: p.x, z: p.y) else { continue }
            }

            let angle = atan2(dir.x, dir.y)

            if path.isCart {
                let scale: Float = 0.0020
                let body = translation(SIMD3(p.x, h, p.y))
                    * rotationY(angle)
                    * scaleMatrix(SIMD3(repeating: scale))
                carts.append(InstanceData(model: body,
                                          color: SIMD4(SIMD3(repeating: 1), 0)))
            } else {
                let scale: Float = 0.0024
                let body = translation(SIMD3(p.x, h, p.y))
                    * rotationY(angle)
                    * scaleMatrix(SIMD3(repeating: scale))
                cars.append(InstanceData(model: body, color: SIMD4(path.colour, 0)))
                carPositions.append(p)

                let front = p + dir * 0.0012
                let light = translation(SIMD3(front.x, h + 0.0006, front.y))
                    * scaleMatrix(SIMD3(repeating: 0.0008))
                cars.append(InstanceData(model: light, color: SIMD4(SIMD3(1.0, 0.9, 0.7), 2.0)))

                // Wet-road spray behind the car, scaled by the local
                // puddle-prone ground rather than a global rain switch.
                let slope = scene.terrain.slopeAt(x: p.x, z: p.y)
                let waterDistance = scene.terrain.waterDistanceAt(x: p.x, z: p.y)
                let flat = 1.0 - smoothstep(0.06, 0.30, slope)
                let low = 1.0 - smoothstep(0.006, 0.040, h)
                let nearWater = 1.0 - min(waterDistance / 12.0, 1.0)
                let localWet = weatherIntensity
                    * (0.20 + 0.45 * flat + 0.20 * low + 0.15 * nearWater)
                if localWet > 0.14 {
                    let wobble = sin(time * 4.0 + p.x * 73.0 + p.y * 51.0)
                    // Inherit the puddle ripple phase at this point.
                    let ripple = sin((p.x * 70.0 + p.y * 55.0) - time * 3.2)
                    let back = p - dir * 0.0013
                    for k in 0..<2 {
                        let spread = SIMD2(-dir.y, dir.x)
                            * (0.00034 * (k == 0 ? -1 : 1) * (0.7 + wobble * 0.2)
                               + ripple * 0.00006)
                        let q = back + spread + dir * (0.00022 * Float(k))
                        let hh = path.bridgeRoute == nil ? scene.terrain.interpolatedHeight(x: q.x, z: q.y) : h
                        guard hh > 0.004 else { continue }
                        let size = (0.00052 + 0.00016 * abs(wobble))
                            * (1.0 + 0.15 * ripple)
                        let mist = translation(SIMD3(q.x,
                                                     hh + 0.00030 + ripple * 0.00005,
                                                     q.y))
                            * scaleMatrix(SIMD3(size, size * 0.55, size))
                        spray.append(InstanceData(
                            model: mist,
                            color: SIMD4(SIMD3(0.74, 0.77, 0.80),
                                         0.03 + 0.14 * localWet
                                         + 0.025 * abs(wobble)
                                         + 0.02 * abs(ripple))))
                    }
                }
            }
        }
        let era = Era.at(reviewYear)
        if [.classical, .medieval, .renaissance].contains(era) {
            let body = tradeCart(for: era)?.pose(at: time).map {
                InstanceData(model: $0, color: SIMD4(1, 1, 1, 0))
            }
            classicalCartBatch?.update(body.map { [$0] } ?? [], device: context.device)
        }
        carBatch.update(cars, device: context.device)
        cartBatch.update(carts, device: context.device)
        if era == .modern { spray += modernSpray }
        sprayBatch.update(spray, device: context.device)
        if era != .modern { updateSignalQueues(carPositions) }

        var hulls: [InstanceData] = []
        var sails: [InstanceData] = []
        for boat in boatPaths {
            let angle = boat.phase + time * boat.speed
            let p = SIMD2<Float>(cos(angle) * boat.radius, sin(angle) * boat.radius)
            let dir = SIMD2<Float>(-sin(angle), cos(angle))
            let heading = atan2(dir.x, dir.y)
            let water = RiverGraph.seaLevel
            let scale: Float = 0.0062
            let model = translation(SIMD3(p.x, water - 0.0004, p.y))
                * rotationY(heading)
                * scaleMatrix(SIMD3(repeating: scale))
            hulls.append(InstanceData(model: model,
                                      color: SIMD4(SIMD3(repeating: 1), 0)))
            sails.append(InstanceData(model: model,
                                      color: SIMD4(SIMD3(repeating: 1), 0)))
        }
        if era == .renaissance, let boat = renaissanceTraffic.boat {
            let instance = InstanceData(model: boat.model(at: time), color: SIMD4(1, 1, 1, 0))
            hulls.append(instance)
            sails.append(instance)
        }
        if let modernPort {
            let sample = modernPort.sample(time)
            coasterBatch?.update([sample.hull], device: context.device)
            portBatch.update(sample.parts, device: context.device)
        } else if let ferry {
            let sample = ferry.sample(time)
            ferryBatch?.update([sample.hull], device: context.device)
            portBatch.update(sample.parts, device: context.device)
        } else if portBatch.count > 0 {
            coasterBatch?.update([], device: context.device)
            portBatch.update([], device: context.device)
        }
        if let energy { powerBatch.update(energy.instances(time), device:context.device) }
        if let airport {
            let parts = era == .information ? airport.informationInstances(time: time) : airport.instances(time: time)
            airBatch.update(parts, device: context.device)
        } else if airBatch.count > 0 {
            airBatch.update([], device: context.device)
        }
        if let factory {
            factoryWheels?.update(factory.wheels(time: time), device: context.device)
            factoryBatch.update(factory.instances(time: time), device: context.device)
        } else if factoryBatch.count > 0 {
            factoryWheels?.update([], device: context.device)
            factoryBatch.update([], device: context.device)
        }
        boatHullBatch.update(hulls, device: context.device)
        boatSailBatch.update(sails, device: context.device)

        var train: [InstanceData] = []
        if let modernRail {
            let sample = modernRail.sample(time)
            train = sample.body
            for (part, batch) in freightBatches where part == .axle {
                batch.update(sample.axles, device: context.device)
            }
        } else if let freight {
            let poses = freight.poses(at: time)
            for (part, batch) in freightBatches {
                batch.update(poses[part, default: []], device: context.device)
            }
        } else if industrialRail == nil, railLength > 0.08, railPoints.count >= 2 { // legacy world units
            let speed: Float = 0.0045
            let carLength: Float = 0.0060
            let gap: Float = 0.0012
            let run = railLength
            let cycle = run * 2
            let raw = time * speed
            let wrapped = raw - floor(raw / cycle) * cycle
            let returning = wrapped >= run
            let head = returning ? cycle - wrapped : wrapped

            for i in 0..<4 {
                let distance = returning
                    ? head + Float(i) * (carLength + gap)
                    : head - Float(i) * (carLength + gap)
                guard distance >= 0, distance <= railLength else { break }

                let (p, baseDir) = sampleRail(distance)
                let dir = returning ? -baseDir : baseDir
                let h = scene.terrain.interpolatedHeight(x: p.x, z: p.y)
                let base = h + 0.0019 // legacy world units
                let angle = atan2(dir.x, dir.y)
                let isLoco = i == 0
                let bodyColour = isLoco ? SIMD3<Float>(0.15, 0.19, 0.17)
                                        : SIMD3<Float>(0.38, 0.22, 0.18)

                let body = translation(SIMD3(p.x, base, p.y))
                    * rotationY(angle)
                    * scaleMatrix(SIMD3(0.0022, 0.0017, carLength))
                train.append(InstanceData(model: body, color: SIMD4(bodyColour, 0)))

                if isLoco {
                    let lightPos = p + dir * (carLength * 0.46)
                    let light = translation(SIMD3(lightPos.x, base + 0.0005, lightPos.y))
                        * scaleMatrix(SIMD3(0.0008, 0.0006, 0.0008))
                    train.append(InstanceData(model: light,
                                              color: SIMD4(SIMD3(1.0, 0.92, 0.75), 2.0)))
                }
            }
        }
        trainBatch.update(train, device: context.device)

        var puffs: [InstanceData] = []
        puffs.reserveCapacity(smokeEmitters.count * 3)
        for (index, base) in smokeEmitters.enumerated() {
            if simd_distance(base, camera.eye) < 0.08 { continue }
            let phaseOffset = Float((index * 37) % 100) / 100
            for k in 0..<6 {
                let raw = time * 0.10 + phaseOffset + Float(k) / 6
                let phase = raw - floor(raw)
                let y = base.y + phase * 0.024
                let drift = phase * 0.010
                let scale = 0.0012 + phase * 0.0046
                let alpha = (1 - phase) * 0.22
                let model = translation(SIMD3(base.x + drift, y, base.z + drift * 0.4))
                    * scaleMatrix(SIMD3(scale, scale, scale))
                puffs.append(InstanceData(model: model,
                                          color: SIMD4(SIMD3(0.68, 0.68, 0.69), alpha)))
            }
        }
        // Industrial stack sockets and plume dimensions in metres. Reconstruct
        // each emission at its own timestamp so scrubbing leaves no stale trail.
        let industrialStart = puffs.count
        func plume(steam: Bool, offset: Float, source: (Float) -> SIMD3<Float>) {
            let lifetime: Float = steam ? 1.6 : 5
            let rain = min(1, max(0, weatherIntensity))
            let tint: SIMD3<Float> = steam ? SIMD3(0.92, 0.93, 0.94) : SIMD3(0.39, 0.37, 0.35)
            for i in 0..<16 {
                let cycle = time / lifetime + offset + Float(i) / 16
                let phase = cycle - floor(cycle)
                let age = lifetime * phase
                let rise = age * (1.65 - 0.55 * rain)
                let drift = age * phase * (1 + rain)
                let centre = source(time - age) + SIMD3(drift, rise, drift * 0.4) / RiverGraph.metresPerUnit
                let radius = (steam ? Float(0.22) : 0.4) + age * 0.38
                if simd_distance(camera.eye, centre) * RiverGraph.metresPerUnit < radius * 2 { continue }
                // The shared smoke sphere has unit diameter.
                let model = translation(centre) * scaleMatrix(SIMD3(repeating: 2 * radius / RiverGraph.metresPerUnit))
                let opacity = min(1, phase * 12) * (1 - phase) * (1 - rain * 0.45)
                puffs.append(InstanceData(model: model, color: SIMD4(tint, opacity * (steam ? 0.23 : 0.17))))
            }
        }
        for work in industrialWorks {
            let mill = work.kind == .mill
            let socket: SIMD4<Float> = mill ? SIMD4(-3.68, 5.585, -0.65, 1) : SIMD4(2.85, 8.458, -2.27, 1)
            let top = NeolithicPeople.xyz(work.instance.model * socket)
            plume(steam: false, offset: mill ? 0 : 0.37) { _ in top }
        }
        if let freight {
            plume(steam: true, offset: 0.21) { freight.funnel(at: $0) }
        }
        industrialPuffRange = industrialStart..<puffs.count
        let bathSteam = ClassicalBaths.steam(classicalBaths, eye: camera.eye, time: time,
                                             sun: sunElevation, rain: weatherIntensity)
        submittedBathPuffCount = bathSteam.count
        puffs += bathSteam
        let hearthSmoke = HearthEffects.smoke(hearthSources, eye: camera.eye, time: time, rain: weatherIntensity)
        submittedHearthPuffCount = hearthSmoke.count
        puffs.append(contentsOf: hearthSmoke)
        smokeBatch.update(puffs, device: context.device)

        let clothing: [SIMD3<Float>] = [
            SIMD3(0.55, 0.20, 0.16), SIMD3(0.20, 0.30, 0.48), SIMD3(0.30, 0.40, 0.22),
            SIMD3(0.60, 0.52, 0.38), SIMD3(0.75, 0.72, 0.64), SIMD3(0.42, 0.26, 0.36),
            SIMD3(0.62, 0.50, 0.18), SIMD3(0.22, 0.40, 0.40), SIMD3(0.38, 0.33, 0.30)
        ]
        var people: [InstanceData] = []
        var heads: [InstanceData] = []
        var brims: [InstanceData] = []
        var legs: [InstanceData] = []
        var arms: [InstanceData] = []
        var carried: [InstanceData] = []
        let currentEra = Era.at(reviewYear)
        if currentEra == .modern, let modernFarm {
            let (boxes,rounds) = modernFarm.instances(time)
            farmBoxes.update(boxes,device:context.device)
            farmRounds?.update(rounds,device:context.device)
        } else if farmBoxes.count > 0 {
            farmBoxes.update([],device:context.device)
            farmRounds?.update([],device:context.device)
        }
        if currentEra == .modern {
            var figures: [InstanceData] = []
            figures.reserveCapacity(modernWalkers.count * 26)
            for route in modernWalkers {
                ModernPeople.sample(route, time: time, scene: scene, into: &figures)
            }
            modernWalkerBatch.update(figures, device: context.device)
            var leisure = cycleLoop.map { ModernLeisure.cycling($0,time:time) } ?? []
            for (i,seat) in modernLayout.benches.prefix(12).enumerated() {
                leisure += ModernLeisure.reader(seat,time:time+Float(i),scene:scene)
            }
            leisureBatch.update(leisure,device:context.device)
        } else if modernWalkerBatch.count > 0 || leisureBatch.count > 0 {
            leisureBatch.update([],device:context.device)
            modernWalkerBatch.update([], device: context.device)
        }
        let contemporary = currentEra == .information && informationReference == nil
        if contemporary || gardenLifeBatch.count > 0 {
            let parts = contemporary ? gardenLife.flatMap { $0.instances(time,scene:scene) } : []
            gardenLifeBatch.update(parts,device:context.device)
        }
        if contemporary {
            var figures = [InstanceData]()
            figures.reserveCapacity(informationWalkers.count * 36)
            for route in informationWalkers {
                ModernPeople.sample(route, time: time, scene: scene, information: true, into: &figures)
            }
            informationWalkerBatch.update(figures, device: context.device)
        } else if informationWalkerBatch.count > 0 {
            informationWalkerBatch.update([], device: context.device)
        }
        for (si, settlement) in livingSettlements.enumerated() where currentEra != .neolithic && currentEra != .modern && !contemporary {
            let fallbackRadius = CityBuilder.cityRadius(settlement.population)
            let grid = si < streetGrids.count
                ? streetGrids[si]
                : CityBuilder.StreetGrid(x: settlement.x, z: settlement.z, angle: 0,
                                         cell: max(fallbackRadius * 0.5, 0.008),
                                         radius: fallbackRadius)
            let dir = SIMD2<Float>(cos(grid.angle), sin(grid.angle))
            let perp = SIMD2<Float>(-sin(grid.angle), cos(grid.angle))
            let half = max(Int(ceil(grid.radius / max(grid.cell, 0.0001))), 2)
            let lanes: Float = 3
            let isBronze = currentEra == .bronze
            let paths = bronzeAmbientWalks[settlement.id] ?? []
            let pedestrianCount = isBronze ? min(paths.count, 8) : 16

            for k in 0..<pedestrianCount {
                let h = hash01(si * 37 + k * 11 + 7)
                let h2 = hash01(si * 19 + k * 23 + 101)
                let h3 = hash01(si * 31 + k * 13 + 313)

                let position: SIMD2<Float>
                let facing: Float
                if isBronze {
                    let walk = paths[k * paths.count / pedestrianCount]
                    let delta = walk.b - walk.a
                    let speed = (0.75 + h2 * 0.40) / RiverGraph.metresPerUnit
                    let phase = (time * speed / simd_length(delta) + h3)
                        .truncatingRemainder(dividingBy: 2)
                    let direction = phase <= 1 ? delta : -delta
                    position = walk.a + delta * (phase <= 1 ? phase : 2 - phase)
                    facing = atan2(direction.x, direction.y)
                } else {
                    let lineIndex = Int(h3 * Float(half * 2 + 1)) - half
                    let offset = Float(lineIndex) * grid.cell
                    let axis = h < 0.5 ? 0 : 1
                    let run = sqrt(max(grid.radius * grid.radius - offset * offset, 0)) * 0.85
                    let span = max(run, grid.cell)
                    let lane = Float(k) - floor(Float(k) / lanes) * lanes - (lanes - 1) * 0.5
                    let lateral = lane * grid.cell * 0.22
                    if !classicalHomeClearance.isEmpty {
                        let alongAxis = axis == 0 ? dir : perp
                        let crossAxis = axis == 0 ? perp : dir
                        let middle = SIMD2(grid.x, grid.z) + crossAxis * (offset + lateral)
                        // The legacy return leg reaches -2 × span. Reserve
                        // the full lane without changing the pedestrian motion.
                        let walk = BronzeLayout.Walk(a: middle - alongAxis * (2 * span),
                                                     b: middle + alongAxis * span)
                        if classicalHomeClearance.intersectsFootprint(walk.outline) { continue }
                    }
                    let speed = 0.010 + h2 * 0.014
                    let t = (time * speed / span + h3).truncatingRemainder(dividingBy: 2)
                    let travelling = t <= 1
                    let along = (travelling ? t * 2 - 1 : 2 - t * 2) * span
                    let lx = axis == 0 ? along : offset + lateral
                    let lz = axis == 0 ? offset + lateral : along
                    position = SIMD2(grid.x + dir.x * lx + perp.x * lz,
                                     grid.z + dir.y * lx + perp.y * lz)
                    let walkAngle = axis == 0 ? grid.angle : grid.angle + Float.pi / 2
                    facing = walkAngle + (travelling ? 0 : Float.pi)
                }
                let x = position.x, z = position.y
                guard neolithicReferenceStage?.containsStagedYard(position) != true,
                      informationReference?.contains(position) != true else { continue }
                let compactPeople = isBronze || informationReference != nil
                let ground = compactPeople
                    ? scene.activityStreets.height(at: position) ?? scene.renderedTerrainHeight(at: position)
                    : scene.terrain.interpolatedHeight(x: x, z: z)
                guard ground > (isBronze ? 0.35 / RiverGraph.metresPerUnit : 0.006),
                      !scene.terrain.isWater(x: x, z: z),
                      scene.riverField.waterLevel(at: position) == nil else { continue }

                let bob = abs(sin(time * 9 + h2 * 6)) * ((compactPeople ? 0.05 : 0.30) / RiverGraph.metresPerUnit)
                let child = h3 < 0.15
                let adultScale: Float = (compactPeople ? 1.75 : 4.4) / RiverGraph.metresPerUnit
                let scale = adultScale * (0.92 + h * 0.16) * (child ? 0.72 : 1.0)
                let coat = clothing[(si * 3 + k) % clothing.count]

                let base = SIMD3<Float>(x, ground + bob, z)
                let body = translation(base)
                    * rotationY(facing)
                    * scaleMatrix(SIMD3(repeating: scale))
                people.append(InstanceData(model: body, color: SIMD4(coat, 0)))
                if h2 > 0.58 {
                    brims.append(InstanceData(model: body, color: SIMD4(SIMD3(repeating: 1), 0)))
                } else {
                    heads.append(InstanceData(model: body, color: SIMD4(SIMD3(repeating: 1), 0)))
                }

                let c = cos(facing), sn = sin(facing)
                func localPoint(_ lx: Float, _ ly: Float, _ lz: Float) -> SIMD3<Float> {
                    SIMD3(base.x + (lx * c + lz * sn) * scale,
                          base.y + ly * scale,
                          base.z + (-lx * sn + lz * c) * scale)
                }

                let stride = sin(time * 7.0 + h2 * 6.283)
                for (side, swingSign) in [(Float(-1), Float(1)), (Float(1), Float(-1))] {
                    let hip = localPoint(side * 0.085, 0.49, 0)
                    let model = translation(hip)
                        * rotationY(facing)
                        * rotationX(stride * 0.55 * swingSign)
                        * scaleMatrix(SIMD3(repeating: scale))
                    legs.append(InstanceData(model: model, color: SIMD4(coat * 0.45, 0)))
                }
                for (side, swingSign) in [(Float(-1), Float(-1)), (Float(1), Float(1))] {
                    let shoulder = localPoint(side * 0.205, 0.845, 0)
                    let model = translation(shoulder)
                        * rotationY(facing)
                        * rotationX(stride * 0.42 * swingSign)
                        * scaleMatrix(SIMD3(repeating: scale))
                    arms.append(InstanceData(model: model, color: SIMD4(coat, 0)))
                }

                if h3 > 0.72 {
                    let hand = localPoint(0.21, 0.50, 0.04)
                    let basket = translation(hand)
                        * rotationY(facing)
                        * scaleMatrix(SIMD3(scale * 0.30, scale * 0.22, scale * 0.24))
                    carried.append(InstanceData(
                        model: basket,
                        color: SIMD4(SIMD3(0.52, 0.40, 0.24), 0)))
                } else if h2 > 0.78 {
                    // A walking staff planted in the hand.
                    let hand = localPoint(0.21, 0.52, 0.02)
                    let shaft = translation(SIMD3(hand.x, (base.y + hand.y) * 0.5, hand.z))
                        * scaleMatrix(SIMD3(scale * 0.07, hand.y - base.y, scale * 0.07))
                    carried.append(InstanceData(
                        model: shaft,
                        color: SIMD4(SIMD3(0.36, 0.26, 0.16), 0)))
                }
            }
        }
        for activity in townActivities where currentEra != .modern && !contemporary {
            let pose = activity.sample(time: time)
            let p = pose.position
            guard neolithicReferenceStage?.containsStagedYard(p) != true else { continue }
            let ground = max(scene.renderedTerrainHeight(at: p), scene.activityStreets.height(at: p) ?? 0)
            let metres = TownActivity.metres
            let isNeolithic = Era.at(reviewYear) == .neolithic
            let scale: Float = (isNeolithic ? 1.45 : (informationReference != nil ? 1.75 : 4.4)) / metres
            let coat = activity.kind.coat
            let bob = abs(pose.stride) * ((isNeolithic || informationReference != nil ? 0.07 : 0.23) / metres)
            let base = translation(SIMD3(p.x, ground + bob, p.y)) * rotationY(pose.facing)
            let lean = activity.kind == .fieldwork ? 0.18 * pose.reach : 0
            let model = base * scaleMatrix(SIMD3(repeating: scale)) * rotationX(lean)
            let cratePitch = -0.89 + pose.reach * 0.55
            people.append(InstanceData(model: model, color: SIMD4(coat, 0)))
            let head = InstanceData(model: model, color: SIMD4(SIMD3(repeating: 1), 0))
            if isNeolithic { heads.append(head) } else { brims.append(head) }

            for side in [Float(-1), 1] {
                let leg = model * translation(SIMD3(side * 0.085, 0.49, 0))
                    * rotationX(side * pose.stride * 0.50)
                legs.append(InstanceData(model: leg, color: SIMD4(coat * 0.45, 0)))

                let swing = side * pose.stride * 0.42
                let handPitch: Float
                switch activity.kind {
                case .fieldwork: handPitch = side > 0 ? -0.15 - pose.reach * 0.65 : swing
                case .market: handPitch = side > 0 ? -0.35 - pose.reach * 1.05 : swing
                case .freight: handPitch = cratePitch
                }
                let arm = model * translation(SIMD3(side * 0.205, 0.845, 0))
                    * rotationX(handPitch)
                arms.append(InstanceData(model: arm, color: SIMD4(coat, 0)))

                if side > 0, activity.kind != .freight {
                    let hand = arm * translation(SIMD3(0, -0.41, 0))
                    if activity.kind == .fieldwork {
                        let handle = hand * rotationX(-handPitch + 0.10 - pose.reach * 0.70)
                        carried.append(InstanceData(
                            model: handle * translation(SIMD3(0, -0.16, 0))
                                * scaleMatrix(SIMD3(0.045, 0.49, 0.045)),
                            color: SIMD4(0.48, 0.33, 0.20, 0)))
                        carried.append(InstanceData(
                            model: handle * translation(SIMD3(0, -0.39, 0.03))
                                * scaleMatrix(SIMD3(0.23, 0.055, 0.125)),
                            color: SIMD4(0.34, 0.36, 0.38, 0)))
                    } else {
                        carried.append(InstanceData(
                            model: hand * rotationX(-handPitch)
                                * scaleMatrix(SIMD3(0.31, 0.22, 0.28)),
                            color: SIMD4(0.66, 0.47, 0.25, 0)))
                    }
                }
            }
            if activity.kind == .freight {
                let hand = rotationX(cratePitch) * SIMD4<Float>(0, -0.41, 0, 1)
                let load = model * translation(SIMD3(0, 0.845 + hand.y, hand.z + 0.12))
                carried.append(InstanceData(
                    model: load * scaleMatrix(SIMD3(0.53, 0.31, 0.33)),
                    color: SIMD4(0.54, 0.37, 0.22, 0)))
                for side in [Float(-1), 1] {
                    carried.append(InstanceData(
                        model: load * translation(SIMD3(side * 0.18, 0, 0))
                            * scaleMatrix(SIMD3(0.037, 0.32, 0.34)),
                        color: SIMD4(0.23, 0.25, 0.26, 0)))
                }
            }
        }

        carryBatch.update(carried, device: context.device)
        personBatch.update(people, device: context.device)
        personHeadBatch.update(heads, device: context.device)
        personHeadBrimBatch.update(brims, device: context.device)
        personLegBatch.update(legs, device: context.device)
        personArmBatch.update(arms, device: context.device)

        if era.rawValue <= Era.renaissance.rawValue {
            let placements: [NeolithicLivestock.Placement]
            switch era {
            case .neolithic: placements = neolithicHerds.flatMap { $0.placements(at: time, in: scene) }
            case .bronze: placements = bronzeHerds.flatMap { $0.placements(at: time, in: scene) }
            case .renaissance:
                placements = renaissanceHerds.map { $0.placement(at: time, in: scene) }
                    + (renaissanceTraffic.cart?.ox(at: time).map { [$0] } ?? [])
            default:
                let traffic = era == .medieval ? medievalTraffic : classicalTraffic
                let pasture = traffic.herds.map { $0.placement(at: time, in: scene) }
                let ox = traffic.cart?.ox(at: time)
                placements = pasture + (ox.map { [$0] } ?? [])
            }
            let byPose = Dictionary(grouping: placements, by: { $0.pose.index })
            for (pose, batch) in livestockBatches {
                batch.update(byPose[pose.index, default: []].map(\.instance), device: context.device)
            }
            animalBatch.update([], device: context.device)
        } else {
            var animals: [InstanceData] = []
            for (si, settlement) in livingSettlements.enumerated() {
                let base = max(CityBuilder.cityRadius(settlement.population) * 1.65 + 0.012, 0.028)
                for k in 0..<5 {
                    let h = hash01(si * 53 + k * 17 + 500)
                    let h2 = hash01(si * 29 + k * 7 + 900)
                    let angle = h * 2 * Float.pi + time * 0.00005
                    let radius = base * (0.8 + 0.5 * h2)
                    let x = settlement.x + cos(angle) * radius
                    let z = settlement.z + sin(angle) * radius
                    let position = SIMD2(x, z)
                    guard neolithicReferenceStage?.containsStagedYard(position) != true,
                          informationReference?.contains(position) != true else { continue }
                    let ground = scene.terrain.interpolatedHeight(x: x, z: z)
                    guard ground > 0.006, !scene.terrain.isWater(x: x, z: z),
                          scene.riverField.waterLevel(at: position) == nil
                    else { continue }

                    let scale: Float = 0.0034
                    let model = translation(SIMD3(x, ground, z))
                        * rotationY(angle + .pi / 2)
                        * scaleMatrix(SIMD3(scale, scale, scale))
                    if let observatory, RiverPlacement.rectanglesOverlap(observatory.outline,
                        RiverPlacement.transformed(ModernAirport.animalBounds, by:model)) { continue }
                    if let tower = waterTower, RiverPlacement.rectanglesOverlap(
                        RiverPlacement.transformed(ModernAirport.animalBounds,by:model),tower.outline) { continue }
                    if let farm = modernFarm, RiverPlacement.rectanglesOverlap(
                        RiverPlacement.transformed(ModernAirport.animalBounds,by:model),farm.outline) { continue }
                    if contemporary {
                        let animal = RiverPlacement.transformed(ModernAirport.animalBounds,by:model)
                        if gardenExclusion.intersectsFootprint(animal) { continue }
                    }
                    if let loop = cycleLoop, RiverPlacement.rectanglesOverlap(
                        RiverPlacement.transformed(ModernAirport.animalBounds,by:model),loop.outline) { continue }
                    if services.contains(where: { $0.excludes(model) }) { continue }
                    if facilities.contains(where: { RiverPlacement.rectanglesOverlap($0.plot,
                        RiverPlacement.transformed(ModernAirport.animalBounds, by: model)) }) { continue }
                    if let energy, RiverPlacement.rectanglesOverlap(energy.outline,
                        RiverPlacement.transformed(ModernAirport.animalBounds, by: model)) { continue }
                    if let relay, RiverPlacement.rectanglesOverlap(relay.outline,
                        RiverPlacement.transformed(ModernAirport.animalBounds, by: model)) { continue }
                    if powerLine?.excludes(model) == true || factory?.excludes(model) == true || airport?.excludes(model) == true { continue }
                    if let modernRail, modernRail.reservation.intersectsFootprint(
                        RiverPlacement.transformed(ModernRail.animalBounds, by: model)) { continue }
                    let coat: SIMD3<Float> = h2 < 0.5 ? SIMD3(0.78, 0.74, 0.66)
                                                     : SIMD3(0.42, 0.30, 0.20)
                    animals.append(InstanceData(model: model, color: SIMD4(coat, 0)))
                }
            }
            animalBatch.update(animals, device: context.device)
        }

        var birds: [InstanceData] = []
        for i in 0..<18 {
            let radius = 0.30 + Float(i % 5) * 0.09
            let speed = 0.05 + Float(i % 3) * 0.012
            let angle = time * speed + Float(i) * 0.9
            let x = cos(angle) * radius
            let z = sin(angle) * radius
            let ground = scene.terrain.interpolatedHeight(x: x, z: z)
            let y = max(ground + 0.05, 0.12) + sin(time * 0.8 + Float(i)) * 0.008
            let heading = -angle
            let scale: Float = 0.009
            let model = translation(SIMD3(x, y, z))
                * rotationY(heading)
                * rotationZ(0.25)
                * scaleMatrix(SIMD3(scale, scale, scale))
            birds.append(InstanceData(model: model,
                                      color: SIMD4(SIMD3(0.12, 0.12, 0.13), 0)))
        }
        birdBatch.update(birds, device: context.device)
    }

    /// Only the Future era still uses the road-offset railway.
    private func rebuildRailPath(_ segments: [RoadBuilder.Segment], era: Era) {
        setRailPath([])

        guard era == .future else {
            try? scene.rebuildRail([], color: .zero)
            return
        }

        var best: RoadBuilder.Segment?
        var bestLength: Float = 0
        for segment in segments {
            guard segment.points.count >= 2 else { continue }
            var length: Float = 0
            for i in 1..<segment.points.count {
                length += simd_distance(segment.points[i - 1], segment.points[i])
            }
            if length > bestLength {
                bestLength = length
                best = segment
            }
        }

        guard let best, best.points.count >= 2 else {
            try? scene.rebuildRail([], color: .zero)
            return
        }

        var offset: [SIMD2<Float>] = []
        offset.reserveCapacity(best.points.count)
        for i in 0..<best.points.count {
            let prev = best.points[max(i - 1, 0)]
            let next = best.points[min(i + 1, best.points.count - 1)]
            var dir = next - prev
            let len = simd_length(dir)
            if len < 1e-6 { dir = SIMD2(1, 0) } else { dir /= len }
            let side = SIMD2<Float>(-dir.y, dir.x)
            offset.append(best.points[i] + side * 0.0045)
        }

        setRailPath(offset)

        do {
            try scene.rebuildRail(offset, color: SIMD3(0.34, 0.31, 0.27))
        } catch {
            NSLog("Evolving: rail mesh failed — \(error)")
        }
    }

    private func setRailPath(_ points: [SIMD2<Float>]) {
        railPoints = points
        railCumulative = [0]
        railLength = 0
        for (a, b) in zip(points, points.dropFirst()) {
            railLength += simd_distance(a, b)
            railCumulative.append(railLength)
        }
    }

    private func sampleRail(_ distance: Float) -> (SIMD2<Float>, SIMD2<Float>) {
        let d = min(max(distance, 0), railLength)
        var i = 1
        while i < railCumulative.count && railCumulative[i] < d { i += 1 }
        let i0 = max(i - 1, 0)
        let i1 = min(i, railPoints.count - 1)
        let segLength = max(railCumulative[i1] - railCumulative[i0], 1e-5)
        let t = (d - railCumulative[i0]) / segLength
        let p = railPoints[i0] + (railPoints[i1] - railPoints[i0]) * t
        var dir = railPoints[i1] - railPoints[i0]
        let len = simd_length(dir)
        dir = len < 1e-6 ? SIMD2(1, 0) : dir / len
        return (p, dir)
    }

    private struct RoadInput: Equatable {
        let id: Int32
        let x: Float
        let z: Float
        let founded: Float
        let population: Float
        let isAlive: Bool

        init(_ settlement: Settlement) {
            id = settlement.id
            x = settlement.x
            z = settlement.z
            founded = settlement.founded
            population = settlement.population
            isAlive = settlement.isAlive
        }
    }

    private var lastRoadInputs: [RoadInput] = []
    private var lastRoadEra: Era?

    /// Road surfaces get darker and wider as the civilisation industrialises.
    static func roadStyle(for era: Era) -> (color: SIMD3<Float>, bridge: SIMD3<Float>,
                                             marking: SIMD3<Float>?, width: Float) {
        switch era {
        case .neolithic, .bronze:
            return (SIMD3(0.42, 0.34, 0.24), SIMD3(0.40, 0.30, 0.20), nil, 0.0016)
        case .classical:
            return (SIMD3(0.52, 0.45, 0.34), SIMD3(0.50, 0.47, 0.41), nil, 0.0020)
        case .medieval, .renaissance:
            return (SIMD3(0.52, 0.45, 0.34), SIMD3(0.50, 0.47, 0.41), nil, 0.0022)
        case .industrial:
            return (SIMD3(0.30, 0.29, 0.28), SIMD3(0.38, 0.38, 0.37), nil, 0.0028)
        case .modern, .information, .future:
            return (SIMD3(0.20, 0.20, 0.21), SIMD3(0.40, 0.40, 0.39),
                    SIMD3(0.72, 0.72, 0.70), 0.0036)
        }
    }

    private func updateTrees(for simulation: Simulation) {
        let trees = CityBuilder.trees(terrain: scene.terrain,
                                     settlements: simulation.settlements,
                                     seed: simulation.seed,
                                     riverField: scene.riverField)
        // Conifers and broadleaves are separate meshes, so separate batches.
        treeBatch.update(trees.conifers, device: context.device)
        broadleafBatch.update(trees.broadleaves, device: context.device)
    }

    /// Read the trunk origins from the same instance buffers used for draws.
    func renderedTreeOrigins() -> (conifers: [SIMD4<Float>], broadleaves: [SIMD4<Float>]) {
        func origins(_ batch: InstanceBatch) -> [SIMD4<Float>] {
            let instances = batch.buffer.contents().assumingMemoryBound(to: InstanceData.self)
            return (0..<batch.count).map { instances[$0].model.columns.3 }
        }
        return (origins(treeBatch), origins(broadleafBatch))
    }

    private lazy var treeBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.treeMesh, device: context.device, capacity: 1024)
    }()

    private lazy var neighbourhoodTrees = InstanceBatch(mesh: scene.gardenTreeMesh, device: context.device, capacity: 128)
    func submittedGardenTrees() -> [InstanceData] { readInstances(neighbourhoodTrees) }
    func submittedWoodland() -> (conifers: [InstanceData], broadleaves: [InstanceData]) {
        (readInstances(treeBatch), readInstances(broadleafBatch))
    }

    private lazy var broadleafBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.treeBroadleafMesh, device: context.device, capacity: 1024)
    }()

    private lazy var roadPropBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.cubeMesh, device: context.device, capacity: 1024)
    }()

    private lazy var roadPropGableBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.gableMesh, device: context.device, capacity: 256)
    }()

    private lazy var catEyeBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.cubeMesh, device: context.device, capacity: 512)
    }()

    private lazy var signPlateBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.signPlateMesh, device: context.device, capacity: 256)
    }()

    private lazy var trafficLightBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.cubeMesh, device: context.device, capacity: 512)
    }()

    private lazy var townSignBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.signPlateMesh, device: context.device, capacity: 128)
    }()

    private lazy var crestBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.crestMesh, device: context.device, capacity: 128)
    }()

    private lazy var emblemBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.cubeMesh, device: context.device, capacity: 256)
    }()

    private lazy var sprayBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.smokeMesh, device: context.device, capacity: 512)
    }()

    /// Street lamps live in their own batch: their emissive weight is a marker
    /// (> 1) so the shader draws a solid point of light instead of windows.
    private lazy var lampBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.cubeMesh, device: context.device, capacity: 512)
    }()

    private lazy var carBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.carMesh, device: context.device, capacity: 256)
    }()

    private lazy var cartBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.cartMesh, device: context.device, capacity: 128)
    }()

    private lazy var classicalCartBatch: InstanceBatch? = {
        guard let mesh = try? Mesh(device: context.device, vertices: Geometry.cart(withOx: false)) else { return nil }
        return InstanceBatch(mesh: mesh, device: context.device, capacity: 1)
    }()

    /// Pitched roofs for the pre-industrial eras.
    private lazy var archBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.archMesh, device: context.device, capacity: 128)
    }()

    private lazy var gableBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.gableMesh, device: context.device, capacity: 1024)
    }()

    private lazy var terminalBatch = InstanceBatch(mesh: scene.cubeMesh, device: context.device, capacity: 128)
    private lazy var ferryBatch: InstanceBatch? = {
        guard let mesh = try? Mesh(device: context.device, vertices: InformationFerry.hull) else { return nil }
        return InstanceBatch(mesh: mesh, device: context.device, capacity: 1)
    }()

    func submittedFerry() -> (terminals: [InstanceData], parts: [InstanceData], hull: [InstanceData], vertices: [Vertex]) {
        guard let batch = ferryBatch else { return ([],[],[],[]) }
        let data = batch.mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        return (readInstances(terminalBatch), readInstances(portBatch), readInstances(batch),
                Array(UnsafeBufferPointer(start: data, count: batch.mesh.vertexCount)))
    }

    private lazy var coasterBatch: InstanceBatch? = {
        guard let mesh = try? Mesh(device: context.device, vertices: ModernPort.hull) else { return nil }
        return InstanceBatch(mesh: mesh, device: context.device, capacity: 1)
    }()

    private lazy var factoryWheels: InstanceBatch? = {
        guard let mesh = try? Mesh(device: context.device, vertices: Geometry.cylinder(segments: 12)) else { return nil }
        return InstanceBatch(mesh: mesh, device: context.device, capacity: 20)
    }()
    func submittedFactoryWheels() -> [InstanceData] { factoryWheels.map(readInstances) ?? [] }
    private lazy var serviceBatch = InstanceBatch(mesh: scene.cubeMesh, device: context.device, capacity: 224)
    private lazy var serviceWheels: InstanceBatch? = {
        guard let mesh = factoryWheels?.mesh else { return nil }
        return InstanceBatch(mesh: mesh, device: context.device, capacity: 8)
    }()
    func submittedServices() -> ([InstanceData], [InstanceData]) {
        (readInstances(serviceBatch), serviceWheels.map(readInstances) ?? [])
    }
    private lazy var powerBatch = InstanceBatch(mesh: scene.cubeMesh, device: context.device, capacity: 208)
    func submittedPower() -> [InstanceData] { readInstances(powerBatch) }
    private lazy var factoryBatch = InstanceBatch(mesh: scene.cubeMesh, device: context.device, capacity: 192)
    func submittedFactory() -> [InstanceData] { readInstances(factoryBatch) }
    private lazy var airBatch = InstanceBatch(mesh: scene.cubeMesh, device: context.device, capacity: 96)
    func submittedAirfieldAnimals() -> [InstanceData] { readInstances(animalBatch) }
    func submittedAirfield() -> [InstanceData] { readInstances(airBatch) }

    private lazy var portBatch = InstanceBatch(mesh: scene.cubeMesh, device: context.device, capacity: 96)

    func submittedModernPort() -> (parts: [InstanceData], hull: InstanceData?, vertices: [Vertex]) {
        guard let batch = coasterBatch else { return ([],nil,[]) }
        let data = batch.mesh.vertexBuffer.contents().assumingMemoryBound(to: Vertex.self)
        return (readInstances(portBatch), readInstances(batch).first,
                Array(UnsafeBufferPointer(start: data, count: batch.mesh.vertexCount)))
    }

    private lazy var boatHullBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.boatHullMesh, device: context.device, capacity: 16)
    }()

    private lazy var boatSailBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.boatSailMesh, device: context.device, capacity: 16)
    }()

    private lazy var trainBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.cubeMesh, device: context.device, capacity: 32)
    }()

    private lazy var smokeBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.smokeMesh, device: context.device, capacity: 256)
    }()

    private lazy var drayBatches: [(IndustrialCart.Part, InstanceBatch)] =
        IndustrialCart.Part.allCases.compactMap { part in
            guard let asset = try? CivMesh.load(named: part.path + ".civmesh"),
                  let mesh = try? Mesh(device: context.device, vertices: asset.vertices, indices: asset.indices)
            else { return nil }
            return (part, InstanceBatch(mesh: mesh, device: context.device, capacity: 4))
        }

    func submittedDray(_ part: IndustrialCart.Part) -> [InstanceData] {
        guard industrialCart != nil, buildingAtlas != nil,
              let batch = drayBatches.first(where: { $0.0 == part })?.1 else { return [] }
        return readInstances(batch)
    }

    private var industrialActivityBatches: [InstanceBatch] {
        industrialPeopleBatches.map(\.1) + (industrialCart == nil ? [] : drayBatches.map(\.1))
    }

    private lazy var industrialPeopleBatches: [(IndustrialPeople.Part, InstanceBatch)] =
        IndustrialPeople.Part.allCases.compactMap { part in
            guard let asset = try? CivMesh.load(named: part.path + ".civmesh"),
                  let mesh = try? Mesh(device: context.device, vertices: asset.vertices, indices: asset.indices)
            else { return nil }
            return (part, InstanceBatch(mesh: mesh, device: context.device, capacity: 32))
        }

    func submittedIndustrialPeople(_ part: IndustrialPeople.Part) -> [InstanceData] {
        guard Era.at(reviewYear) == .industrial, buildingAtlas != nil,
              let batch = industrialPeopleBatches.first(where: { $0.0 == part })?.1 else { return [] }
        return readInstances(batch)
    }

    private lazy var busFurniture = InstanceBatch(mesh: scene.cubeMesh, device: context.device)
    func submittedStops() -> [InstanceData] { readInstances(busFurniture) }

    private lazy var motorLights = InstanceBatch(mesh: scene.cubeMesh, device: context.device)
    private var modernSpray: [InstanceData] = []

    private lazy var informationMotors: [(InformationVehicle, InstanceBatch)] = InformationVehicle.allCases.compactMap { kind in
        guard let mesh = scene.buildingMeshes.first(where: { $0.path == kind.path })?.mesh else { return nil }
        return (kind, InstanceBatch(mesh: mesh, device: context.device, capacity: 64))
    }

    func submittedInformationMotors(_ kind: InformationVehicle) -> [InstanceData] {
        guard let batch = informationMotors.first(where: { $0.0 == kind }) else { return [] }
        return readInstances(batch.1)
    }

    private lazy var motorBatches: [(ModernVehicle, InstanceBatch)] = ModernTraffic.fleet.compactMap { kind in
        guard let mesh = scene.buildingMeshes.first(where: { $0.path == kind.path })?.mesh else { return nil }
        return (kind, InstanceBatch(mesh: mesh, device: context.device, capacity: 64))
    }

    func submittedMotors(_ kind: ModernVehicle) -> [InstanceData] {
        guard Era.at(reviewYear) == .modern, buildingAtlas != nil,
              let batch = motorBatches.first(where: { $0.0 == kind })?.1 else { return [] }
        return readInstances(batch)
    }

    private lazy var freightBatches: [(IndustrialTrain.Part, InstanceBatch)] =
        IndustrialTrain.Part.allCases.compactMap { part in
            guard let asset = try? CivMesh.load(named: part.path + ".civmesh"),
                  let mesh = try? Mesh(device: context.device, vertices: asset.vertices, indices: asset.indices)
            else { return nil }
            return (part, InstanceBatch(mesh: mesh, device: context.device, capacity: 6))
        }

    func submittedModernRail() -> (body: [InstanceData], axles: [InstanceData], station: [InstanceData]) {
        guard let modernRail, buildingAtlas != nil,
              let wheels = freightBatches.first(where: { $0.0 == .axle })?.1 else { return ([],[],[]) }
        return (readInstances(trainBatch), readInstances(wheels), Array(readInstances(boxBatch).dropLast(modernPort?.port.boxes.count ?? 0).suffix(modernRail.boxes.count)))
    }

    func submittedFreight(_ part: IndustrialTrain.Part) -> [InstanceData] {
        guard freight != nil, buildingAtlas != nil,
              let batch = freightBatches.first(where: { $0.0 == part })?.1 else { return [] }
        return readInstances(batch)
    }

    private lazy var cerealBatches: [(NeolithicHarvest.Part, InstanceBatch)] =
        NeolithicHarvest.Part.allCases.compactMap { part in
            guard let asset = try? CivMesh.load(named: part.path + ".civmesh"),
                  let mesh = try? Mesh(device: context.device, vertices: asset.vertices, indices: asset.indices)
            else { return nil }
            return (part, InstanceBatch(mesh: mesh, device: context.device, capacity: 128))
        }

    private lazy var neolithicPeopleBatches: [(NeolithicPeople.Part, InstanceBatch)] =
        NeolithicPeople.Part.allCases.compactMap { part in
            guard part != .quernBed,
                  let asset = try? CivMesh.load(named: part.path + ".civmesh"),
                  let mesh = try? Mesh(device: context.device, vertices: asset.vertices, indices: asset.indices)
            else { return nil }
            return (part, InstanceBatch(mesh: mesh, device: context.device, capacity: 64))
        }

    private lazy var bronzePeopleBatches: [(BronzePeople.Part, InstanceBatch)] =
        BronzePeople.Part.allCases.compactMap { part in
            guard let asset = try? CivMesh.load(named: part.path + ".civmesh"),
                  let mesh = try? Mesh(device: context.device, vertices: asset.vertices, indices: asset.indices)
            else { return nil }
            return (part, InstanceBatch(mesh: mesh, device: context.device, capacity: 64))
        }

    private lazy var classicalPeopleBatches: [(ClassicalPeople.Part, InstanceBatch)] =
        ClassicalPeople.Part.allCases.compactMap { part in
            guard let asset = try? CivMesh.load(named: part.path + ".civmesh"),
                  let mesh = try? Mesh(device: context.device, vertices: asset.vertices, indices: asset.indices)
            else { return nil }
            return (part, InstanceBatch(mesh: mesh, device: context.device, capacity: 64))
        }

    private lazy var medievalPeopleBatches: [(MedievalPeople.Part, InstanceBatch)] =
        MedievalPeople.Part.allCases.compactMap { part in
            guard let asset = try? CivMesh.load(named: part.path + ".civmesh"),
                  let mesh = try? Mesh(device: context.device, vertices: asset.vertices, indices: asset.indices)
            else { return nil }
            return (part, InstanceBatch(mesh: mesh, device: context.device, capacity: 64))
        }

    private lazy var renaissancePeopleBatches: [(RenaissancePeople.Part, InstanceBatch)] =
        RenaissancePeople.Part.allCases.compactMap { part in
            let mesh: Mesh
            if let path = part.path {
                guard let asset = try? CivMesh.load(named: path + ".civmesh"),
                      let uploaded = try? Mesh(device: context.device, vertices: asset.vertices, indices: asset.indices)
                else { return nil }
                mesh = uploaded
            } else {
                mesh = scene.cubeMesh
            }
            return (part, InstanceBatch(mesh: mesh, device: context.device, capacity: 64))
        }

    private lazy var personBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.personBodyMesh, device: context.device, capacity: 1024)
    }()

    private lazy var personHeadBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.personHeadMesh, device: context.device, capacity: 1024)
    }()

    private lazy var personHeadBrimBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.personHeadBrimMesh, device: context.device, capacity: 1024)
    }()

    private lazy var personLegBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.personLegMesh, device: context.device, capacity: 2048)
    }()

    private lazy var personArmBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.personArmMesh, device: context.device, capacity: 2048)
    }()

    private lazy var carryBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.cubeMesh, device: context.device, capacity: 512)
    }()

    private lazy var livestockBatches: [(NeolithicLivestock.Pose, InstanceBatch)] =
        NeolithicLivestock.poses.compactMap { pose in
            guard let asset = try? CivMesh.load(named: pose.path + ".civmesh"),
                  let mesh = try? Mesh(device: context.device, vertices: asset.vertices, indices: asset.indices)
            else { return nil }
            return (pose, InstanceBatch(mesh: mesh, device: context.device, capacity: 64))
        }

    func submittedClassicalCart() -> [InstanceData] {
        guard Era.at(reviewYear) == .classical, let batch = classicalCartBatch else { return [] }
        return readInstances(batch)
    }

    func submittedMedievalCart() -> [InstanceData] {
        guard Era.at(reviewYear) == .medieval, let batch = classicalCartBatch else { return [] }
        return readInstances(batch)
    }

    private func tradeCart(for era: Era) -> ClassicalTraffic.Cart? {
        switch era {
        case .classical: return classicalTraffic.cart
        case .medieval: return medievalTraffic.cart
        case .renaissance: return renaissanceTraffic.cart
        default: return nil
        }
    }

    func submittedRenaissanceTraffic() -> (cart: [InstanceData], hulls: [InstanceData], sails: [InstanceData]) {
        guard Era.at(reviewYear) == .renaissance else { return ([], [], []) }
        return (classicalCartBatch.map(readInstances) ?? [], readInstances(boatHullBatch), readInstances(boatSailBatch))
    }

    func submittedLivestock(_ pose: NeolithicLivestock.Pose) -> [InstanceData] {
        let era = Era.at(reviewYear)
        guard buildingAtlas != nil, era.rawValue <= Era.renaissance.rawValue,
              let batch = livestockBatches.first(where: { $0.0 == pose })?.1 else { return [] }
        return readInstances(batch)
    }

    func submittedNeolithicLivestockCounts() -> [Int] {
        guard buildingAtlas != nil, Era.at(reviewYear) == .neolithic else {
            return Array(repeating: 0, count: NeolithicLivestock.poses.count)
        }
        var counts = Array(repeating: 0, count: NeolithicLivestock.poses.count)
        for (pose, batch) in livestockBatches { counts[pose.index] = batch.count }
        return counts
    }

    private lazy var renaissanceWheelBatch: InstanceBatch? = {
        guard let mesh = try? Mesh(device: context.device, vertices: Geometry.waterwheel()) else { return nil }
        return InstanceBatch(mesh: mesh, device: context.device, capacity: 1)
    }()

    func submittedRenaissanceWheel() -> [InstanceData] {
        guard renaissanceMill != nil || industrialRenaissanceLandmark?.mill != nil,
              let batch = renaissanceWheelBatch else { return [] }
        return readInstances(batch)
    }

    private var renaissanceWorkerBatches: [InstanceBatch] {
        renaissancePeopleBatches.map(\.1) + renaissanceHenBatches.map(\.1)
    }

    private lazy var renaissanceHenBatches: [(Int, InstanceBatch)] = (0..<3).compactMap { frame in
        guard let mesh = try? Mesh(device: context.device, vertices: Geometry.hen(frame: frame)) else { return nil }
        return (frame, InstanceBatch(mesh: mesh, device: context.device, capacity: 32))
    }

    func submittedRenaissanceHens(_ frame: Int) -> [InstanceData] {
        guard Era.at(reviewYear) == .renaissance,
              let batch = renaissanceHenBatches.first(where: { $0.0 == frame })?.1 else { return [] }
        return readInstances(batch)
    }

    private lazy var animalBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.animalMesh, device: context.device, capacity: 512)
    }()

    private lazy var birdBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.birdMesh, device: context.device, capacity: 32)
    }()

    private lazy var rainBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.cubeMesh, device: context.device, capacity: 512)
    }()

    private lazy var snowBatch: InstanceBatch = {
        InstanceBatch(mesh: scene.smokeMesh, device: context.device, capacity: 512)
    }()

    // MARK: - Weather

    private func hash01(_ value: Int) -> Float {
        var x = UInt64(bitPattern: Int64(value)) &* 0x9E37_79B9_7F4A_7C15
        x ^= x >> 30
        x &*= 0xBF58_476D_1CE4_E5B9
        x ^= x >> 27
        x &*= 0x94D0_49BB_1331_11EB
        x ^= x >> 31
        return Float(x >> 40) / Float(1 << 24)
    }

    /// Precipitation changes every six hours, smoothed so it fades in and out.
    /// Snow when the season is cold, rain otherwise.
    private func weatherState() -> (intensity: Float, snow: Bool) {
        let snow = snowOverride ?? (season() > 0.62)

        if let override = weatherOverride {
            return (min(max(override, 0), 1), snow)
        }

        let t = Date().timeIntervalSince1970 / 21_600.0
        let bucket = floor(t)
        let fraction = t - bucket
        let a = hash01(Int(bucket))
        let b = hash01(Int(bucket) + 1)
        let smooth = Float(fraction * fraction * (3 - 2 * fraction))
        let value = a + (b - a) * smooth
        return (smoothstep(0.22, 0.34, value), snow)
    }

    private func updateWeather(time: Float, camera: Camera) {
        guard weatherIntensity > 0.01 else {
            rainBatch.update([], device: context.device)
            snowBatch.update([], device: context.device)
            return
        }

        let count = weatherIsSnow ? 280 : 420
        let centre = SIMD2<Float>(camera.target.x, camera.target.z)
        var instances: [InstanceData] = []
        instances.reserveCapacity(count)

        for i in 0..<count {
            let h1 = hash01(i * 3 + 1)
            let h2 = hash01(i * 3 + 2)
            let h3 = hash01(i * 3 + 3)

            let x = centre.x + (h1 - 0.5) * 0.85
            let z = centre.y + (h2 - 0.5) * 0.85
            let fall: Float = weatherIsSnow ? 0.035 : 0.35
            let raw = h3 + time * fall
            let phase = raw - floor(raw)
            let y = 0.55 - phase * 0.55

            if weatherIsSnow {
                let drift = sin(time * 0.6 + h1 * 20) * 0.012
                let scale: Float = 0.0018
                let model = translation(SIMD3(x + drift, y, z + drift * 0.5))
                    * scaleMatrix(SIMD3(scale, scale, scale))
                instances.append(InstanceData(
                    model: model,
                    color: SIMD4(SIMD3(0.92, 0.94, 0.97), 0.85 * weatherIntensity)))
            } else {
                let metres = RiverGraph.metresPerUnit
                let model = translation(SIMD3(x + phase * 58 / metres, y, z))
                    * rotationZ(0.13)
                    * scaleMatrix(SIMD3(0.18, 6, 0.18) / metres)
                instances.append(InstanceData(
                    model: model,
                    color: SIMD4(SIMD3(0.62, 0.72, 0.82), 0.28 * weatherIntensity)))
            }
        }

        if weatherIsSnow {
            snowBatch.update(instances, device: context.device)
            rainBatch.update([], device: context.device)
        } else {
            rainBatch.update(instances, device: context.device)
            snowBatch.update([], device: context.device)
        }
    }

    // MARK: - Camera + sun

    func automaticCamera(time: Float) -> Camera {
        switch cameraMode {
        case .wide:  return wideCamera(time: time)
        case .coast: return coastCamera(time: time)
        case .city:  return cityCamera(time: time)
        case .street: return streetCamera(time: time)
        case .square: return squareCamera(time: time)
        case .auto:  return cyclingCamera(time: time)
        }
    }

    private func wideCamera(time: Float) -> Camera {
        let orbit = time * 0.016 + 0.55
        let eye = SIMD3<Float>(cos(orbit) * 1.66,
                               0.48 + sin(time * 0.031) * 0.04,
                               sin(orbit) * 1.66)
        return Camera(eye: eye, target: SIMD3(0, 0.10, 0), fov: 36)
    }

    private func coastCamera(time: Float) -> Camera {
        let orbit = time * 0.016 + 0.55
        let eye = SIMD3<Float>(cos(orbit) * 1.80,
                               0.20 + sin(time * 0.023) * 0.03,
                               sin(orbit) * 1.80)
        return Camera(eye: eye, target: SIMD3(0, 0.02, 0), fov: 40)
    }

    /// Picks an azimuth around the largest settlement with open ground and a
    /// clear line of sight, so the close shot never stares into a hillside.
    private func updateCloseAzimuth() {
        let radius: Float = 0.56
        var bestAngle = closeAzimuth
        var bestScore: Float = -1e9

        for k in 0..<32 {
            let angle = Float(k) / 32 * 2 * Float.pi
            let x = focusPoint.x + cos(angle) * radius
            let z = focusPoint.z + sin(angle) * radius
            let ground = scene.terrain.interpolatedHeight(x: x, z: z)
            guard ground > 0.006 else { continue }

            let eyeY = max(ground + 0.22, 0.30)
            let eye = SIMD3<Float>(x, eyeY, z)
            let target = SIMD3<Float>(focusPoint.x, 0.02, focusPoint.z)
            guard hasClearView(from: eye, to: target) else { continue }

            let score = -ground * 3 - eyeY * 0.3
            if score > bestScore {
                bestScore = score
                bestAngle = angle
            }
        }

        if bestScore > -1e8 { closeAzimuth = bestAngle }
    }

    private func hasClearView(from eye: SIMD3<Float>, to target: SIMD3<Float>) -> Bool {
        for step in 1...10 {
            let t = Float(step) / 11
            let p = eye + (target - eye) * t
            let ground = scene.terrain.interpolatedHeight(x: p.x, z: p.z)
            if ground > p.y - 0.005 { return false }
        }
        return true
    }

    private func cityCamera(time: Float) -> Camera {
        let radius: Float = 0.56
        let angle = closeAzimuth + sin(time * 0.05) * 0.10
        let x = focusPoint.x + cos(angle) * radius
        let z = focusPoint.z + sin(angle) * radius
        let ground = scene.terrain.interpolatedHeight(x: x, z: z)
        let eyeY = max(ground + 0.22, 0.30) + sin(time * 0.07) * 0.01
        let eye = SIMD3<Float>(x, eyeY, z)
        let target = SIMD3<Float>(focusPoint.x, 0.02, focusPoint.z)
        return Camera(eye: eye, target: target, fov: 32)
    }

    /// Picks an azimuth at `radius` with dry land under the camera and no other
    /// town between it and the focus, so the hero shot frames its own town.
    private func clearAngle(radius: Float) -> Float {
        var bestAngle = landAngle(radius: radius)
        var bestScore: Float = -Float.greatestFiniteMagnitude

        let centre = scene.terrain.interpolatedHeight(x: focusPoint.x, z: focusPoint.z)
        let target = SIMD3<Float>(focusPoint.x, centre + radius * 0.06, focusPoint.z)

        for k in 0..<32 {
            let angle = Float(k) / 32 * 2 * Float.pi
            let x = focusPoint.x + cos(angle) * radius
            let z = focusPoint.z + sin(angle) * radius
            let ground = scene.terrain.interpolatedHeight(x: x, z: z)
            guard ground > 0.008, !scene.terrain.isWater(x: x, z: z) else { continue }

            // The eye must actually see over the ground between it and town.
            let eyeY = max(ground + radius * 0.39 + 0.015, 0.024)
            guard hasClearView(from: SIMD3<Float>(x, eyeY, z), to: target) else { continue }

            let eye = SIMD2<Float>(x, z)
            let target = SIMD2<Float>(focusPoint.x, focusPoint.z)
            var score: Float = 0

            for grid in streetGrids {
                let centre = SIMD2<Float>(grid.x, grid.z)
                let gap = pointToSegment(centre, eye, target)
                let blocked = grid.radius * 1.05 - gap
                if blocked > 0 {
                    score -= blocked / max(grid.radius, 0.001) * 12
                }
            }

            if score > bestScore {
                bestScore = score
                bestAngle = angle
            }
        }

        return bestAngle
    }

    private func pointToSegment(_ p: SIMD2<Float>,
                                _ a: SIMD2<Float>,
                                _ b: SIMD2<Float>) -> Float {
        let ab = b - a
        let lengthSquared = simd_length_squared(ab)
        guard lengthSquared > 1e-8 else { return simd_distance(p, a) }
        let t = max(0, min(1, simd_dot(p - a, ab) / lengthSquared))
        return simd_distance(p, a + ab * t)
    }

    /// Picks an azimuth at `radius` that is on dry land.
    private func landAngle(radius: Float) -> Float {
        for k in 0..<24 {
            let angle = Float(k) / 24 * 2 * Float.pi
            let x = focusPoint.x + cos(angle) * radius
            let z = focusPoint.z + sin(angle) * radius
            let ground = scene.terrain.interpolatedHeight(x: x, z: z)
            if ground > 0.008, !scene.terrain.isWater(x: x, z: z) {
                return angle
            }
        }
        return closeAzimuth
    }

    private func streetCamera(time: Float) -> Camera {
        let town = max(focusRadius, 0.028)
        let radius = town * 1.45 + 0.045
        let angle = closeAzimuth + sin(time * 0.03) * 0.18
        let x = focusPoint.x + cos(angle) * radius
        let z = focusPoint.z + sin(angle) * radius
        let ground = scene.terrain.interpolatedHeight(x: x, z: z)
        let eyeY = max(ground + town * 0.55 + 0.020, 0.032) + sin(time * 0.05) * 0.0015
        let centre = scene.terrain.interpolatedHeight(x: focusPoint.x, z: focusPoint.z)
        return Camera(eye: SIMD3(x, eyeY, z),
                      target: SIMD3(focusPoint.x, centre + town * 0.10, focusPoint.z),
                      fov: 44)
    }

    /// The close hero shot: just outside the town, above the rooftops, looking
    /// across the square and the streets. The distance tracks the town's size,
    /// so a young hamlet fills the frame without a metropolis swallowing the
    /// camera.
    private func squareCamera(time: Float) -> Camera {
        let town = max(focusRadius, 0.028)
        let radius = town * 2.30 + 0.012
        let angle = squareAngle + sin(time * 0.03) * 0.05
        let x = focusPoint.x + cos(angle) * radius
        let z = focusPoint.z + sin(angle) * radius
        let ground = scene.terrain.interpolatedHeight(x: x, z: z)
        let centre = scene.terrain.interpolatedHeight(x: focusPoint.x, z: focusPoint.z)
        let eyeY = max(ground + town * 0.90 + 0.015, 0.024) + sin(time * 0.05) * 0.001
        return Camera(eye: SIMD3(x, eyeY, z),
                      target: SIMD3(focusPoint.x, centre + town * 0.10, focusPoint.z),
                      fov: 46)
    }

    private enum AutomaticShot {
        case island, coast, valley, town
    }

    private struct CameraFraming {
        // Polar framing: distance and elevation are metres, FOV is degrees.
        let radius: Float
        let elevation: Float
        let fov: Float
        let focus: Float
        let islandAim: Float
    }

    // Vary the order and dwell, while the bearing continues through every
    // transition and through the wrap. Times are in seconds.
    private static let automaticShots: [(shot: AutomaticShot, hold: Float, move: Float)] = [
        (.island, 34, 16), (.coast, 26, 19), (.valley, 29, 14), (.town, 25, 21),
        (.island, 28, 20), (.town, 23, 17), (.valley, 31, 19), (.coast, 24, 15),
        (.island, 36, 18), (.valley, 26, 19), (.coast, 30, 21), (.town, 27, 22),
        (.coast, 24, 19), (.island, 33, 20), (.town, 32, 16), (.valley, 25, 20),
        (.island, 29, 14), (.coast, 28, 16), (.town, 26, 18), (.valley, 32, 18)
    ]
    private static let automaticDuration = automaticShots.reduce(Float(0)) { $0 + $1.hold + $1.move }

    private static func cameraEase(_ progress: Float) -> Float {
        let t = min(max(progress, 0), 1)
        return t * t * t * (t * (t * 6 - 15) + 10)
    }

    private func automaticFocus(at time: Float) -> (point: SIMD3<Float>, radius: Float) {
        guard let old = autoFocusTransition else { return (focusPoint, focusRadius) }
        // A newly dominant town or changing population can alter framing
        // at a simulation tick. Keep the visible focus and glide to its update.
        let t = Renderer.cameraEase((time - old.time) / 12)
        return (old.point + (focusPoint - old.point) * t, old.radius + (focusRadius - old.radius) * t)
    }

    private func framing(_ shot: AutomaticShot, focusRadius: Float) -> CameraFraming {
        switch shot {
        case .island: return CameraFraming(radius: 1900, elevation: 610, fov: 46, focus: 0, islandAim: 90)
        case .coast: return CameraFraming(radius: 1750, elevation: 265, fov: 42, focus: 0, islandAim: 65)
        case .valley where hasFocus: return CameraFraming(radius: 700, elevation: 350, fov: 39, focus: 1, islandAim: 0)
        case .town where hasFocus:
            let town = focusRadius * RiverNetwork.metresPerUnit
            return CameraFraming(radius: max(245, town * 3.5), elevation: max(155, town * 2.2),
                                 fov: 50, focus: 1, islandAim: 0)
        default: return CameraFraming(radius: 1560, elevation: 450, fov: 48, focus: 0, islandAim: 95)
        }
    }

    private func cyclingCamera(time: Float) -> Camera {
        let shots = Renderer.automaticShots
        var phase = max(time, 0).truncatingRemainder(dividingBy: Renderer.automaticDuration)
        var index = 0
        while phase >= shots[index].hold + shots[index].move {
            phase -= shots[index].hold + shots[index].move
            index += 1
        }
        let shot = shots[index]
        let focus = automaticFocus(at: time)
        let a = framing(shot.shot, focusRadius: focus.radius)
        let b = framing(shots[(index + 1) % shots.count].shot, focusRadius: focus.radius)
        let eased = Renderer.cameraEase((phase - shot.hold) / shot.move)
        func blend(_ lhs: Float, _ rhs: Float) -> Float { lhs + (rhs - lhs) * eased }

        let metres = RiverNetwork.metresPerUnit
        let weight = blend(a.focus, b.focus)
        let focusXZ = SIMD2(focus.point.x, focus.point.z)
        let centre = focusXZ * weight
        let townAim = scene.renderedTerrainHeight(at: focusXZ) + max(28 / metres, focus.radius * 0.38)
        let targetY = weight * townAim + blend(a.islandAim, b.islandAim) / metres
        let radius = blend(a.radius, b.radius) / metres
        // Orbit the changing subject in polar coordinates. Cartesian blending
        // between opposite viewpoints could take a chord directly into town.
        let bearing = 0.55 + time * 0.011 + 0.18 * sin(time * 0.006)
        let offset = SIMD2(cos(bearing), sin(bearing)) * radius
        let eye = centre + offset
        let preferredY = targetY + blend(a.elevation, b.elevation) / metres
        var eyeY = max(preferredY, scene.renderedTerrainHeight(at: eye) + 24 / metres)
        if weight > 0 {
            var sightlineY = eyeY
            // Check the approach outside the immediate roofs/banks around
            // the subject. Solve for the eye height that clears each sample.
            let start = min(0.5, 30 / metres / radius)
            let samples = Int(ceil(radius * metres / 8))
            for i in 0..<samples {
                let u = start + (1 - start) * Float(i) / Float(samples)
                let ground = scene.renderedTerrainHeight(at: centre + offset * u)
                sightlineY = max(sightlineY, targetY + (ground + 8 / metres - targetY) / u)
            }
            eyeY += (sightlineY - eyeY) * weight
        }
        return Camera(eye: SIMD3(eye.x, eyeY, eye.y),
                      target: SIMD3(centre.x, targetY, centre.y), fov: blend(a.fov, b.fov))
    }

    private struct SolarLight {
        let hour: Float
        let direction: SIMD3<Float>
        let elevation: Float
        let night: Float
        let twilight: SIMD2<Float>
    }

    private func solarLight() -> SolarLight {
        let hour: Float
        if let override = hourOverride {
            hour = override
        } else {
            let comps = Calendar.current.dateComponents([.hour, .minute, .second], from: Date())
            hour = Float(comps.hour ?? 12) + Float(comps.minute ?? 0) / 60 + Float(comps.second ?? 0) / 3600
        }
        let a = (hour / 24) * 2 * Float.pi - .pi / 2
        let elevation = sin(a)
        let azimuth = cos(a)
        let direction = simd_normalize(SIMD3<Float>(azimuth * 0.86, elevation, 0.38))
        let night = 1 - smoothstep(-0.22, 0.07, elevation)
        let window = smoothstep(-0.32, -0.055, elevation) * (1 - smoothstep(0.025, 0.37, elevation))
        let morning = smoothstep(-0.22, 0.22, azimuth)
        return SolarLight(hour: hour, direction: direction, elevation: elevation, night: night,
                          twilight: SIMD2(window * morning, window * (1 - morning)))
    }

    /// Season as 0 (midsummer) … 1 (midwinter), derived from the real date.
    /// Cosmetic only: it never feeds back into the simulation. Linear between
    /// the solstices (northern hemisphere), so thresholds behave predictably.
    private func season() -> Float {
        if let override = seasonOverride {
            return min(max(override, 0), 1)
        }

        var day = Double(Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 172)
        let summer = 172.0   // ~21 June
        let winter = 355.0   // ~21 December
        let year = 365.25

        if southernHemisphere {
            day += year * 0.5
            if day > year { day -= year }
        }

        if day >= summer && day <= winter {
            return Float((day - summer) / (winter - summer))
        }
        let wrapped = day < summer ? day + year : day
        return Float(1.0 - (wrapped - winter) / (year - (winter - summer)))
    }

    private func lightMatrix(sunDir: SIMD3<Float>) -> simd_float4x4 {
        lightMatrix(sunDir: sunDir, centre: SIMD3<Float>(0, 0.05, 0), extent: 1.45)
    }

    private func lightMatrix(sunDir: SIMD3<Float>,
                             centre: SIMD3<Float>,
                             extent: Float) -> simd_float4x4 {
        let eye = centre + sunDir * 3.0
        let up = abs(sunDir.y) > 0.98 ? SIMD3<Float>(0, 0, 1) : SIMD3<Float>(0, 1, 0)
        let view = lookAt(eye: eye, center: centre, up: up)
        let ortho = orthographic(-extent, extent, -extent, extent, 0.1, 6.0)
        return ortho * view
    }

    // Share immutable instance buffers between detail levels and shadow passes.
    // Consecutive instances with the same detail level still draw as one batch.
    private func drawBuilding(_ entry: (path: String, batch: InstanceBatch),
                              encoder: MTLRenderCommandEncoder, eye: SIMD3<Float>, record: Bool) {
        let batch = entry.batch
        guard let far = distantTowers[entry.path] else {
            encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
            draw(batch.mesh, with: encoder, instances: batch.count)
            return
        }
        let instances = batch.buffer.contents().assumingMemoryBound(to: InstanceData.self)
        func distant(_ i: Int) -> Bool {
            let p = instances[i].model.columns.3
            return simd_distance(SIMD3(p.x, p.y, p.z), eye) >= ModernFrontage.detailDistance
        }
        var first = 0
        while first < batch.count {
            let low = distant(first)
            var end = first + 1
            while end < batch.count && distant(end) == low { end += 1 }
            let mesh = low ? far : batch.mesh
            encoder.setVertexBuffer(batch.buffer, offset: first * MemoryLayout<InstanceData>.stride, index: 2)
            draw(mesh, with: encoder, instances: end - first)
            if record { towerDraws.append((entry.path, first..<end, mesh)) }
            first = end
        }
    }

    private func encodeShadow(commandBuffer: MTLCommandBuffer,
                              map: MTLTexture?,
                              lightVP: simd_float4x4,
                              includeTerrain: Bool, eye: SIMD3<Float>) {
        guard let map else { return }

        let pass = MTLRenderPassDescriptor()
        pass.depthAttachment.texture = map
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .store
        pass.depthAttachment.clearDepth = 1.0

        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.label = "Evolving shadow"
        encoder.setRenderPipelineState(shadowPipeline)
        encoder.setDepthStencilState(depthWriting)
        encoder.setCullMode(.back)
        encoder.setFrontFacing(.counterClockwise)

        var uniforms = FrameUniforms(viewProjection: lightVP,
                                     lightViewProjection: lightVP,
                                     inverseViewProjection: matrix_identity_float4x4,
                                     cameraAndTime: .zero,
                                     sunAndPad: .zero,
                                     night: .zero,
                                     shadow: .zero,
                                     closeLightViewProjection: matrix_identity_float4x4,
                                     closeShadow: .zero,
                                     twilight: .zero)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<FrameUniforms>.stride, index: 1)

        encoder.setVertexBuffer(identityBatch.buffer, offset: 0, index: 2)
        encoder.setFragmentTexture(groundAlbedo, index: 6)
        encoder.setFragmentTexture(groundNormal, index: 7)
        encoder.setFragmentTexture(rockAlbedo, index: 8)
        encoder.setFragmentTexture(rockNormal, index: 9)
        encoder.setFragmentTexture(groundFine, index: 12)
        encoder.setFragmentTexture(groundFineNormal, index: 13)
        encoder.setFragmentTexture(scene.submittedHeightTexture, index: 14)
        draw(scene.terrainMesh, with: encoder, instances: 1)

        if let buffer = bankIdentityBuffer {
            encoder.setVertexBuffer(buffer, offset: 0, index: 2)
        }
        if ProcessInfo.processInfo.environment["EVOLVING_HIDE_BANKS"] != "1" {
            if let banks = scene.riverBankMesh { draw(banks, with:encoder,instances:1) }
        }

        for banks in [scene.bronzeEnclosureMesh, scene.bronzeCommunal?.banks, scene.classicalArena?.banks].compactMap({ $0 }) {
            guard let buffer = enclosureIdentityBuffer else { break }
            encoder.setVertexBuffer(buffer, offset: 0, index: 2)
            draw(banks, with: encoder, instances: 1)
        }
        for batch in [boxBatch, treeBatch, broadleafBatch, neighbourhoodTrees, coneBatch] where batch.count > 0 {
            encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
            draw(batch.mesh, with: encoder, instances: batch.count)
        }
        if domePanels.count > 0, let drums = domeDrums {
            for batch in [domePanels,drums] {
                encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                draw(batch.mesh, with: encoder, instances: batch.count)
            }
        }
        if towerFrame.count > 0, let tank = towerTank {
            for batch in [towerFrame,tank] {
                encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                draw(batch.mesh, with: encoder, instances: batch.count)
            }
        }
        if farmBoxes.count > 0, let rounds = farmRounds {
            for batch in [farmBoxes,rounds] {
                encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                draw(batch.mesh, with: encoder, instances: batch.count)
            }
        }
        if gardenLifeBatch.count > 0 {
            encoder.setVertexBuffer(gardenLifeBatch.buffer, offset: 0, index: 2)
            draw(gardenLifeBatch.mesh, with: encoder, instances: gardenLifeBatch.count)
        }
        if leisureBatch.count > 0 {
            encoder.setVertexBuffer(leisureBatch.buffer, offset: 0, index: 2)
            draw(leisureBatch.mesh, with: encoder, instances: leisureBatch.count)
        }
        if informationWalkerBatch.count > 0 {
            encoder.setVertexBuffer(informationWalkerBatch.buffer, offset: 0, index: 2)
            draw(informationWalkerBatch.mesh, with: encoder, instances: informationWalkerBatch.count)
        }
        if modernWalkerBatch.count > 0 {
            encoder.setVertexBuffer(modernWalkerBatch.buffer, offset: 0, index: 2)
            draw(modernWalkerBatch.mesh, with: encoder, instances: modernWalkerBatch.count)
        }
        if !services.isEmpty {
            encoder.setVertexBuffer(serviceBatch.buffer, offset: 0, index: 2)
            draw(serviceBatch.mesh, with: encoder, instances: serviceBatch.count)
            if let batch = serviceWheels, batch.count > 0 {
                encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                draw(batch.mesh, with: encoder, instances: batch.count)
            }
        }
        if (powerLine != nil || energy != nil) && powerBatch.count > 0 {
            encoder.setVertexBuffer(powerBatch.buffer, offset: 0, index: 2)
            draw(powerBatch.mesh, with: encoder, instances: powerBatch.count)
        }
        if factory != nil, let batch = factoryWheels, batch.count > 0 {
            encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
            draw(batch.mesh, with: encoder, instances: batch.count)
        }
        if factory != nil && factoryBatch.count > 0 {
            encoder.setVertexBuffer(factoryBatch.buffer, offset: 0, index: 2)
            draw(factoryBatch.mesh, with: encoder, instances: factoryBatch.count)
        }
        if airport != nil && airBatch.count > 0 {
            encoder.setVertexBuffer(airBatch.buffer, offset: 0, index: 2)
            draw(airBatch.mesh, with: encoder, instances: airBatch.count)
        }
        if modernPort != nil, let batch = coasterBatch, batch.count > 0 {
            encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
            draw(batch.mesh, with: encoder, instances: batch.count)
        }
        if ferry != nil, let batch = ferryBatch, batch.count > 0 {
            encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
            draw(batch.mesh, with: encoder, instances: batch.count)
            encoder.setVertexBuffer(terminalBatch.buffer, offset: 0, index: 2)
            draw(terminalBatch.mesh, with: encoder, instances: terminalBatch.count)
        }
        if (modernPort != nil || ferry != nil) && portBatch.count > 0 {
            encoder.setVertexBuffer(portBatch.buffer, offset: 0, index: 2)
            draw(portBatch.mesh, with: encoder, instances: portBatch.count)
        }
        if modernRail != nil && trainBatch.count > 0 {
            encoder.setVertexBuffer(trainBatch.buffer, offset: 0, index: 2)
            draw(trainBatch.mesh, with: encoder, instances: trainBatch.count)
        }
        if Era.at(reviewYear) == .modern && busFurniture.count > 0 {
            encoder.setVertexBuffer(busFurniture.buffer, offset: 0, index: 2)
            draw(busFurniture.mesh, with: encoder, instances: busFurniture.count)
        }
        if Era.at(reviewYear) == .modern {
            for (_, batch) in motorBatches where batch.count > 0 {
                encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                draw(batch.mesh, with: encoder, instances: batch.count)
            }
        } else if Era.at(reviewYear) == .information {
            for (_, batch) in informationMotors where batch.count > 0 {
                encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                draw(batch.mesh, with: encoder, instances: batch.count)
            }
        }
        for entry in buildingBatches where entry.batch.count > 0
            && nearbyBuildings.contains(entry.path) {
            drawBuilding(entry, encoder: encoder, eye: eye, record: false)
        }

        if Era.at(reviewYear) == .neolithic {
            for (_, batch) in neolithicPeopleBatches where batch.count > 0 {
                encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                draw(batch.mesh, with: encoder, instances: batch.count)
            }
        }

        if Era.at(reviewYear) == .bronze {
            for (_, batch) in bronzePeopleBatches where batch.count > 0 {
                encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                draw(batch.mesh, with: encoder, instances: batch.count)
            }
        }

        if Era.at(reviewYear) == .classical {
            for (_, batch) in classicalPeopleBatches where batch.count > 0 {
                encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                draw(batch.mesh, with: encoder, instances: batch.count)
            }
        }
        if Era.at(reviewYear) == .medieval {
            for (_, batch) in medievalPeopleBatches where batch.count > 0 {
                encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                draw(batch.mesh, with: encoder, instances: batch.count)
            }
        }
        if Era.at(reviewYear) == .industrial {
            for batch in industrialActivityBatches where batch.count > 0 {
                encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                draw(batch.mesh, with: encoder, instances: batch.count)
            }
        }
        if Era.at(reviewYear) == .renaissance {
            for batch in renaissanceWorkerBatches where batch.count > 0 {
                encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                draw(batch.mesh, with: encoder, instances: batch.count)
            }
        }

        if renaissanceMill != nil || industrialRenaissanceLandmark?.mill != nil,
           let wheel = renaissanceWheelBatch, wheel.count > 0 {
            encoder.setVertexBuffer(wheel.buffer, offset: 0, index: 2)
            draw(wheel.mesh, with: encoder, instances: wheel.count)
        }

        encoder.endEncoding()
    }

    // MARK: - Encoding

    /// Renders the scene into an offscreen target and composites it into
    /// `target` with the post pass. Used by both the live view and the snapshot
    /// tool so they always look the same.
    func encodeFrame(commandBuffer: MTLCommandBuffer,
                     target: MTLTexture,
                     time: Float) {
        let width = target.width
        let height = target.height
        reviewViewport = (width, height)
        guard width > 0, height > 0 else { return }

        // Very large displays render the scene below native resolution; the
        // post pass still writes every pixel, so the HUD and UI stay crisp.
        let sceneScale = renderScale(width: width, height: height)
        let sceneWidth = max(Int(Float(width) * sceneScale), 1)
        let sceneHeight = max(Int(Float(height) * sceneScale), 1)

        guard ensureSceneTargets(width: sceneWidth, height: sceneHeight),
              let sceneColor, let msaaColor, let msaaDepth else { return }

        let scenePass = MTLRenderPassDescriptor()
        scenePass.colorAttachments[0].texture = msaaColor
        scenePass.colorAttachments[0].resolveTexture = sceneColor
        scenePass.colorAttachments[0].loadAction = .clear
        scenePass.colorAttachments[0].storeAction = .multisampleResolve
        scenePass.colorAttachments[0].clearColor = MTLClearColor(red: 0.02, green: 0.03, blue: 0.05, alpha: 1)
        scenePass.depthAttachment.texture = msaaDepth
        scenePass.depthAttachment.loadAction = .clear
        scenePass.depthAttachment.storeAction = .dontCare
        scenePass.depthAttachment.clearDepth = 1.0

        switch Era.at(reviewYear) {
        case .information:
            for (kind, batch) in informationMotors {
                let motors = informationTraffic.trips.compactMap { trip -> InstanceData? in
                    guard trip.kind == kind, let pose = trip.sample(time) else { return nil }
                    return InstanceData(model: pose.model, color: SIMD4(1, 1, 1, 0), material: SIMD4(9, 0, 0, 0))
                }
                batch.update(motors, device: context.device)
            }
        case .modern:
            updateModernMotors(time: time)
        case .industrial:
            if let cart = industrialCart {
                let team = IndustrialCart.sample(cart, time: time, scene: scene)
                for (part, batch) in drayBatches {
                    batch.update(team[part, default: []], device: context.device)
                }
            }
            var poses: [IndustrialPeople.Part: [InstanceData]] = [:]
            for worker in industrialPeople {
                IndustrialPeople.sample(worker, time: time, scene: scene) { part, pose in
                    poses[part, default: []].append(pose)
                }
            }
            for (part, batch) in industrialPeopleBatches {
                batch.update(poses[part, default: []], device: context.device)
            }
        case .neolithic: updateNeolithicPeople(time: time)
        case .bronze: updateBronzePeople(time: time)
        case .classical: updateClassicalPeople(time: time)
        case .medieval: updateMedievalPeople(time: time)
        case .renaissance:
            updateRenaissancePeople(time: time)
            let hens = Dictionary(grouping: renaissanceYards.yards.map { $0.chicken.sample(at: time, in: scene) },
                                  by: \.frame)
            for (frame, batch) in renaissanceHenBatches {
                batch.update(hens[frame, default: []].map(\.instance), device: context.device)
            }
        default: break
        }
        if let mill = renaissanceMill ?? industrialRenaissanceLandmark?.mill {
            renaissanceWheelBatch?.update([mill.wheel(at: time)], device: context.device)
        }
        let light = solarLight()
        currentLightVP = lightMatrix(sunDir: light.direction)
        currentCloseLightVP = lightMatrix(sunDir: light.direction,
                                          centre: SIMD3<Float>(focusPoint.x, 0.03, focusPoint.z),
                                          extent: 0.30)
        let camera = cameraOverride ?? automaticCamera(time: time)
        if light.elevation > 0.02 {
            encodeShadow(commandBuffer: commandBuffer, map: shadowMap,
                         lightVP: currentLightVP, includeTerrain: true, eye: camera.eye)
            if let closeShadowMap {
                encodeShadow(commandBuffer: commandBuffer, map: closeShadowMap,
                             lightVP: currentCloseLightVP, includeTerrain: true, eye: camera.eye)
            }
        }

        encodeScene(commandBuffer: commandBuffer,
                    passDescriptor: scenePass,
                    size: CGSize(width: sceneWidth, height: sceneHeight),
                    time: time,
                    light: light, cam: camera)

        if sceneScale >= 0.999 {
            // Native or near-native: composite straight into the drawable.
            let postPass = MTLRenderPassDescriptor()
            postPass.colorAttachments[0].texture = target
            postPass.colorAttachments[0].loadAction = .dontCare
            postPass.colorAttachments[0].storeAction = .store

            encodePost(commandBuffer: commandBuffer,
                       scene: sceneColor,
                       passDescriptor: postPass,
                       height: Float(height),
                       sceneScale: sceneScale,
                       time: time)
        } else {
            // Very large display: run the post pass at scene resolution, then
            // upscale it. The expensive 15-tap post never touches 8K pixels.
            guard ensurePostTarget(width: sceneWidth, height: sceneHeight),
                  let postColor else { return }

            let postPass = MTLRenderPassDescriptor()
            postPass.colorAttachments[0].texture = postColor
            postPass.colorAttachments[0].loadAction = .dontCare
            postPass.colorAttachments[0].storeAction = .store

            encodePost(commandBuffer: commandBuffer,
                       scene: sceneColor,
                       passDescriptor: postPass,
                       height: Float(height),
                       sceneScale: sceneScale,
                       time: time)

            let upscalePass = MTLRenderPassDescriptor()
            upscalePass.colorAttachments[0].texture = target
            upscalePass.colorAttachments[0].loadAction = .dontCare
            upscalePass.colorAttachments[0].storeAction = .store

            encodeBlit(commandBuffer: commandBuffer,
                       source: postColor,
                       passDescriptor: upscalePass)
        }
    }

    private func ensurePostTarget(width: Int, height: Int) -> Bool {
        if width == postWidth, height == postHeight, postColor != nil {
            return true
        }

        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb,
                                                            width: width,
                                                            height: height,
                                                            mipmapped: false)
        desc.usage = [.renderTarget, .shaderRead]
        desc.storageMode = .private

        guard let texture = context.device.makeTexture(descriptor: desc) else { return false }
        postColor = texture
        postWidth = width
        postHeight = height
        return true
    }

    private func encodeBlit(commandBuffer: MTLCommandBuffer,
                            source: MTLTexture,
                            passDescriptor: MTLRenderPassDescriptor) {
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: passDescriptor) else { return }
        encoder.label = "Evolving upscale"
        encoder.setRenderPipelineState(blitPipeline)
        encoder.setFragmentTexture(source, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    /// Caps the scene pass at roughly 6 MP. Above that the scene is rendered
    /// smaller and upscaled by the post pass, which keeps frame rate on 5K/6K
    /// displays without touching the simulation.
    func renderScale(width: Int, height: Int) -> Float {
        let pixels = Float(width * height)
        let budget: Float = 5_500_000
        // Keep the scene under ~30 ms: mild supersampling on small panels,
        // native on a laptop display, and a graceful step down on 4K/6K.
        let base: Float
        if pixels <= 4_500_000 { base = 1.35 }
        else if pixels <= 6_500_000 { base = 1.15 }
        else if pixels <= 9_000_000 { base = 1.00 }
        else { base = max(0.48, sqrt(budget / pixels)) }
        return min(1.35, max(0.50, base * dynamicScale))
    }

    private func ensureSceneTargets(width: Int, height: Int) -> Bool {
        if width == sceneWidth, height == sceneHeight,
           sceneColor != nil, msaaColor != nil, msaaDepth != nil {
            return true
        }

        // Single-sample resolve target that the post pass samples.
        let resolveDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb,
                                                                   width: width,
                                                                   height: height,
                                                                   mipmapped: false)
        resolveDesc.usage = [.renderTarget, .shaderRead]
        resolveDesc.storageMode = .private

        let colorDesc = MTLTextureDescriptor()
        colorDesc.textureType = .type2DMultisample
        colorDesc.pixelFormat = .bgra8Unorm_srgb
        colorDesc.width = width
        colorDesc.height = height
        colorDesc.sampleCount = Renderer.msaaSampleCount
        colorDesc.usage = [.renderTarget]
        colorDesc.storageMode = .private

        let depthDesc = MTLTextureDescriptor()
        depthDesc.textureType = .type2DMultisample
        depthDesc.pixelFormat = .depth32Float
        depthDesc.width = width
        depthDesc.height = height
        depthDesc.sampleCount = Renderer.msaaSampleCount
        depthDesc.usage = [.renderTarget]
        depthDesc.storageMode = .private

        guard let resolve = context.device.makeTexture(descriptor: resolveDesc),
              let msaa = context.device.makeTexture(descriptor: colorDesc),
              let depth = context.device.makeTexture(descriptor: depthDesc) else {
            return false
        }

        sceneColor = resolve
        msaaColor = msaa
        msaaDepth = depth
        sceneWidth = width
        sceneHeight = height
        return true
    }

    private func encodePost(commandBuffer: MTLCommandBuffer,
                            scene: MTLTexture,
                            passDescriptor: MTLRenderPassDescriptor,
                            height: Float,
                            sceneScale: Float,
                            time: Float) {
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: passDescriptor) else { return }
        encoder.label = "Evolving post"

        // The blur radius is expressed in pixels at 1000 px tall, so the look is
        // identical whether we are drawing a 1600×1000 still or a 6 MP display.
        let scale = max(height / 1000.0, 0.5)
        let warmth = currentTwilight.y - currentTwilight.x * 0.45
        let saturation = 1.04 - currentNight * 0.07 - weatherIntensity * 0.19
        let contrast = 1.03 - currentNight * 0.045 - weatherIntensity * 0.065

        var uniforms = PostUniforms(
            params: SIMD4(0.50, 0.25, 0.30, 3.2 * scale),
            extra: SIMD4(time, 0.30, 0.62 * currentNight, 0),
            view: SIMD4(sceneScale, 0.0025, 0, 0),
            grade: SIMD4(warmth, contrast, saturation, 0.29)
        )

        encoder.setRenderPipelineState(postPipeline)
        encoder.setFragmentTexture(scene, index: 0)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<PostUniforms>.stride, index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    private func encodeScene(commandBuffer: MTLCommandBuffer,
                             passDescriptor: MTLRenderPassDescriptor,
                             size: CGSize,
                             time: Float,
                             light: SolarLight, cam: Camera) {
        guard size.width > 0, size.height > 0 else { return }
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: passDescriptor) else { return }
        encoder.label = "Evolving frame"

        let aspect = Float(size.width / size.height)
        towerDraws.removeAll(keepingCapacity: true)
        lastCameraTime = time
        lastRenderedCamera = cam
        let view = lookAt(eye: cam.eye, center: cam.target, up: SIMD3(0, 1, 0))
        let projection = perspective(fovyRadians: degreesToRadians(cam.fov),
                                     aspect: aspect, near: 0.004, far: 30)

        let weather = weatherState()
        weatherIntensity = weather.intensity
        weatherIsSnow = weather.snow

        // Still-frame debugging aids. They cost nothing in the normal path.
        let debug = ProcessInfo.processInfo.environment
        let riverView = riverReviewMode ?? debug["EVOLVING_RIVER_VIEW"] ?? ""
        let hideRiver = debug["EVOLVING_HIDE_RIVER"] == "1" || ["banks", "terrain"].contains(riverView)
        let hideBanks = debug["EVOLVING_HIDE_BANKS"] == "1" || ["water", "wire", "terrain"].contains(riverView)
        let debugShadow: Float
        if validationWaterMesh != nil { debugShadow = 1 }
        else if riverView == "flat" { debugShadow = 7 }
        else if riverView == "height" { debugShadow = 6 }
        else if riverView == "depth" { debugShadow = 5 }
        else if debug["EVOLVING_NO_SHADOW"] == "1" { debugShadow = 1 }
        else if debug["EVOLVING_RIVER_MAGENTA"] == "1" { debugShadow = 2 }
        else if debug["EVOLVING_RIVER_UV"] == "1" { debugShadow = 3 }
        else if debug["EVOLVING_RIVER_FOAM"] == "1" { debugShadow = 4 }
        else { debugShadow = 0 }

        var uniforms = FrameUniforms(
            viewProjection: projection * view,
            lightViewProjection: currentLightVP,
            inverseViewProjection: simd_inverse(projection * view),
            cameraAndTime: SIMD4(cam.eye.x, cam.eye.y, cam.eye.z, time),
            sunAndPad: SIMD4(light.direction, light.elevation),
            night: SIMD4(light.night, season(), 1, weather.intensity),
            shadow: SIMD4(1.0 / Float(shadowSize), 0.0015, 0.00012, debugShadow),
            closeLightViewProjection: currentCloseLightVP,
            closeShadow: SIMD4(1.0 / Float(closeShadowSize), 0.00070, 0.00010, validationLegacyWaterDepth ? 1 : 0),
            twilight: SIMD4(light.twilight.x, light.twilight.y,
                            lampGrid == nil && informationLampGrid == nil ? 0 : Float(Self.lampGridSide),
                            weather.snow ? 0 : weather.intensity)
        )
        if Era.at(reviewYear) == .information {
            let evening = smoothstep(16,19,light.hour) * (1-smoothstep(21,24,light.hour))
            uniforms.atmosphere = SIMD4(1,weather.snow ? weather.intensity : 0,0.22+0.56*evening,0)
        }
        lastReviewView = RiverReviewView(seed: reviewSeed, year: reviewYear, hour: light.hour,
            season: uniforms.night.y, precipitation: weather.intensity, snow: weather.snow,
            animationTime: time, eye: [cam.eye.x, cam.eye.y, cam.eye.z],
            target: [cam.target.x, cam.target.y, cam.target.z], fov: cam.fov,
            width: reviewViewport.width, height: reviewViewport.height)
        currentNight = light.night
        currentTwilight = light.twilight

        updateTraffic(time: time, camera: cam, sunElevation: light.elevation)
        updateWeather(time: time, camera: cam)

        // Sky.
        encoder.setRenderPipelineState(skyPipeline)
        encoder.setDepthStencilState(depthDisabled)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<FrameUniforms>.stride, index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        // Opaque geometry.
        encoder.setRenderPipelineState(meshPipeline)
        encoder.setDepthStencilState(depthWriting)
        encoder.setCullMode(.back)
        encoder.setFrontFacing(.counterClockwise)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<FrameUniforms>.stride, index: 1)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<FrameUniforms>.stride, index: 1)
        if let lampGrid = informationLampGrid ?? lampGrid {
            encoder.setFragmentBuffer(lampGrid, offset: 0, index: 4)
        } else {
            var dark = SIMD4<Float>.zero
            encoder.setFragmentBytes(&dark, length: MemoryLayout<SIMD4<Float>>.stride, index: 4)
        }
        submittedHearthLights = HearthEffects.lights(hearthSources, eye: cam.eye, time: time,
            dusk: smoothstep(0.07, 0.80, light.night), rain: weatherIntensity)
        var lights = [SIMD4<Float>(Float(submittedHearthLights.count), 0, 0, 0)] + submittedHearthLights
        lights += Array(repeating: .zero, count: 5 - lights.count)
        lights.withUnsafeBytes { bytes in
            encoder.setFragmentBytes(bytes.baseAddress!, length: bytes.count, index: 3)
        }
        encoder.setFragmentTexture(shadowMap, index: 1)
        encoder.setFragmentTexture(closeShadowMap, index: 4)

        encoder.setVertexBuffer(identityBatch.buffer, offset: 0, index: 2)
        encoder.setFragmentTexture(groundAlbedo, index: 6)
        encoder.setFragmentTexture(groundNormal, index: 7)
        encoder.setFragmentTexture(rockAlbedo, index: 8)
        encoder.setFragmentTexture(rockNormal, index: 9)
        encoder.setFragmentTexture(groundFine, index: 12)
        encoder.setFragmentTexture(groundFineNormal, index: 13)
        encoder.setFragmentTexture(scene.submittedHeightTexture, index: 14)
        if !["water", "wire", "flat", "depth", "height"].contains(riverView) {
            draw(scene.terrainMesh, with: encoder, instances: 1)
        }

        if let buffer = bankIdentityBuffer {
            encoder.setVertexBuffer(buffer, offset: 0, index: 2)
        }
        if !hideBanks {
            if let banks = scene.riverBankMesh { draw(banks, with:encoder,instances:1) }
        }

        if riverView.isEmpty {
        if let yards = scene.yardMesh, let buffer = yardIdentityBuffer {
            encoder.setVertexBuffer(buffer, offset: 0, index: 2)
            draw(yards, with: encoder, instances: 1)
        }
        for access in [scene.bronzeAccessMesh, scene.bronzeCommunal?.ground,
                       scene.classicalArena?.ground, scene.classicalArena?.banks].compactMap({ $0 }) {
            guard let buffer = yardIdentityBuffer else { break }
            encoder.setVertexBuffer(buffer, offset: 0, index: 2)
            draw(access, with: encoder, instances: 1)
        }
        for enclosure in [scene.bronzeEnclosureMesh, scene.bronzeCommunal?.banks].compactMap({ $0 }) {
            guard let buffer = enclosureIdentityBuffer else { break }
            encoder.setVertexBuffer(buffer, offset: 0, index: 2)
            draw(enclosure, with: encoder, instances: 1)
        }
        if let harvestMesh, let buffer = fieldIdentityBuffer {
            encoder.setVertexBuffer(buffer, offset: 0, index: 2)
            draw(harvestMesh, with: encoder, instances: 1)
        }
        if let fields = scene.fieldMesh, let buffer = fieldIdentityBuffer {
            encoder.setVertexBuffer(buffer, offset: 0, index: 2)
            draw(fields, with: encoder, instances: 1)
        }
        if let beds = scene.cerealMesh, let buffer = cerealIdentityBuffer {
            encoder.setVertexBuffer(buffer, offset: 0, index: 2)
            draw(beds, with: encoder, instances: 1)
        }
        // Roads sit just above the terrain and below the buildings.
        if let streets = scene.streetMesh {
            if let buffer = streetIdentityBuffer {
                encoder.setVertexBuffer(buffer, offset: 0, index: 2)
            }
            draw(streets, with: encoder, instances: 1)
        }
        if let paving = scene.classicalPavingMesh, let buffer = streetIdentityBuffer {
            encoder.setVertexBuffer(buffer, offset: 0, index: 2)
            draw(paving, with: encoder, instances: 1)
        }
        if let approach = scene.classicalApproachMesh, let buffer = streetIdentityBuffer {
            encoder.setVertexBuffer(buffer, offset: 0, index: 2)
            draw(approach, with: encoder, instances: 1)
        }
        if let aqueduct = scene.classicalAqueductMesh, let buffer = streetIdentityBuffer {
            encoder.setVertexBuffer(buffer, offset: 0, index: 2)
            draw(aqueduct, with: encoder, instances: 1)
        }
        if let landing = scene.classicalLandingMesh, let buffer = landingIdentityBuffer {
            encoder.setVertexBuffer(buffer, offset: 0, index: 2)
            draw(landing, with: encoder, instances: 1)
        }
        if let roads = scene.roadMesh {
            if let buffer = roadIdentityBuffer {
                encoder.setVertexBuffer(buffer, offset: 0, index: 2)
            }
            draw(roads, with: encoder, instances: 1)
        }
        }
        if let buffer = riverIdentityBuffer {
            encoder.setVertexBuffer(buffer, offset: 0, index: 2)
        }
        if !hideRiver {
            if riverView == "wire" { encoder.setTriangleFillMode(.lines) }
            if let river = validationWaterMesh ?? scene.riverMesh { draw(river,with:encoder,instances:1) }
            // Material overrides inspect the same coastal faces once, using
            // the river diagnostic pipeline instead of the ocean pipeline.
            if !riverView.isEmpty, let coast = scene.coastalRiverMesh { draw(coast,with:encoder,instances:1) }
            encoder.setTriangleFillMode(.fill)
        }
        if riverView.isEmpty {
        if let fill = runwayShoulders, let identity = railIdentityBuffer {
            encoder.setVertexBuffer(identity, offset: 0, index: 2)
            draw(fill, with: encoder, instances: 1)
        }
        if let rail = scene.railMesh {
            if let buffer = railIdentityBuffer {
                encoder.setVertexBuffer(buffer, offset: 0, index: 2)
            }
            draw(rail, with: encoder, instances: 1)
        }

        if signPlateBatch.count > 0 {
            if let signAtlas {
                encoder.setFragmentTexture(signAtlas, index: 10)
            }
            encoder.setVertexBuffer(signPlateBatch.buffer, offset: 0, index: 2)
            draw(signPlateBatch.mesh, with: encoder, instances: signPlateBatch.count)
        }
        if townSignBatch.count > 0 {
            if let texture = townSignTexture {
                encoder.setFragmentTexture(texture, index: 11)
            }
            encoder.setVertexBuffer(townSignBatch.buffer, offset: 0, index: 2)
            draw(townSignBatch.mesh, with: encoder, instances: townSignBatch.count)
        }

        if Era.at(reviewYear) == .modern && busFurniture.count > 0 {
            encoder.setVertexBuffer(busFurniture.buffer, offset: 0, index: 2)
            draw(busFurniture.mesh, with: encoder, instances: busFurniture.count)
        }
        if domePanels.count > 0, let drums = domeDrums {
            for batch in [domePanels,drums] {
                encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                draw(batch.mesh, with: encoder, instances: batch.count)
            }
        }
        if towerFrame.count > 0, let tank = towerTank {
            for batch in [towerFrame,tank] {
                encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                draw(batch.mesh, with: encoder, instances: batch.count)
            }
        }
        if farmBoxes.count > 0, let rounds = farmRounds {
            for batch in [farmBoxes,rounds] {
                encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                draw(batch.mesh, with: encoder, instances: batch.count)
            }
        }
        if gardenLifeBatch.count > 0 {
            encoder.setVertexBuffer(gardenLifeBatch.buffer, offset: 0, index: 2)
            draw(gardenLifeBatch.mesh, with: encoder, instances: gardenLifeBatch.count)
        }
        if leisureBatch.count > 0 {
            encoder.setVertexBuffer(leisureBatch.buffer, offset: 0, index: 2)
            draw(leisureBatch.mesh, with: encoder, instances: leisureBatch.count)
        }
        if informationWalkerBatch.count > 0 {
            encoder.setVertexBuffer(informationWalkerBatch.buffer, offset: 0, index: 2)
            draw(informationWalkerBatch.mesh, with: encoder, instances: informationWalkerBatch.count)
        }
        if modernWalkerBatch.count > 0 {
            encoder.setVertexBuffer(modernWalkerBatch.buffer, offset: 0, index: 2)
            draw(modernWalkerBatch.mesh, with: encoder, instances: modernWalkerBatch.count)
        }
        if !services.isEmpty {
            encoder.setVertexBuffer(serviceBatch.buffer, offset: 0, index: 2)
            draw(serviceBatch.mesh, with: encoder, instances: serviceBatch.count)
            if let batch = serviceWheels, batch.count > 0 {
                encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                draw(batch.mesh, with: encoder, instances: batch.count)
            }
        }
        if (powerLine != nil || energy != nil) && powerBatch.count > 0 {
            encoder.setVertexBuffer(powerBatch.buffer, offset: 0, index: 2)
            draw(powerBatch.mesh, with: encoder, instances: powerBatch.count)
        }
        if factory != nil, let batch = factoryWheels, batch.count > 0 {
            encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
            draw(batch.mesh, with: encoder, instances: batch.count)
        }
        if factory != nil && factoryBatch.count > 0 {
            encoder.setVertexBuffer(factoryBatch.buffer, offset: 0, index: 2)
            draw(factoryBatch.mesh, with: encoder, instances: factoryBatch.count)
        }
        if airport != nil && airBatch.count > 0 {
            encoder.setVertexBuffer(airBatch.buffer, offset: 0, index: 2)
            draw(airBatch.mesh, with: encoder, instances: airBatch.count)
        }
        if modernPort != nil, let batch = coasterBatch, batch.count > 0 {
            encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
            draw(batch.mesh, with: encoder, instances: batch.count)
        }
        if ferry != nil, let batch = ferryBatch, batch.count > 0 {
            encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
            draw(batch.mesh, with: encoder, instances: batch.count)
            encoder.setVertexBuffer(terminalBatch.buffer, offset: 0, index: 2)
            draw(terminalBatch.mesh, with: encoder, instances: terminalBatch.count)
        }
        if (modernPort != nil || ferry != nil) && portBatch.count > 0 {
            encoder.setVertexBuffer(portBatch.buffer, offset: 0, index: 2)
            draw(portBatch.mesh, with: encoder, instances: portBatch.count)
        }
        if Era.at(reviewYear) == .modern && motorLights.count > 0 {
            encoder.setVertexBuffer(motorLights.buffer, offset: 0, index: 2)
            draw(motorLights.mesh, with: encoder, instances: motorLights.count)
        }
        for batch in [boxBatch, gableBatch, archBatch, roadPropBatch, roadPropGableBatch, catEyeBatch, crestBatch, emblemBatch, trafficLightBatch, treeBatch, broadleafBatch, neighbourhoodTrees, coneBatch, lampBatch, carBatch, cartBatch, boatHullBatch, boatSailBatch, trainBatch, birdBatch, personBatch, personHeadBatch, personHeadBrimBatch, personLegBatch, personArmBatch, carryBatch, animalBatch] where batch.count > 0 {
            encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
            draw(batch.mesh, with: encoder, instances: batch.count)
        }

        if [.classical, .medieval, .renaissance].contains(Era.at(reviewYear)),
           let batch = classicalCartBatch, batch.count > 0 {
            encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
            draw(batch.mesh, with: encoder, instances: batch.count)
        }

        if let buildingAtlas {
            encoder.setFragmentTexture(buildingAtlas, index: 2)
            encoder.setFragmentTexture(buildingNormal, index: 3)
            encoder.setFragmentTexture(buildingRoughness, index: 5)
            if freight != nil || modernRail != nil {
                for (part, batch) in freightBatches where batch.count > 0 && (freight != nil || part == .axle) {
                    encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                    draw(batch.mesh, with: encoder, instances: batch.count)
                }
            }
            if Era.at(reviewYear) == .modern {
                for (_, batch) in motorBatches where batch.count > 0 {
                    encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                    draw(batch.mesh, with: encoder, instances: batch.count)
                }
            } else if Era.at(reviewYear) == .information {
                for (_, batch) in informationMotors where batch.count > 0 {
                    encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                    draw(batch.mesh, with: encoder, instances: batch.count)
                }
            }
            for entry in buildingBatches where entry.batch.count > 0 {
                drawBuilding(entry, encoder: encoder, eye: cam.eye, record: true)
            }
            let era = Era.at(reviewYear)
            if era == .neolithic || era == .bronze {
                for (_, batch) in cerealBatches where batch.count > 0 {
                    encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                    draw(batch.mesh, with: encoder, instances: batch.count)
                }
            }
            if era == .neolithic {
                for (_, batch) in neolithicPeopleBatches where batch.count > 0 {
                    encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                    draw(batch.mesh, with: encoder, instances: batch.count)
                }
            }
            if era.rawValue <= Era.renaissance.rawValue {
                for (_, batch) in livestockBatches where batch.count > 0 {
                    encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                    draw(batch.mesh, with: encoder, instances: batch.count)
                }
            }
            if era == .bronze {
                for (_, batch) in bronzePeopleBatches where batch.count > 0 {
                    encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                    draw(batch.mesh, with: encoder, instances: batch.count)
                }
            }
            if era == .classical {
                for (_, batch) in classicalPeopleBatches where batch.count > 0 {
                    encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                    draw(batch.mesh, with: encoder, instances: batch.count)
                }
            }
            if era == .medieval {
                for (_, batch) in medievalPeopleBatches where batch.count > 0 {
                    encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                    draw(batch.mesh, with: encoder, instances: batch.count)
                }
            }
            if era == .industrial {
                for batch in industrialActivityBatches where batch.count > 0 {
                    encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                    draw(batch.mesh, with: encoder, instances: batch.count)
                }
            }
            if era == .renaissance {
                for batch in renaissanceWorkerBatches where batch.count > 0 {
                    encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                    draw(batch.mesh, with: encoder, instances: batch.count)
                }
            }
        }

        if riverView.isEmpty, renaissanceMill != nil || industrialRenaissanceLandmark?.mill != nil,
           let wheel = renaissanceWheelBatch, wheel.count > 0 {
            encoder.setVertexBuffer(wheel.buffer, offset: 0, index: 2)
            draw(wheel.mesh, with: encoder, instances: wheel.count)
        }

        // Smoke: blended, depth tested, no depth writes.
        if smokeBatch.count > 0 || sprayBatch.count > 0 {
            encoder.setRenderPipelineState(smokePipeline)
            encoder.setDepthStencilState(waterDepthState)
            encoder.setCullMode(.back)
            for batch in [smokeBatch, sprayBatch] where batch.count > 0 {
                encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                draw(batch.mesh, with: encoder, instances: batch.count)
            }
        }

        // Water last: blended, depth tested, no depth writes.
        encoder.setRenderPipelineState(waterPipeline)
        encoder.setDepthStencilState(waterDepthState)
        encoder.setVertexBuffer(identityBatch.buffer, offset: 0, index: 2)
        encoder.setFragmentTexture(scene.heightTexture, index: 0)
        draw(scene.waterMesh, with: encoder, instances: 1)
        if !hideRiver, let coast = scene.coastalRiverMesh { draw(coast,with:encoder,instances:1) }

        }
        // Weather particles sit in front of the finished scene.
        if weatherIntensity > 0.01 {
            let batch = weatherIsSnow ? snowBatch : rainBatch
            if batch.count > 0 {
                encoder.setRenderPipelineState(weatherPipeline)
                encoder.setDepthStencilState(waterDepthState)
                encoder.setCullMode(.back)
                encoder.setVertexBuffer(batch.buffer, offset: 0, index: 2)
                draw(batch.mesh, with: encoder, instances: batch.count)
            }
        }

        encoder.endEncoding()
    }

    /// A one-instance buffer that supplies a single material id to a mesh that
    /// is drawn without instancing (terrain, roads, streets, rail).
    private static func makeIdentityBuffer(device: MTLDevice,
                                           material: Float) -> MTLBuffer? {
        var instance = InstanceData(model: matrix_identity_float4x4,
                                    color: SIMD4<Float>(1, 1, 1, 0),
                                    material: SIMD4<Float>(material, 0, 0, 0))
        return device.makeBuffer(bytes: &instance,
                                 length: MemoryLayout<InstanceData>.stride,
                                 options: .storageModeShared)
    }

    private func draw(_ mesh: Mesh, with encoder: MTLRenderCommandEncoder, instances: Int) {
        encoder.setVertexBuffer(mesh.vertexBuffer, offset: 0, index: 0)
        if let indices = mesh.indexBuffer {
            encoder.drawIndexedPrimitives(type: .triangle,
                                          indexCount: mesh.indexCount,
                                          indexType: .uint32,
                                          indexBuffer: indices,
                                          indexBufferOffset: 0,
                                          instanceCount: instances,
                                          baseVertex: 0,
                                          baseInstance: 0)
        } else {
            encoder.drawPrimitives(type: .triangle,
                                   vertexStart: 0,
                                   vertexCount: mesh.vertexCount,
                                   instanceCount: instances,
                                   baseInstance: 0)
        }
    }

    // MARK: - MTKViewDelegate

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let drawable = view.currentDrawable,
              let commandBuffer = context.queue.makeCommandBuffer() else {
            return
        }

        let now = CACurrentMediaTime()
        // Scene construction can take seconds. Anchor playback to the first drawable.
        if let offset = pendingReviewStart {
            startTime = now - Double(offset)
            pendingReviewStart = nil
        }
        let time = referenceAnimationTime ?? Float(now - startTime)
        encodeFrame(commandBuffer: commandBuffer,
                    target: drawable.texture,
                    time: time)

        commandBuffer.addCompletedHandler { buffer in
            if let error = buffer.error {
                NSLog("Evolving: frame error — \(error)")
            }
            if ProcessInfo.processInfo.environment["EVOLVING_GPU_LOG"] == "1" {
                let ms = (buffer.gpuEndTime - buffer.gpuStartTime) * 1000
                NSLog("Evolving gpu: %.2f ms", ms)
            }
        }
        if let presentations {
            drawable.addPresentedHandler { presentations.record($0.presentedTime) }
        }
        commandBuffer.present(drawable)
        commandBuffer.commit()
        framesDrawn &+= 1
    }
}
