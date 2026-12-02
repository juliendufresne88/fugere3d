// FeuFeuilles.swift — simulation GPU (compute) + rendu instancié des feuilles tropicales.
// Deux façons de dessiner :
//   • encodeDraw(into:) dans une passe existante (recommandé dans le jeu : passe HDR de GlobeRenderer,
//     après les opaques, pour que les feuilles passent DERRIÈRE les cocotiers et le relief) ;
//   • encodeOverlay(...) : passe autonome avec sa propre profondeur (banc d'essai, ou accroche simple
//     dans GlobeScene après renderer.encode — les feuilles sont alors toujours au premier plan).
import Foundation
import Metal
import simd

public final class FeuFeuilles {
    public let device: MTLDevice
    public var config: FeuConfig
    public private(set) var capacity: Int
    private let pSim: MTLComputePipelineState
    private var pDraw: [String: MTLRenderPipelineState] = [:]
    private let library: MTLLibrary
    private let dsLeaves: MTLDepthStencilState
    private var particles: MTLBuffer
    private var emitters: MTLBuffer
    private var emitterCount = 0
    private var uniforms = FeuUniforms()
    private var overlayDepth: MTLTexture?
    /// Soleil (direction VERS le soleil, repère monde) et intensité ; flash d'éclair additionnel.
    public var sunDir = SIMD3<Float>(-0.55, 0.65, 0.5)
    public var sunIntensity: Float = 1.0
    public var flash: Float = 0

    public init(device: MTLDevice, config: FeuConfig = FeuConfig()) throws {
        self.device = device
        self.config = config
        library = try device.makeLibrary(source: feuMetalSource, options: nil)
        guard let f = library.makeFunction(name: "feu_simuler") else { throw FeuErreur.metal("feu_simuler introuvable") }
        pSim = try device.makeComputePipelineState(function: f)
        let d = MTLDepthStencilDescriptor(); d.depthCompareFunction = .less; d.isDepthWriteEnabled = true
        dsLeaves = device.makeDepthStencilState(descriptor: d)!
        capacity = max(config.count, 1)
        particles = device.makeBuffer(length: capacity * feuParticleStride, options: .storageModePrivate)!
        emitters = device.makeBuffer(length: 256 * 16, options: .storageModeShared)!
        try reset()
    }

    /// Remet toutes les feuilles à zéro (elles repartent étalées dans le temps).
    public func reset() throws {
        capacity = max(config.count, 1)
        particles = device.makeBuffer(length: capacity * feuParticleStride, options: .storageModePrivate)!
        guard let q = device.makeCommandQueue(), let cb = q.makeCommandBuffer(), let b = cb.makeBlitCommandEncoder() else { throw FeuErreur.metal("file de commandes") }
        b.fill(buffer: particles, range: 0..<particles.length, value: 0); b.endEncoding(); cb.commit(); cb.waitUntilCompleted()
    }

    /// Points d'où tombent les feuilles : xyz = couronne d'un cocotier, w = hauteur du sol sous lui. 256 max.
    public func setEmitters(_ e: [SIMD4<Float>]) {
        emitterCount = min(e.count, 256)
        let p = emitters.contents().bindMemory(to: SIMD4<Float>.self, capacity: 256)
        for i in 0..<emitterCount { p[i] = e[i] }
    }

    /// Émetteurs à partir des cocotiers du jeu (GlobeIslandModel.palmSpecs, repère île) :
    /// couronne = base + haut × H + inclinaison × H ; passer `model` = islandModel si l'île bouge.
    public static func emitters(palms: [(base: SIMD3<Float>, height: Float, lean: SIMD3<Float>, seed: Int)],
                                model: simd_float4x4 = matrix_identity_float4x4) -> [SIMD4<Float>] {
        palms.map { p in
            let top = p.base + SIMD3(0, p.height, 0) + p.lean * p.height
            let wt = model * SIMD4(top, 1), wb = model * SIMD4(p.base, 1)
            return SIMD4(wt.x, wt.y, wt.z, wb.y)
        }
    }

    /// Avance la simulation de `dt` secondes (compute, une seule dispatch, 2 sous-pas internes).
    public func encodeSimulation(commandBuffer cb: MTLCommandBuffer, camera: FeuCamera, time: Float, dt: Float) {
        guard config.enabled else { return }
        fillUniforms(camera: camera, time: time, dt: min(max(dt, 0), 1.0 / 20))
        guard let e = cb.makeComputeCommandEncoder() else { return }
        e.label = "feuilles-simulation"
        e.setComputePipelineState(pSim)
        e.setBuffer(particles, offset: 0, index: 0)
        e.setBytes(&uniforms, length: MemoryLayout<FeuUniforms>.stride, index: 1)
        e.setBuffer(emitters, offset: 0, index: 2)
        let w = pSim.threadExecutionWidth
        e.dispatchThreads(MTLSize(width: capacity, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: w, height: 1, depth: 1))
        e.endEncoding()
    }

    /// Pipeline de dessin pour un format de couleur/profondeur donné. `srgbOut` = sortie gamma (cible 8 bits non linéaire).
    public func drawPipeline(color: MTLPixelFormat, depth: MTLPixelFormat = .depth32Float, srgbOut: Bool = false, sampleCount: Int = 1) throws -> MTLRenderPipelineState {
        let key = "\(color.rawValue)-\(depth.rawValue)-\(srgbOut)-\(sampleCount)"
        if let p = pDraw[key] { return p }
        let d = MTLRenderPipelineDescriptor()
        d.label = "feuilles"
        d.vertexFunction = library.makeFunction(name: "feu_feuilleVS")
        d.fragmentFunction = library.makeFunction(name: srgbOut ? "feu_feuilleFS_srgb" : "feu_feuilleFS")
        d.colorAttachments[0].pixelFormat = color
        d.depthAttachmentPixelFormat = depth
        d.rasterSampleCount = sampleCount
        let p = try device.makeRenderPipelineState(descriptor: d)
        pDraw[key] = p
        return p
    }

    /// Dessine les feuilles dans une passe déjà ouverte (profondeur testée ET écrite).
    public func encodeDraw(into e: MTLRenderCommandEncoder, pipeline: MTLRenderPipelineState) {
        guard config.enabled else { return }
        e.pushDebugGroup("feuilles")
        e.setRenderPipelineState(pipeline)
        e.setDepthStencilState(dsLeaves)
        e.setCullMode(.none)
        e.setVertexBuffer(particles, offset: 0, index: 0)
        e.setVertexBytes(&uniforms, length: MemoryLayout<FeuUniforms>.stride, index: 1)
        e.setFragmentBytes(&uniforms, length: MemoryLayout<FeuUniforms>.stride, index: 1)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: feuVerticesPerLeaf, instanceCount: capacity)
        e.popDebugGroup()
    }

    /// Passe autonome par-dessus `target` (contenu conservé), avec une profondeur à elle.
    public func encodeOverlay(commandBuffer cb: MTLCommandBuffer, target: MTLTexture, srgbOut: Bool) {
        guard config.enabled else { return }
        if overlayDepth == nil || overlayDepth!.width != target.width || overlayDepth!.height != target.height {
            let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: target.width, height: target.height, mipmapped: false)
            td.usage = .renderTarget; td.storageMode = .private
            overlayDepth = device.makeTexture(descriptor: td)
        }
        guard let pipe = try? drawPipeline(color: target.pixelFormat, srgbOut: srgbOut) else { return }
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = target
        rp.colorAttachments[0].loadAction = .load
        rp.colorAttachments[0].storeAction = .store
        rp.depthAttachment.texture = overlayDepth
        rp.depthAttachment.loadAction = .clear
        rp.depthAttachment.storeAction = .dontCare
        rp.depthAttachment.clearDepth = 1
        guard let e = cb.makeRenderCommandEncoder(descriptor: rp) else { return }
        e.label = "feuilles-surimpression"
        encodeDraw(into: e, pipeline: pipe)
        e.endEncoding()
    }

    /// Tampon GPU des feuilles (lecture seule) : passe d'ombre de contrib/feuilles-plus/1-ombres.
    public var feuillesPlusParticules: MTLBuffer { particles }

    /// Copie des feuilles vers le CPU (tests et statistiques du banc d'essai).
    public func readBack(commandQueue q: MTLCommandQueue) -> [SIMD4<Float>] {
        let n = capacity * feuParticleStride
        guard let shared = device.makeBuffer(length: n, options: .storageModeShared), let cb = q.makeCommandBuffer(),
              let b = cb.makeBlitCommandEncoder() else { return [] }
        b.copy(from: particles, sourceOffset: 0, to: shared, destinationOffset: 0, size: n); b.endEncoding()
        cb.commit(); cb.waitUntilCompleted()
        let p = shared.contents().bindMemory(to: SIMD4<Float>.self, capacity: capacity * 6)
        return Array(UnsafeBufferPointer(start: p, count: capacity * 6))
    }

    private func fillUniforms(camera c: FeuCamera, time: Float, dt: Float) {
        let th = tan(c.fovY * 0.5)
        uniforms.viewProj = c.viewProj
        uniforms.camPos = SIMD4(c.eye, time)
        uniforms.camRight = SIMD4(c.right, 0)
        uniforms.camUp = SIMD4(c.up, 0)
        uniforms.camFwd = SIMD4(c.forward, config.ambientGround)
        uniforms.sunDir = SIMD4(simd_normalize(sunDir), sunIntensity)
        uniforms.wind = SIMD4(config.wind, config.gust)
        uniforms.params = SIMD4(dt, config.scale, config.opacity, Float(capacity))
        uniforms.params2 = SIMD4(Float(emitterCount), emitterCount == 0 ? 1 : config.ambientShare, config.lifeMin, config.lifeMax)
        uniforms.ambient = SIMD4(config.ambientNear, config.ambientFar, th * c.aspect, th)
        uniforms.skyCol = SIMD4(config.skyColor, config.fogDensity)
        uniforms.sunCol = SIMD4(config.sunColor, flash)
    }
}

public enum FeuErreur: Error, CustomStringConvertible {
    case metal(String)
    public var description: String { switch self { case .metal(let s): return "Feuilles : Metal \(s)" } }
}
