// FeuillesEau.swift — Tetris Gilligan 3D · contrib/feuilles-plus/4-eau
// Quand une feuille touche l'eau : une petite ondulation circulaire part du point de contact (anneaux qui
// s'élargissent et s'amortissent). La feuille flotte ensuite en dérivant avec la houle (2-posees), puis
// COULE au bout de 10 à 20 s (tiré au hasard par feuille), avec une petite ondulation plus faible.
//
// Deux morceaux :
//  • un petit kernel (après feuposees_maj de 2-posees, avant les ombres 1-ombres et le dessin) : la coulée ;
//  • un dessin des ondulations juste APRÈS l'océan, compilé avec les shaders de l'app (globeMetalSource) :
//    même houle (gWaveGrad), même ciel (gIslandSky + ecl_ciel), même ombre (ecl_ombre), même Fresnel que
//    globe_oceanFS. On n'ajoute que la DIFFÉRENCE de couleur due à la normale de l'ondulation (mélange additif
//    dans la cible HDR float) : là où l'ondulation est nulle, l'eau est exactement celle de l'app.
// Interrupteur : `actif = false` -> rien n'est encodé ni dessiné, et 2-posees retrouve ses réglages d'origine.
// Préfixes : FeuillesEau / feueau_ / fea_.
import Foundation
import Metal
import simd

enum FeuillesEauErreur: Error, CustomStringConvertible {
    case metal(String)
    var description: String { switch self { case .metal(let s): return "Feuilles sur l'eau : Metal \(s)" } }
}

struct FeuillesEauReglages: Equatable {
    /// Interrupteur général.
    var actif = true
    /// Ondulation : durée de vie (s), vitesse du front (m/s), longueur d'onde (m), amplitude (m), rayon max (m).
    var dureeOnde: Float = 3.0
    var vitesseFront: Float = 0.6
    var longueurOnde: Float = 0.28
    var amplitude: Float = 0.045
    var rayonMax: Float = 2.4
    /// Force de la petite ondulation quand la feuille coule (fraction de celle du contact).
    var ondeCoulee: Float = 0.4
    /// Au-delà de cette distance à la caméra (m), pas d'ondulation (moins d'un pixel).
    var distanceMax: Float = 220
    /// Flottaison avant de couler (s, tiré au hasard par feuille), vitesse de descente (m/s), profondeur de disparition (m).
    var flotteMin: Float = 10
    var flotteMax: Float = 20
    var vitesseCoule: Float = 0.08
    var profondeurFin: Float = 0.45
}

/// Copie octet pour octet de `struct FeaU` (64 octets).
struct FeuillesEauUniformes {
    var onde = SIMD4<Float>(repeating: 0)    // durée, vitesse du front, longueur d'onde, amplitude
    var onde2 = SIMD4<Float>(repeating: 0)   // rayon max, force à la coulée, distance max, niveau de l'eau
    var flot = SIMD4<Float>(repeating: 0)    // flotte min, max, vitesse coule, profondeur de fin
    var divers = SIMD4<Float>(repeating: 0)  // nombre de feuilles, -, -, -
}

private let feaCommun = #"""
struct FeaU { float4 onde; float4 onde2; float4 flot; float4 divers; };
struct FeaS { float4 a; float4 b; float4 c; float4 q; };          // = FpoS (2-posees) : a = mode, génération, âge au contact, échouée
struct FeaP { float4 pos; float4 vel; float4 rot; float4 info; float4 angv; float4 ext; };   // = FeuP (contrib/feuilles)
static float fea_h(uint n) {                                       // = feu_h
    n = (n << 13U) ^ n; n = n * (n * n * 15731U + 789221U) + 1376312589U;
    return float(n & 0x7fffffffU) / float(0x7fffffff);
}
static float fea_r(uint seed, uint gen, uint k) { return fea_h(seed * 1973U + gen * 9277U + k * 26699U + 7U); }   // = feu_r
// Durée de flottaison de la feuille (tirée une fois par génération).
static float fea_duree(uint id, uint gen, constant FeaU& u) { return mix(u.flot.x, u.flot.y, fea_r(id, gen, 44U)); }
// Ondulation : pente radiale dh/dr (m/m) à la distance r du point de contact, t s après le contact, force f.
// Paquet d'anneaux : front raide, 2-3 anneaux derrière, s'élargit (dispersion), s'amortit, rayon borné.
static float fea_pente(float r, float t, float f, constant FeaU& u) {
    if (t < 0.0 || t > u.onde.x || r > u.onde2.x) return 0.0;
    float lam = u.onde.z * (1.0 + 0.3 * t);
    float k = 6.2831853 / lam;
    float x = r - u.onde.y * t - 0.03;
    float sa = 0.35 * lam, sb = 1.3 * lam;
    float env = x > 0.0 ? exp(-x * x / (2.0 * sa * sa)) : exp(-x * x / (2.0 * sb * sb));
    float amp = u.onde.w * f * exp(-1.4 * t) / sqrt(1.0 + r / 0.12);
    amp *= smoothstep(u.onde2.x, u.onde2.x * 0.75, r) * smoothstep(u.onde.x, u.onde.x * 0.7, t) * smoothstep(0.0, 0.06, t);
    return -amp * k * sin(k * x) * env;
}
"""#

/// Partie « calcul » (compilée après feuMetalSource) : la coulée.
let feuillesEauCalculMetal = feaCommun + #"""
kernel void feueau_couler(device FeaP* ps [[buffer(0)]], device FeaS* st [[buffer(1)]], constant FeaU& u [[buffer(2)]],
                          uint id [[thread_position_in_grid]]) {
    if (id >= uint(u.divers.x)) return;
    FeaS S = st[id];
    if (S.a.x < 1.5 || S.a.x > 2.5) return;                      // seulement les feuilles qui flottent (mode 2)
    FeaP P = ps[id];
    uint gen = uint(P.info.w);
    if (uint(S.a.y) != gen || P.pos.w < 0.0 || P.vel.w <= 0.0) return;
    float ts = P.pos.w - S.a.z;
    float prof = max(0.0, ts - fea_duree(id, gen, u)) * u.flot.z;
    if (prof <= 0.0) return;
    P.pos.y -= prof;
    float op = P.ext.z * (1.0 - smoothstep(u.flot.w * 0.3, u.flot.w, prof));
    if (op <= 0.002) { S.a.x = 3.0; op = 0.0; P.vel.w = P.pos.w - 0.001; st[id] = S; }   // finie : l'app la fait renaître
    P.ext.z = op;
    ps[id] = P;
}
// Tests : profil de l'ondulation, pts[i] = (r, t, force) -> pente.
kernel void feueau_profil(const device float4* pts [[buffer(0)]], device float* o [[buffer(1)]], constant FeaU& u [[buffer(2)]],
                          constant uint& n [[buffer(3)]], uint i [[thread_position_in_grid]]) {
    if (i >= n) return;
    o[i] = fea_pente(pts[i].x, pts[i].y, pts[i].z, u);
}
"""#

/// Partie « dessin » (compilée après globeMetalSource : GU, gWaveGrad, gIslandSky, gIslandH, EclU, ecl_* disponibles).
let feuillesEauDessinMetal = feaCommun + #"""
struct FeaVOut { float4 pos [[position]]; float3 wp; float2 off; float t [[flat]]; float f [[flat]]; };

vertex FeaVOut feueau_ondeVS(uint vid [[vertex_id]], uint iid [[instance_id]], constant GU& u [[buffer(1)]],
                             const device FeaP* ps [[buffer(8)]], const device FeaS* st [[buffer(9)]], constant FeaU& fu [[buffer(10)]]) {
    FeaVOut o;
    o.pos = float4(0.0, 0.0, 2.0, 1.0); o.wp = 0.0; o.off = 0.0; o.t = -1.0; o.f = 0.0;
    FeaS S = st[iid]; FeaP P = ps[iid];
    uint gen = uint(P.info.w);
    if (uint(S.a.y) != gen || S.a.x < 1.5 || P.pos.w < 0.0 || P.vel.w <= 0.0) return o;
    float ts = P.pos.w - S.a.z;
    float t = -1.0, f = 0.0;
    if (ts <= fu.onde.x) { t = ts; f = 1.0; }                                         // contact
    else if (S.a.x < 2.5) { float tc = ts - fea_duree(iid, gen, fu); if (tc >= 0.0 && tc <= fu.onde.x) { t = tc; f = fu.onde2.y; } }   // coulée
    if (t < 0.0) return o;
    // centre : point de contact (repère île -> monde), ou la feuille elle-même pour la coulée
    float3 c = f >= 1.0 ? (u.islandModel * float4(S.b.x, 0.0, S.b.y, 1.0)).xyz : P.pos.xyz;
    c.y = fu.onde2.w + 0.012;
    if (length(u.camPos.xyz - c) > fu.onde2.z) return o;
    // carré à la taille du cercle À CET INSTANT (front + traîne devant), borné par le rayon max : moins de pixels
    float lam = fu.onde.z * (1.0 + 0.3 * t);
    float R = min(fu.onde2.x, fu.onde.y * t + 0.03 + 0.8 * lam);
    float2 k = gCorners[vid];
    o.off = k * R;
    o.wp = c + float3(o.off.x, 0.0, o.off.y);
    o.pos = u.viewProj * float4(o.wp, 1.0);
    o.t = t; o.f = f * clamp(P.info.y, 0.5, 1.5);
    return o;
}

// Termes de globe_oceanFS qui dépendent de la normale n : Fresnel et reflet du soleil (le ciel reflété, lui, varie peu
// sur une si petite inclinaison : on l'évalue une seule fois, ce qui divise le coût par deux).
static float fea_fresnel(float3 n, float3 V) { return 0.02 + 0.98 * pow(1.0 - saturate(dot(n, V)), 5.0); }
static float3 fea_soleil(float3 n, float3 V, float3 S, float shO) {
    float3 R = reflect(-V, n); R.y = abs(R.y);
    return float3(1.0, 0.92, 0.8) * pow(max(dot(R, S), 0.0), 600.0) * 30.0 * shO;
}

fragment float4 feueau_ondeFS(FeaVOut in [[stage_in]], constant GU& u [[buffer(0)]], texture2d<float> isl [[texture(0)]],
                              constant EclU& ecl [[buffer(7)]], depth2d<float> eclCarte [[texture(7)]], constant FeaU& fu [[buffer(10)]]) {
    float r = length(in.off);
    float s = fea_pente(r, in.t, in.f, fu);
    if (fabs(s) < 2e-3) discard_fragment();              // pente invisible : rien à ajouter
    float2 gr = r > 1e-4 ? in.off / r * s : float2(0.0);
    float tt = u.island.x;
    float dist = length(u.camPos.xyz - in.wp);
    float2 g = gWaveGrad(in.wp.xz, tt) / (1.0 + dist * 0.0015);
    float3 n0 = normalize(float3(-g.x, 1.0, -g.y));
    float3 n1 = normalize(float3(-(g.x + gr.x), 1.0, -(g.y + gr.y)));
    float th = gIslandH(isl, in.wp.xz, u.island.z) - u.story.x;
    float depth = max(-th, 0.0);
    float sh = exp(-depth * 0.22);
    float3 V = normalize(u.camPos.xyz - in.wp);
    float3 S = u.sunDir.xyz;
    float shO = ecl.soleil.w > 0.0 ? mix(1.0, ecl_ombre(eclCarte, ecl, in.wp, float3(0.0, 1.0, 0.0)), ecl.soleil.w) : 1.0;
    float3 body = mix(float3(0.0, 0.035, 0.11), float3(0.04, 0.50, 0.52), sh) * (u.sunDir.w * 0.35 * max(S.y, 0.0) * shO + 0.15);
    float3 R0 = reflect(-V, n0); R0.y = abs(R0.y);
    float3 sky = ecl_ciel(ecl, R0, gIslandSky(R0, u));
    float f0 = fea_fresnel(n0, V), f1 = fea_fresnel(n1, V);
    float3 c0 = mix(body, sky, f0) + fea_soleil(n0, V, S, shO);
    float3 c1 = mix(body, sky, f1) + fea_soleil(n1, V, S, shO);
    float a0 = max(mix(0.45, 1.0, 1.0 - sh), f0);
    float fog = 1.0 - exp(-dist * 0.00006);
    float3 d = clamp((c1 - c0) * a0 * (1.0 - fog), -1.0, 2.0);   // reflets du soleil bornés (pas d'éclat géant dans le bloom)
    return float4(d, 0.0);                                      // additif (cible HDR float : la différence peut être négative)
}
"""#

final class FeuillesEau {
    let device: MTLDevice
    /// Réglages ; `actif` coupe tout (et rend à 2-posees ses réglages d'origine).
    var reglages: FeuillesEauReglages { didSet { appliquerPosees() } }
    private(set) weak var posees: FeuillesPosees?
    private let reglagesPoseesOrigine: FeuillesPoseesReglages
    private let pCouler: MTLComputePipelineState
    private let pProfil: MTLComputePipelineState
    let pOnde: MTLRenderPipelineState
    private let dsOnde: MTLDepthStencilState
    /// Nombre de passes encodées (banc d'essai, tests).
    private(set) var passesCalcul = 0, passesOndes = 0

    /// - posees : l'instance 2-posees de l'app (flottaison, dérive, houle) dont on prolonge la flottaison.
    /// - sourceGlobe : source Metal de l'app (globeMetalSource) ; couleur / profondeur : formats de la passe scène.
    init(device: MTLDevice, posees: FeuillesPosees, sourceGlobe: String, couleur: MTLPixelFormat, profondeur: MTLPixelFormat,
         reglages: FeuillesEauReglages = FeuillesEauReglages()) throws {
        self.device = device
        self.posees = posees
        self.reglagesPoseesOrigine = posees.reglages
        self.reglages = reglages
        let lc: MTLLibrary
        do { lc = try device.makeLibrary(source: feuMetalSource + "\n" + feuillesEauCalculMetal, options: nil) }
        catch { throw FeuillesEauErreur.metal("compilation (calcul) : \(error)") }
        guard let fc = lc.makeFunction(name: "feueau_couler"), let fp = lc.makeFunction(name: "feueau_profil") else { throw FeuillesEauErreur.metal("kernels") }
        pCouler = try device.makeComputePipelineState(function: fc)
        pProfil = try device.makeComputePipelineState(function: fp)
        let opts = MTLCompileOptions()
        opts.languageVersion = .version3_0                         // comme GlobeRenderer
        let ld: MTLLibrary
        guard let marque = sourceGlobe.range(of: "// ---- GLOBE_METAL_END ----") else { throw FeuillesEauErreur.metal("marqueur GLOBE_METAL_END absent") }
        let src = String(sourceGlobe[..<marque.lowerBound]) + feuillesEauDessinMetal + "\n" + String(sourceGlobe[marque.lowerBound...])
        do { ld = try device.makeLibrary(source: src, options: opts) }
        catch { throw FeuillesEauErreur.metal("compilation (dessin) : \(error)") }
        let d = MTLRenderPipelineDescriptor()
        d.label = "feuilles-eau ondulations"
        d.vertexFunction = ld.makeFunction(name: "feueau_ondeVS")
        d.fragmentFunction = ld.makeFunction(name: "feueau_ondeFS")
        d.colorAttachments[0].pixelFormat = couleur
        d.colorAttachments[0].isBlendingEnabled = true
        d.colorAttachments[0].rgbBlendOperation = .add
        d.colorAttachments[0].sourceRGBBlendFactor = .one
        d.colorAttachments[0].destinationRGBBlendFactor = .one
        d.colorAttachments[0].alphaBlendOperation = .add
        d.colorAttachments[0].sourceAlphaBlendFactor = .zero
        d.colorAttachments[0].destinationAlphaBlendFactor = .one
        d.depthAttachmentPixelFormat = profondeur
        do { pOnde = try device.makeRenderPipelineState(descriptor: d) }
        catch { throw FeuillesEauErreur.metal("pipeline des ondulations : \(error)") }
        let ds = MTLDepthStencilDescriptor(); ds.depthCompareFunction = .lessEqual; ds.isDepthWriteEnabled = false
        dsOnde = device.makeDepthStencilState(descriptor: ds)!
        appliquerPosees()
    }

    /// 2-posees ne fait plus s'effacer ni couler les feuilles qui flottent : c'est la coulée 10-20 s d'ici qui les termine.
    private func appliquerPosees() {
        guard let p = posees else { return }
        var r = reglagesPoseesOrigine
        if reglages.actif {
            r.partCoule = 0
            r.dureeEauMin = 10_000; r.dureeEauMax = 10_000
        }
        p.reglages = r
    }

    func uniformes(nombre: Int) -> FeuillesEauUniformes {
        let r = reglages
        var u = FeuillesEauUniformes()
        u.onde = SIMD4(r.dureeOnde, r.vitesseFront, r.longueurOnde, r.amplitude)
        u.onde2 = SIMD4(r.rayonMax, r.ondeCoulee, r.distanceMax, posees?.reglages.niveauEau ?? 0)
        u.flot = SIMD4(r.flotteMin, max(r.flotteMax, r.flotteMin), r.vitesseCoule, r.profondeurFin)
        u.divers = SIMD4(Float(nombre), 0, 0, 0)
        return u
    }

    /// À encoder juste APRÈS `feuillesPosees.encoder(...)` (et avant les ombres 1-ombres et le dessin).
    func encoder(_ cb: MTLCommandBuffer, feuilles: FeuFeuilles) {
        guard reglages.actif, feuilles.config.enabled, let p = posees, p.reglages.actif, let etat = p.etat else { return }
        let n = min(feuilles.capacity, etat.length / MemoryLayout<FeuillesPoseesEtat>.stride)
        guard n > 0, let e = cb.makeComputeCommandEncoder() else { return }
        e.label = "feuilles sur l'eau : coulée"
        var u = uniformes(nombre: n)
        e.setComputePipelineState(pCouler)
        e.setBuffer(feuilles.feuillesPlusParticules, offset: 0, index: 0)
        e.setBuffer(etat, offset: 0, index: 1)
        e.setBytes(&u, length: MemoryLayout<FeuillesEauUniformes>.stride, index: 2)
        e.dispatchThreads(MTLSize(width: n, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: pCouler.threadExecutionWidth, height: 1, depth: 1))
        e.endEncoding()
        passesCalcul += 1
    }

    /// Ondulations, dans la passe scène juste APRÈS l'océan. Prérequis (vrais dans GlobeRenderer à cet endroit) :
    /// GU en tampon de sommets 1 et de fragments 0, relief de l'île en texture de fragments 0, ecl.lier(e).
    /// Utilise les tampons de sommets 8, 9, 10 et de fragments 10 (libres dans l'app).
    func dessinerOndes(_ e: MTLRenderCommandEncoder, feuilles: FeuFeuilles) {
        guard reglages.actif, feuilles.config.enabled, let p = posees, p.reglages.actif, let etat = p.etat else { return }
        let n = min(feuilles.capacity, etat.length / MemoryLayout<FeuillesPoseesEtat>.stride)
        guard n > 0 else { return }
        e.pushDebugGroup("feuilles-eau ondulations")
        var u = uniformes(nombre: n)
        e.setRenderPipelineState(pOnde)
        e.setDepthStencilState(dsOnde)
        e.setVertexBuffer(feuilles.feuillesPlusParticules, offset: 0, index: 8)
        e.setVertexBuffer(etat, offset: 0, index: 9)
        e.setVertexBytes(&u, length: MemoryLayout<FeuillesEauUniformes>.stride, index: 10)
        e.setFragmentBytes(&u, length: MemoryLayout<FeuillesEauUniformes>.stride, index: 10)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: n)
        e.popDebugGroup()
        passesOndes += 1
    }

    /// Profil de l'ondulation évalué par le GPU (tests) : (r, t, force) -> pente dh/dr.
    func profil(_ pts: [SIMD3<Float>], file: MTLCommandQueue) -> [Float] {
        guard !pts.isEmpty else { return [] }
        var n = UInt32(pts.count)
        var u = uniformes(nombre: 0)
        let ent = pts.map { SIMD4<Float>($0, 0) }
        guard let bi = device.makeBuffer(bytes: ent, length: ent.count * 16, options: .storageModeShared),
              let bo = device.makeBuffer(length: pts.count * 4, options: .storageModeShared),
              let cb = file.makeCommandBuffer(), let e = cb.makeComputeCommandEncoder() else { return [] }
        e.setComputePipelineState(pProfil)
        e.setBuffer(bi, offset: 0, index: 0); e.setBuffer(bo, offset: 0, index: 1)
        e.setBytes(&u, length: MemoryLayout<FeuillesEauUniformes>.stride, index: 2); e.setBytes(&n, length: 4, index: 3)
        e.dispatchThreads(MTLSize(width: pts.count, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: 64, height: 1, depth: 1))
        e.endEncoding(); cb.commit(); cb.waitUntilCompleted()
        let o = bo.contents().bindMemory(to: Float.self, capacity: pts.count)
        return Array(UnsafeBufferPointer(start: o, count: pts.count))
    }
}
