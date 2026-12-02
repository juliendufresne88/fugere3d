// GlobeRenderer.swift — rendu Metal : ciel étoilé, Terre déplacée (relief ETOPO),
// nuages, atmosphère, île + chute d'eau, puis bloom, rayons de soleil et tonemapping.
import Foundation
import Metal
import MetalKit
import simd

@MainActor
final class GlobeRenderer {
    let device: MTLDevice
    let queue: MTLCommandQueue
    let tex: GlobeTextures
    let islandModel: GlobeIslandModel
    private let library: MTLLibrary
    private let hdrFormat: MTLPixelFormat = .rgba16Float
    private let depthFormat: MTLPixelFormat = .depth32Float

    private var pSky, pEarth, pCloud, pAtmo, pIslandSky, pTerrain, pOcean, pWf, pMist, pPalm: MTLRenderPipelineState
    private var pBright, pBlur, pRays: MTLRenderPipelineState
    private var pComposite: [UInt: MTLRenderPipelineState] = [:]
    private let dsWrite, dsRead, dsOff: MTLDepthStencilState

    private let sphereLL: MTLBuffer, sphereIdx: MTLBuffer, sphereIdxCount: Int
    private let terrainVB: MTLBuffer, terrainIB: MTLBuffer, terrainIdxCount: Int
    private let oceanVB: MTLBuffer, oceanIB: MTLBuffer, oceanIdxCount: Int
    private let wfVB: MTLBuffer, wfVertCount: Int
    private let palmVB: MTLBuffer?, palmVertCount: Int
    private let islandHeightTex: MTLTexture
    // Jalon D : maillages texturés (cocotiers, cabane, rochers, personnages, banc de sable)
    private var pMesh: MTLRenderPipelineState, pSmoke: MTLRenderPipelineState
    private let storyAlb: MTLTexture, storyNrm: MTLTexture
    private let staticVB: MTLBuffer?, staticCount: Int
    private var protoV: [Float] = []
    private var protoRanges: [StMeshKey: StRange] = [:]
    private var protoVB: MTLBuffer?
    private var protoDirty = true
    private let layout: StLayout
    /// Sommet du volcan (monde), pour la lueur de lave des gags 3D de lentille (contrib/camera-gags-3d).
    var craterWorld: SIMD3<Float> { layout.crater }

    private var hdr: MTLTexture?, depth: MTLTexture?
    /// Gags 3D v3 (contrib/camera-gags-3d) : garder la profondeur de la passe scène (storeAction .store) pour la leur
    /// prêter en LECTURE SEULE, même quand le module de particules est absent.
    var keepDepthForGags = false
    /// Profondeur de la passe scène (depth32Float, usage renderTarget + shaderRead, private, taille de la cible).
    /// Contenu valide après `encode` d'une image de l'histoire, dans le même command buffer, si `keepDepthForGags`
    /// ou si le module de particules est actif (sinon storeAction .dontCare : contenu indéfini).
    var sceneDepth: MTLTexture? { depth }
    /// Particules de contrib/particules (nil si le module n'a pas pu démarrer : la scène continue sans).
    private(set) var storyFX: GilliganStoryFX?
    /// Personnages v2 (nil si les fichiers manquent : l'histoire continue sans eux).
    private(set) var persos: GilliganPersoGPU?
    /// Feuilles tropicales (contrib/feuilles). nil si désactivées (TG_FEUILLES=0) ou si Metal refuse : la scène continue sans.
    private var feu: FeuFeuilles?
    private var feuPipe: MTLRenderPipelineState?
    private var feuCouronnes: [(base: SIMD3<Float>, height: Float, lean: SIMD3<Float>, seed: Int)] = []
    private var feuDernierT: Float = -1
    /// FEUILLES-PLUS (contrib/feuilles-plus/3-contours) : bords des feuilles anticrénelés, fondu en transparence.
    var feuillesContours: FeuillesContours?
    /// FEUILLES-PLUS (contrib/feuilles-plus/2-posees) : feuilles posées sur la pente du sable, flottantes sur l'eau.
    var feuillesPosees: FeuillesPosees?
    /// FEUILLES-PLUS (contrib/feuilles-plus/4-eau) : ondulation quand une feuille touche l'eau, coulée après 10-20 s.
    var feuillesEau: FeuillesEau?
    /// FEUILLES-PLUS (contrib/feuilles-plus/5-sable-rafales) : grains de sable soulevés par les rafales du vent commun.
    var sableRafales: SableRafales?
    /// FEUILLES-PLUS (contrib/feuilles-plus/1-ombres) : ombres des feuilles dans la shadow map du soleil.
    var feuillesOmbres: FeuillesOmbres?
    /// Interrupteur à chaud. Si `TG_FEUILLES=0` à l'init, `feu` était nil et l'ancien setter
    /// restait sans effet. Désormais la première activation crée FeuFeuilles / le pipeline / les ombres.
    var feuillesActives: Bool {
        get { feu?.config.enabled ?? false }
        set {
            if newValue {
                assurerFeuillesCreees()
                feu?.config.enabled = true
            } else {
                feu?.config.enabled = false
            }
        }
    }

    /// Création paresseuse : même si les feuilles ont été sautées au démarrage, on peut les rallumer depuis Options.
    /// Si Metal refuse, `feu` reste nil et `feuillesActives` demeure faux (limitation restante).
    func assurerFeuillesCreees() {
        if feu != nil { return }
        var cfg = FeuConfig()
        cfg.enabled = true
        guard let f = try? FeuFeuilles(device: device, config: cfg) else {
            tgLog("feuilles : création à la demande impossible")
            return
        }
        guard let pipe = try? f.drawPipeline(color: hdrFormat, depth: depthFormat) else {
            tgLog("feuilles : pipeline à la demande impossible")
            return
        }
        feu = f
        feuPipe = pipe
        if feuCouronnes.isEmpty {
            feuCouronnes = GlobeRenderer.feuCocotiers(island: islandModel, layout: layout)
        }
        if feuillesOmbres == nil {
            feuillesOmbres = try? FeuillesOmbres(device: device)
        }
        tgLog("feuilles : créées à la demande, \(cfg.count) feuilles, \(feuCouronnes.count) cocotiers")
    }
    /// ECL (contrib/eclairage) : soleil ombré, ciel, lave, éclairs.
    let ecl: EclairageGPU
    /// VENT (contrib/vegetation-vent) : cocotiers, herbes et buissons au vent.
    let vent: VentGPU
    private var ventPoidsDecor: MTLBuffer?, ventPoidsProtos: MTLBuffer?
    private var pPerso: MTLRenderPipelineState!, pPersoT: MTLRenderPipelineState!
    private var bright: MTLTexture?, blurA: MTLTexture?, blurB: MTLTexture?, rays: MTLTexture?
    private var size = (0, 0)

    var reliefExaggeration: Float = 20
    var atmosphereStrength: Float = 1
    var exposure: Float = 1
    var bloomStrength: Float = 0.6
    var raysStrength: Float = 0.9
    let sunIntensity: Float = 3.0
    let islandSunIntensity: Float = 1.8

    init(device: MTLDevice, assetsDirectory: URL, island: GlobeIslandModel) throws {
        self.device = device
        guard let q = device.makeCommandQueue() else { throw GlobeError.metal("file de commandes") }
        queue = q
        let opts = MTLCompileOptions()
        opts.languageVersion = .version3_0
        let lib: MTLLibrary
        do { lib = try device.makeLibrary(source: globeMetalSource, options: opts) }
        catch { throw GlobeError.metal("compilation des shaders : \(error)") }
        library = lib
        tex = try GlobeAssetLoader.load(device: device, queue: q, directory: assetsDirectory)
        islandModel = island

        func ds(_ test: Bool, _ write: Bool) -> MTLDepthStencilState {
            let d = MTLDepthStencilDescriptor()
            d.depthCompareFunction = test ? .less : .always
            d.isDepthWriteEnabled = write
            return device.makeDepthStencilState(descriptor: d)!
        }
        dsWrite = ds(true, true); dsRead = ds(true, false); dsOff = ds(false, false)

        enum B { case none, alpha, premul }
        func pipe(_ vs: String, _ fs: String, _ color: MTLPixelFormat, depth: Bool, blend: B) throws -> MTLRenderPipelineState {
            guard let v = lib.makeFunction(name: vs), let f = lib.makeFunction(name: fs) else {
                throw GlobeError.metal("fonction \(vs)/\(fs) absente")
            }
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = v; d.fragmentFunction = f
            d.colorAttachments[0].pixelFormat = color
            if depth { d.depthAttachmentPixelFormat = .depth32Float }
            let c = d.colorAttachments[0]!
            switch blend {
            case .none: break
            case .alpha:
                c.isBlendingEnabled = true
                c.sourceRGBBlendFactor = .sourceAlpha; c.destinationRGBBlendFactor = .oneMinusSourceAlpha
                c.sourceAlphaBlendFactor = .one; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            case .premul:
                c.isBlendingEnabled = true
                c.sourceRGBBlendFactor = .one; c.destinationRGBBlendFactor = .oneMinusSourceAlpha
                c.sourceAlphaBlendFactor = .one; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            do { return try device.makeRenderPipelineState(descriptor: d) }
            catch { throw GlobeError.metal("pipeline \(fs) : \(error)") }
        }
        let H = hdrFormat
        pSky = try pipe("globe_fsVS", "globe_skyFS", H, depth: true, blend: .none)
        pEarth = try pipe("globe_earthVS", "globe_earthFS", H, depth: true, blend: .none)
        pCloud = try pipe("globe_cloudVS", "globe_cloudFS", H, depth: true, blend: .premul)
        pAtmo = try pipe("globe_fsVS", "globe_atmoFS", H, depth: true, blend: .premul)
        pIslandSky = try pipe("globe_fsVS", "globe_islandSkyFS", H, depth: true, blend: .none)
        pTerrain = try pipe("globe_terrainVS", "globe_terrainFS", H, depth: true, blend: .none)
        pOcean = try pipe("globe_oceanVS", "globe_oceanFS", H, depth: true, blend: .alpha)
        pWf = try pipe("globe_wfVS", "globe_wfFS", H, depth: true, blend: .premul)
        pMist = try pipe("globe_mistVS", "globe_mistFS", H, depth: true, blend: .premul)
        pPalm = try pipe("globe_palmVS", "globe_palmFS", H, depth: true, blend: .none)
        pMesh = try pipe("globe_meshVS", "globe_meshFS", H, depth: true, blend: .none)
        pPerso = try pipe("globe_persoVS", "globe_persoFS", H, depth: true, blend: .none)
        pPersoT = try pipe("globe_persoVS", "globe_persoFS", H, depth: true, blend: .premul)
        pSmoke = try pipe("globe_smokeVS", "globe_smokeFS", H, depth: true, blend: .premul)
        pBright = try pipe("globe_fsVS", "globe_brightFS", H, depth: false, blend: .none)
        pBlur = try pipe("globe_fsVS", "globe_blurFS", H, depth: false, blend: .none)
        pRays = try pipe("globe_fsVS", "globe_raysFS", H, depth: false, blend: .none)
        let makeComposite: (MTLPixelFormat) throws -> MTLRenderPipelineState = { fmt in
            try pipe("globe_fsVS", "globe_compositeFS", fmt, depth: false, blend: .none)
        }
        let compositeBGRA = try makeComposite(.bgra8Unorm)
        // ECL : pipelines « profondeur seule » sur les vertex shaders de l'île (passe d'ombre du soleil).
        do { ecl = try EclairageGPU(device: device, library: lib, fonctionsSommet: ["globe_meshVS", "globe_persoVS", "globe_palmVS", "vent_vegetationVS"]) }
        catch { throw GlobeError.metal("éclairage : \(error)") }

        // Sphère : grille lon/lat 1024 x 512 (sommets dupliqués à la couture).
        let W = 1024, Hh = 512
        var ll = [SIMD2<Float>](); ll.reserveCapacity((W + 1) * (Hh + 1))
        for j in 0...Hh {
            let lat = Float.pi / 2 - Float(j) / Float(Hh) * .pi
            for i in 0...W { ll.append(SIMD2(-Float.pi + Float(i) / Float(W) * 2 * .pi, lat)) }
        }
        var idx = [UInt32](); idx.reserveCapacity(W * Hh * 6)
        for j in 0..<Hh { for i in 0..<W {
            let a = UInt32(j * (W + 1) + i), b = a + 1, c = a + UInt32(W + 1), d = c + 1
            idx += [a, c, b, b, c, d]
        } }
        sphereLL = device.makeBuffer(bytes: ll, length: ll.count * MemoryLayout<SIMD2<Float>>.stride, options: .storageModeShared)!
        sphereIdx = device.makeBuffer(bytes: idx, length: idx.count * 4, options: .storageModeShared)!
        sphereIdxCount = idx.count

        terrainVB = device.makeBuffer(bytes: island.vertices, length: island.vertices.count * 4, options: .storageModeShared)!
        terrainIB = device.makeBuffer(bytes: island.indices, length: island.indices.count * 4, options: .storageModeShared)!
        terrainIdxCount = island.indices.count

        // Océan : grille 96 x 96 sur 40 km.
        let on = 96, osz: Float = 40000
        var ov = [SIMD2<Float>](), oi = [UInt32]()
        for j in 0...on { for i in 0...on {
            ov.append(SIMD2(-osz / 2 + Float(i) / Float(on) * osz, -osz / 2 + Float(j) / Float(on) * osz))
        } }
        for j in 0..<on { for i in 0..<on {
            let a = UInt32(j * (on + 1) + i), b = a + 1, c = a + UInt32(on + 1), d = c + 1
            oi += [a, c, b, b, c, d]
        } }
        oceanVB = device.makeBuffer(bytes: ov, length: ov.count * 8, options: .storageModeShared)!
        oceanIB = device.makeBuffer(bytes: oi, length: oi.count * 4, options: .storageModeShared)!
        oceanIdxCount = oi.count

        wfVB = device.makeBuffer(bytes: island.wfVertices, length: island.wfVertices.count * 4, options: .storageModeShared)!
        wfVertCount = island.wfVertices.count / 5
        palmVertCount = island.palmVertices.count / 9
        palmVB = palmVertCount > 0 ? device.makeBuffer(bytes: island.palmVertices, length: island.palmVertices.count * 4, options: .storageModeShared) : nil

        let n = GlobeIslandModel.n
        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r32Float, width: n, height: n, mipmapped: false)
        td.usage = [.shaderRead]; td.storageMode = .shared
        let iht = device.makeTexture(descriptor: td)!
        island.heights.withUnsafeBytes { b in
            iht.replace(region: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0, withBytes: b.baseAddress!, bytesPerRow: n * 4)
        }
        islandHeightTex = iht
        if ProcessInfo.processInfo.environment["GLOBE_DEBUG"] != nil {
            print("GlobeGilligan debug : relief \(tex.hMin)..\(tex.hMax) m, île plateau \(island.plateau) m, cocotiers \(island.palmCount), chute \(island.wfTop) -> \(island.wfBottom)")
        }
        // Textures CC0 (Poly Haven / ambientCG) en tableaux 1024² avec mipmaps.
        let stTex = try GlobeRenderer.loadStoryTextures(device: device, queue: q, dir: assetsDirectory.appendingPathComponent("story"))
        storyAlb = stTex.0
        storyNrm = stTex.1
        layout = StLayout.make(island: island)
        let pdir = Bundle.main.resourceURL.map { $0 } ?? assetsDirectory
        persos = GilliganPersoGPU(device: device, dir: ProcessInfo.processInfo.environment["TG_PERSO_DIR"].map { URL(fileURLWithPath: $0) } ?? pdir)
        if let p = persos { GilliganStory.raftAnchors = p.anchors }
        var sb = StMeshBuilder()
        var ventArbres: [VentArbre] = []
        GlobeRenderer.buildIslandProps(&sb, island: island, layout: layout, ventArbres: &ventArbres)
        staticCount = sb.vertexCount
        staticVB = staticCount > 0 ? device.makeBuffer(bytes: sb.v, length: sb.v.count * 4, options: .storageModeShared) : nil
        let ventGPU: VentGPU
        do { ventGPU = try VentGPU(device: device, library: lib, island: island, layout: layout) }
        catch { throw GlobeError.metal("vent : \(error)") }
        vent = ventGPU
        ventPoidsDecor = ventGPU.tamponPoids(sommets: sb.v, arbres: ventArbres)
        // préchauffe : maillages procéduraux de l'histoire (banc de sable, bébé cocotier)
        _ = protoRange(.patch); _ = protoRange(.babyPalm)
        uploadProtos()
        storyFX = GilliganStoryFX(device: device, layout: layout, island: island)
        pComposite[MTLPixelFormat.bgra8Unorm.rawValue] = compositeBGRA
        compositeFactory = makeComposite
        // Feuilles tropicales (contrib/feuilles) : 500 feuilles par défaut ; interrupteur FeuConfig.enabled / TG_FEUILLES=0
        let feuCfg = FeuConfig()
        if feuCfg.enabled {
            feu = try? FeuFeuilles(device: device, config: feuCfg)
            feuPipe = try? feu?.drawPipeline(color: hdrFormat, depth: depthFormat)
            // FEUILLES-PLUS 3-contours : même vertex shader, fragment adouci (fwidth) + mélange alpha ; repli = pipeline d'origine
            if feuPipe != nil, let fc = try? FeuillesContours(device: device, couleur: hdrFormat, profondeur: depthFormat) {
                feuillesContours = fc; feuPipe = fc.pipeline
            }
            if feuPipe == nil { feu = nil }
            feuCouronnes = GlobeRenderer.feuCocotiers(island: island, layout: layout)
            if feu != nil { feuillesPosees = try? FeuillesPosees(device: device, ile: island) }   // FEUILLES-PLUS 2-posees
            if let fp = feuillesPosees {                                                          // FEUILLES-PLUS 4-eau
                feuillesEau = try? FeuillesEau(device: device, posees: fp, sourceGlobe: globeMetalSource, couleur: hdrFormat, profondeur: depthFormat)
            }
            if feu != nil { feuillesOmbres = try? FeuillesOmbres(device: device) }   // FEUILLES-PLUS
        }
        sableRafales = try? SableRafales(device: device, ile: island, couleur: hdrFormat, profondeur: depthFormat)   // FEUILLES-PLUS 5-sable-rafales
        tgLog("feuilles : \(feu != nil ? "actives, \(feuCfg.count) feuilles, \(feuCouronnes.count) cocotiers" : "désactivées")")
    }

    private var compositeFactory: ((MTLPixelFormat) throws -> MTLRenderPipelineState)?

    private func compositePipe(_ fmt: MTLPixelFormat) -> MTLRenderPipelineState? {
        if let p = pComposite[fmt.rawValue] { return p }
        guard let f = compositeFactory, let p = try? f(fmt) else { return nil }
        pComposite[fmt.rawValue] = p
        return p
    }

    private func ensureTargets(_ w: Int, _ h: Int) {
        if size == (w, h), hdr != nil { return }
        size = (w, h)
        func t(_ fmt: MTLPixelFormat, _ w: Int, _ h: Int) -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: fmt, width: max(w, 1), height: max(h, 1), mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]; d.storageMode = .private
            return device.makeTexture(descriptor: d)!
        }
        hdr = t(hdrFormat, w, h); depth = t(depthFormat, w, h)
        let hw = max(w / 2, 1), hh = max(h / 2, 1)
        bright = t(hdrFormat, hw, hh); blurA = t(hdrFormat, hw, hh); blurB = t(hdrFormat, hw, hh); rays = t(hdrFormat, hw, hh)
    }

    func encode(frame f: GlobeFrame, target: MTLTexture, commandBuffer cb: MTLCommandBuffer) {
        let w = target.width, h = target.height
        ensureTargets(w, h)
        guard let hdr, let depth, let bright, let blurA, let blurB, let rays,
              let comp = compositePipe(target.pixelFormat) else { return }
        let aspect = Float(w) / Float(max(h, 1))
        let proj = gPerspective(fovY: f.fovY, aspect: aspect, near: f.near, far: f.far)
        let view = gLookAt(eye: f.eye, center: f.target, up: f.up)
        let vp = proj * view
        var u = GlobeGPUUniforms()
        u.viewProj = vp
        u.invViewProj = vp.inverse
        u.camPos = SIMD4(f.eye, f.time)
        u.sunDir = SIMD4(f.sunDir, f.mode == .globe ? sunIntensity : islandSunIntensity)
        let relief = reliefExaggeration / 6_371_000
        let maxDisp = max(tex.hMax, 0) * relief
        let cloudR = 1 + maxDisp * 0.6 + 0.006
        u.earth = SIMD4(relief, f.earthRot, f.cloudRot, cloudR)
        u.height = SIMD4(tex.hMin, tex.hMax, cloudR + 0.022, atmosphereStrength)
        u.post = SIMD4(f.fade, f.fadeWhite ? 1 : 0, bloomStrength, raysStrength)
        u.island = SIMD4(f.islandTime, 0, GlobeIslandModel.size, exposure)
        u.wfTop = SIMD4(islandModel.wfTop, 0)
        u.wfBottom = SIMD4(islandModel.wfBottom, 0)
        let fwd = simd_normalize(f.target - f.eye)
        var right = simd_cross(fwd, f.up)
        if simd_length(right) < 1e-5 { right = SIMD3(1, 0, 0) }
        right = simd_normalize(right)
        u.camRight = SIMD4(right, 0)
        u.camUp = SIMD4(simd_cross(right, fwd), 0)
        if let st = f.story {
            u.islandModel = st.islandModel
            u.story = SIMD4(st.sink, st.quake, st.eruption, st.fissure)
            u.volcano = SIMD4(layout.crater, 0)
            u.fissure = SIMD4(layout.beach.x, layout.beach.z, layout.f.x, layout.f.z)
            if let sfx = storyFX {
                sfx.update(story: st)
                u.sunDir.w *= 1 + ecl.reglages.eclairDansSoleil * sfx.fx.flashIntensity   // ECL : le reste de l'éclair = lumière bleutée à part
            }
        }
        // Soleil à l'écran (pour les rayons).
        let sp = vp * SIMD4(f.eye + f.sunDir * (f.far * 0.5), 1)
        var vis: Float = 0
        var suv = SIMD2<Float>(0.5, 0.5)
        if sp.w > 0 {
            let ndc = SIMD2(sp.x, sp.y) / sp.w
            suv = SIMD2(ndc.x * 0.5 + 0.5, 0.5 - ndc.y * 0.5)
            let edge = min(min(suv.x, 1 - suv.x), min(suv.y, 1 - suv.y))
            vis = gSmooth(-0.25, 0.1, edge) * max(simd_dot(fwd, f.sunDir), 0)
            if f.mode == .globe {
                // Soleil caché par la Terre ?
                let b = simd_dot(f.eye, f.sunDir), c = simd_dot(f.eye, f.eye) - 1
                if b < 0 && b * b - c > 0 { vis = 0 }
            } else { vis *= 0.35 }
        }
        u.sunScreen = SIMD4(suv.x, suv.y, vis, aspect)

        // --- ECL : état d'éclairage + passe d'ombre du soleil (avant la scène, même command buffer)
        if f.mode == .island {
            ecl.preparer(EclEntrees(frame: f, cratere: layout.crater, fx: storyFX?.fx))
            vent.preparer(VentEntrees(frame: f))          // VENT
            sableRafales?.encoder(cb, vent: vent.uniformes, modele: u.islandModel, camera: f.eye)   // FEUILLES-PLUS 5-sable-rafales
            if let st = f.story {
                for d in st.draws { _ = protoRange(d.key) }
                if protoDirty { uploadProtos() }
                if let pg = persos, !st.persos.isEmpty { pg.prepare(st.persos, cam: f.eye) }
            }
            var su = u
            ecl.encoderOmbres(cb) { e, passe in
                su.viewProj = passe.lumiereVP
                e.setVertexBytes(&su, length: MemoryLayout<GlobeGPUUniforms>.stride, index: 1)
                vent.lier(e)                              // VENT : même déplacement que la passe scène
                if let p = passe.pipeline("globe_meshVS") {
                    e.setRenderPipelineState(p)
                    if let staticVB {
                        var du = GlobeRenderer.drawUniforms(su.islandModel, SIMD3(1, 1, 1), -1, 0)
                        e.setVertexBuffer(staticVB, offset: 0, index: 0)
                        e.setVertexBuffer(ventPoidsDecor, offset: 0, index: VentGPU.indexPoids)
                        e.setVertexBytes(&du, length: MemoryLayout<StDrawGPU>.stride, index: 2)
                        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: staticCount)
                    }
                    if let st = f.story, let pvb = protoVB {
                        e.setVertexBuffer(pvb, offset: 0, index: 0)
                        e.setVertexBuffer(ventPoidsProtos, offset: 0, index: VentGPU.indexPoids)
                        for d in st.draws {
                            guard let r = protoRanges[d.key] else { continue }
                            var du = GlobeRenderer.drawUniforms(d.model, d.tint, d.mat, d.emis)
                            e.setVertexBytes(&du, length: MemoryLayout<StDrawGPU>.stride, index: 2)
                            e.drawPrimitives(type: .triangle, vertexStart: r.start, vertexCount: r.count)
                        }
                    }
                }
                if let st = f.story, let pg = persos, !st.persos.isEmpty, let p = passe.pipeline("globe_persoVS") {
                    e.setRenderPipelineState(p)
                    pg.draw(e, persos: st.persos, cam: f.eye, translucent: false)   // personnages + radeau-Sam
                }
                if let palmVB, let p = passe.pipeline("globe_palmVS") {
                    e.setRenderPipelineState(p)
                    e.setVertexBuffer(palmVB, offset: 0, index: 0)
                    e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: palmVertCount)
                }
                vent.dessinerOmbres(e, pipeline: passe.pipeline("vent_vegetationVS"))   // VENT : ombres des buissons
            }
        }

        // --- Feuilles tropicales : simulation GPU (île seulement, avant la passe scène)
        if f.mode == .island, let feu {
            let t = f.time
            let dt: Float = feuDernierT < 0 || t <= feuDernierT ? 1.0 / 60 : min(t - feuDernierT, 1.0 / 20)
            feuDernierT = t
            // les 16 cocotiers les plus proches de la caméra : les feuilles tombent là où l'on regarde
            let feuEm = FeuFeuilles.emitters(palms: feuCouronnes, model: u.islandModel)
            feu.setEmitters(Array(feuEm.sorted { simd_length_squared(SIMD3($0.x, $0.y, $0.z) - f.eye) < simd_length_squared(SIMD3($1.x, $1.y, $1.z) - f.eye) }.prefix(16)))
            let ventFeu = vent.etat.versFeuilles()        // VENT : un seul vent pour les palmes et les feuilles qui tombent
            feu.config.wind = ventFeu.wind; feu.config.gust = ventFeu.gust
            feu.sunDir = f.sunDir
            feu.sunIntensity = u.sunDir.w * 0.6                           // la passe HDR est plus lumineuse que le banc
            feu.flash = storyFX?.fx.flashIntensity ?? 0
            feu.config.ambientShare = f.eye.y > 120 ? 0 : 0.30          // pas de feuilles « ambiantes » en altitude
            feu.config.ambientGround = 0
            feu.config.opacity = max(0, 1 - u.story.x / 15)               // l'île s'enfonce : les feuilles s'effacent
            feu.encodeSimulation(commandBuffer: cb, camera: FeuCamera(eye: f.eye, target: f.target, up: f.up, fovY: f.fovY,
                                                                      aspect: aspect, near: f.near, far: f.far), time: t, dt: dt)
            // FEUILLES-PLUS 2-posees : feuilles couchées sur la pente du sable / flottantes (avant les ombres et le dessin)
            feuillesPosees?.encoder(cb, feuilles: feu, modele: u.islandModel, tempsVagues: f.islandTime, temps: t, dt: dt)
            feuillesEau?.encoder(cb, feuilles: feu)       // FEUILLES-PLUS 4-eau : coulée après 10-20 s (avant ombres et dessin)
            // FEUILLES-PLUS : ombres des feuilles de CETTE image (après la simulation), ajoutées à la carte de l'éclairage
            if let fo = feuillesOmbres, ecl.ombresActives {
                fo.encoder(cb, feuilles: feu, carte: ecl.carte, lumiereVP: ecl.etat.lumiereVP, camera: f.eye, temps: t)
            }
        }

        // --- passe scène HDR
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = hdr
        rp.colorAttachments[0].loadAction = .clear
        rp.colorAttachments[0].storeAction = .store
        rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        rp.depthAttachment.texture = depth
        rp.depthAttachment.loadAction = .clear
        rp.depthAttachment.storeAction = f.story != nil && (storyFX != nil || keepDepthForGags) ? .store : .dontCare   // gags 3D v3 : profondeur lue
        rp.depthAttachment.clearDepth = 1
        guard let e = cb.makeRenderCommandEncoder(descriptor: rp) else { return }
        e.label = "GlobeScene"
        e.setCullMode(.none)
        let us = MemoryLayout<GlobeGPUUniforms>.stride
        if f.mode == .globe {
            e.setRenderPipelineState(pSky); e.setDepthStencilState(dsOff)
            e.setFragmentBytes(&u, length: us, index: 0)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

            e.setRenderPipelineState(pEarth); e.setDepthStencilState(dsWrite)
            e.setVertexBuffer(sphereLL, offset: 0, index: 0)
            e.setVertexBytes(&u, length: us, index: 1)
            e.setVertexTexture(tex.height, index: 0)
            e.setFragmentBytes(&u, length: us, index: 0)
            e.setFragmentTexture(tex.albedo, index: 0)
            e.setFragmentTexture(tex.height, index: 1)
            e.setFragmentTexture(tex.water, index: 2)
            e.setFragmentTexture(tex.clouds, index: 3)
            e.drawIndexedPrimitives(type: .triangle, indexCount: sphereIdxCount, indexType: .uint32, indexBuffer: sphereIdx, indexBufferOffset: 0)

            e.setRenderPipelineState(pCloud); e.setDepthStencilState(dsRead)
            e.setFragmentTexture(tex.clouds, index: 0)
            e.drawIndexedPrimitives(type: .triangle, indexCount: sphereIdxCount, indexType: .uint32, indexBuffer: sphereIdx, indexBufferOffset: 0)

            e.setRenderPipelineState(pAtmo); e.setDepthStencilState(dsOff)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        } else {
            ecl.lier(e)                                   // ECL : EclU (tampon 7) + shadow map (texture 7)
            vent.lier(e)                                  // VENT : VentU (tampon de sommets 6)
            e.setRenderPipelineState(pIslandSky); e.setDepthStencilState(dsOff)
            e.setFragmentBytes(&u, length: us, index: 0)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

            e.setRenderPipelineState(pTerrain); e.setDepthStencilState(dsWrite)
            e.setVertexBuffer(terrainVB, offset: 0, index: 0)
            e.setVertexBytes(&u, length: us, index: 1)
            e.setFragmentTexture(storyAlb, index: 0)
            e.setFragmentTexture(storyNrm, index: 1)
            e.drawIndexedPrimitives(type: .triangle, indexCount: terrainIdxCount, indexType: .uint32, indexBuffer: terrainIB, indexBufferOffset: 0)

            // maillages texturés : décor de l'île (suit la bascule), puis personnages et banc de sable
            e.setRenderPipelineState(pMesh)
            e.setFragmentTexture(storyAlb, index: 0)
            e.setFragmentTexture(storyNrm, index: 1)
            if let staticVB {
                var du = GlobeRenderer.drawUniforms(u.islandModel, SIMD3(1, 1, 1), -1, 0)
                e.setVertexBuffer(staticVB, offset: 0, index: 0)
                e.setVertexBuffer(ventPoidsDecor, offset: 0, index: VentGPU.indexPoids)
                e.setVertexBytes(&du, length: MemoryLayout<StDrawGPU>.stride, index: 2)
                e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: staticCount)
            }
            vent.dessiner(e)                              // VENT : herbes et buissons (albédo encore en texture 0)
            e.setRenderPipelineState(pMesh)
            if let st = f.story {
                for d in st.draws { _ = protoRange(d.key) }
                if protoDirty { uploadProtos() }
                if let pvb = protoVB {
                    e.setVertexBuffer(pvb, offset: 0, index: 0)
                    e.setVertexBuffer(ventPoidsProtos, offset: 0, index: VentGPU.indexPoids)
                    for d in st.draws {
                        guard let r = protoRanges[d.key] else { continue }
                        var du = GlobeRenderer.drawUniforms(d.model, d.tint, d.mat, d.emis)
                        e.setVertexBytes(&du, length: MemoryLayout<StDrawGPU>.stride, index: 2)
                        e.drawPrimitives(type: .triangle, vertexStart: r.start, vertexCount: r.count)
                    }
                }
                if let pg = persos, !st.persos.isEmpty {
                    // ECL : pg.prepare(...) est maintenant appelé avant la passe d'ombre
                    e.setRenderPipelineState(pPerso)
                    pg.draw(e, persos: st.persos, cam: f.eye, translucent: false)
                }
            }

            if let palmVB {
                e.setRenderPipelineState(pPalm)
                e.setVertexBuffer(palmVB, offset: 0, index: 0)
                e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: palmVertCount)
            }

            // Feuilles tropicales (contrib/feuilles) : après les opaques, avant l'eau → cachées par les cocotiers et le relief
            if let feu, let feuPipe, feu.config.opacity > 0.001 {
                feu.encodeDraw(into: e, pipeline: feuPipe)
                e.setDepthStencilState(dsWrite); e.setCullMode(.none)
                e.setVertexBytes(&u, length: us, index: 1)                 // rétablit GU (tampon 1) pour l'océan
            }

            e.setRenderPipelineState(pOcean)
            e.setVertexBuffer(oceanVB, offset: 0, index: 0)
            e.setFragmentTexture(islandHeightTex, index: 0)
            e.drawIndexedPrimitives(type: .triangle, indexCount: oceanIdxCount, indexType: .uint32, indexBuffer: oceanIB, indexBufferOffset: 0)
            if let fe = feuillesEau, let feu, feu.config.opacity > 0.001 { fe.dessinerOndes(e, feuilles: feu) }   // FEUILLES-PLUS 4-eau : ondulations
            sableRafales?.dessiner(e, viewProj: vp, droite: right, haut: simd_cross(right, fwd), fovY: f.fovY,
                                   hauteurPixels: hdr.height, soleil: u.sunDir)   // FEUILLES-PLUS 5-sable-rafales

            e.setRenderPipelineState(pWf); e.setDepthStencilState(dsRead)
            e.setVertexBuffer(wfVB, offset: 0, index: 0)
            e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: wfVertCount)

            e.setRenderPipelineState(pMist)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: 240)
            if let st = f.story, let pg = persos, !st.persos.isEmpty {     // Jell-O translucide, après l'eau
                e.setRenderPipelineState(pPersoT); e.setDepthStencilState(dsRead)
                e.setVertexBytes(&u, length: us, index: 1)
                pg.draw(e, persos: st.persos, cam: f.eye, translucent: true)
            }
            if u.story.z > 0.001 && storyFX == nil {   // fumée de secours si le module de particules manque
                e.setRenderPipelineState(pSmoke)
                e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: 420)
            }
        }
        e.endEncoding()
        // particules GPU (après l'opaque, avec la profondeur, dans la cible HDR : le bloom s'y applique)
        if let st = f.story, let sfx = storyFX {
            sfx.encode(hdr: hdr, depth: depth, cb: cb, time: st.time, view: view, proj: proj)
        }

        // --- bloom + rayons (demi-résolution)
        func fs(_ dst: MTLTexture, _ p: MTLRenderPipelineState, _ setup: (MTLRenderCommandEncoder) -> Void) {
            let d = MTLRenderPassDescriptor()
            d.colorAttachments[0].texture = dst
            d.colorAttachments[0].loadAction = .dontCare
            d.colorAttachments[0].storeAction = .store
            guard let en = cb.makeRenderCommandEncoder(descriptor: d) else { return }
            en.setRenderPipelineState(p)
            setup(en)
            en.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            en.endEncoding()
        }
        fs(bright, pBright) { $0.setFragmentTexture(hdr, index: 0) }
        let hw = Float(bright.width), hh = Float(bright.height)
        var src: MTLTexture = bright
        for k in 0..<2 {
            var dx = SIMD2<Float>(Float(1 + k) / hw, 0), dy = SIMD2<Float>(0, Float(1 + k) / hh)
            let s0 = src
            fs(blurB, pBlur) { $0.setFragmentTexture(s0, index: 0); $0.setFragmentBytes(&dx, length: 8, index: 0) }
            fs(blurA, pBlur) { $0.setFragmentTexture(blurB, index: 0); $0.setFragmentBytes(&dy, length: 8, index: 0) }
            src = blurA
        }
        fs(rays, pRays) { $0.setFragmentTexture(bright, index: 0); $0.setFragmentBytes(&u, length: us, index: 0) }

        // --- composition finale vers la cible
        let fd = MTLRenderPassDescriptor()
        fd.colorAttachments[0].texture = target
        fd.colorAttachments[0].loadAction = .dontCare
        fd.colorAttachments[0].storeAction = .store
        guard let ce = cb.makeRenderCommandEncoder(descriptor: fd) else { return }
        ce.setRenderPipelineState(comp)
        ce.setFragmentTexture(hdr, index: 0)
        ce.setFragmentTexture(blurA, index: 1)
        ce.setFragmentTexture(rays, index: 2)
        ce.setFragmentBytes(&u, length: us, index: 0)
        ce.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        ce.endEncoding()
    }

    // MARK: - Jalon D

    private func protoRange(_ key: StMeshKey) -> StRange {
        if let r = protoRanges[key] { return r }
        var b = StMeshBuilder()
        switch key {
        case .patch:
            // banc de sable : dôme aplati, bosselé, sable sec dessus / mouillé sur les bords
            b.ellipsoid(SIMD3(0, -0.3, 0), SIMD3(4.8, 0.65, 4.0), seg: 40, SIMD3(1, 1, 1), StMat.sand, uvRep: SIMD2(1, 1)) { n in
                0.04 * sin(n.x * 9) * cos(n.z * 7)
            }
            b.ellipsoid(SIMD3(0, -0.45, 0), SIMD3(5.6, 0.5, 4.8), seg: 40, SIMD3(1, 1, 1), StMat.wetSand, uvRep: SIMD2(1, 1))
            b.ellipsoid(SIMD3(-1.6, 0.25, 1.2), SIMD3(0.35, 0.2, 0.3), seg: 12, SIMD3(1, 1, 1), StMat.rock, uvRep: SIMD2(1, 1))
        case .babyPalm:
            b.palm(base: SIMD3(0, -0.1, 0), height: 0.55, lean: SIMD3(0.08, 0, 0.03), seed: 7, scale: 0.13, fronds: 6)
            b.ellipsoid(SIMD3(0.12, -0.02, 0.05), SIMD3(0.16, 0.12, 0.16), seg: 14, SIMD3(0.55, 0.4, 0.25), StMat.bark, uvRep: SIMD2(1, 1))
        }
        let start = protoV.count / 12
        protoV += b.v
        let r = StRange(start: start, count: b.vertexCount)
        protoRanges[key] = r
        protoDirty = true
        return r
    }

    private func uploadProtos() {
        guard !protoV.isEmpty else { return }
        protoVB = device.makeBuffer(bytes: protoV, length: protoV.count * 4, options: .storageModeShared)
        protoDirty = false
        ventPoidsProtos = vent.tamponPoids(sommets: protoV, arbres: VentApp.arbresProtos(bebeCocotier: protoRanges[.babyPalm].map { ($0.start, $0.count) }))
    }

    static func drawUniforms(_ model: float4x4, _ tint: SIMD3<Float>, _ mat: Float, _ emis: Float) -> StDrawGPU {
        let m3 = float3x3(SIMD3(model.columns.0.x, model.columns.0.y, model.columns.0.z),
                          SIMD3(model.columns.1.x, model.columns.1.y, model.columns.1.z),
                          SIMD3(model.columns.2.x, model.columns.2.y, model.columns.2.z))
        let det = m3.determinant
        let n3 = abs(det) > 1e-12 ? m3.inverse.transpose : m3
        let nrm = float4x4(SIMD4(n3.columns.0, 0), SIMD4(n3.columns.1, 0), SIMD4(n3.columns.2, 0), SIMD4(0, 0, 0, 1))
        return StDrawGPU(model: model, nrm: nrm, tint: SIMD4(tint, 1), params: SIMD4(mat, emis, 0, 0))
    }

    /// Cocotiers (positions de l'île d'origine), cabane en planches, rochers, bûche — dans le repère de l'île.
    static func buildIslandProps(_ b: inout StMeshBuilder, island: GlobeIslandModel, layout L: StLayout) {
        var ignores: [VentArbre] = []
        buildIslandProps(&b, island: island, layout: L, ventArbres: &ignores)
    }

    /// VENT : idem, et note la plage de sommets de chaque cocotier (balancement au vent).
    static func buildIslandProps(_ b: inout StMeshBuilder, island: GlobeIslandModel, layout L: StLayout, ventArbres: inout [VentArbre]) {
        for p in island.palmSpecs {
            if simd_length(SIMD2(p.base.x - L.beach.x, p.base.z - L.beach.z)) < 16 { continue }
            if simd_length(SIMD2(p.base.x - L.hut.x, p.base.z - L.hut.z)) < 7 { continue }
            let ventDebut = b.vertexCount
            b.palm(base: p.base, height: p.height, lean: p.lean, seed: p.seed)
            ventArbres.append(VentArbre(debut: ventDebut, nombre: b.vertexCount - ventDebut, base: p.base, hauteur: p.height,
                                        inclinaison: p.lean, graine: p.seed))
        }
        // quelques cocotiers près de la plage des naufragés
        for i in 0..<5 {
            let off = L.r * (Float(i) * 7 - 16) - L.f * (12 + Float(i % 2) * 6)
            var base = L.beach + off
            base.y = island.heightAt(base.x, base.z) - 0.3
            let lean = (L.f * 0.25 + L.r * (stHash(i, 3) - 0.5) * 0.3)
            let ventDebut = b.vertexCount, ventH = 7.5 + 3 * stHash(i, 5)
            b.palm(base: base, height: ventH, lean: lean, seed: 500 + i)
            ventArbres.append(VentArbre(debut: ventDebut, nombre: b.vertexCount - ventDebut, base: base, hauteur: ventH,
                                        inclinaison: lean, graine: 500 + i))
        }
        // cabane de planches au toit de palmes
        let hut = L.hut
        let yaw = atan2(L.f.x, L.f.z)
        let R = stRot(SIMD3(0, 1, 0), yaw)
        b.box(hut + SIMD3(0, 1.1, 0), SIMD3(1.8, 1.1, 1.5), rot: R, SIMD3(1, 1, 1), StMat.planks, uvPerM: 0.45)
        for sgn: Float in [-1, 1] {
            let roofRot = R * stRot(SIMD3(1, 0, 0), 0.55 * sgn)
            let c = hut + SIMD3(0, 2.75, 0) + stXYZ(R * SIMD4(0, 0, 0.8 * sgn, 0))
            b.box(c, SIMD3(2.2, 0.12, 1.0), rot: roofRot, SIMD3(0.95, 0.8, 0.45), StMat.leaf, uvPerM: 0.7)
        }
        for k in 0..<4 {
            let corner = SIMD3<Float>(k % 2 == 0 ? -1.75 : 1.75, 0, k < 2 ? -1.45 : 1.45)
            let c = hut + stXYZ(R * SIMD4(corner, 0))
            b.tube(sides: 8, segs: 2, SIMD3(1, 1, 1), StMat.bark, uvRep: SIMD2(1, 2), path: { t in c + SIMD3(0, -0.2 + 2.6 * t, 0) }, radius: { _ in 0.1 })
        }
        // rochers volcaniques et bûche de bois flotté sur la plage
        for i in 0..<9 {
            let a = Float(i) * 1.7
            var c = L.beach + L.r * (cos(a) * 14 + 4) - L.f * (6 + 5 * stHash(i, 9)) + L.f * sin(a) * 2
            c.y = island.heightAt(c.x, c.z)
            let s = 0.4 + 0.9 * stHash(i, 13)
            b.ellipsoid(c, SIMD3(s * 1.3, s * 0.8, s), rot: stRot(SIMD3(0, 1, 0), a), seg: 16, SIMD3(1, 1, 1), StMat.rock, uvRep: SIMD2(1, 1)) { n in
                0.12 * sin(n.x * 7 + Float(i)) * sin(n.z * 5) + 0.06 * sin(n.y * 11)
            }
        }
        let l0 = L.beach - L.f * 4 - L.r * 7, l1 = L.beach - L.f * 3 - L.r * 11
        b.tube(sides: 12, segs: 6, SIMD3(0.9, 0.85, 0.8), StMat.bark, uvRep: SIMD2(1, 3), path: { t in
            var p = l0 + (l1 - l0) * t
            p.y = island.heightAt(p.x, p.z) + 0.22
            return p
        }, radius: { t in 0.26 - 0.06 * t })
    }

    static func loadStoryTextures(device: MTLDevice, queue: MTLCommandQueue, dir: URL) throws -> (MTLTexture, MTLTexture) {
        let loader = MTKTextureLoader(device: device)
        func load(_ name: String, srgb: Bool) throws -> MTLTexture {
            let url = dir.appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath: url.path) else { throw GlobeError.missingAsset("story/" + name) }
            return try loader.newTexture(URL: url, options: [.SRGB: srgb, .generateMipmaps: true,
                .textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue),
                .textureStorageMode: NSNumber(value: MTLStorageMode.private.rawValue)])
        }
        func array(_ suffix: String, srgb: Bool) throws -> MTLTexture {
            let texs = try StMat.files.map { try load("\($0)_\(suffix).jpg", srgb: srgb) }
            let t0 = texs[0]
            // Valider AVANT de créer l'encodeur : un encodeur abandonné sans endEncoding() fait planter Metal.
            for (i, t) in texs.enumerated() where t.width != t0.width || t.height != t0.height || t.pixelFormat != t0.pixelFormat {
                throw GlobeError.badAsset("story/\(StMat.files[i])_\(suffix) : \(t.width)×\(t.height) au lieu de \(t0.width)×\(t0.height)")
            }
            let d = MTLTextureDescriptor()
            d.textureType = .type2DArray
            d.pixelFormat = t0.pixelFormat
            d.width = t0.width; d.height = t0.height
            d.mipmapLevelCount = t0.mipmapLevelCount
            d.arrayLength = texs.count
            d.usage = [.shaderRead]
            d.storageMode = .private
            guard let arr = device.makeTexture(descriptor: d), let cb = queue.makeCommandBuffer(), let bl = cb.makeBlitCommandEncoder() else {
                throw GlobeError.metal("tableau de textures")
            }
            for (i, t) in texs.enumerated() {
                for l in 0..<min(t.mipmapLevelCount, d.mipmapLevelCount) {
                    bl.copy(from: t, sourceSlice: 0, sourceLevel: l, to: arr, destinationSlice: i, destinationLevel: l, sliceCount: 1, levelCount: 1)
                }
            }
            bl.endEncoding()
            cb.commit()
            cb.waitUntilCompleted()
            return arr
        }
        return (try array("diff", srgb: true), try array("nor", srgb: false))
    }
}

/// Doit correspondre à `struct DU` dans GlobeShaders.swift.
struct StDrawGPU {
    var model: float4x4
    var nrm: float4x4
    var tint: SIMD4<Float>
    var params: SIMD4<Float>
}


// MARK: - Feuilles tropicales (contrib/feuilles) : couronnes des cocotiers réellement dessinés (mêmes règles que buildIslandProps)
extension GlobeRenderer {
    static func feuCocotiers(island: GlobeIslandModel, layout L: StLayout) -> [(base: SIMD3<Float>, height: Float, lean: SIMD3<Float>, seed: Int)] {
        var out: [(base: SIMD3<Float>, height: Float, lean: SIMD3<Float>, seed: Int)] = []
        for p in island.palmSpecs {
            if simd_length(SIMD2(p.base.x - L.beach.x, p.base.z - L.beach.z)) < 16 { continue }
            if simd_length(SIMD2(p.base.x - L.hut.x, p.base.z - L.hut.z)) < 7 { continue }
            out.append(p)
        }
        for i in 0..<5 {
            let off = L.r * (Float(i) * 7 - 16) - L.f * (12 + Float(i % 2) * 6)
            var base = L.beach + off
            base.y = island.heightAt(base.x, base.z) - 0.3
            let lean = (L.f * 0.25 + L.r * (stHash(i, 3) - 0.5) * 0.3)
            out.append((base: base, height: 7.5 + 3 * stHash(i, 5), lean: lean, seed: 500 + i))
        }
        return out
    }
}
