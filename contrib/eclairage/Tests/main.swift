// Tests headless du module éclairage (sans l'app) : calculs CPU, mise en mémoire GPU, et une petite
// scène d'essai (sol de sable, pilier, palmier, radeau) rendue hors écran avec et sans ombres.
// Usage : eclairage-tests <dossier de sortie des captures>
import Foundation
import Metal
import simd
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

nonisolated(unsafe) var ok = 0, ko = 0
func check(_ c: Bool, _ msg: String) {
    if c { ok += 1; print("  OK     \(msg)") } else { ko += 1; print("  ÉCHEC  \(msg)") }
}
func proj(_ m: simd_float4x4, _ p: SIMD3<Float>) -> SIMD3<Float> {
    let c = m * SIMD4(p, 1); return SIMD3(c.x, c.y, c.z) / c.w
}

func ecrirePNG(_ px: [UInt8], _ w: Int, _ h: Int, _ url: URL) -> Bool {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let prov = CGDataProvider(data: Data(px) as CFData),
          let img = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: cs,
                            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: prov,
                            decode: nil, shouldInterpolate: false, intent: .defaultIntent),
          let d = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return false }
    CGImageDestinationAddImage(d, img, nil)
    return CGImageDestinationFinalize(d)
}

// ------------------------------------------------------------------ 1. calculs CPU
func testsCPU() {
    print("== 1. Calculs CPU (EclModele)")
    var r = EclReglages()
    var e = EclEntrees()
    e.soleilDir = simd_normalize(SIMD3(0.55, 0.70, 0.45))
    e.vise = SIMD3(120, 2, -40); e.oeil = e.vise + SIMD3(0, 8, 20)
    let s = EclModele.calculer(e, r)
    let c = proj(s.lumiereVP, e.vise)
    check(abs(c.x) < 0.01 && abs(c.y) < 0.01 && abs(c.z - 0.5) < 0.01, "le point visé tombe au centre de la shadow map (ndc \(c))")
    let rayon = s.rayonOmbre
    check(rayon >= r.rayonOmbreMin && rayon <= r.rayonOmbreMax && rayon.truncatingRemainder(dividingBy: r.rayonOmbrePas) == 0,
          "rayon de la zone d'ombre \(rayon) m (borné, arrondi au pas de \(r.rayonOmbrePas) m)")
    check(abs(s.tailleTexel - 2 * rayon / 2048) < 1e-6, "taille d'un texel \(s.tailleTexel * 100) cm (qualité moyenne, 2048²)")
    // un point plus près du soleil a une profondeur plus petite ; un point sur le même rayon a le même xy
    let a = proj(s.lumiereVP, e.vise + s.soleilDir * 10), b = proj(s.lumiereVP, e.vise - s.soleilDir * 10)
    check(a.z < c.z && c.z < b.z, "profondeur croissante en s'éloignant du soleil (\(a.z) < \(c.z) < \(b.z))")
    check(simd_length(SIMD2(a.x, a.y) - SIMD2(b.x, b.y)) < 1e-4, "projection orthographique le long du rayon du soleil")
    // personnage de 2 m à 1 m du centre : dans la carte
    let tete = proj(s.lumiereVP, e.vise + SIMD3(1, 2, 0))
    check(abs(tete.x) < 1 && abs(tete.y) < 1 && tete.z > 0 && tete.z < 1, "un personnage près du point visé est dans la carte")
    // palmier de 12 m à 200 m de profondeur : pas coupé
    let haut = proj(s.lumiereVP, e.vise + SIMD3(0, 12, 0) + s.soleilDir * 200)
    check(haut.z > 0 && haut.z < 1, "profondeur ±\(r.profondeurOmbre) m : rien n'est coupé (z \(haut.z))")
    // stabilité : déplacer la caméra d'un tiers de texel ne change le centre que par pas entiers de texel
    var e2 = e; e2.vise += SIMD3(s.tailleTexel * 0.3, 0, 0); e2.oeil += SIMD3(s.tailleTexel * 0.3, 0, 0)
    let s2 = EclModele.calculer(e2, r)
    let v = EclModele.vueSoleil(e.soleilDir)
    let d4 = v * SIMD4(s2.centreOmbre - s.centreOmbre, 0)
    let tx = d4.x / s.tailleTexel, ty = d4.y / s.tailleTexel
    check(abs(tx - tx.rounded()) < 1e-2 && abs(ty - ty.rounded()) < 1e-2, "centre arrondi au texel (décalage \(tx), \(ty) texels) : ombres stables")
    // lave
    var el = e; el.lueurLave = 1; el.eruption = 1; el.temps = 25
    let sl = EclModele.calculer(el, r)
    check(simd_reduce_max(sl.laveCouleur) > 0 && simd_reduce_max(s.laveCouleur) == 0, "la lave n'éclaire que si fx.lavaGlow > 0")
    check(sl.soleilCouleur.x < s.soleilCouleur.x && sl.cielHaut.z < s.cielHaut.z, "éruption : soleil voilé, ciel moins bleu")
    var fmin: Float = 9, fmax: Float = 0
    for i in 0..<2000 { let f = EclModele.scintillement(Float(i) * 0.013, seisme: 1); fmin = min(fmin, f); fmax = max(fmax, f) }
    check(fmin > 0.7 && fmax < 1.2, "scintillement de la lave borné (\(fmin)…\(fmax))")
    var prev: Float = 2, mono = true
    for d in stride(from: Float(0), through: 1500, by: 10) {
        let a = EclModele.attenuationLave(distance: d, demiPortee: r.demiPorteeLave, portee: r.porteeLave)
        if a > prev + 1e-7 { mono = false }; prev = a
    }
    check(mono && prev == 0, "atténuation de la lave décroissante, nulle au-delà de \(r.porteeLave) m")
    for d: Float in [300, 450, 600] {
        let a = EclModele.attenuationLave(distance: d, demiPortee: r.demiPorteeLave, portee: r.porteeLave) * r.intensiteLave
        print("         lueur de lave à \(Int(d)) m du cratère : \(String(format: "%.2f", a)) (soleil de l'île = 1,8)")
    }
    // éclairs
    var ef = e; ef.eclair = 1
    let sf = EclModele.calculer(ef, r)
    check(simd_reduce_max(s.eclairCouleur) == 0 && sf.eclairCouleur.z > sf.eclairCouleur.x, "éclair : lumière bleutée seulement si fx.flashIntensity > 0")
    check(sf.eclairDir.y >= 0.34, "l'éclair vient d'en haut")
    check(abs(sf.facteurSoleilApp - (1 + r.eclairDansSoleil)) < 1e-6 && s.facteurSoleilApp == 1, "facteur u.sunDir.w de l'app : 1 + \(r.eclairDansSoleil) × éclair")
    // qualité
    r.qualite = .basse
    check(EclModele.calculer(e, r).tailleCarte == 1024, "qualité basse : carte 1024²")
    // l'île qui s'enfonce emporte la lave
    var es = el; es.ile = simd_float4x4(columns: (SIMD4(1, 0, 0, 0), SIMD4(0, 1, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(0, -100, 0, 1)))
    check(abs(EclModele.calculer(es, EclReglages()).lavePos.y - (sl.lavePos.y - 100)) < 1e-3, "la lumière de lave suit la matrice de l'île")
    // mémoire
    check(MemoryLayout<EclGPUUniforms>.stride == 256, "EclGPUUniforms = 256 octets")
}

// ------------------------------------------------------------------ 2. GPU
let shadersTest = """

struct TU { float4x4 viewProj; float4 cam; };
struct TV { packed_float3 p; packed_float3 n; packed_float3 c; };
struct TO { float4 pos [[position]]; float3 wp; float3 n; float3 c; };
vertex TO t_sceneVS(uint vid [[vertex_id]], const device TV* v [[buffer(0)]], constant TU& u [[buffer(1)]]) {
    TO o; o.wp = float3(v[vid].p); o.n = float3(v[vid].n); o.c = float3(v[vid].c);
    o.pos = u.viewProj * float4(o.wp, 1.0); return o;
}
fragment float4 t_sceneFS(TO in [[stage_in]], constant TU& u [[buffer(1)]],
                          constant EclU& ecl [[buffer(7)]], depth2d<float> eclCarte [[texture(7)]]) {
    float3 N = normalize(in.n);
    float3 V = normalize(u.cam.xyz - in.wp);
    if (dot(N, V) < 0.0) N = -N;
    EclLum el = ecl_eclairer(ecl, eclCarte, in.wp, N, N, V, 1.8, 0.0, 0.05, 24.0, 0.9);
    float3 c = in.c * el.diffus + el.speculaire;
    c = (c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14);
    return float4(pow(saturate(c), float3(1.0 / 2.2)), 1.0);
}
fragment float4 t_cielFS(TO in [[stage_in]]) { return float4(0); }
kernel void t_taille(device uint* o [[buffer(0)]]) { o[0] = sizeof(EclU); }
"""

struct TU { var viewProj: simd_float4x4; var cam: SIMD4<Float> }

func scene() -> [Float] {
    var v: [Float] = []
    func tri(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ col: SIMD3<Float>) {
        let n = simd_normalize(simd_cross(b - a, c - a))
        for p in [a, b, c] { v += [p.x, p.y, p.z, n.x, n.y, n.z, col.x, col.y, col.z] }
    }
    func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, _ col: SIMD3<Float>) { tri(a, b, c, col); tri(a, c, d, col) }
    func boite(_ o: SIMD3<Float>, _ h: SIMD3<Float>, _ col: SIMD3<Float>) {
        let p = { (x: Float, y: Float, z: Float) in o + SIMD3(x * h.x, y * h.y, z * h.z) }
        quad(p(-1, 1, -1), p(-1, 1, 1), p(1, 1, 1), p(1, 1, -1), col)
        quad(p(-1, -1, 1), p(1, -1, 1), p(1, 1, 1), p(-1, 1, 1), col)
        quad(p(1, -1, -1), p(-1, -1, -1), p(-1, 1, -1), p(1, 1, -1), col)
        quad(p(1, -1, 1), p(1, -1, -1), p(1, 1, -1), p(1, 1, 1), col)
        quad(p(-1, -1, -1), p(-1, -1, 1), p(-1, 1, 1), p(-1, 1, -1), col)
        quad(p(-1, -1, -1), p(1, -1, -1), p(1, -1, 1), p(-1, -1, 1), col)
    }
    let sable = SIMD3<Float>(0.86, 0.76, 0.55)
    quad(SIMD3(-40, 0, -40), SIMD3(-40, 0, 40), SIMD3(40, 0, 40), SIMD3(40, 0, -40), sable)
    boite(SIMD3(0, 1.0, 0), SIMD3(0.35, 1.0, 0.25), SIMD3(0.9, 0.35, 0.3))        // « personnage » 2 m
    boite(SIMD3(-6, 4.5, -3), SIMD3(0.22, 4.5, 0.22), SIMD3(0.45, 0.33, 0.2))     // tronc de palmier 9 m
    for k in 0..<6 {                                                               // palmes
        let a = Float(k) * .pi / 3, d = SIMD3<Float>(cos(a), -0.25, sin(a)), q = SIMD3<Float>(-sin(a), 0, cos(a)) * 0.6
        let t = SIMD3<Float>(-6, 9, -3)
        quad(t - q * 0.2, t + q * 0.2, t + d * 4 + q, t + d * 4 - q, SIMD3(0.25, 0.55, 0.2))
    }
    boite(SIMD3(6, 1.2, 4), SIMD3(2.2, 0.15, 1.5), SIMD3(0.55, 0.4, 0.25))       // radeau (soulevé par une vague)
    return v
}

@MainActor func testsGPU(sortie: URL) {
    print("== 2. GPU (prélude Metal, shadow map, scène d'essai)")
    guard let dev = MTLCreateSystemDefaultDevice(), let q = dev.makeCommandQueue() else { check(false, "pas de GPU Metal"); return }
    let opts = MTLCompileOptions(); opts.languageVersion = .version3_0
    let lib: MTLLibrary
    let t0 = CFAbsoluteTimeGetCurrent()
    do { lib = try dev.makeLibrary(source: eclMetalAutonome + shadersTest, options: opts) }
    catch { check(false, "compilation du prélude Metal : \(error)"); return }
    check(true, String(format: "prélude Metal compilé (%.0f ms) sur %@", (CFAbsoluteTimeGetCurrent() - t0) * 1000, dev.name))
    // taille de EclU côté GPU
    if let k = lib.makeFunction(name: "t_taille"), let ps = try? dev.makeComputePipelineState(function: k),
       let buf = dev.makeBuffer(length: 4, options: .storageModeShared), let cb = q.makeCommandBuffer(), let ce = cb.makeComputeCommandEncoder() {
        ce.setComputePipelineState(ps); ce.setBuffer(buf, offset: 0, index: 0)
        ce.dispatchThreads(MTLSize(width: 1, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: 1, height: 1, depth: 1))
        ce.endEncoding(); cb.commit(); cb.waitUntilCompleted()
        let n = buf.contents().load(as: UInt32.self)
        check(Int(n) == MemoryLayout<EclGPUUniforms>.stride, "sizeof(EclU) GPU = \(n) = Swift \(MemoryLayout<EclGPUUniforms>.stride) octets")
    } else { check(false, "noyau t_taille") }

    let ecl: EclairageGPU
    do { ecl = try EclairageGPU(device: dev, library: lib, fonctionsSommet: ["t_sceneVS"]) }
    catch { check(false, "EclairageGPU : \(error)"); return }
    check(ecl.carte.width == 2048 && ecl.carte.pixelFormat == .depth32Float, "shadow map \(ecl.carte.width)² depth32Float (\(ecl.memoireOctets / 1_048_576) Mo)")
    let pd = MTLRenderPipelineDescriptor()
    pd.vertexFunction = lib.makeFunction(name: "t_sceneVS"); pd.fragmentFunction = lib.makeFunction(name: "t_sceneFS")
    pd.colorAttachments[0].pixelFormat = .rgba8Unorm; pd.depthAttachmentPixelFormat = .depth32Float
    guard let pScene = try? dev.makeRenderPipelineState(descriptor: pd) else { check(false, "pipeline scène"); return }
    let dsd = MTLDepthStencilDescriptor(); dsd.depthCompareFunction = .less; dsd.isDepthWriteEnabled = true
    let ds = dev.makeDepthStencilState(descriptor: dsd)!
    let verts = scene()
    nonisolated(unsafe) let vb = dev.makeBuffer(bytes: verts, length: verts.count * 4, options: .storageModeShared)!
    let nv = verts.count / 9
    let W = 960, H = 540
    func tex(_ f: MTLPixelFormat, _ shared: Bool) -> MTLTexture {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: W, height: H, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]; d.storageMode = shared ? .shared : .private
        return dev.makeTexture(descriptor: d)!
    }
    let color = tex(.rgba8Unorm, true), depth = tex(.depth32Float, false)
    let eye = SIMD3<Float>(9, 9, 16), target = SIMD3<Float>(0, 1.5, 0)
    let f = simd_normalize(target - eye), sx = simd_normalize(simd_cross(f, SIMD3(0, 1, 0))), uy = simd_cross(sx, f)
    let view = simd_float4x4(columns: (SIMD4(sx.x, uy.x, -f.x, 0), SIMD4(sx.y, uy.y, -f.y, 0), SIMD4(sx.z, uy.z, -f.z, 0),
                                       SIMD4(-simd_dot(sx, eye), -simd_dot(uy, eye), simd_dot(f, eye), 1)))
    let fy: Float = 1 / tan(0.5 * 45 * .pi / 180), asp = Float(W) / Float(H), zn: Float = 0.1, zf: Float = 500
    let pr = simd_float4x4(columns: (SIMD4(fy / asp, 0, 0, 0), SIMD4(0, fy, 0, 0), SIMD4(0, 0, zf / (zn - zf), -1), SIMD4(0, 0, zn * zf / (zn - zf), 0)))
    var tu = TU(viewProj: pr * view, cam: SIMD4(eye, 0))
    let soleil = simd_normalize(SIMD3<Float>(-0.45, 0.70, -0.55))  // même hauteur (~44°) que le soleil de l'île, ombres vers la caméra

    func rendre(ombres: Bool, lave: Float, eclair: Float) -> (px: [UInt8], gpuMs: Double) {
        var en = EclEntrees()
        en.soleilDir = soleil; en.oeil = eye; en.vise = target
        en.lueurLave = lave; en.eruption = lave; en.eclair = eclair; en.temps = 25
        en.cratere = SIMD3(-60, 8, -140)                       // volcan derrière, à ~150 m
        ecl.ombresActives = ombres
        ecl.preparer(en)
        let cb = q.makeCommandBuffer()!
        var su = tu
        ecl.encoderOmbres(cb) { e, passe in
            su.viewProj = passe.lumiereVP
            e.setRenderPipelineState(passe.pipeline("t_sceneVS")!)
            e.setVertexBuffer(vb, offset: 0, index: 0)
            e.setVertexBytes(&su, length: MemoryLayout<TU>.stride, index: 1)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: nv)
        }
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = color; rp.colorAttachments[0].loadAction = .clear; rp.colorAttachments[0].storeAction = .store
        rp.colorAttachments[0].clearColor = MTLClearColor(red: 0.62, green: 0.76, blue: 0.95, alpha: 1)
        rp.depthAttachment.texture = depth; rp.depthAttachment.loadAction = .clear; rp.depthAttachment.clearDepth = 1; rp.depthAttachment.storeAction = .dontCare
        let e = cb.makeRenderCommandEncoder(descriptor: rp)!
        e.setCullMode(.none); e.setDepthStencilState(ds); e.setRenderPipelineState(pScene)
        ecl.lier(e)
        e.setVertexBuffer(vb, offset: 0, index: 0)
        e.setVertexBytes(&tu, length: MemoryLayout<TU>.stride, index: 1)
        e.setFragmentBytes(&tu, length: MemoryLayout<TU>.stride, index: 1)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: nv)
        e.endEncoding()
        cb.commit(); cb.waitUntilCompleted()
        if cb.status == .error { check(false, "command buffer : \(String(describing: cb.error))") }
        var px = [UInt8](repeating: 0, count: W * H * 4)
        color.getBytes(&px, bytesPerRow: W * 4, from: MTLRegionMake2D(0, 0, W, H), mipmapLevel: 0)
        return (px, (cb.gpuEndTime - cb.gpuStartTime) * 1000)
    }
    func lum(_ px: [UInt8], _ p: SIMD3<Float>) -> SIMD3<Float> {
        let c = proj(tu.viewProj, p)
        let x = Int((c.x * 0.5 + 0.5) * Float(W)), y = Int((0.5 - c.y * 0.5) * Float(H))
        var s = SIMD3<Float>(0, 0, 0), n: Float = 0
        for dy in -2...2 { for dx in -2...2 {
            let xx = min(max(x + dx, 0), W - 1), yy = min(max(y + dy, 0), H - 1), i = (yy * W + xx) * 4
            s += SIMD3(Float(px[i]), Float(px[i + 1]), Float(px[i + 2])) / 255; n += 1
        } }
        return s / n
    }
    // point dans l'ombre du « personnage » : au sol, à l'opposé du soleil ; point au soleil : symétrique
    let horiz = simd_normalize(SIMD3(soleil.x, 0, soleil.z))
    let pOmbre = SIMD3<Float>(0, 0, 0) - horiz * 1.2, pSoleil = SIMD3<Float>(4, 0, -2)
    let avant = rendre(ombres: false, lave: 0, eclair: 0)
    let apres = rendre(ombres: true, lave: 0, eclair: 0)
    let laveImg = rendre(ombres: true, lave: 1, eclair: 0)
    let eclairImg = rendre(ombres: true, lave: 1, eclair: 1)
    let lo = simd_reduce_add(lum(apres.px, pOmbre)), ls = simd_reduce_add(lum(apres.px, pSoleil))
    check(lo < 0.85 * ls, String(format: "ombre portée du personnage sur le sable (%.2f à l’ombre contre %.2f au soleil, après tonemapping)", lo / 3, ls / 3))
    let lo0 = simd_reduce_add(lum(avant.px, pOmbre)), ls0 = simd_reduce_add(lum(avant.px, pSoleil))
    check(abs(lo0 - ls0) < 0.1 * ls0, String(format: "sans ombres : même sable des deux côtés (%.2f / %.2f)", lo0 / 3, ls0 / 3))
    let ombreRadeau = SIMD3<Float>(6.5, 0, 5.9)
    let lr = simd_reduce_add(lum(apres.px, ombreRadeau)), lr0 = simd_reduce_add(lum(avant.px, ombreRadeau))
    check(lr < 0.8 * lr0, String(format: "ombre du radeau sous lui (%.2f contre %.2f sans ombre)", lr / 3, lr0 / 3))
    let cs = lum(apres.px, pSoleil), cl = lum(laveImg.px, pSoleil), cf = lum(eclairImg.px, pSoleil)
    check(cl.x / max(cl.z, 1e-3) > cs.x / max(cs.z, 1e-3), String(format: "la lave rougit la scène (r/b %.2f → %.2f)", cs.x / cs.z, cl.x / cl.z))
    let co = lum(laveImg.px, pOmbre), cfo = lum(eclairImg.px, pOmbre)
    check(simd_reduce_add(cfo) > simd_reduce_add(co) && cf.z / max(cf.x, 1e-3) >= cl.z / max(cl.x, 1e-3),
          String(format: "l'éclair illumine (aussi dans l'ombre) en bleuté (ombre %.2f → %.2f)", simd_reduce_add(co) / 3, simd_reduce_add(cfo) / 3))
    try? FileManager.default.createDirectory(at: sortie, withIntermediateDirectories: true)
    let noms = [("scene-essai-1-avant-sans-ombres.png", avant.px), ("scene-essai-2-apres-ombres.png", apres.px),
                ("scene-essai-3-apres-lave.png", laveImg.px), ("scene-essai-4-apres-lave-eclair.png", eclairImg.px)]
    var tous = true
    for (n, p) in noms { tous = ecrirePNG(p, W, H, sortie.appendingPathComponent(n)) && tous }
    check(tous, "4 captures de la scène d'essai écrites dans \(sortie.path)")
    // coût de la passe d'ombre seule, à vide de géométrie lourde : clear + 1 draw (borne basse)
    var tOmb: [Double] = [], tSans: [Double] = []
    for _ in 0..<30 { tOmb.append(rendre(ombres: true, lave: 1, eclair: 0).gpuMs); tSans.append(rendre(ombres: false, lave: 1, eclair: 0).gpuMs) }
    let mo = tOmb.sorted()[15], ms = tSans.sorted()[15]
    print(String(format: "         scène d'essai %d×%d : GPU médian %.3f ms avec ombres, %.3f ms sans (passe d'ombre 2048² ≈ %.3f ms)", W, H, mo, ms, max(mo - ms, 0)))
    check(mo < 4, "passe d'ombre + scène d'essai sous 4 ms")
    // qualité basse : carte 1024
    ecl.reglages.qualite = .basse
    _ = rendre(ombres: true, lave: 0, eclair: 0)
    check(ecl.carte.width == 1024, "changement de qualité à chaud : carte recréée en 1024²")
}

print("Tests éclairage Tetris Gilligan — \(Date())")
let sortie = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "captures/scene-essai")
testsCPU()
MainActor.assumeIsolated { testsGPU(sortie: sortie) }
print("RÉSULTAT : \(ok) OK, \(ko) ÉCHEC")
exit(ko == 0 ? 0 : 1)
