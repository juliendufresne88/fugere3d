// EngloutissementFX.swift — système de particules GPU (calcul Metal) + fissures + éclairs + miroitement.
// Point d'entrée public bas niveau : s'insère dans la boucle de rendu existante de l'hôte.
//   let fx = try EngloutissementFX(device: dev)
//   fx.trigger(.debrisSeisme, at: t); fx.start(.fumeeVolcan, at: t + 2)
//   // à chaque image, après la scène opaque :
//   fx.encode(to: drawable.texture, depth: depthTex, commandBuffer: cb, time: t, camera: cam)
import Foundation
import Metal
import simd

@MainActor
public final class EngloutissementFX {
    public let device: MTLDevice
    public let config: EnglFXConfig
    /// Vrai si l'atlas n'a pas été trouvé (disques doux générés à la place).
    public private(set) var usingFallbackAtlas = false
    /// Dossier d'assets réellement utilisé (nil si atlas de secours).
    public private(set) var assetsDirectory: URL?

    // monde (modifiable à chaud)
    public var waterLevel: Float
    /// Enfoncement de l'île en mètres (0 = normale ; > hauteur du volcan = engloutie).
    public var islandSink: Float = 0
    public var wind: SIMD3<Float>
    /// Lueur de lave 0…1 (suit automatiquement `.lueurLave` en ~1,5 s ; lisible par l'hôte pour son éclairage).
    public private(set) var lavaGlow: Float = 0
    /// Intensité du flash des éclairs 0…1 pour l'image courante (à utiliser pour éclairer la scène hôte).
    public private(set) var flashIntensity: Float = 0
    /// Position monde du dernier éclair (sommet), pour un éventuel éclairage ponctuel de l'hôte.
    public private(set) var lastBoltTop: SIMD3<Float>?

    // GPU
    let library: MTLLibrary
    private let spawnPSO: MTLComputePipelineState
    private let updatePSO: MTLComputePipelineState
    private var renderPSOs: [UInt: (part: MTLRenderPipelineState, crack: MTLRenderPipelineState, bolt: MTLRenderPipelineState, shimmer: MTLRenderPipelineState)] = [:]
    private let atlas: MTLTexture
    private let dummyDepth: MTLTexture
    private var depthCopy: MTLTexture?
    private var colorCopy: MTLTexture?
    private let particles: MTLBuffer
    private let layerBuf: [MTLBuffer]
    private let frameBuf: [MTLBuffer]
    private let spawnBuf: [MTLBuffer]
    private let crackBuf: [MTLBuffer]
    private let segBuf: [MTLBuffer]
    private var slot = 0
    static let inFlight = 3
    static let maxSpawnPerFrame = 65_536
    static let maxSegments = 2048
    static let maxCracks = 8

    // état CPU
    private var layers: [EnglLayerDef]
    private var layerBase: [Int] = []
    private var layerCap: [Int] = []
    private var layerCursor: [UInt32]
    private var layerAcc: [Float]
    private var emitterAcc: [EnglEmitter: Float] = [:]
    private var params: [EnglEmitter: EnglEmitterParams] = [:]
    private var running: Set<EnglEmitter> = []
    private var spawned: [EnglEmitter: Int] = [:]
    private var pendingSpawns: [EnglSpawnGPU] = []
    private struct Event { var time: Double; var order: Int; var kind: Kind
        enum Kind { case start(EnglEmitter), stop(EnglEmitter), trigger(EnglEmitter, SIMD3<Float>?, Int?) } }
    private var events: [Event] = []
    private var eventOrder = 0
    private var cracks: [EnglCrackGPU] = []
    private var crackCounter: UInt32 = 0
    private struct Bolt { var start: Double; var strokes: [Double]; var segs: [EnglSegGPU]; var top: SIMD3<Float> }
    private var bolts: [Bolt] = []
    private var boltCounter: UInt32 = 0
    private var lastTime: Double?
    private var now: Double = 0
    private var seed: UInt32
    private var frame = EnglFrameGPU()
    private var segCount = 0
    public let totalCapacity: Int

    /// Compile les shaders (à l'exécution) et charge l'atlas. Lance EnglFXError si Metal échoue.
    public init(device: MTLDevice, config: EnglFXConfig = EnglFXConfig()) throws {
        self.device = device
        self.config = config
        self.waterLevel = config.waterLevel
        self.wind = config.wind
        self.seed = config.seed
        library = try EngloutissementFX.makeLibrary(device: device)
        guard let fs = library.makeFunction(name: "englSpawn"), let fu = library.makeFunction(name: "englUpdate") else {
            throw EnglFXError.shader("fonctions de calcul introuvables")
        }
        do {
            spawnPSO = try device.makeComputePipelineState(function: fs)
            updatePSO = try device.makeComputePipelineState(function: fu)
        } catch { throw EnglFXError.shader("pipeline de calcul : \(error)") }
        if let dir = EnglAssetLoader.resolveDirectory(config.assetsDirectory) {
            atlas = try EnglAssetLoader.loadAtlas(device: device, directory: dir)
            assetsDirectory = dir
        } else {
            atlas = try EnglAssetLoader.fallbackAtlas(device: device)
            usingFallbackAtlas = true
        }
        let dd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: 1, height: 1, mipmapped: false)
        dd.usage = .shaderRead; dd.storageMode = .private
        guard let dummy = device.makeTexture(descriptor: dd) else { throw EnglFXError.metal("texture de profondeur factice") }
        dummyDepth = dummy

        layers = EnglLayers.table
        var base = 0
        let scale = min(max(config.capacityScale, 0.25), 4)
        for l in layers {
            layerBase.append(base)
            let cap = max(16, Int(Float(l.capacity) * scale))
            layerCap.append(cap)
            base += cap
        }
        totalCapacity = base
        layerCursor = Array(repeating: 0, count: layers.count)
        layerAcc = Array(repeating: 0, count: layers.count)
        for e in EnglEmitter.allCases { params[e] = EnglEmitterParams.defaults(for: e); spawned[e] = 0 }

        let partBytes = MemoryLayout<EnglPartGPU>.stride * totalCapacity
        guard let pb = device.makeBuffer(length: partBytes, options: .storageModeShared) else { throw EnglFXError.metal("tampon de particules") }
        memset(pb.contents(), 0, partBytes)
        particles = pb
        func bufs(_ len: Int, _ name: String) throws -> [MTLBuffer] {
            try (0..<EngloutissementFX.inFlight).map { i in
                guard let b = device.makeBuffer(length: max(len, 16), options: .storageModeShared) else { throw EnglFXError.metal("tampon \(name)") }
                b.label = "engl.\(name).\(i)"; return b
            }
        }
        layerBuf = try bufs(MemoryLayout<EnglLayerGPU>.stride * layers.count, "couches")
        frameBuf = try bufs(MemoryLayout<EnglFrameGPU>.stride, "image")
        spawnBuf = try bufs(MemoryLayout<EnglSpawnGPU>.stride * EngloutissementFX.maxSpawnPerFrame, "emission")
        crackBuf = try bufs(MemoryLayout<EnglCrackGPU>.stride * EngloutissementFX.maxCracks, "fissures")
        segBuf = try bufs(MemoryLayout<EnglSegGPU>.stride * EngloutissementFX.maxSegments, "eclairs")
        pb.label = "engl.particules"
    }

    static func makeLibrary(device: MTLDevice) throws -> MTLLibrary {
        let opts = MTLCompileOptions()
        do { return try device.makeLibrary(source: englMetalSource, options: opts) }
        catch { throw EnglFXError.shader("compilation Metal à l'exécution : \(error)") }
    }

    // MARK: - API émetteurs

    public func params(for e: EnglEmitter) -> EnglEmitterParams { params[e] ?? .defaults(for: e) }
    public func setParams(_ p: EnglEmitterParams, for e: EnglEmitter) { params[e] = p }
    public func isRunning(_ e: EnglEmitter) -> Bool { running.contains(e) }

    /// Émission continue à partir de `time` (débit `params.rate`).
    public func start(_ e: EnglEmitter, at time: Double) { enqueue(time, .start(e)) }
    /// Arrête l'émission continue (les particules vivantes finissent leur vie).
    public func stop(_ e: EnglEmitter, at time: Double) { enqueue(time, .stop(e)) }
    /// Rafale ponctuelle à `time` : `count` (défaut `params.burst`) au point `origin` (défaut : position de config).
    public func trigger(_ e: EnglEmitter, at time: Double, origin: SIMD3<Float>? = nil, count: Int? = nil) {
        enqueue(time, .trigger(e, origin, count))
    }
    /// Arrête toutes les émissions continues et annule les événements à venir.
    public func stopAll() { running.removeAll(); events.removeAll() }

    /// Remet tout à zéro (particules, fissures, éclairs, compteurs). Même graine → même résultat.
    public func reset(seed newSeed: UInt32? = nil) {
        if let s = newSeed { seed = s } else { seed = config.seed }
        memset(particles.contents(), 0, particles.length)
        for i in layers.indices { layerCursor[i] = 0; layerAcc[i] = 0 }
        emitterAcc.removeAll(); running.removeAll(); events.removeAll(); cracks.removeAll(); bolts.removeAll()
        pendingSpawns.removeAll(); crackCounter = 0; boltCounter = 0; lastTime = nil; lavaGlow = 0; flashIntensity = 0
        islandSink = 0; waterLevel = config.waterLevel; wind = config.wind; segCount = 0; lastBoltTop = nil
        for e in EnglEmitter.allCases { spawned[e] = 0 }
    }

    private func enqueue(_ t: Double, _ k: Event.Kind) {
        eventOrder += 1
        events.append(Event(time: t, order: eventOrder, kind: k))
        events.sort { $0.time != $1.time ? $0.time < $1.time : $0.order < $1.order }
    }

    // MARK: - monde

    /// Hauteur de la surface de l'île en (x, z) (même formule que le shader), enfoncement compris.
    public func surfaceHeight(x: Float, z: Float) -> Float {
        let c = config
        let r = simd_length(SIMD2(x - c.islandCenter.x, z - c.islandCenter.z)) / c.islandRadius
        let h = r < 1 ? c.islandHeight * (1 - r * r) : -c.islandHeight * 2 * (r - 1)
        let vc = SIMD2(c.islandCenter.x + c.volcanoOffset.x, c.islandCenter.z + c.volcanoOffset.y)
        let rv = simd_length(SIMD2(x, z) - vc) / c.volcanoRadius
        let cr = c.craterRadius / c.volcanoRadius
        let cone: Float
        if rv > cr { cone = c.volcanoHeight * max(0, 1 - rv) }
        else { let q = rv / cr; cone = c.volcanoHeight * (1 - cr) - c.volcanoHeight * 0.12 * (1 - q * q) }
        return max(h + cone, -40) - islandSink
    }
    /// Centre du cratère (fond du cratère + 1 m), enfoncement compris.
    public var craterPosition: SIMD3<Float> {
        let x = config.islandCenter.x + config.volcanoOffset.x, z = config.islandCenter.z + config.volcanoOffset.y
        return SIMD3(x, surfaceHeight(x: x, z: z) + 1, z)
    }
    /// Vrai quand le cratère est passé sous le niveau de l'eau (île engloutie).
    public var craterSubmerged: Bool { craterPosition.y - 1 < waterLevel }
    /// Pied de la chute d'eau (config ou automatique à l'ouest).
    public var waterfallBase: SIMD3<Float> {
        if let w = config.waterfallBase { return w - SIMD3(0, islandSink, 0) }
        let a: Float = 2.75, r = config.islandRadius * 0.86
        let x = config.islandCenter.x + cos(a) * r, z = config.islandCenter.z + sin(a) * r
        return SIMD3(x, max(surfaceHeight(x: x, z: z), waterLevel) + 0.3, z)
    }
    /// Point de débarquement (config ou automatique sur la plage sud-est).
    public var landingPoint: SIMD3<Float> {
        if let l = config.landingPoint { return l - SIMD3(0, islandSink, 0) }
        let a: Float = 0.75, r = config.islandRadius * 0.9
        let x = config.islandCenter.x + cos(a) * r, z = config.islandCenter.z + sin(a) * r
        return SIMD3(x, max(surfaceHeight(x: x, z: z), waterLevel) + 0.05, z)
    }
    /// Ligne d'eau actuelle : centre (xz) et rayon de la partie émergée (0 si engloutie).
    public func waterline() -> (center: SIMD3<Float>, radius: Float) {
        let ic = config.islandCenter
        let vc = SIMD3(ic.x + config.volcanoOffset.x, waterLevel, ic.z + config.volcanoOffset.y)
        let domeUp = surfaceHeight(x: ic.x, z: ic.z) > waterLevel + 0.3
        let c = domeUp ? SIMD3(ic.x, waterLevel, ic.z) : vc
        var r = config.islandRadius * 1.2
        while r > 0 {
            var above = 0
            for k in 0..<16 {
                let a = Float(k) / 16 * 2 * .pi
                if surfaceHeight(x: c.x + cos(a) * r, z: c.z + sin(a) * r) > waterLevel { above += 1 }
            }
            if above >= 8 { return (c, r) }
            r -= 0.25
        }
        return (c, 0)
    }

    private func defaultOrigin(_ kind: EnglOriginKind) -> SIMD3<Float> {
        let ic = config.islandCenter
        switch kind {
        case .islandCore: let x = ic.x - 8, z = ic.z + 6; return SIMD3(x, surfaceHeight(x: x, z: z), z)
        case .crater: return craterPosition
        case .ashCloud: return craterPosition + SIMD3(0, 12, 0)
        case .lightningCloud: return craterPosition + SIMD3(wind.x * 2, 34, wind.z * 2)
        case .waterline: return waterline().center
        case .waterfall: return waterfallBase
        case .landing: return landingPoint
        }
    }

    // MARK: - statistiques (pour les tests ; lire après la fin du command buffer)

    /// Nombre total de particules émises (toutes couches de l'émetteur ; éclairs : nb d'éclairs ; fissures : nb de fissures).
    public func spawnedTotal(of e: EnglEmitter) -> Int { spawned[e] ?? 0 }
    /// Particules vivantes dans le tampon GPU (lecture CPU ; appeler après `waitUntilCompleted`).
    public func aliveCount(of e: EnglEmitter) -> Int { particleSamples(of: e).count }
    public func capacity(of e: EnglEmitter) -> Int { layers.indices.filter { layers[$0].emitter == e }.reduce(0) { $0 + layerCap[$1] } }
    public var activeCrackCount: Int { cracks.count }
    public var activeBoltSegmentCount: Int { segCount }
    public var pendingEventCount: Int { events.count }
    public func particleSamples(of e: EnglEmitter) -> [EnglParticleSample] {
        let p = particles.contents().bindMemory(to: EnglPartGPU.self, capacity: totalCapacity)
        var out: [EnglParticleSample] = []
        for li in layers.indices where layers[li].emitter == e {
            for i in layerBase[li]..<(layerBase[li] + layerCap[li]) where p[i].velLife.w > 0 {
                let q = p[i]
                out.append(EnglParticleSample(position: SIMD3(q.posAge.x, q.posAge.y, q.posAge.z),
                                              velocity: SIMD3(q.velLife.x, q.velLife.y, q.velLife.z), age: q.posAge.w, life: q.velLife.w))
            }
        }
        return out
    }
    /// Copie brute du tampon de particules (déterminisme).
    public func particleBufferSnapshot() -> Data { Data(bytes: particles.contents(), count: particles.length) }

    // MARK: - mise à jour (calcul GPU)

    /// Avance la simulation jusqu'à `time` et encode le calcul GPU (émission + intégration) dans `commandBuffer`.
    /// À appeler une fois par image (ou utiliser `encode(to:…)` qui l'appelle).
    public func update(commandBuffer: MTLCommandBuffer, time: Double) {
        slot = (slot + 1) % EngloutissementFX.inFlight
        let dt = Float(min(max(time - (lastTime ?? (time - 1.0 / 60.0)), 0), 0.1))
        lastTime = time
        now = time
        while let ev = events.first, ev.time <= time {
            events.removeFirst()
            switch ev.kind {
            case .start(let e): running.insert(e)
            case .stop(let e): running.remove(e)
            case .trigger(let e, let o, let n): burst(e, origin: o, count: n, at: ev.time)
            }
        }
        for e in EnglEmitter.allCases where running.contains(e) { continuous(e, dt: dt) }
        let target: Float = running.contains(.lueurLave) && !craterSubmerged ? 1 : 0
        lavaGlow += (target - lavaGlow) * (1 - exp(-dt / 0.6))
        updateBolts()
        cracks.removeAll { Double($0.b.z) + 2.5 < now }

        // couches GPU (paramètres appliqués)
        let lp = layerBuf[slot].contents().bindMemory(to: EnglLayerGPU.self, capacity: layers.count)
        for (i, d) in layers.enumerated() {
            let p = params[d.emitter] ?? .defaults(for: d.emitter)
            var g = d.gpu
            g.speed.x *= p.speedScale; g.speed.y *= p.speedScale; g.speed.z *= p.speedScale
            g.life.x *= p.lifeScale; g.life.y *= p.lifeScale
            g.life.z *= p.sizeScale; g.life.w *= p.sizeScale
            g.shape.w *= p.windFactor
            let tint = SIMD4<Float>(p.tint.x, p.tint.y, p.tint.z, p.opacity)
            g.color0 *= tint; g.color1 *= tint
            lp[i] = g
        }
        fillWorldUniforms(dt: dt)
        frameBuf[slot].contents().storeBytes(of: frame, as: EnglFrameGPU.self)

        let n = min(pendingSpawns.count, EngloutissementFX.maxSpawnPerFrame)
        if n > 0 {
            pendingSpawns.withUnsafeBytes { src in
                spawnBuf[slot].contents().copyMemory(from: src.baseAddress!, byteCount: n * MemoryLayout<EnglSpawnGPU>.stride)
            }
        }
        pendingSpawns.removeAll(keepingCapacity: true)
        guard let ce = commandBuffer.makeComputeCommandEncoder() else { return }
        ce.label = "engl.calcul"
        ce.setBuffer(particles, offset: 0, index: 0)
        ce.setBuffer(layerBuf[slot], offset: 0, index: 1)
        ce.setBuffer(frameBuf[slot], offset: 0, index: 3)
        if n > 0 {
            var cnt = UInt32(n)
            ce.setComputePipelineState(spawnPSO)
            ce.setBuffer(spawnBuf[slot], offset: 0, index: 2)
            ce.setBytes(&cnt, length: 4, index: 4)
            let w = spawnPSO.threadExecutionWidth
            ce.dispatchThreadgroups(MTLSize(width: (n + w - 1) / w, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: w, height: 1, depth: 1))
            ce.memoryBarrier(scope: .buffers)
        }
        var total = UInt32(totalCapacity)
        ce.setComputePipelineState(updatePSO)
        ce.setBytes(&total, length: 4, index: 4)
        let w = updatePSO.threadExecutionWidth
        ce.dispatchThreadgroups(MTLSize(width: (totalCapacity + w - 1) / w, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: w, height: 1, depth: 1))
        ce.endEncoding()
    }

    private func fillWorldUniforms(dt: Float) {
        let c = config
        frame.camPos.w = Float(now)
        frame.camRight.w = dt
        frame.camUp.w = flashIntensity
        frame.wind = SIMD4(wind, c.softDistance)
        frame.island = SIMD4(c.islandCenter.x, c.islandCenter.z, c.islandRadius, c.islandHeight)
        frame.volcano = SIMD4(c.islandCenter.x + c.volcanoOffset.x, c.islandCenter.z + c.volcanoOffset.y, c.volcanoRadius, c.volcanoHeight)
        frame.world = SIMD4(waterLevel, islandSink, c.craterRadius, lavaGlow)
        frame.shimmer = SIMD4(craterPosition, c.heatShimmer ? lavaGlow : 0)
        frame.counts = SIMD4(Float(cracks.count), 14, -40, 0)
    }

    private func layerIndices(_ e: EnglEmitter) -> [Int] { layers.indices.filter { layers[$0].emitter == e && layers[$0].rateRatio + layers[$0].burstRatio > 0 } }

    private func continuous(_ e: EnglEmitter, dt: Float) {
        let p = params(for: e)
        switch e {
        case .fissures, .eclairs:
            var acc = (emitterAcc[e] ?? 0) + p.rate * dt
            while acc >= 1 { acc -= 1; burst(e, origin: nil, count: 1, at: now) }
            emitterAcc[e] = acc
        default:
            for li in layerIndices(e) {
                layerAcc[li] += p.rate * layers[li].rateRatio * dt
                let k = Int(layerAcc[li]); layerAcc[li] -= Float(k)
                if k > 0 { emit(layer: li, count: k, origin: p.origin, params: p) }
            }
        }
    }

    private func burst(_ e: EnglEmitter, origin: SIMD3<Float>?, count: Int?, at t: Double) {
        let p = params(for: e)
        switch e {
        case .fissures: addCracks(count ?? p.burst, origin: origin ?? p.origin, params: p, at: t)
        case .eclairs: for _ in 0..<(count ?? p.burst) { addBolt(origin: origin ?? p.origin, params: p, at: t) }
        default:
            let n = count ?? p.burst
            for li in layerIndices(e) {
                let k = li == layerIndices(e).first ? n : Int((Float(n) * layers[li].burstRatio).rounded())
                emit(layer: li, count: k, origin: origin ?? p.origin, params: p)
            }
        }
    }

    private func emit(layer li: Int, count: Int, origin: SIMD3<Float>?, params p: EnglEmitterParams) {
        guard count > 0 else { return }
        let d = layers[li]
        // cratère sous l'eau : plus de fumée, cendres ni lave émises depuis le cratère
        if origin == nil && (d.originKind == .crater || d.originKind == .ashCloud) && craterSubmerged { return }
        var o = (origin ?? defaultOrigin(d.originKind)) + d.lift
        var radius = p.radius * d.radiusScale
        if d.originKind == .waterline && (p.radius <= 0 || d.radiusScale == 0) {
            let wlc = waterline()
            if origin == nil { o = wlc.center }
            radius = p.radius > 0 ? p.radius : max(wlc.radius, 6)
        }
        let n = min(count, layerCap[li])
        let e = d.emitter
        for _ in 0..<n {
            let s = layerBase[li] + Int(layerCursor[li] % UInt32(layerCap[li]))
            let sd = EnglRNG.hash(seed ^ (UInt32(li) &* 0x0100_0193) ^ EnglRNG.hash(layerCursor[li] &+ 0x51ED))
            layerCursor[li] &+= 1
            pendingSpawns.append(EnglSpawnGPU(a: SIMD4(UInt32(s), UInt32(li), sd, 0), origin: SIMD4(o, radius)))
        }
        spawned[e, default: 0] += n
    }

    // MARK: - fissures

    private func addCracks(_ n: Int, origin: SIMD3<Float>?, params p: EnglEmitterParams, at t: Double) {
        let o = origin ?? defaultOrigin(.islandCore)
        for _ in 0..<n {
            crackCounter &+= 1
            var rng = EnglRNG(EnglRNG.hash(seed ^ 0xC4AC_0000 ^ crackCounter))
            let a = rng.range(0, 2 * .pi), r = rng.range(0, p.radius * 0.6)
            let c = EnglCrackGPU(a: SIMD4(o.x + cos(a) * r, o.z + sin(a) * r, p.radius * rng.range(0.6, 1.0), Float(t)),
                                 b: SIMD4(2.5 * p.lifeScale, rng.range(0, 10), Float(t) + 14 * p.lifeScale, p.opacity))
            if cracks.count >= EngloutissementFX.maxCracks { cracks.removeFirst() }
            cracks.append(c)
        }
        spawned[.fissures, default: 0] += n
    }

    // MARK: - éclairs

    private func addBolt(origin: SIMD3<Float>?, params p: EnglEmitterParams, at t: Double) {
        boltCounter &+= 1
        var rng = EnglRNG(EnglRNG.hash(seed ^ 0xB017_0000 ^ boltCounter))
        let c = origin ?? defaultOrigin(.lightningCloud)
        let a = rng.range(0, 2 * .pi), rr = rng.range(0, p.radius)
        let top = c + SIMD3(cos(a) * rr, rng.range(-4, 4), sin(a) * rr)
        let end: SIMD3<Float>
        if rng.next() < 0.6 {   // vers la mer / l'île
            let b = rng.range(0, 2 * .pi), br = rng.range(5, 40)
            let x = top.x + cos(b) * br, z = top.z + sin(b) * br
            end = SIMD3(x, max(surfaceHeight(x: x, z: z), waterLevel), z)
        } else {                // dans le nuage
            let b = rng.range(0, 2 * .pi), br = rng.range(15, 32)
            end = top + SIMD3(cos(b) * br, rng.range(-10, 2), sin(b) * br)
        }
        var segs: [EnglSegGPU] = []
        var branches = 0
        func sub(_ A: SIMD3<Float>, _ B: SIMD3<Float>, _ disp: Float, _ depth: Int, _ width: Float, _ bright: Float) {
            if segs.count >= 600 { return }
            if depth == 0 { segs.append(EnglSegGPU(a: SIMD4(A, width), b: SIMD4(B, bright))); return }
            let axis = B - A
            var rnd = SIMD3(rng.range(-1, 1), rng.range(-1, 1), rng.range(-1, 1))
            let len = simd_length(axis)
            if len > 1e-4 { let u = axis / len; rnd -= u * simd_dot(rnd, u) }
            let mid = (A + B) * 0.5 + rnd * disp
            sub(A, mid, disp * 0.55, depth - 1, width, bright)
            sub(mid, B, disp * 0.55, depth - 1, width, bright)
            if depth >= 3 && branches < 7 && rng.next() < 0.33 {
                branches += 1
                let dir = simd_normalize(axis + SIMD3(rng.range(-1, 1), rng.range(-0.8, 0.2), rng.range(-1, 1)) * len * 0.6)
                let endB = mid + dir * len * rng.range(0.3, 0.6)
                sub(mid, endB, disp * 0.6, depth - 2, width * 0.5, bright * 0.55)
            }
        }
        sub(top, end, simd_length(end - top) * 0.18, 6, 0.35 * p.sizeScale, p.opacity)
        let nStrokes = 2 + Int(rng.next() * 2)
        var strokes: [Double] = [0]
        for k in 1..<nStrokes { strokes.append(Double(k) * Double(rng.range(0.06, 0.11))) }
        bolts.append(Bolt(start: t, strokes: strokes, segs: segs, top: top))
        lastBoltTop = top
        spawned[.eclairs, default: 0] += 1
        // halo dans le nuage (couche additive)
        let gl = EnglLayers.eclairLueur
        for _ in 0..<2 {
            let s = layerBase[gl] + Int(layerCursor[gl] % UInt32(layerCap[gl]))
            let sd = EnglRNG.hash(seed ^ 0x6C75_0000 ^ layerCursor[gl])
            layerCursor[gl] &+= 1
            pendingSpawns.append(EnglSpawnGPU(a: SIMD4(UInt32(s), UInt32(gl), sd, 0), origin: SIMD4(top, 3)))
        }
    }

    private func updateBolts() {
        bolts.removeAll { now - $0.start > 0.7 }
        var flash: Float = 0
        var n = 0
        let sp = segBuf[slot].contents().bindMemory(to: EnglSegGPU.self, capacity: EngloutissementFX.maxSegments)
        for b in bolts {
            let age = now - b.start
            var inten: Float = 0
            for s in b.strokes where age >= s { inten += Float(exp(-(age - s) * 22)) }
            inten = min(inten, 1.5)
            flash = max(flash, min(inten, 1))
            for s in b.segs where n < EngloutissementFX.maxSegments {
                var q = s; q.b.w *= inten; sp[n] = q; n += 1
            }
        }
        segCount = n
        flashIntensity = flash
        let cp = crackBuf[slot].contents().bindMemory(to: EnglCrackGPU.self, capacity: EngloutissementFX.maxCracks)
        for (i, c) in cracks.enumerated() { cp[i] = c }
    }

    // MARK: - rendu

    /// Mise à jour + dessin : `update(commandBuffer:time:)` puis `draw(to:…)`.
    /// - target : couleur de l'image (après la scène opaque). Le miroitement exige `framebufferOnly == false`.
    /// - depth : profondeur de la scène (depth32Float conseillé) pour particules douces + occlusion ; nil = sans.
    public func encode(to target: MTLTexture, depth: MTLTexture? = nil, commandBuffer: MTLCommandBuffer, time: Double, camera: EnglFXCamera) {
        update(commandBuffer: commandBuffer, time: time)
        draw(to: target, depth: depth, commandBuffer: commandBuffer, camera: camera)
    }

    func cameraUniforms(_ cam: EnglFXCamera, width: Int, height: Int) {
        let vp = cam.projection * cam.view
        frame.viewProj = vp
        frame.invViewProj = vp.inverse
        let inv = cam.view.inverse
        frame.camPos = SIMD4(inv.columns.3.x, inv.columns.3.y, inv.columns.3.z, frame.camPos.w)
        frame.camRight = SIMD4(simd_normalize(SIMD3(inv.columns.0.x, inv.columns.0.y, inv.columns.0.z)), frame.camRight.w)
        frame.camUp = SIMD4(simd_normalize(SIMD3(inv.columns.1.x, inv.columns.1.y, inv.columns.1.z)), frame.camUp.w)
        frame.camFwd = SIMD4(-simd_normalize(SIMD3(inv.columns.2.x, inv.columns.2.y, inv.columns.2.z)), frame.camFwd.w)
        frame.viewport = SIMD4(Float(width), Float(height), 1 / Float(width), 1 / Float(height))
    }

    /// Uniformes courants (pour le décor de prévisualisation).
    func frameForBackdrop(camera: EnglFXCamera, width: Int, height: Int) -> EnglFrameGPU {
        if lastTime == nil { fillWorldUniforms(dt: 0) }
        cameraUniforms(camera, width: width, height: height)
        return frame
    }

    private func pipelines(for fmt: MTLPixelFormat) throws -> (part: MTLRenderPipelineState, crack: MTLRenderPipelineState, bolt: MTLRenderPipelineState, shimmer: MTLRenderPipelineState) {
        if let p = renderPSOs[fmt.rawValue] { return p }
        func make(_ vs: String, _ fs: String, blend: Bool) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: vs)
            d.fragmentFunction = library.makeFunction(name: fs)
            d.colorAttachments[0].pixelFormat = fmt
            if blend {
                let c = d.colorAttachments[0]!
                c.isBlendingEnabled = true
                c.rgbBlendOperation = .add; c.alphaBlendOperation = .add
                c.sourceRGBBlendFactor = .one; c.destinationRGBBlendFactor = .oneMinusSourceAlpha
                c.sourceAlphaBlendFactor = .one; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            do { return try device.makeRenderPipelineState(descriptor: d) }
            catch { throw EnglFXError.shader("pipeline \(vs) : \(error)") }
        }
        let p = (part: try make("englPartVS", "englPartFS", blend: true),
                 crack: try make("englCrackVS", "englCrackFS", blend: true),
                 bolt: try make("englBoltVS", "englBoltFS", blend: true),
                 shimmer: try make("englShimmerVS", "englShimmerFS", blend: true))
        renderPSOs[fmt.rawValue] = p
        return p
    }

    /// Prépare les pipelines de rendu pour un format de couleur (sinon fait au premier `draw`).
    public func preparePipelines(colorPixelFormat: MTLPixelFormat) throws { _ = try pipelines(for: colorPixelFormat) }

    /// Dessine particules, fissures, éclairs et miroitement dans `target` (sans attache de profondeur :
    /// l'occlusion se fait en lisant `depth`). Appeler après `update` dans le même command buffer.
    public func draw(to target: MTLTexture, depth: MTLTexture? = nil, commandBuffer: MTLCommandBuffer, camera: EnglFXCamera) {
        guard let pso = try? pipelines(for: target.pixelFormat) else { return }
        cameraUniforms(camera, width: target.width, height: target.height)
        var depTex: MTLTexture = dummyDepth
        frame.camFwd.w = 0
        if let d = depth, d.width == target.width, d.height == target.height {
            if d.usage.contains(.shaderRead) { depTex = d; frame.camFwd.w = 1 }
            else if let copy = ensureCopy(&depthCopy, like: d), let bl = commandBuffer.makeBlitCommandEncoder() {
                bl.label = "engl.copie-profondeur"; bl.copy(from: d, to: copy); bl.endEncoding()
                depTex = copy; frame.camFwd.w = 1
            }
        }
        frameBuf[slot].contents().storeBytes(of: frame, as: EnglFrameGPU.self)

        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = target
        rp.colorAttachments[0].loadAction = .load
        rp.colorAttachments[0].storeAction = .store
        guard let re = commandBuffer.makeRenderCommandEncoder(descriptor: rp) else { return }
        re.label = "engl.particules"
        if !cracks.isEmpty {
            re.setRenderPipelineState(pso.crack)
            re.setVertexBuffer(crackBuf[slot], offset: 0, index: 0)
            re.setVertexBuffer(frameBuf[slot], offset: 0, index: 1)
            re.setFragmentBuffer(crackBuf[slot], offset: 0, index: 0)
            re.setFragmentBuffer(frameBuf[slot], offset: 0, index: 1)
            re.setFragmentTexture(depTex, index: 1)
            re.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 96 * 96 * 6, instanceCount: cracks.count)
        }
        re.setRenderPipelineState(pso.part)
        re.setVertexBuffer(particles, offset: 0, index: 0)
        re.setVertexBuffer(layerBuf[slot], offset: 0, index: 1)
        re.setVertexBuffer(frameBuf[slot], offset: 0, index: 2)
        re.setFragmentTexture(atlas, index: 0)
        re.setFragmentTexture(depTex, index: 1)
        re.setFragmentBuffer(frameBuf[slot], offset: 0, index: 0)
        for li in EnglLayers.drawOrder where layerCursor[li] > 0 {
            var base = UInt32(layerBase[li])
            re.setVertexBytes(&base, length: 4, index: 3)
            re.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: min(layerCap[li], Int(layerCursor[li])))
        }
        if segCount > 0 {
            re.setRenderPipelineState(pso.bolt)
            re.setVertexBuffer(segBuf[slot], offset: 0, index: 0)
            re.setVertexBuffer(frameBuf[slot], offset: 0, index: 1)
            re.setFragmentBuffer(frameBuf[slot], offset: 0, index: 1)
            re.setFragmentTexture(depTex, index: 1)
            re.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: segCount)
        }
        re.endEncoding()

        if config.heatShimmer, lavaGlow > 0.02, !target.isFramebufferOnly,
           let copy = ensureCopy(&colorCopy, like: target), let bl = commandBuffer.makeBlitCommandEncoder() {
            bl.label = "engl.copie-couleur"; bl.copy(from: target, to: copy); bl.endEncoding()
            let rp2 = MTLRenderPassDescriptor()
            rp2.colorAttachments[0].texture = target
            rp2.colorAttachments[0].loadAction = .load
            rp2.colorAttachments[0].storeAction = .store
            if let se = commandBuffer.makeRenderCommandEncoder(descriptor: rp2) {
                se.label = "engl.miroitement"
                se.setRenderPipelineState(pso.shimmer)
                se.setVertexBuffer(frameBuf[slot], offset: 0, index: 1)
                se.setFragmentBuffer(frameBuf[slot], offset: 0, index: 1)
                se.setFragmentTexture(copy, index: 0)
                se.setFragmentTexture(depTex, index: 1)
                se.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
                se.endEncoding()
            }
        }
    }

    private func ensureCopy(_ store: inout MTLTexture?, like t: MTLTexture) -> MTLTexture? {
        if let c = store, c.width == t.width, c.height == t.height, c.pixelFormat == t.pixelFormat { return c }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: t.pixelFormat, width: t.width, height: t.height, mipmapped: false)
        d.usage = .shaderRead; d.storageMode = .private
        store = device.makeTexture(descriptor: d)
        return store
    }
}
