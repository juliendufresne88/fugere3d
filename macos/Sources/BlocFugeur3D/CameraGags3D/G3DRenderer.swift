// G3DRenderer.swift — passe Metal des gags 3D. S'encode APRÈS la scène, dans la même texture couleur
// (loadAction .load), avec sa propre profondeur (les gags sont tous devant la scène : ils sont sur l'objectif).
// Entrées venant du renderer de l'app : texture cible, (optionnel) copie de l'image de la scène pour la
// réfraction de la vitre, matrice de vue de la scène (pour passer le soleil en espace caméra), éclairage.
// v2 (26 nov. 2026) : réfraction complète de la vitre (mode .full : la cible est copiée APRÈS les objets des gags,
// ce qui exige une cible non framebufferOnly — MTKView.framebufferOnly = false), soft particles (profondeur de vue
// des objets opaques écrite en mémoire de tuile, color(1), lue par les sprites), profondeur en mémoire de tuile.
// v3 (26 nov. 2026) : profondeur de la scène de l'app (GlobeRenderer, depth32Float, LECTURE SEULE) passée en
// `sceneDepth:` → réfraction selon la profondeur (objets proches de la vitre non décalés) et soft particles près
// de l'île / de la géométrie. sceneDepth = nil → exactement le chemin v2.

import Foundation
import Metal
import simd
import CoreGraphics
import ImageIO

/// Éclairage de la scène, en ESPACE MONDE (converti en espace caméra avec la matrice de vue).
public struct G3DLighting: Sendable {
    /// Direction VERS le soleil (monde).
    public var sunDirection: SIMD3<Float>
    public var sunColor: SIMD3<Float>
    public var sunIntensity: Float
    public var ambientSky: SIMD3<Float>
    public var ambientGround: SIMD3<Float>
    /// Éclair (ParticulesGilligan : `EngloutissementFX.flashIntensity`).
    public var flashColor: SIMD3<Float> = SIMD3(0.75, 0.82, 1.0)
    public var flashIntensity: Float = 0
    /// Lueur de lave (ParticulesGilligan : `EngloutissementFX.lavaGlow`) et direction VERS la lave (monde).
    public var lavaColor: SIMD3<Float> = SIMD3(1.0, 0.38, 0.08)
    public var lavaIntensity: Float = 0
    public var lavaDirection: SIMD3<Float> = SIMD3(0, -1, 0)

    public init(sunDirection: SIMD3<Float>, sunColor: SIMD3<Float>, sunIntensity: Float = 1,
                ambientSky: SIMD3<Float>, ambientGround: SIMD3<Float>) {
        self.sunDirection = sunDirection
        self.sunColor = sunColor
        self.sunIntensity = sunIntensity
        self.ambientSky = ambientSky
        self.ambientGround = ambientGround
    }

    /// Jour tropical (valeurs par défaut des aperçus ; l'app passe les siennes).
    public static let tropicalDay = G3DLighting(sunDirection: simd_normalize(SIMD3(0.45, 0.75, 0.5)), sunColor: SIMD3(1.0, 0.95, 0.85),
                                                sunIntensity: 1.0, ambientSky: SIMD3(0.38, 0.45, 0.55), ambientGround: SIMD3(0.28, 0.24, 0.18))
}

/// v3 : profondeur de la scène de l'app, en LECTURE SEULE (jamais attachée ni écrite par le G3D).
/// Projection perspective Metal standard [0, 1] non inversée (gPerspective de l'app) : D = B / (d + A).
public struct G3DSceneDepth {
    /// depth32Float (ou depth16Unorm / depth32Float_stencil8), usage .shaderRead, même taille que la cible.
    public var texture: MTLTexture
    /// Plans proche / lointain de la projection de la SCÈNE (unités de la scène).
    public var near: Float
    public var far: Float
    /// Mètres par unité de scène (île de l'app : 1, le terrain fait 1600 m). Les gags sont en mètres (vitre à 0,30 m).
    public var metersPerUnit: Float
    public init(texture: MTLTexture, near: Float, far: Float, metersPerUnit: Float = 1) {
        self.texture = texture
        self.near = near
        self.far = far
        self.metersPerUnit = metersPerUnit
    }
    var A: Float { far / (near - far) }
    var B: Float { far * near / (near - far) }
    /// Profondeur de vue (m) d'une valeur du tampon (CPU, tests).
    public func viewDepthMeters(_ d: Float) -> Float { metersPerUnit * B / min(d + A, -1e-12) }
}

/// v3 : sort de la profondeur fournie lors de la dernière passe.
public enum G3DSceneDepthStatus: String, Sendable {
    /// Aucune profondeur fournie : chemin v2.
    case none
    case used
    /// Ignorée (chemin v2) : taille différente de la cible.
    case sizeMismatch
    /// Ignorée (chemin v2) : texture sans usage .shaderRead.
    case notShaderRead
    /// Ignorée (chemin v2) : format non pris en charge.
    case unsupportedFormat
    /// Ignorée (chemin v2) : near/far invalides.
    case invalidRange
}

/// Mode de réfraction de la vitre.
public enum G3DRefractionMode: String, Sendable, CaseIterable {
    /// Aucune réfraction (vitre dessinée sans lire la scène).
    case off
    /// Comportement v1 : décalage de `sceneColor` le long des craques seulement.
    case cracks
    /// v2 : vraie réfraction (normales + IOR + dispersion) d'une copie de la cible prise APRÈS les objets des gags.
    /// Exige `target.isFramebufferOnly == false` ; sinon repli automatique sur `.cracks` (si sceneColor) ou rien.
    case full
}

/// Chemin réellement pris par la dernière passe.
public enum G3DRefractionPath: String, Sendable {
    case none, cracks, full
    /// Mode .full demandé mais la cible est framebufferOnly (drawable d'un MTKView avec framebufferOnly = true).
    case unavailableFramebufferOnly
}

/// Pipelines pour un format de couleur donné.
struct G3DPipelines {
    // passe principale : couleur + profondeur de vue (color(1), r32Float) + profondeur
    let litOpaque: MTLRenderPipelineState
    let litBlend: MTLRenderPipelineState
    let sprite: MTLRenderPipelineState
    let glass: MTLRenderPipelineState
    let full: MTLRenderPipelineState
    // passe « après copie » (réfraction .full) : couleur seule, sans profondeur
    let glassPost: MTLRenderPipelineState
    let fullPost: MTLRenderPipelineState
    // décor d'aperçu
    let back: MTLRenderPipelineState
    // v3 : décor d'aperçu + profondeur (tests / banc)
    let backDepth: MTLRenderPipelineState
}

struct G3DUniforms {
    var proj = matrix_identity_float4x4
    var lightDir = SIMD4<Float>(0, 0, 1, 1)
    var lightColor = SIMD4<Float>(1, 1, 1, 0)
    var ambSky = SIMD4<Float>(0.3, 0.3, 0.3, 0)
    var ambGround = SIMD4<Float>(0.2, 0.2, 0.2, 0)
    var flash = SIMD4<Float>(0, 0, 0, 0)
    var lava = SIMD4<Float>(0, 0, 0, 0)
    var lavaDir = SIMD4<Float>(0, -1, 0, 0)
    var misc = SIMD4<Float>(0, 1, 1, 1)
    var misc2 = SIMD4<Float>(0, 0, 3, 0)
    var misc3 = SIMD4<Float>(0, 1.52, 0.012, 22)
    var misc4 = SIMD4<Float>(0.06, 1, 0, 0)
    var misc5 = SIMD4<Float>(0, -1, -0.05, 1)
    var misc6 = SIMD4<Float>(0.15, 0, 0, 0.30)
}
struct G3DInstance { var model: float4x4; var normalM: float4x4; var tint: SIMD4<Float>; var params: SIMD4<Float> }
struct G3DSpriteInstance { var center: SIMD4<Float>; var half: SIMD4<Float>; var color: SIMD4<Float> }
struct G3DGlassUniforms { var a: SIMD4<Float>; var counts: SIMD4<Int32>; var impact: SIMD4<Float> }
/// v3 : accessoires du décor d'aperçu avec profondeur (sphère : centre caméra + rayon ; mur : z ; sky : near, far, hauteur).
struct G3DBackDepthUniforms { var sphere: SIMD4<Float>; var wall: SIMD4<Float>; var sky: SIMD4<Float> }

/// v3 : décor d'aperçu avec profondeur (tests / banc), en mètres, espace caméra des gags.
public struct G3DPreviewProps: Sendable {
    /// Rocher rayé : centre (caméra, m) et rayon (m) ; rayon ≤ 0 = absent.
    public var sphereCenter = SIMD3<Float>(0, 0, -1)
    public var sphereRadius: Float = 0
    /// Mur quadrillé plein écran à cette profondeur (m) ; ≤ 0 = absent.
    public var wallDepth: Float = 0
    /// Projection de la « scène » d'aperçu (pour le tampon de profondeur).
    public var near: Float = 0.05
    public var far: Float = 2000
    public var cameraHeight: Float = 1.6
    public init() {}
}

/// Statistiques de la dernière passe (tests / journal / banc).
public struct G3DPassStats: Sendable {
    public var meshInstances = 0
    public var sprites = 0
    public var glassSegments = 0
    public var drawCalls = 0
    /// Encodeurs de rendu utilisés (1, ou 2 avec la réfraction .full quand la vitre est visible).
    public var renderEncoders = 0
    /// Copie de la cible faite pour la réfraction .full.
    public var copiedTarget = false
    public var refractionPath: G3DRefractionPath = .none
    /// v3 : profondeur de la scène (utilisée / ignorée et pourquoi).
    public var sceneDepth: G3DSceneDepthStatus = .none
    /// v3 : réfraction selon la profondeur active sur cette passe.
    public var depthAwareRefraction = false
}

public final class CameraGags3DRenderer {
    public let device: MTLDevice
    public let library: MTLLibrary
    public let atlas: MTLTexture
    public private(set) var usingFallbackAtlas: Bool
    public private(set) var lastStats = G3DPassStats()
    /// Force de la réfraction v1 le long des craques (mode .cracks).
    public var refractionStrength: Float = 3.0
    /// Champ vertical de la caméra des gags (indépendant de celle de la scène).
    public var lensFovDegrees: Float = 50
    /// v2 : mode de réfraction (défaut .full ; repli automatique si la cible est framebufferOnly).
    public var refractionMode: G3DRefractionMode = .full
    /// v2 : indice de réfraction de la vitre (verre crown ≈ 1,52).
    public var glassIOR: Float = 1.52
    /// v2 : dispersion (écart d'IOR entre rouge/vert et vert/bleu).
    public var glassDispersion: Float = 0.012
    /// v2 : pente des facettes le long des craques (normale = −décalage × échelle).
    public var crackNormalScale: Float = 22
    /// v2 : soft particles (fondu des sprites près des objets opaques des gags).
    public var softParticles = true
    /// v2 : portée du fondu, relative à la profondeur de vue (0,06 → 18 mm à la vitre).
    public var softRange: Float = 0.06
    /// v2 (perf) : saute la boucle des craques hors de leur disque englobant (false = v1, pour comparaison).
    public var crackCulling = true
    /// v3 : réfraction selon la profondeur (quand sceneDepth est fourni et le mode .full actif).
    public var depthAwareRefraction = true
    /// v3 : portée du fondu des sprites près de la géométrie de la SCÈNE, relative à la profondeur de vue (0,15).
    public var sceneSoftRange: Float = 0.15

    private var pipelines: [UInt: G3DPipelines] = [:]
    private var meshBuffers: [G3DMeshID: (MTLBuffer, Int)] = [:]
    private var depth: MTLTexture?
    private var aux: MTLTexture?
    private var copyTex: MTLTexture?
    private let dummy: MTLTexture
    /// v3 : profondeur 1×1 (valeur 1) liée quand aucune profondeur de scène n'est fournie (jamais lue alors).
    private let dummyDepth: MTLTexture
    /// v3 : profondeur de vue des objets des gags CONSERVÉE (private) pour la 2e passe quand la réfraction dépend de la profondeur.
    private var auxStored: MTLTexture?
    private let depthOn: MTLDepthStencilState
    private let depthRead: MTLDepthStencilState
    private let depthOff: MTLDepthStencilState
    private let depthAlwaysWrite: MTLDepthStencilState
    /// Mémoire de tuile disponible (GPU Apple) : profondeur et color(1) sans aller-retour en mémoire vive.
    public let usesMemorylessAttachments: Bool

    /// `assetsDirectory` : dossier contenant `gags3d_atlas.png` (contrib/camera-gags-3d/assets ou ressources du bundle).
    public init(device: MTLDevice, assetsDirectory: URL? = nil) throws {
        self.device = device
        usesMemorylessAttachments = device.supportsFamily(.apple4)
        library = try device.makeLibrary(source: G3DShaderSource.metal, options: nil)
        if let dir = assetsDirectory, let t = G3DRenderer_loadPNG(device: device, url: dir.appendingPathComponent("gags3d_atlas.png")) {
            atlas = t
            usingFallbackAtlas = false
        } else {
            atlas = try G3DRenderer_fallbackAtlas(device: device)
            usingFallbackAtlas = true
        }
        let dd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
        dd.usage = [.shaderRead]
        guard let dm = device.makeTexture(descriptor: dd) else { throw G3DError.texture }
        var px: [UInt8] = [0, 0, 0, 255]
        dm.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &px, bytesPerRow: 4)
        dummy = dm
        let zd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: 1, height: 1, mipmapped: false)
        zd.usage = [.renderTarget, .shaderRead]
        zd.storageMode = .private
        guard let zt = device.makeTexture(descriptor: zd), let q0 = device.makeCommandQueue(), let c0 = q0.makeCommandBuffer() else { throw G3DError.texture }
        zt.label = "g3d.dummyDepth"
        let zp = MTLRenderPassDescriptor()
        zp.depthAttachment.texture = zt
        zp.depthAttachment.loadAction = .clear
        zp.depthAttachment.clearDepth = 1
        zp.depthAttachment.storeAction = .store
        c0.makeRenderCommandEncoder(descriptor: zp)?.endEncoding()
        c0.commit()
        c0.waitUntilCompleted()
        dummyDepth = zt
        func ds(_ cmp: MTLCompareFunction, _ write: Bool) throws -> MTLDepthStencilState {
            let d = MTLDepthStencilDescriptor()
            d.depthCompareFunction = cmp
            d.isDepthWriteEnabled = write
            guard let s = device.makeDepthStencilState(descriptor: d) else { throw G3DError.pipeline("depth") }
            return s
        }
        depthOn = try ds(.less, true)
        depthRead = try ds(.less, false)
        depthOff = try ds(.always, false)
        depthAlwaysWrite = try ds(.always, true)
        for id in G3DMeshID.allCases {
            let v = G3DMeshes.build(id)
            guard let b = device.makeBuffer(bytes: v, length: max(16, v.count * 4), options: .storageModeShared) else { throw G3DError.buffer }
            b.label = "g3d.mesh.\(id)"
            meshBuffers[id] = (b, v.count / 12)
        }
    }

    /// Nombre de sommets d'un maillage (tests).
    public func vertexCount(_ id: G3DMeshID) -> Int { meshBuffers[id]?.1 ?? 0 }
    /// Boîte englobante locale d'un maillage (tests : placement devant le plan proche).
    public static func localBounds(_ id: G3DMeshID) -> (min: SIMD3<Float>, max: SIMD3<Float>) {
        let v = G3DMeshes.build(id)
        var lo = SIMD3<Float>(repeating: .greatestFiniteMagnitude), hi = -lo
        var i = 0
        while i + 2 < v.count { let p = SIMD3(v[i], v[i + 1], v[i + 2]); lo = simd_min(lo, p); hi = simd_max(hi, p); i += 12 }
        return (lo, hi)
    }

    @discardableResult
    public func preparePipelines(colorPixelFormat fmt: MTLPixelFormat) throws -> Bool {
        if pipelines[fmt.rawValue] != nil { return true }
        func fn(_ n: String) throws -> MTLFunction {
            guard let f = library.makeFunction(name: n) else { throw G3DError.pipeline("fonction \(n)") }
            return f
        }
        /// aux : 2e attachement r32Float (profondeur de vue) ; auxWrite : le shader l'écrit ; depth : attachement de profondeur.
        func make(_ vs: String, _ fs: String, blend: Int, aux: Bool, auxWrite: Bool = false, depth: Bool = true) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = try fn(vs)
            d.fragmentFunction = try fn(fs)
            d.colorAttachments[0].pixelFormat = fmt
            if aux {
                d.colorAttachments[1].pixelFormat = .r32Float
                d.colorAttachments[1].writeMask = auxWrite ? .all : []
            }
            d.depthAttachmentPixelFormat = depth ? .depth32Float : .invalid
            if blend > 0 {
                let c = d.colorAttachments[0]!
                c.isBlendingEnabled = true
                c.rgbBlendOperation = .add; c.alphaBlendOperation = .add
                c.sourceRGBBlendFactor = .one
                c.destinationRGBBlendFactor = .oneMinusSourceAlpha
                c.sourceAlphaBlendFactor = .one
                c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            d.label = "g3d.\(vs).\(fs).\(blend)\(aux ? ".aux" : "")\(depth ? "" : ".post")"
            return try device.makeRenderPipelineState(descriptor: d)
        }
        pipelines[fmt.rawValue] = G3DPipelines(
            litOpaque: try make("g3dLitVS", "g3dLitFS", blend: 0, aux: true, auxWrite: true),
            litBlend: try make("g3dLitVS", "g3dLitFS", blend: 1, aux: true),
            sprite: try make("g3dSpriteVS", "g3dSpriteFS", blend: 1, aux: true),
            glass: try make("g3dGlassVS", "g3dGlassFS", blend: 1, aux: true),
            full: try make("g3dFullVS", "g3dFullFS", blend: 1, aux: true),
            glassPost: try make("g3dGlassVS", "g3dGlassFS", blend: 1, aux: false, depth: false),
            fullPost: try make("g3dFullVS", "g3dFullFS", blend: 1, aux: false, depth: false),
            back: try make("g3dFullVS", "g3dBackFS", blend: 0, aux: false),
            backDepth: try make("g3dFullVS", "g3dBackDepthFS", blend: 0, aux: false))
        return true
    }

    /// Uniformes communs (éclairage passé en espace caméra avec `view`).
    func uniforms(space L: G3DLensSpace, lighting li: G3DLighting, view: float4x4, width: Int, height: Int, t: Float) -> G3DUniforms {
        var u = G3DUniforms()
        u.proj = L.projection
        func toCam(_ d: SIMD3<Float>) -> SIMD3<Float> {
            let q = view * SIMD4(d, 0)
            let v = SIMD3(q.x, q.y, q.z)
            return simd_length(v) > 1e-6 ? simd_normalize(v) : SIMD3(0, 0, 1)
        }
        u.lightDir = SIMD4(toCam(li.sunDirection), li.sunIntensity)
        u.lightColor = SIMD4(li.sunColor, 0)
        u.ambSky = SIMD4(li.ambientSky, 0)
        u.ambGround = SIMD4(li.ambientGround, 0)
        u.flash = SIMD4(li.flashColor * li.flashIntensity, li.flashIntensity)
        u.lava = SIMD4(li.lavaColor * li.lavaIntensity, li.lavaIntensity)
        u.lavaDir = SIMD4(toCam(li.lavaDirection), 0)
        u.misc = SIMD4(t, L.aspect, Float(width), Float(height))
        let clip = L.projection * SIMD4<Float>(0, 0, -L.paneDepth, 1)
        u.misc2 = SIMD4(clip.z / clip.w, 0, refractionStrength, 0)
        u.misc3 = SIMD4(0, max(1.0001, glassIOR), glassDispersion, crackNormalScale)
        u.misc4 = SIMD4(softRange, softParticles ? 1 : 0, 0, 0)
        u.misc6 = SIMD4(sceneSoftRange, 0, 0, L.paneDepth)
        return u
    }

    private func attachment(_ cached: inout MTLTexture?, _ fmt: MTLPixelFormat, _ w: Int, _ h: Int, _ label: String) throws -> MTLTexture {
        if let d = cached, d.width == w, d.height == h { return d }
        let dd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: fmt, width: w, height: h, mipmapped: false)
        dd.usage = [.renderTarget]
        dd.storageMode = usesMemorylessAttachments ? .memoryless : .private
        guard let t = device.makeTexture(descriptor: dd) else { throw G3DError.texture }
        t.label = label
        cached = t
        return t
    }
    private func depthTexture(_ w: Int, _ h: Int) throws -> MTLTexture { try attachment(&depth, .depth32Float, w, h, "g3d.depth") }
    private func auxTexture(_ w: Int, _ h: Int) throws -> MTLTexture { try attachment(&aux, .r32Float, w, h, "g3d.viewZ") }
    private func auxStoredTexture(_ w: Int, _ h: Int) throws -> MTLTexture {
        if let t = auxStored, t.width == w, t.height == h { return t }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r32Float, width: w, height: h, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .private
        guard let t = device.makeTexture(descriptor: d) else { throw G3DError.texture }
        t.label = "g3d.viewZ.conservée"
        auxStored = t
        return t
    }

    /// v3 : la profondeur fournie est-elle utilisable pour cette cible ? (sinon : chemin v2, et la raison)
    public func sceneDepthStatus(_ d: G3DSceneDepth?, target: MTLTexture) -> G3DSceneDepthStatus {
        guard let d else { return .none }
        let t = d.texture
        guard [.depth32Float, .depth16Unorm, .depth32Float_stencil8].contains(t.pixelFormat), t.textureType == .type2D else { return .unsupportedFormat }
        guard t.usage.contains(.shaderRead) else { return .notShaderRead }
        guard t.width == target.width, t.height == target.height else { return .sizeMismatch }
        guard d.near > 0, d.far > d.near, d.metersPerUnit > 0, d.near.isFinite, d.far.isFinite else { return .invalidRange }
        return .used
    }
    private func copyTexture(like t: MTLTexture) throws -> MTLTexture {
        if let c = copyTex, c.width == t.width, c.height == t.height, c.pixelFormat == t.pixelFormat { return c }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: t.pixelFormat, width: t.width, height: t.height, mipmapped: false)
        d.usage = [.shaderRead]
        d.storageMode = .private
        guard let c = device.makeTexture(descriptor: d) else { throw G3DError.texture }
        c.label = "g3d.refractionCopy"
        copyTex = c
        return c
    }

    /// Chemin de réfraction que prendrait une passe sur cette cible (sans rien encoder).
    public func refractionPath(target: MTLTexture, sceneColor: MTLTexture?) -> G3DRefractionPath {
        switch refractionMode {
        case .off: return .none
        case .cracks: return sceneColor != nil ? .cracks : .none
        case .full:
            if !target.isFramebufferOnly { return .full }
            return sceneColor != nil ? .cracks : .unavailableFramebufferOnly
        }
    }

    /// Point d'entrée principal : dessine les gags du temps `t` par-dessus `target`.
    /// - sceneColor : copie de l'image de la scène (même taille) pour la réfraction v1 (.cracks) ; ignorée en .full
    ///   (le renderer copie lui-même la cible après les objets des gags) ; nil = pas de réfraction v1.
    /// - view : matrice monde → caméra de la SCÈNE (pour orienter le soleil et la lave).
    public func encode(commandBuffer cb: MTLCommandBuffer, target: MTLTexture, sceneColor: MTLTexture?,
                       t: Float, view: float4x4, lighting: G3DLighting, options: G3DOptions = G3DOptions(),
                       sceneDepth: G3DSceneDepth? = nil) throws {
        let space = G3DLensSpace(aspect: Float(target.width) / Float(max(1, target.height)), fovDegrees: lensFovDegrees)
        let frame = LensOverlay3D.build(t: t, space: space, options: options)
        try encode(commandBuffer: cb, target: target, sceneColor: sceneColor, frame: frame, view: view, lighting: lighting, sceneDepth: sceneDepth)
    }

    public func encode(commandBuffer cb: MTLCommandBuffer, target: MTLTexture, sceneColor: MTLTexture?,
                       frame: G3DFrame, view: float4x4, lighting: G3DLighting, sceneDepth: G3DSceneDepth? = nil) throws {
        try preparePipelines(colorPixelFormat: target.pixelFormat)
        guard let P = pipelines[target.pixelFormat.rawValue] else { throw G3DError.pipeline("format") }
        var stats = G3DPassStats()
        let path = refractionPath(target: target, sceneColor: sceneColor)
        stats.refractionPath = path
        let gl = frame.glass
        let split = path == .full && !gl.isEmpty
        var u = uniforms(space: frame.space, lighting: lighting, view: view, width: target.width, height: target.height, t: frame.t)
        u.misc2.y = path == .cracks ? 1 : (path == .full ? 2 : 0)
        // v3 : profondeur de la scène (lecture seule). Invalide ou absente → uniformes v2, textures factices jamais lues.
        let dStatus = sceneDepthStatus(sceneDepth, target: target)
        stats.sceneDepth = dStatus
        let appDepth: MTLTexture = dStatus == .used ? sceneDepth!.texture : dummyDepth
        let refrDepth = dStatus == .used && split && depthAwareRefraction
        stats.depthAwareRefraction = refrDepth
        if dStatus == .used, let sd = sceneDepth {
            u.misc5 = SIMD4(1, sd.A, sd.B, sd.metersPerUnit)
            u.misc6.z = refrDepth ? 1 : 0
        }

        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = target
        rp.colorAttachments[0].loadAction = .load
        rp.colorAttachments[0].storeAction = .store
        // v3 : avec la réfraction selon la profondeur, la profondeur de vue des gags est conservée pour la passe de la vitre.
        let auxTex = refrDepth ? try auxStoredTexture(target.width, target.height) : try auxTexture(target.width, target.height)
        rp.colorAttachments[1].texture = auxTex
        rp.colorAttachments[1].loadAction = .clear
        rp.colorAttachments[1].clearColor = MTLClearColor(red: 1e4, green: 0, blue: 0, alpha: 0)
        rp.colorAttachments[1].storeAction = refrDepth ? .store : .dontCare
        rp.depthAttachment.texture = try depthTexture(target.width, target.height)
        rp.depthAttachment.loadAction = .clear
        rp.depthAttachment.clearDepth = 1
        rp.depthAttachment.storeAction = .dontCare
        guard let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { throw G3DError.encoder }
        enc.label = "CameraGags3D"
        stats.renderEncoders = 1
        enc.setCullMode(.none)
        enc.setVertexBytes(&u, length: MemoryLayout<G3DUniforms>.stride, index: 2)
        enc.setFragmentBytes(&u, length: MemoryLayout<G3DUniforms>.stride, index: 2)

        // Maillages : opaques d'abord, puis translucides (plumes qui s'estompent…), groupés par maillage (instanciés).
        let opaque = frame.draws.filter { $0.tint.w >= 0.999 }
        let blended = frame.draws.filter { $0.tint.w < 0.999 }
        func instances(_ list: [G3DDraw]) -> [(G3DMeshID, [G3DInstance])] {
            var groups: [G3DMeshID: [G3DInstance]] = [:]
            var order: [G3DMeshID] = []
            for d in list {
                let n = simd_transpose(simd_inverse(d.model))
                let inst = G3DInstance(model: d.model, normalM: n, tint: d.tint, params: SIMD4(d.emissive, d.flutter.x, d.flutter.y, 0))
                if groups[d.mesh] == nil { order.append(d.mesh) }
                groups[d.mesh, default: []].append(inst)
            }
            return order.map { ($0, groups[$0]!) }
        }
        for (pass, list) in [(0, opaque), (1, blended)] where !list.isEmpty {
            enc.setRenderPipelineState(pass == 0 ? P.litOpaque : P.litBlend)
            enc.setDepthStencilState(pass == 0 ? depthOn : depthRead)
            let groups = instances(list)
            var all: [G3DInstance] = []
            for g in groups { all += g.1 }
            guard let ib = device.makeBuffer(bytes: all, length: all.count * MemoryLayout<G3DInstance>.stride, options: .storageModeShared) else { throw G3DError.buffer }
            var off = 0
            for (mesh, insts) in groups {
                let (vb, n) = meshBuffers[mesh]!
                enc.setVertexBuffer(vb, offset: 0, index: 0)
                enc.setVertexBuffer(ib, offset: off * MemoryLayout<G3DInstance>.stride, index: 1)
                enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: n, instanceCount: insts.count)
                off += insts.count
                stats.drawCalls += 1
            }
            stats.meshInstances += all.count
        }

        // Sprites (étincelles, lueurs, traits de vitesse, bouffée de sable) — soft particles via color(1).
        if !frame.sprites.isEmpty {
            let sorted = frame.sprites.filter { !$0.additive } + frame.sprites.filter { $0.additive }
            let si = sorted.map { G3DSpriteInstance(center: SIMD4($0.center, $0.rot), half: SIMD4($0.half.x, $0.half.y, Float($0.cell.rawValue), $0.additive ? 1 : 0), color: $0.color) }
            guard let sb = device.makeBuffer(bytes: si, length: si.count * MemoryLayout<G3DSpriteInstance>.stride, options: .storageModeShared) else { throw G3DError.buffer }
            enc.setRenderPipelineState(P.sprite)
            enc.setDepthStencilState(depthRead)
            enc.setVertexBuffer(sb, offset: 0, index: 1)
            enc.setFragmentTexture(atlas, index: 0)
            enc.setFragmentTexture(appDepth, index: 2)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: si.count)
            stats.sprites = si.count
            stats.drawCalls += 1
        }

        // Vitre, puis flash et noir. En .full (vitre visible) : fin de la passe, copie de la cible, 2e passe.
        var post: MTLRenderCommandEncoder = enc
        var glassPS = P.glass, fullPS = P.full
        var sceneTex: MTLTexture = (path == .cracks ? sceneColor : nil) ?? dummy
        if split {
            enc.endEncoding()
            let copy = try copyTexture(like: target)
            guard let bl = cb.makeBlitCommandEncoder() else { throw G3DError.encoder }
            bl.label = "CameraGags3D.copieRéfraction"
            bl.copy(from: target, to: copy)
            bl.endEncoding()
            stats.copiedTarget = true
            let rp2 = MTLRenderPassDescriptor()
            rp2.colorAttachments[0].texture = target
            rp2.colorAttachments[0].loadAction = .load
            rp2.colorAttachments[0].storeAction = .store
            guard let e2 = cb.makeRenderCommandEncoder(descriptor: rp2) else { throw G3DError.encoder }
            e2.label = "CameraGags3D.vitre"
            e2.setCullMode(.none)
            e2.setVertexBytes(&u, length: MemoryLayout<G3DUniforms>.stride, index: 2)
            e2.setFragmentBytes(&u, length: MemoryLayout<G3DUniforms>.stride, index: 2)
            post = e2
            stats.renderEncoders = 2
            glassPS = P.glassPost
            fullPS = P.fullPost
            sceneTex = copy
        }
        if !gl.isEmpty {
            var data: [SIMD4<Float>] = []
            for i in 0..<gl.segments.count { data.append(gl.segments[i]); data.append(gl.segmentParams[i]) }
            for i in 0..<gl.smudges.count { data.append(gl.smudges[i]); data.append(gl.smudgeParams[i]) }
            for i in 0..<gl.washBands.count { data.append(gl.washBands[i]); data.append(gl.washParams[i]) }
            if data.isEmpty { data.append(.zero) }
            guard let db = device.makeBuffer(bytes: data, length: data.count * MemoryLayout<SIMD4<Float>>.stride, options: .storageModeShared) else { throw G3DError.buffer }
            // v2 (perf) : rayon du disque (centré sur l'impact) qui contient toutes les craques, + 12 largeurs de marge.
            var reach: Float = 0, wMax: Float = 0
            for i in 0..<gl.segments.count {
                let s = gl.segments[i]
                reach = max(reach, simd_length(SIMD2(s.x, s.y) - gl.impact), simd_length(SIMD2(s.z, s.w) - gl.impact))
                wMax = max(wMax, gl.segmentParams[i].x)
            }
            var gu = G3DGlassUniforms(a: SIMD4(frame.space.aspect, gl.crackAmount, gl.glint, refractionStrength),
                                      counts: SIMD4(Int32(gl.segments.count), Int32(gl.smudges.count), Int32(gl.washBands.count), 0),
                                      impact: SIMD4(gl.impact.x, gl.impact.y, frame.t, gl.segments.isEmpty ? -1 : (crackCulling ? reach + 12 * wMax : 1e9)))
            post.setRenderPipelineState(glassPS)
            if !split { post.setDepthStencilState(depthRead) }
            post.setFragmentBytes(&gu, length: MemoryLayout<G3DGlassUniforms>.stride, index: 3)
            post.setFragmentBuffer(db, offset: 0, index: 4)
            post.setFragmentTexture(atlas, index: 0)
            post.setFragmentTexture(sceneTex, index: 1)
            post.setFragmentTexture(appDepth, index: 2)
            post.setFragmentTexture(refrDepth ? auxTex : dummy, index: 3)
            post.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            stats.glassSegments = gl.segments.count
            stats.drawCalls += 1
        }

        // Flash et noir.
        if !split { post.setDepthStencilState(depthOff) }
        for c in [SIMD4<Float>(1, 1, 1, frame.flash), SIMD4<Float>(0, 0, 0, frame.black)] where c.w > 0.001 {
            var cc = c
            post.setRenderPipelineState(fullPS)
            post.setFragmentBytes(&cc, length: MemoryLayout<SIMD4<Float>>.stride, index: 0)
            post.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            stats.drawCalls += 1
        }
        post.endEncoding()
        lastStats = stats
    }

    /// Décor de prévisualisation (ciel, mer, île) — sert aux aperçus hors écran et au banc, pas à l'app.
    /// v3 : décor d'aperçu ET sa profondeur (depth32Float, .store) — tient lieu de passe scène de l'app dans les tests / le banc.
    public func encodePreviewBackdrop(commandBuffer cb: MTLCommandBuffer, target: MTLTexture, depth: MTLTexture, view: float4x4,
                                      lighting: G3DLighting, props: G3DPreviewProps) throws {
        try preparePipelines(colorPixelFormat: target.pixelFormat)
        guard let P = pipelines[target.pixelFormat.rawValue] else { throw G3DError.pipeline("format") }
        var u = uniforms(space: G3DLensSpace(aspect: Float(target.width) / Float(max(1, target.height)), fovDegrees: lensFovDegrees),
                         lighting: lighting, view: view, width: target.width, height: target.height, t: 0)
        var b = G3DBackDepthUniforms(sphere: SIMD4(props.sphereCenter, props.sphereRadius), wall: SIMD4(props.wallDepth, 0, 0, 0),
                                     sky: SIMD4(props.near, props.far, props.cameraHeight, 0))
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = target
        rp.colorAttachments[0].loadAction = .dontCare
        rp.colorAttachments[0].storeAction = .store
        rp.depthAttachment.texture = depth
        rp.depthAttachment.loadAction = .clear
        rp.depthAttachment.clearDepth = 1
        rp.depthAttachment.storeAction = .store
        guard let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { throw G3DError.encoder }
        enc.label = "G3D.décorProfondeur"
        enc.setRenderPipelineState(P.backDepth)
        enc.setDepthStencilState(depthAlwaysWrite)
        enc.setFragmentBytes(&u, length: MemoryLayout<G3DUniforms>.stride, index: 2)
        enc.setFragmentBytes(&b, length: MemoryLayout<G3DBackDepthUniforms>.stride, index: 5)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
    }

    public func encodePreviewBackdrop(commandBuffer cb: MTLCommandBuffer, target: MTLTexture, view: float4x4, lighting: G3DLighting) throws {
        try preparePipelines(colorPixelFormat: target.pixelFormat)
        guard let P = pipelines[target.pixelFormat.rawValue] else { throw G3DError.pipeline("format") }
        var u = uniforms(space: G3DLensSpace(aspect: Float(target.width) / Float(max(1, target.height)), fovDegrees: lensFovDegrees),
                         lighting: lighting, view: view, width: target.width, height: target.height, t: 0)
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = target
        rp.colorAttachments[0].loadAction = .dontCare
        rp.colorAttachments[0].storeAction = .store
        rp.depthAttachment.texture = try depthTexture(target.width, target.height)
        rp.depthAttachment.loadAction = .clear
        rp.depthAttachment.storeAction = .dontCare
        guard let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { throw G3DError.encoder }
        enc.setRenderPipelineState(P.back)
        enc.setDepthStencilState(depthOff)
        enc.setFragmentBytes(&u, length: MemoryLayout<G3DUniforms>.stride, index: 2)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
    }
}

public enum G3DError: Error { case texture, buffer, encoder, pipeline(String) }

// MARK: - Atlas

func G3DRenderer_loadPNG(device: MTLDevice, url: URL) -> MTLTexture? {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
    let w = img.width, h = img.height
    var px = [UInt8](repeating: 0, count: w * h * 4)
    let ok: Bool = px.withUnsafeMutableBytes { raw in
        guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        return true
    }
    guard ok else { return nil }
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: false)
    d.usage = [.shaderRead]
    guard let t = device.makeTexture(descriptor: d) else { return nil }
    t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: px, bytesPerRow: w * 4)
    t.label = "g3d.atlas"
    return t
}

/// Atlas de secours (disques doux) si le PNG manque : le module reste utilisable.
func G3DRenderer_fallbackAtlas(device: MTLDevice) throws -> MTLTexture {
    let n = 256, W = n * 4
    var px = [UInt8](repeating: 0, count: W * W * 4)
    for cy in 0..<4 { for cx in 0..<4 { for y in 0..<n { for x in 0..<n {
        let dx = (Float(x) + 0.5) / Float(n) * 2 - 1, dy = (Float(y) + 0.5) / Float(n) * 2 - 1
        let a = max(0, 1 - sqrt(dx * dx + dy * dy))
        let i = ((cy * n + y) * W + cx * n + x) * 4
        let v = UInt8(min(255, a * a * 255))
        px[i] = v; px[i + 1] = v; px[i + 2] = v; px[i + 3] = v
    } } } }
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: W, height: W, mipmapped: false)
    d.usage = [.shaderRead]
    guard let t = device.makeTexture(descriptor: d) else { throw G3DError.texture }
    t.replace(region: MTLRegionMake2D(0, 0, W, W), mipmapLevel: 0, withBytes: px, bytesPerRow: W * 4)
    return t
}
