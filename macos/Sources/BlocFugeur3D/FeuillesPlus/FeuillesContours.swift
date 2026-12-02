// FeuillesContours.swift — Tetris Gilligan 3D · contrib/feuilles-plus/3-contours
// Bords des feuilles anticrénelés + fondu moins granuleux.
//
// La passe scène de l'île n'est PAS multi-échantillonnée (GlobeRenderer : pas de rasterSampleCount) :
// l'alpha-to-coverage n'y donnerait qu'un seuil binaire. On utilise donc un bord adouci ANALYTIQUE :
// pour chaque test de la forme de la feuille (feu_forme), distance signée / fwidth -> couverture 0…1
// sur ~1 pixel, puis mélange alpha (src·a + dst·(1−a)) au lieu du « discard » binaire.
// Le fondu d'apparition / disparition passe aussi par l'alpha au lieu de la trame écran granuleuse.
//
// Découpe identique aux ombres (1-ombres) : la couverture vaut > 0,5 EXACTEMENT là où feu_forme dit
// « dedans » (on la borne par le masque binaire), donc le contour à 50 % est celui de l'alpha-test des ombres.
// Préfixes : FeuillesContours / feucontours_ / fct_.
import Foundation
import Metal
import simd

enum FeuillesContoursErreur: Error, CustomStringConvertible {
    case metal(String)
    var description: String { switch self { case .metal(let s): return "Contours des feuilles : Metal \(s)" } }
}

struct FeuillesContoursReglages: Sendable, Equatable {
    /// Bords adoucis (faux = bord binaire d'origine).
    var bordsDoux = true
    /// Fondu par transparence (faux = trame écran d'origine).
    var fonduAlpha = true
    /// En dessous de cette opacité, le fragment est jeté (n'écrit pas la profondeur).
    var seuil: Float = 1.0 / 255.0
    /// Largeur du bord adouci, en pixels (1 = anticrénelage standard).
    var largeur: Float = 1.0
}

let feuillesContoursMetal = #"""
// ---------- contrib/feuilles-plus/3-contours (compilé APRÈS feuMetalSource : FeuVOut, feu_forme, feu_couleur, FeuU) ----------
constant bool  fct_bordsDoux  [[function_constant(0)]];
constant bool  fct_fonduAlpha [[function_constant(1)]];
constant float fct_seuil      [[function_constant(2)]];
constant float fct_largeur    [[function_constant(3)]];

static float fct_cov(float d, float w) { return saturate(d / max(w * fct_largeur, 1e-6) + 0.5); }
// distance signée (en unités de s) à l'intervalle périodique fract(s) ∈ [0, a)
static float fct_perio(float s, float a) { float f = fract(s); return f < a ? min(a - f, f) : -min(f - a, 1.0 - f); }

// Couverture adoucie de la forme ; mêmes expressions que feu_forme (FeuShaders.swift), dérivées calculées hors branches.
static float fct_couverture(uint t, float2 uv, float var) {
    float x = uv.x, y = uv.y, ax = fabs(x);
    float wy = fwidth(y), wax = fwidth(ax);
    if (t == 0U) {                     // palme : rachis + folioles en peigne
        float e = 0.5 * smoothstep(0.03, 0.16, y) * (1.0 - 0.72 * y);
        float s = y * 15.0 - ax * 4.5 + var * 3.0;
        float f = fract(s), tip = 1.0 - 0.35 * f;
        float ws = fwidth(s), wea = fwidth(e - ax);
        float rach = min(fct_cov(0.028 - ax, wax), fct_cov(0.99 - y, wy));
        float fol = min(min(fct_cov(e * tip - ax, wea), fct_cov(fct_perio(s, 0.66), ws)), fct_cov(y - 0.04, wy));
        return max(rach, fol);
    } else if (t == 1U) {              // monstera : cœur, fentes, trous
        float2 p = float2(x / 0.5, (y - 0.42) / 0.58);
        float r = length(p), th = atan2(p.x, p.y), ath = fabs(th);
        float R = (0.64 + 0.36 * pow(cos(th * 0.5), 6.0)) * (1.0 - 0.45 * smoothstep(2.6, 3.14, ath));
        float qs = ath / M_PI_F * 5.0 + 0.1 + var * 0.1, q = fract(qs);
        float wR = fwidth(R - r), wr = fwidth(r), wth = fwidth(ath), wq = fwidth(qs);
        float cR = fct_cov(R - r, wR);
        float fente = min(min(fct_cov(fct_perio(qs, 0.10), wq), fct_cov(r - 0.40 * R, wr)), min(fct_cov(ath - 0.3, wth), fct_cov(2.7 - ath, wth)));
        float trou = var > 0.3 ? min(min(fct_cov(0.07 - fabs(q - 0.55), wq), fct_cov(0.06 - fabs(r - 0.33 * R), wr)),
                                     min(fct_cov(ath - 0.5, wth), fct_cov(2.4 - ath, wth))) : 0.0;
        return min(cR, min(1.0 - fente, 1.0 - trou));
    } else if (t == 2U) {              // bananier : ovale, nervure, déchirures
        float e = 0.5 * pow(sin(M_PI_F * clamp(y * 0.96 + 0.02, 0.0, 1.0)), 0.55);
        float ls = y * 17.0 - ax * 1.2;
        float we = fwidth(e - ax), wl = fwidth(ls);
        float li = floor(y * 17.0);
        float hh = fract(sin(li * 12.9898 + var * 78.233) * 43758.5453);
        float dech = hh < 0.5 ? min(fct_cov(fct_perio(ls, 0.07), wl), fct_cov(ax - (0.06 + 0.3 * fract(hh * 7.13)), wax)) : 0.0;
        return min(fct_cov(e - ax, we), max(fct_cov(0.035 - ax, wax), 1.0 - dech));
    } else {                           // petite feuille ovale
        float e = 0.5 * sin(M_PI_F * pow(clamp(y, 0.0, 1.0), 0.8)) * (1.0 - 0.25 * y) * (0.93 + 0.07 * sin(y * 40.0));
        float we = fwidth(e - ax);
        return max(min(fct_cov(e - ax, we), fct_cov(y - 0.05, wy)), fct_cov(0.03 - ax, wax));
    }
}

// Couverture finale : bornée par le masque binaire de feu_forme -> contour à 50 % = contour des ombres (1-ombres).
static float fct_alpha(FeuVOut in, thread float& nerv, thread float& bord) {
    uint t = uint(in.type);
    float m = feu_forme(t, in.uv, in.var, nerv, bord);
    float c = fct_couverture(t, in.uv, in.var);
    if (!fct_bordsDoux) c = m;
    else c = m > 0.5 ? max(c, 0.5 + 1.0 / 512.0) : min(c, 0.5 - 1.0 / 512.0);
    return c;
}

// Même éclairage que feu_ombrer (FeuShaders.swift), sans les deux « discard ».
static float3 fct_couleur(FeuVOut in, bool front, constant FeuU& u, float nerv, float bord) {
    uint t = uint(in.type);
    float3 base = feu_couleur(t, in.var);
    base = mix(base, base * float3(1.25, 1.35, 0.55) + float3(0.04, 0.03, 0.0), nerv * 0.55);
    base = mix(base, base * 0.75 + float3(0.05, 0.03, 0.0), smoothstep(0.75, 1.0, bord) * 0.5);
    float3 N = normalize(front ? in.n : -in.n);
    float3 L = normalize(u.sunDir.xyz), V = normalize(u.camPos.xyz - in.wp);
    if (!front) base = mix(base, float3(dot(base, float3(0.33))), 0.2) * 1.12;
    float diff = max(dot(N, L), 0.0);
    float trans = max(dot(-N, L), 0.0) * 0.55;
    float spec = pow(max(dot(reflect(-L, N), V), 0.0), t == 1U ? 28.0 : 14.0) * (t == 1U ? 0.35 : 0.12);
    float3 col = base * (u.sunCol.rgb * u.sunDir.w * (diff + trans * float3(1.1, 1.3, 0.5)) + u.skyCol.rgb * 0.55)
               + u.sunCol.rgb * spec * u.sunDir.w + base * u.sunCol.w;
    float fog = 1.0 - exp(-length(u.camPos.xyz - in.wp) * u.skyCol.w);
    return mix(col, u.skyCol.rgb, fog);
}

fragment float4 feucontours_FS(FeuVOut in [[stage_in]], bool front [[front_facing]], constant FeuU& u [[buffer(1)]]) {
    float nerv, bord;
    float a = fct_alpha(in, nerv, bord);
    if (fct_fonduAlpha) a *= in.fade;
    else {
        float dith = fract(52.9829189 * fract(dot(in.pos.xy, float2(0.06711056, 0.00583715))));
        if (dith > in.fade) discard_fragment();
    }
    if (a < max(fct_seuil, 1e-4)) discard_fragment();
    return float4(fct_couleur(in, front, u, nerv, bord), a);
}

// Essais : r = couverture adoucie, g = masque binaire feu_forme, b = fondu, a = 1 (cible rgba16Float, sans mélange).
fragment float4 feucontours_essaiFS(FeuVOut in [[stage_in]]) {
    float nerv, bord;
    uint t = uint(in.type);
    float m = feu_forme(t, in.uv, in.var, nerv, bord);
    float a = fct_alpha(in, nerv, bord);
    return float4(a, m, in.fade, 1.0);
}
"""#

final class FeuillesContours {
    let device: MTLDevice
    let reglages: FeuillesContoursReglages
    private let library: MTLLibrary
    /// Pipeline de dessin des feuilles (même vertex shader feu_feuilleVS, fragment adouci + mélange alpha).
    let pipeline: MTLRenderPipelineState

    init(device: MTLDevice, couleur: MTLPixelFormat, profondeur: MTLPixelFormat = .depth32Float,
         reglages: FeuillesContoursReglages = FeuillesContoursReglages()) throws {
        self.device = device; self.reglages = reglages
        do { library = try device.makeLibrary(source: feuMetalSource + "\n" + feuillesContoursMetal, options: nil) }
        catch { throw FeuillesContoursErreur.metal("compilation : \(error)") }
        pipeline = try FeuillesContours.pipe(device, library, "feucontours_FS", couleur, profondeur, reglages, melange: true)
    }

    private static func pipe(_ device: MTLDevice, _ lib: MTLLibrary, _ fs: String, _ couleur: MTLPixelFormat, _ profondeur: MTLPixelFormat,
                             _ r: FeuillesContoursReglages, melange: Bool) throws -> MTLRenderPipelineState {
        let cv = MTLFunctionConstantValues()
        var b1 = r.bordsDoux, b2 = r.fonduAlpha, s = r.seuil, l = max(r.largeur, 0.05)
        cv.setConstantValue(&b1, type: .bool, index: 0)
        cv.setConstantValue(&b2, type: .bool, index: 1)
        cv.setConstantValue(&s, type: .float, index: 2)
        cv.setConstantValue(&l, type: .float, index: 3)
        let d = MTLRenderPipelineDescriptor()
        d.label = "feuilles (contours adoucis)"
        guard let vs = lib.makeFunction(name: "feu_feuilleVS") else { throw FeuillesContoursErreur.metal("feu_feuilleVS introuvable") }
        d.vertexFunction = vs
        do { d.fragmentFunction = try lib.makeFunction(name: fs, constantValues: cv) }
        catch { throw FeuillesContoursErreur.metal("\(fs) : \(error)") }
        d.colorAttachments[0].pixelFormat = couleur
        if melange {
            let c = d.colorAttachments[0]!
            c.isBlendingEnabled = true
            c.rgbBlendOperation = .add; c.alphaBlendOperation = .add
            c.sourceRGBBlendFactor = .sourceAlpha; c.destinationRGBBlendFactor = .oneMinusSourceAlpha
            c.sourceAlphaBlendFactor = .one; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }
        d.depthAttachmentPixelFormat = profondeur
        return try device.makeRenderPipelineState(descriptor: d)
    }

    /// Pipeline d'essai (tests) : sortie couverture / masque / fondu, sans mélange.
    func pipelineEssai(couleur: MTLPixelFormat, profondeur: MTLPixelFormat = .depth32Float) throws -> MTLRenderPipelineState {
        try FeuillesContours.pipe(device, library, "feucontours_essaiFS", couleur, profondeur, reglages, melange: false)
    }
    /// Autre variante (tests, A/B) avec d'autres réglages, même bibliothèque.
    func pipelineVariante(_ r: FeuillesContoursReglages, couleur: MTLPixelFormat, profondeur: MTLPixelFormat = .depth32Float) throws -> MTLRenderPipelineState {
        try FeuillesContours.pipe(device, library, "feucontours_FS", couleur, profondeur, r, melange: true)
    }
}
