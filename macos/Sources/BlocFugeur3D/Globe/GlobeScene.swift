// GlobeScene.swift — point d'entrée public sans fenêtre : pilote + rendu.
// À utiliser si l'app a déjà sa propre boucle MTKView ; sinon voir GlobeView.
import Foundation
import Metal
import QuartzCore
import simd

@MainActor
public final class GlobeScene {
    public let device: MTLDevice
    public let config: GlobeConfig
    private let director: GlobeDirector
    private let renderer: GlobeRenderer

    /* Accès options (contrib/interface) : correspond à renderer.vent.reglages.actif, etc. */
    var ventActif: Bool {
        get { renderer.vent.reglages.actif }
        set { renderer.vent.reglages.actif = newValue }
    }
    var ombresFeuillesActives: Bool {
        get { renderer.feuillesOmbres?.reglages.actif ?? false }
        set { renderer.feuillesOmbres?.reglages.actif = newValue }
    }
    var feuillesActives: Bool {
        get { renderer.feuillesActives }
        set { renderer.feuillesActives = newValue }
    }

    /// Gags de lentille en vrais objets 3D (contrib/camera-gags-3d, Mousse de nombril) ; nil = repli sur le calque 2D.
    private let gags3D: CameraGags3DRenderer?
    /// Vrai quand la passe 3D des gags remplace le calque 2D (TgOverlayView ne dessine alors plus LensOverlay).
    var gags3DActive: Bool { gags3D != nil }
    /// Sons des gags 3D v2 (synthèse locale CC0) — seulement avec TG_GAGS3D_SONS=1 : par défaut, les sons des gags
    /// restent ceux de GagAudioPlayer (2D / ElevenLabs), pour ne pas les jouer en double.
    private let gags3DSons: G3DSoundPlayer?
    private var gags3DPathLogged = false
    /// Gags 3D v3 : la profondeur de la scène (GlobeRenderer, depth32Float) leur est passée en LECTURE SEULE (réfraction selon
    /// la profondeur, soft particles près de l'île). TG_GAGS3D_PROFONDEUR=0 → comportement v2 exact.
    private let gags3DDepth: Bool
    private var gags3DDepthLogged = false

    /// Appelé une seule fois quand la scène de l'île est terminée (après le fondu au noir).
    public var onFinished: (() -> Void)? {
        get { director.onFinished }
        set { director.onFinished = newValue }
    }
    /// Appelé à chaque changement de phase.
    public var onPhaseChange: ((GlobePhase) -> Void)? {
        get { director.onPhaseChange }
        set { director.onPhaseChange = newValue }
    }
    public var phase: GlobePhase { director.phase }
    /// Jalon D : sons de l'histoire (accroche contrib/audio) et temps des gags de lentille (calque CG).
    var onCue: ((StoryCue) -> Void)? {
        get { director.onCue }
        set { director.onCue = newValue }
    }
    var lensTime: Float? { director.lastStory?.lensTime }
    var storyTime: Float? { director.lastStory?.time }
    var storyPhase: StoryPhase? { director.lastStory?.phase }
    func seekStory(_ s: Double, now t: Double) { director.seekStory(s, now: t) }

    /// Charge les shaders et les textures. Lance une erreur GlobeError si un asset manque.
    public init(device: MTLDevice, config: GlobeConfig = GlobeConfig()) throws {
        self.device = device
        self.config = config
        let dir = try GlobeAssetLoader.resolveDirectory(config.assetsDirectory)
        director = GlobeDirector(config: config)
        renderer = try GlobeRenderer(device: device, assetsDirectory: dir, island: director.island)
        renderer.reliefExaggeration = config.reliefExaggeration
        renderer.atmosphereStrength = config.atmosphereStrength
        renderer.exposure = config.exposure
        renderer.bloomStrength = config.bloomStrength
        renderer.raysStrength = config.sunRaysStrength
        if ProcessInfo.processInfo.environment["TG_GAGS_2D"] == "1" {
            gags3D = nil
        } else {
            do {
                let g = try CameraGags3DRenderer(device: device, assetsDirectory: Bundle.main.resourceURL?.appendingPathComponent("camera-gags-3d"))
                gags3D = g
                tgLog("gags 3D : prêts\(g.usingFallbackAtlas ? " (atlas de secours)" : "")")
            } catch {
                gags3D = nil
                tgLog("gags 3D : indisponibles (\(error)), calque 2D conservé")
            }
        }
        if gags3D != nil, ProcessInfo.processInfo.environment["TG_GAGS3D_SONS"] == "1", let p = G3DSoundPlayer() {
            gags3DSons = p.start() ? p : nil
            tgLog("gags 3D : sons v2 \(gags3DSons != nil ? "actifs" : "indisponibles (moteur audio)")")
        } else {
            gags3DSons = nil
        }
        gags3DDepth = gags3D != nil && ProcessInfo.processInfo.environment["TG_GAGS3D_PROFONDEUR"] != "0"
        renderer.keepDepthForGags = gags3DDepth
        if gags3D != nil { tgLog("gags 3D : profondeur de la scène \(gags3DDepth ? "prêtée (v3)" : "non prêtée (TG_GAGS3D_PROFONDEUR=0, v2)")") }
    }

    /// Démarre la séquence (ciel étoilé, petite Terre au loin). `time` en secondes (horloge libre, ex. CACurrentMediaTime()).
    public func start(at time: Double) { director.start(at: time) }
    /// Zoom caméra jusqu'à `distance` rayons terrestres (3.2 = la Terre remplit l'écran).
    public func zoom(toDistance distance: Float, duration: Double, at time: Double) {
        director.zoom(to: distance, duration: duration, at: time)
    }
    /// Descente vers l'île (puis scène de l'île et onFinished).
    public func beginDescent(at time: Double) { director.beginDescent(at: time) }
    /// Saute directement à la scène de l'île.
    public func skipToIsland(at time: Double) { director.skipToIsland(at: time) }
    /// Avance la chronologie sans dessiner (utile hors écran ou pour sauter des images).
    public func advance(to time: Double) { _ = director.update(time: time) }

    /// Encode une image complète dans `target` (couleur, ex. drawable .bgra8Unorm).
    public func encode(to target: MTLTexture, commandBuffer: MTLCommandBuffer, time: Double) {
        let f = director.update(time: time)
        renderer.encode(frame: f, target: target, commandBuffer: commandBuffer)
        if let g = gags3D, let lt = director.lastStory?.lensTime {
            // après la scène, même command buffer ; sceneColor nil : en v2 le renderer copie lui-même la cible APRÈS les objets
            // des gags pour la vraie réfraction de la vitre (exige GlobeView.framebufferOnly = false ; sinon repli sans réfraction)
            var li = G3DLighting(sunDirection: f.sunDir, sunColor: SIMD3(1, 0.95, 0.85), sunIntensity: 1,
                                 ambientSky: SIMD3(0.38, 0.45, 0.55), ambientGround: SIMD3(0.28, 0.24, 0.18))
            li.flashIntensity = renderer.storyFX?.fx.flashIntensity ?? 0
            li.lavaIntensity = renderer.storyFX?.fx.lavaGlow ?? 0
            let dl = renderer.craterWorld - f.eye
            if simd_length(dl) > 1e-3 { li.lavaDirection = simd_normalize(dl) }
            // v3 : profondeur de la passe scène, en lecture seule (île : 1 unité = 1 m ; même projection que la scène)
            let sd: G3DSceneDepth? = gags3DDepth && f.mode == .island
                ? renderer.sceneDepth.map { G3DSceneDepth(texture: $0, near: f.near, far: f.far, metersPerUnit: 1) } : nil
            do {
                try g.encode(commandBuffer: commandBuffer, target: target, sceneColor: nil, t: lt,
                             view: g3dLookAt(eye: f.eye, target: f.target, up: f.up), lighting: li, sceneDepth: sd)
                if !gags3DDepthLogged, sd != nil {
                    gags3DDepthLogged = true
                    tgLog("gags 3D : profondeur de la scène = \(g.lastStats.sceneDepth.rawValue)")
                }
                if !gags3DPathLogged, g.lastStats.copiedTarget || g.lastStats.refractionPath == .unavailableFramebufferOnly {
                    gags3DPathLogged = true
                    tgLog("gags 3D : réfraction de la vitre = \(g.lastStats.refractionPath.rawValue)")
                }
            } catch {
                tgLog("gags 3D : erreur d'encodage \(error)")
            }
            gags3DSons?.update(lensTime: lt)
        }
        perf.frame(phase: "\(f.phase)", now: CACurrentMediaTime(), tris: renderer.persos?.trianglesLastFrame ?? 0, cb: commandBuffer,
                   w: target.width, h: target.height, lens: director.lastStory?.lensTime, story: director.lastStory?.time)
    }
    let perf = GlobePerf()
}


/// Jalon E : mesure des images par seconde (intervalle CPU entre images + temps GPU) par phase, journalisée à chaque changement.
@MainActor
final class GlobePerf {
    final class Gpu: @unchecked Sendable {
        let lock = NSLock(); var sum = 0.0, max = 0.0, n = 0
        func add(_ d: Double) { lock.lock(); sum += d; if d > max { max = d }; n += 1; lock.unlock() }
        func take() -> (Double, Double, Int) { lock.lock(); defer { sum = 0; max = 0; n = 0; lock.unlock() }; return (sum, max, n) }
    }
    private var phase = "", last = 0.0, frames = 0, sumDt = 0.0, maxDt = 0.0, maxTris = 0, slow = 0, size = ""
    private let gpu = Gpu()
    // Mesure en jeu (contrib/camera-gags-3d/v3/mesure-en-jeu, optionnel) : TG_PERF_IMAGES=1 → une ligne « perfimg » par image,
    // écrite d'un bloc au changement de phase (aucune écriture disque par image). Sans la variable : comportement inchangé.
    final class GpuImages: @unchecked Sendable {
        let lock = NSLock(); var d: [Int: Double] = [:]
        func put(_ k: Int, _ v: Double) { lock.lock(); d[k] = v; lock.unlock() }
        func take(_ ks: [Int]) -> [Int: Double] {
            lock.lock(); defer { lock.unlock() }
            var r: [Int: Double] = [:]; for k in ks { r[k] = d.removeValue(forKey: k) }; return r
        }
    }
    private let perImage = ProcessInfo.processInfo.environment["TG_PERF_IMAGES"] == "1"
    private let gpuImages = GpuImages()
    private var imageIndex = 0
    private var imageRows: [(k: Int, now: Double, dt: Double, lens: Float?, story: Float?)] = []
    func frame(phase p: String, now: Double, tris: Int, cb: MTLCommandBuffer, w: Int, h: Int, lens: Float? = nil, story: Float? = nil) {
        let g = gpu
        cb.addCompletedHandler { c in let d = c.gpuEndTime - c.gpuStartTime; if d > 0 { g.add(d) } }
        let k = imageIndex; imageIndex += 1
        if perImage { let gi = gpuImages; cb.addCompletedHandler { c in let d = c.gpuEndTime - c.gpuStartTime; if d > 0 { gi.put(k, d) } } }
        if p != phase { flush(); phase = p; last = now; size = "\(w)×\(h)"; return }
        let dt = now - last; last = now
        frames += 1; sumDt += dt; maxDt = Swift.max(maxDt, dt); maxTris = Swift.max(maxTris, tris)
        if dt > 1.0 / 50 { slow += 1 }
        if perImage { imageRows.append((k, now, dt, lens, story)) }
    }
    func flush() {
        let (gs, gm, gn) = gpu.take()
        guard frames > 0 else { return }
        tgLog(String(format: "perf %@ (%@) : %.1f i/s moy, pire image %.1f ms, %d images > 20 ms sur %d, GPU moy %.2f ms max %.2f ms, triangles personnages max %d",
                     phase, size, Double(frames) / sumDt, maxDt * 1000, slow, frames, gn > 0 ? gs / Double(gn) * 1000 : 0, gm * 1000, maxTris))
        if perImage, !imageRows.isEmpty {
            let gd = gpuImages.take(imageRows.map { $0.k })
            func f3(_ x: Float?) -> String { x.map { String(format: "%.3f", $0) } ?? "na" }
            tgLog(imageRows.map { r in
                String(format: "perfimg phase=%@ k=%d t=%.4f dt_ms=%.3f gpu_ms=%@ lentille=%@ histoire=%@", phase, r.k, r.now, r.dt * 1000,
                       gd[r.k].map { String(format: "%.3f", $0 * 1000) } ?? "na", f3(r.lens), f3(r.story))
            }.joined(separator: "\n"))
        }
        imageRows.removeAll(keepingCapacity: true)
        frames = 0; sumDt = 0; maxDt = 0; maxTris = 0; slow = 0
    }
}
