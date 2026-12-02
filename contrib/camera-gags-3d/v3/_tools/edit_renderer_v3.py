# v3 : G3DRenderer.swift (copie v2) → profondeur de la scène de l'app en lecture seule. Remplacements exacts.
import sys, pathlib
p = pathlib.Path(sys.argv[1])
s = p.read_text()
def rep(old, new, count=1):
    global s
    n = s.count(old)
    if n != count:
        sys.exit(f"motif trouvé {n} fois (attendu {count}) : {old[:80]!r}")
    s = s.replace(old, new)

rep("// des objets opaques écrite en mémoire de tuile, color(1), lue par les sprites), profondeur en mémoire de tuile.\n",
    "// des objets opaques écrite en mémoire de tuile, color(1), lue par les sprites), profondeur en mémoire de tuile.\n"
    "// v3 (26 nov. 2026) : profondeur de la scène de l'app (GlobeRenderer, depth32Float, LECTURE SEULE) passée en\n"
    "// `sceneDepth:` → réfraction selon la profondeur (objets proches de la vitre non décalés) et soft particles près\n"
    "// de l'île / de la géométrie. sceneDepth = nil → exactement le chemin v2.\n")

rep("/// Mode de réfraction de la vitre.\n",
"""/// v3 : profondeur de la scène de l'app, en LECTURE SEULE (jamais attachée ni écrite par le G3D).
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
""")
rep("    // décor d'aperçu\n    let back: MTLRenderPipelineState\n}",
    "    // décor d'aperçu\n    let back: MTLRenderPipelineState\n    // v3 : décor d'aperçu + profondeur (tests / banc)\n    let backDepth: MTLRenderPipelineState\n}")
rep("    var misc4 = SIMD4<Float>(0.06, 1, 0, 0)\n}",
    "    var misc4 = SIMD4<Float>(0.06, 1, 0, 0)\n    var misc5 = SIMD4<Float>(0, -1, -0.05, 1)\n    var misc6 = SIMD4<Float>(0.15, 0, 0, 0.30)\n}")
rep("struct G3DGlassUniforms { var a: SIMD4<Float>; var counts: SIMD4<Int32>; var impact: SIMD4<Float> }",
    "struct G3DGlassUniforms { var a: SIMD4<Float>; var counts: SIMD4<Int32>; var impact: SIMD4<Float> }\n"
    "/// v3 : accessoires du décor d'aperçu avec profondeur (sphère : centre caméra + rayon ; mur : z ; sky : near, far, hauteur).\n"
    "struct G3DBackDepthUniforms { var sphere: SIMD4<Float>; var wall: SIMD4<Float>; var sky: SIMD4<Float> }\n\n"
    "/// v3 : décor d'aperçu avec profondeur (tests / banc), en mètres, espace caméra des gags.\n"
    "public struct G3DPreviewProps: Sendable {\n"
    "    /// Rocher rayé : centre (caméra, m) et rayon (m) ; rayon ≤ 0 = absent.\n"
    "    public var sphereCenter = SIMD3<Float>(0, 0, -1)\n"
    "    public var sphereRadius: Float = 0\n"
    "    /// Mur quadrillé plein écran à cette profondeur (m) ; ≤ 0 = absent.\n"
    "    public var wallDepth: Float = 0\n"
    "    /// Projection de la « scène » d'aperçu (pour le tampon de profondeur).\n"
    "    public var near: Float = 0.05\n"
    "    public var far: Float = 2000\n"
    "    public var cameraHeight: Float = 1.6\n"
    "    public init() {}\n"
    "}")
rep("    public var refractionPath: G3DRefractionPath = .none\n}",
    "    public var refractionPath: G3DRefractionPath = .none\n"
    "    /// v3 : profondeur de la scène (utilisée / ignorée et pourquoi).\n"
    "    public var sceneDepth: G3DSceneDepthStatus = .none\n"
    "    /// v3 : réfraction selon la profondeur active sur cette passe.\n"
    "    public var depthAwareRefraction = false\n"
    "}")
rep("    public var crackCulling = true\n",
    "    public var crackCulling = true\n"
    "    /// v3 : réfraction selon la profondeur (quand sceneDepth est fourni et le mode .full actif).\n"
    "    public var depthAwareRefraction = true\n"
    "    /// v3 : portée du fondu des sprites près de la géométrie de la SCÈNE, relative à la profondeur de vue (0,15).\n"
    "    public var sceneSoftRange: Float = 0.15\n")
rep("    private let dummy: MTLTexture\n",
    "    private let dummy: MTLTexture\n"
    "    /// v3 : profondeur 1×1 (valeur 1) liée quand aucune profondeur de scène n'est fournie (jamais lue alors).\n"
    "    private let dummyDepth: MTLTexture\n"
    "    /// v3 : profondeur de vue des objets des gags CONSERVÉE (private) pour la 2e passe quand la réfraction dépend de la profondeur.\n"
    "    private var auxStored: MTLTexture?\n")
rep("        dummy = dm\n",
    "        dummy = dm\n"
    "        let zd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: 1, height: 1, mipmapped: false)\n"
    "        zd.usage = [.renderTarget, .shaderRead]\n"
    "        zd.storageMode = .private\n"
    "        guard let zt = device.makeTexture(descriptor: zd), let q0 = device.makeCommandQueue(), let c0 = q0.makeCommandBuffer() else { throw G3DError.texture }\n"
    "        zt.label = \"g3d.dummyDepth\"\n"
    "        let zp = MTLRenderPassDescriptor()\n"
    "        zp.depthAttachment.texture = zt\n"
    "        zp.depthAttachment.loadAction = .clear\n"
    "        zp.depthAttachment.clearDepth = 1\n"
    "        zp.depthAttachment.storeAction = .store\n"
    "        c0.makeRenderCommandEncoder(descriptor: zp)?.endEncoding()\n"
    "        c0.commit()\n"
    "        c0.waitUntilCompleted()\n"
    "        dummyDepth = zt\n")
rep("            back: try make(\"g3dFullVS\", \"g3dBackFS\", blend: 0, aux: false))",
    "            back: try make(\"g3dFullVS\", \"g3dBackFS\", blend: 0, aux: false),\n"
    "            backDepth: try make(\"g3dFullVS\", \"g3dBackDepthFS\", blend: 0, aux: false))")
rep("        u.misc4 = SIMD4(softRange, softParticles ? 1 : 0, 0, 0)\n        return u",
    "        u.misc4 = SIMD4(softRange, softParticles ? 1 : 0, 0, 0)\n"
    "        u.misc6 = SIMD4(sceneSoftRange, 0, 0, L.paneDepth)\n        return u")
rep("""    private func auxTexture(_ w: Int, _ h: Int) throws -> MTLTexture { try attachment(&aux, .r32Float, w, h, "g3d.viewZ") }""",
"""    private func auxTexture(_ w: Int, _ h: Int) throws -> MTLTexture { try attachment(&aux, .r32Float, w, h, "g3d.viewZ") }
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
    }""")
# encode(t:) — paramètre sceneDepth
rep("""                       t: Float, view: float4x4, lighting: G3DLighting, options: G3DOptions = G3DOptions()) throws {
        let space = G3DLensSpace(aspect: Float(target.width) / Float(max(1, target.height)), fovDegrees: lensFovDegrees)
        let frame = LensOverlay3D.build(t: t, space: space, options: options)
        try encode(commandBuffer: cb, target: target, sceneColor: sceneColor, frame: frame, view: view, lighting: lighting)""",
"""                       t: Float, view: float4x4, lighting: G3DLighting, options: G3DOptions = G3DOptions(),
                       sceneDepth: G3DSceneDepth? = nil) throws {
        let space = G3DLensSpace(aspect: Float(target.width) / Float(max(1, target.height)), fovDegrees: lensFovDegrees)
        let frame = LensOverlay3D.build(t: t, space: space, options: options)
        try encode(commandBuffer: cb, target: target, sceneColor: sceneColor, frame: frame, view: view, lighting: lighting, sceneDepth: sceneDepth)""")
rep("""                       frame: G3DFrame, view: float4x4, lighting: G3DLighting) throws {""",
"""                       frame: G3DFrame, view: float4x4, lighting: G3DLighting, sceneDepth: G3DSceneDepth? = nil) throws {""")
rep("""        u.misc2.y = path == .cracks ? 1 : (path == .full ? 2 : 0)
""", """        u.misc2.y = path == .cracks ? 1 : (path == .full ? 2 : 0)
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
""")
rep("""        rp.colorAttachments[1].texture = try auxTexture(target.width, target.height)
        rp.colorAttachments[1].loadAction = .clear
        rp.colorAttachments[1].clearColor = MTLClearColor(red: 1e4, green: 0, blue: 0, alpha: 0)
        rp.colorAttachments[1].storeAction = .dontCare""",
"""        // v3 : avec la réfraction selon la profondeur, la profondeur de vue des gags est conservée pour la passe de la vitre.
        let auxTex = refrDepth ? try auxStoredTexture(target.width, target.height) : try auxTexture(target.width, target.height)
        rp.colorAttachments[1].texture = auxTex
        rp.colorAttachments[1].loadAction = .clear
        rp.colorAttachments[1].clearColor = MTLClearColor(red: 1e4, green: 0, blue: 0, alpha: 0)
        rp.colorAttachments[1].storeAction = refrDepth ? .store : .dontCare""")
rep("""            enc.setFragmentTexture(atlas, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: si.count)""",
"""            enc.setFragmentTexture(atlas, index: 0)
            enc.setFragmentTexture(appDepth, index: 2)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: si.count)""")
rep("""            post.setFragmentTexture(sceneTex, index: 1)
            post.drawPrimitives""",
"""            post.setFragmentTexture(sceneTex, index: 1)
            post.setFragmentTexture(appDepth, index: 2)
            post.setFragmentTexture(refrDepth ? auxTex : dummy, index: 3)
            post.drawPrimitives""")
# split doit être calculé avant le bloc v3 : vérification d'ordre
i_split = s.index("let split = path == .full && !gl.isEmpty")
i_v3 = s.index("let dStatus = sceneDepthStatus")
if i_split > i_v3: sys.exit("ordre split / v3 incorrect")
# décor d'aperçu avec profondeur
rep("""    public func encodePreviewBackdrop(commandBuffer cb: MTLCommandBuffer, target: MTLTexture, view: float4x4, lighting: G3DLighting) throws {""",
"""    /// v3 : décor d'aperçu ET sa profondeur (depth32Float, .store) — tient lieu de passe scène de l'app dans les tests / le banc.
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
        enc.setDepthStencilState(depthOff)    // écriture inconditionnelle via [[depth(any)]] : compare .always, write true
        enc.setDepthStencilState(depthAlwaysWrite)
        enc.setFragmentBytes(&u, length: MemoryLayout<G3DUniforms>.stride, index: 2)
        enc.setFragmentBytes(&b, length: MemoryLayout<G3DBackDepthUniforms>.stride, index: 5)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
    }

    public func encodePreviewBackdrop(commandBuffer cb: MTLCommandBuffer, target: MTLTexture, view: float4x4, lighting: G3DLighting) throws {""")
rep("    private let depthOff: MTLDepthStencilState\n",
    "    private let depthOff: MTLDepthStencilState\n    private let depthAlwaysWrite: MTLDepthStencilState\n")
rep("        depthOff = try ds(.always, false)\n", "        depthOff = try ds(.always, false)\n        depthAlwaysWrite = try ds(.always, true)\n")
p.write_text(s)
print("G3DRenderer.swift : modifications v3 appliquées")
