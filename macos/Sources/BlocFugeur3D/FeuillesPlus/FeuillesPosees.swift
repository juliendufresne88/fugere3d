// FeuillesPosees.swift — Tetris Gilligan 3D · contrib/feuilles-plus/2-posees
// Feuilles posées : à l'atterrissage, la feuille se couche sur la pente du sable (normale exacte du triangle
// du relief, île mobile comprise : séisme, bascule, engloutissement). Sur l'eau elle flotte : dérive avec le
// vent et un faible courant, se balance avec la houle (MÊME fonction de vagues que l'océan de l'app,
// gWaveGrad de GlobeShaders.swift) puis coule doucement ou s'efface. Une feuille qui dérive jusqu'au rivage
// s'échoue sur le sable ; une feuille posée que l'eau rattrape (île qui s'enfonce) se met à flotter.
//
// Fonctionnement : un petit kernel de calcul passe APRÈS feu_simuler (app) et AVANT la passe d'ombre
// (1-ombres) et le dessin : il corrige l'état des feuilles dans le même tampon. Ombres et dessin lisent
// donc les mêmes feuilles posées, à la même image. Aucun changement dans les shaders de l'app.
// Préfixes : FeuillesPosees / feuposees_ / fpo_.
import Foundation
import Metal
import simd

enum FeuillesPoseesErreur: Error, CustomStringConvertible {
    case metal(String)
    var description: String { switch self { case .metal(let s): return "Feuilles posées : Metal \(s)" } }
}

/// Réglages (valeurs par défaut choisies sur les captures de la plage).
struct FeuillesPoseesReglages {
    /// Interrupteur général (faux = l'app se comporte exactement comme avant).
    var actif = true
    /// Sable : durée visible après l'atterrissage, durée du fondu, temps pour se coucher sur la pente (s).
    var dureeSable: Float = 4.0
    var fonduSable: Float = 1.5
    var tassement: Float = 0.25
    /// Hauteur au-dessus du sol / de l'eau (m) : évite que la feuille clignote avec le sol.
    var decalage: Float = 0.025
    /// Eau : niveau (m, repère monde, comme l'océan de l'app à y = 0).
    var niveauEau: Float = 0
    /// Houle : l'océan de l'app est plat (seules ses normales ondulent) ; on garde donc une petite
    /// montée/descente (fraction de la hauteur des vagues) et l'inclinaison complète des normales.
    var houle: Float = 0.06
    var inclinaisonVagues: Float = 1.0
    /// Durée de flottaison avant fondu (s, tirée au hasard par feuille) ; part des feuilles qui coulent.
    var dureeEauMin: Float = 6
    var dureeEauMax: Float = 10
    var partCoule: Float = 0.4
    /// Vitesse de descente (m/s) d'une feuille qui coule, et délai avant de couler (s).
    var vitesseCoule: Float = 0.05
    var delaiCoule: Float = 2.0
    /// Dérive : fraction du vent (≈ 3 % comme une feuille réelle) + courant (m/s, repère monde xz).
    var deriveVent: Float = 0.035
    var courant = SIMD2<Float>(0.06, 0.03)
    /// Rotation lente sur l'eau (rad/s, maximum).
    var rotationEau: Float = 0.35
}

/// État par feuille (GPU, 64 octets).
struct FeuillesPoseesEtat {
    var a = SIMD4<Float>(repeating: 0)   // mode (0 vol, 1 sable, 2 eau, 3 fini), génération, âge au contact, échouée (1)
    var b = SIMD4<Float>(repeating: 0)   // sable : x, z dans le repère de l'île ; -, profondeur coulée
    var c = SIMD4<Float>(repeating: 0)   // dérive vx, vz (monde) ; vitesse de rotation ; -
    var q = SIMD4<Float>(repeating: 0)   // orientation au contact
    var mode: Int { Int(a.x) }
}

/// Copie octet pour octet de `struct FpoU`.
struct FeuillesPoseesUniformes {
    var modele = matrix_identity_float4x4
    var modeleInv = matrix_identity_float4x4
    var temps = SIMD4<Float>(repeating: 0)    // dt, temps des vagues (f.islandTime), nombre, temps de la simulation
    var eau = SIMD4<Float>(repeating: 0)      // niveau, houle, inclinaison, décalage
    var sable = SIMD4<Float>(repeating: 0)    // durée, fondu, tassement, -
    var flot = SIMD4<Float>(repeating: 0)     // durée min, max, part coule, vitesse coule
    var derive = SIMD4<Float>(repeating: 0)   // facteur vent, courant x, courant z, rotation max
    var grille = SIMD4<Float>(repeating: 0)   // n, taille (m), délai coule, -
}

/// Houle : copie EXACTE des fonctions de vagues de l'océan de l'app (autonome : vérifiable contre globeMetalSource).
let feuillesPoseesVaguesMetal = #"""
// --- copie EXACTE de gHash2 / gNoise2 / gWaveGrad (GlobeShaders.swift, océan de l'app) ---
static float fpo_hash2(float2 p) {
    float3 p3 = fract(float3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}
static float fpo_noise2(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 w = f * f * (3.0 - 2.0 * f);
    float a = fpo_hash2(i), b = fpo_hash2(i + float2(1, 0)), c = fpo_hash2(i + float2(0, 1)), d = fpo_hash2(i + float2(1, 1));
    return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}
static float2 fpo_vagueGrad(float2 p, float t) {
    float2 grad = float2(0.0);
    float2 k0 = float2(0.21, 0.07), k1 = float2(-0.12, 0.19), k2 = float2(0.45, -0.31), k3 = float2(0.9, 0.6);
    grad += 0.35 * k0 * cos(dot(k0, p) - sqrt(9.8 * length(k0)) * t);
    grad += 0.25 * k1 * cos(dot(k1, p) - sqrt(9.8 * length(k1)) * t);
    grad += 0.08 * k2 * cos(dot(k2, p) - sqrt(9.8 * length(k2)) * t);
    grad += 0.03 * k3 * cos(dot(k3, p) - sqrt(9.8 * length(k3)) * t);
    float e = 0.15;
    float2 q = p * 1.3 + t * 0.4;
    float n0 = fpo_noise2(q), nx = fpo_noise2(q + float2(e * 1.3, 0.0)), nz = fpo_noise2(q + float2(0.0, e * 1.3));
    grad += float2(nx - n0, nz - n0) / e * 0.06;
    return grad;
}
// Hauteur dont gWaveGrad est le gradient (même houle, même phase).
static float fpo_vagueH(float2 p, float t) {
    float2 k0 = float2(0.21, 0.07), k1 = float2(-0.12, 0.19), k2 = float2(0.45, -0.31), k3 = float2(0.9, 0.6);
    return 0.35 * sin(dot(k0, p) - sqrt(9.8 * length(k0)) * t) + 0.25 * sin(dot(k1, p) - sqrt(9.8 * length(k1)) * t)
         + 0.08 * sin(dot(k2, p) - sqrt(9.8 * length(k2)) * t) + 0.03 * sin(dot(k3, p) - sqrt(9.8 * length(k3)) * t)
         + 0.06 * fpo_noise2(p * 1.3 + t * 0.4);
}

"""#

let feuillesPoseesMetal = feuillesPoseesVaguesMetal + #"""
// ---------- contrib/feuilles-plus/2-posees (compilé APRÈS feuMetalSource : FeuP, FeuU, feu_* disponibles) ----------
struct FpoS { float4 a; float4 b; float4 c; float4 q; };
struct FpoU {
    float4x4 modele; float4x4 modeleInv;
    float4 temps; float4 eau; float4 sable; float4 flot; float4 derive; float4 grille;
};

// Relief de l'île : hauteur ET normale du triangle réellement dessiné (maillage GlobeIslandModel :
// triangles (a, c, b) et (b, c, d) de chaque case, sommet i en x = -taille/2 + i·pas).
static float fpo_relief(const device float* H, float2 xz, float4 g, thread float3& nrm) {
    uint n = uint(g.x); float size = g.y, nm1 = g.x - 1.0, pas = size / nm1;
    float2 f = (xz / size + 0.5) * nm1;
    nrm = float3(0.0, 1.0, 0.0);
    if (any(f < 0.0) || any(f >= nm1)) return -30.0;        // hors du terrain : comme heightAt()
    float2 i = floor(f); float2 w = f - i;
    uint ix = uint(i.x), iz = uint(i.y);
    float a = H[iz * n + ix], b = H[iz * n + ix + 1], c = H[(iz + 1) * n + ix], d = H[(iz + 1) * n + ix + 1];
    float h, dx, dz;
    if (w.x + w.y <= 1.0) { h = a + (b - a) * w.x + (c - a) * w.y; dx = (b - a) / pas; dz = (c - a) / pas; }
    else { h = d + (c - d) * (1.0 - w.x) + (b - d) * (1.0 - w.y); dx = (d - c) / pas; dz = (d - b) / pas; }
    nrm = normalize(float3(-dx, 1.0, -dz));
    return h;
}

// Quaternion (convention feu_qrot) de la base orthonormée (X, Y, Z) = images de x, y, z locaux.
static float4 fpo_quatBase(float3 X, float3 Y, float3 Z) {
    float tr = X.x + Y.y + Z.z; float4 q;
    if (tr > 0.0) { float s = sqrt(tr + 1.0) * 2.0; q = float4((Y.z - Z.y) / s, (Z.x - X.z) / s, (X.y - Y.x) / s, 0.25 * s); }
    else if (X.x > Y.y && X.x > Z.z) { float s = sqrt(1.0 + X.x - Y.y - Z.z) * 2.0; q = float4(0.25 * s, (Y.x + X.y) / s, (Z.x + X.z) / s, (Y.z - Z.y) / s); }
    else if (Y.y > Z.z) { float s = sqrt(1.0 + Y.y - X.x - Z.z) * 2.0; q = float4((Y.x + X.y) / s, 0.25 * s, (Z.y + Y.z) / s, (Z.x - X.z) / s); }
    else { float s = sqrt(1.0 + Z.z - X.x - Y.y) * 2.0; q = float4((Z.x + X.z) / s, (Z.y + Y.z) / s, 0.25 * s, (X.y - Y.x) / s); }
    return normalize(q);
}
// Couche la feuille sur le plan de normale N en gardant son cap (axe tige → pointe), tourné de « lacet ».
static float4 fpo_coucher(float4 q0, float3 N, float lacet) {
    float3 L = feu_qrot(q0, float3(0, 1, 0));
    float3 Y = L - dot(L, N) * N;
    if (length(Y) < 1e-3) { float3 A = feu_qrot(q0, float3(1, 0, 0)); Y = cross(N, A - dot(A, N) * N); }
    if (length(Y) < 1e-3) Y = fabs(N.x) < 0.9 ? cross(N, float3(1, 0, 0)) : cross(N, float3(0, 0, 1));
    Y = normalize(Y);
    Y = Y * cos(lacet) + cross(N, Y) * sin(lacet);
    float3 X = cross(Y, N);
    return fpo_quatBase(X, Y, N);
}
static float4 fpo_nlerp(float4 a, float4 b, float t) {
    if (dot(a, b) < 0.0) b = -b;
    return normalize(mix(a, b, t));
}

kernel void feuposees_maj(device FeuP* ps [[buffer(0)]], device FpoS* st [[buffer(1)]], constant FpoU& u [[buffer(2)]],
                          const device float* H [[buffer(3)]], constant FeuU& fu [[buffer(4)]], uint id [[thread_position_in_grid]]) {
    if (id >= uint(u.temps.z)) return;
    FeuP P = ps[id]; FpoS S = st[id];
    uint gen = uint(P.info.w);
    if (uint(S.a.y) != gen || P.vel.w <= 0.0) { S.a = float4(0.0, float(gen), 0.0, 0.0); S.b = 0.0; S.c = 0.0; S.q = float4(0, 0, 0, 1); }
    if (P.pos.w < 0.0 || P.vel.w <= 0.0) { st[id] = S; return; }
    float dt = u.temps.x, tv = u.temps.y, age = P.pos.w;
    float W = u.eau.x, dec = u.eau.w;
    int mode = int(S.a.x);
    if (mode == 3) { st[id] = S; return; }                    // rendue à l'app (renaissance à l'image suivante)

    float3 p = P.pos.xyz;
    float3 pl = (u.modeleInv * float4(p, 1.0)).xyz;
    float3 nl; float hl = fpo_relief(H, pl.xz, u.grille, nl);
    float gw = (u.modele * float4(pl.x, hl, pl.z, 1.0)).y;    // sol (monde) sous la feuille
    bool surEau = gw < W;
    if (mode == 0) {
        bool contact = surEau ? (p.y <= W + 0.02) : (pl.y <= hl + 0.02);
        if (!contact && P.ext.y < 0.0) {
            // l'app ne doit plus poser la feuille à la hauteur du pied du cocotier : sol réel - 0,5 m (filet de sécurité)
            P.ext.x = (surEau ? W : gw) - 0.5;
            ps[id] = P; st[id] = S; return;
        }
        S.a.x = surEau ? 2.0 : 1.0; S.a.z = age; S.q = P.rot;
        S.b = float4(pl.x, pl.z, 0.0, 0.0);
        S.c = float4(P.vel.x * 0.15, P.vel.z * 0.15, (feu_r(id, gen, 41U) - 0.5) * 2.0 * u.derive.w, 0.0);
        mode = int(S.a.x);
    }
    float ts = age - S.a.z;                                    // temps passé au sol / sur l'eau
    float op = 1.0;
    if (mode == 1) {
        // posée : suit le sol de l'île (séisme, bascule, enfoncement) ; l'eau la rattrape -> flotte
        float3 nb; float hb = fpo_relief(H, S.b.xy, u.grille, nb);
        float3 gp = (u.modele * float4(S.b.x, hb, S.b.y, 1.0)).xyz;
        if (gp.y < W) {
            mode = 2; S.a.x = 2.0; S.a.z = age - min(ts, 1.0); S.q = P.rot; S.c.xy = 0.0; ts = age - S.a.z;
            p = float3(gp.x, W, gp.z);
        } else {
            float3 N = normalize((u.modele * float4(nb, 0.0)).xyz);
            float k = smoothstep(0.0, max(u.sable.z, 1e-3), ts);
            P.rot = fpo_nlerp(S.q, fpo_coucher(S.q, N, 0.0), k);
            P.pos.xyz = gp + N * dec;
            op = 1.0 - smoothstep(u.sable.x, u.sable.x + u.sable.y, ts);
        }
    }
    if (mode == 2) {
        // flotte : dérive (vent + courant), houle de l'océan, rotation lente ; coule ou s'efface
        float3 vent = feu_vent(float3(p.x, W + 0.5, p.z), fu.camPos.w, fu);
        float2 cible = vent.xz * u.derive.x + u.derive.yz;
        S.c.xy += (cible - S.c.xy) * min(1.0, dt * 0.8);
        float2 xz = p.xz + S.c.xy * dt;
        float3 pn = (u.modeleInv * float4(xz.x, W, xz.y, 1.0)).xyz;
        float3 nn; float hn = fpo_relief(H, pn.xz, u.grille, nn);
        float gn = (u.modele * float4(pn.x, hn, pn.z, 1.0)).y;
        if (gn > W + 0.01) {
            // échouée sur le rivage : redevient une feuille posée sur le sable
            float3 pc = (u.modeleInv * float4(p.x, W, p.z, 1.0)).xyz;
            S.a.x = 1.0; S.a.w = 1.0; S.b.xy = pc.xz; S.q = P.rot; S.a.z = age - min(ts, u.sable.x * 0.5);
            float3 nb; float hb = fpo_relief(H, pc.xz, u.grille, nb);
            float3 gp = (u.modele * float4(pc.x, hb, pc.z, 1.0)).xyz;
            P.pos.xyz = float3(gp.x, max(gp.y, W), gp.z) + float3(0.0, dec, 0.0);
            ts = age - S.a.z;
            op = 1.0 - smoothstep(u.sable.x, u.sable.x + u.sable.y, ts);
        } else {
            float2 g = fpo_vagueGrad(xz, tv) * u.eau.z;
            float3 N = normalize(float3(-g.x, 1.0, -g.y));
            float hv = fpo_vagueH(xz, tv) * u.eau.y;
            float choc = -0.03 * exp(-ts * 4.0) * sin(ts * 11.0);               // petit plongeon à l'arrivée
            bool coule = feu_r(id, gen, 42U) < u.flot.z;
            float prof = coule ? max(0.0, ts - u.grille.z) * u.flot.w : 0.0;
            S.b.w = prof;
            float k = smoothstep(0.0, 0.35, ts);
            P.rot = fpo_nlerp(S.q, fpo_coucher(S.q, N, S.c.z * ts), k);
            P.pos.xyz = float3(xz.x, W + dec + hv + choc - prof, xz.y);
            float duree = mix(u.flot.x, u.flot.y, feu_r(id, gen, 43U));
            op = 1.0 - smoothstep(duree - 1.5, duree, ts);
            if (coule) op = min(op, 1.0 - smoothstep(0.12, 0.45, prof));       // disparaît sous la surface
        }
    }
    // l'app garde la feuille « tout juste posée » (pas de recyclage à 2,5 s, pas de fin de vie)
    P.vel.xyz = 0.0; P.angv.xyz = 0.0;
    P.ext.y = age - 0.05;
    P.vel.w = max(P.vel.w, age + 1.0);
    op *= smoothstep(0.0, 0.6, age);
    if (op <= 0.002) { S.a.x = 3.0; op = 0.0; P.vel.w = age - 0.001; }     // finie : l'app la fait renaître
    P.ext.z = op;
    ps[id] = P; st[id] = S;
}

// Houle évaluée sur GPU (tests / banc d'essai) : pts[i] = (x, z, t) -> (pente x, pente z, hauteur, -).
kernel void feuposees_vagues(const device float4* pts [[buffer(0)]], device float4* o [[buffer(1)]], constant uint& n [[buffer(2)]],
                             uint i [[thread_position_in_grid]]) {
    if (i >= n) return;
    float2 p = pts[i].xy; float t = pts[i].z;
    o[i] = float4(fpo_vagueGrad(p, t), fpo_vagueH(p, t), 0.0);
}
"""#

final class FeuillesPosees {
    let device: MTLDevice
    var reglages: FeuillesPoseesReglages
    let n: Int
    let taille: Float
    private let pipeline: MTLComputePipelineState
    private let pipelineVagues: MTLComputePipelineState
    private let file: MTLCommandQueue
    private let hauteurs: MTLBuffer
    /// État par feuille (partagé : lisible par les tests et le banc d'essai).
    private(set) var etat: MTLBuffer?
    private var capaciteEtat = 0
    /// Nombre de passes encodées (statistiques du banc d'essai).
    private(set) var passes = 0
    /// Dernières feuilles traitées (banc d'essai : relecture du tampon).
    private(set) weak var dernieresFeuilles: FeuFeuilles?

    /// - hauteurs : n × n hauteurs du relief (repère île, ligne par ligne z puis x), comme GlobeIslandModel.heights.
    init(device: MTLDevice, hauteurs h: [Float], n: Int, taille: Float, reglages: FeuillesPoseesReglages = FeuillesPoseesReglages()) throws {
        guard n >= 2, h.count == n * n else { throw FeuillesPoseesErreur.metal("relief \(h.count) ≠ \(n)²") }
        self.device = device; self.reglages = reglages; self.n = n; self.taille = taille
        let lib: MTLLibrary
        do { lib = try device.makeLibrary(source: feuMetalSource + "\n" + feuillesPoseesMetal, options: nil) }
        catch { throw FeuillesPoseesErreur.metal("compilation : \(error)") }
        guard let f = lib.makeFunction(name: "feuposees_maj") else { throw FeuillesPoseesErreur.metal("feuposees_maj introuvable") }
        pipeline = try device.makeComputePipelineState(function: f)
        guard let fv = lib.makeFunction(name: "feuposees_vagues"), let qq = device.makeCommandQueue() else { throw FeuillesPoseesErreur.metal("feuposees_vagues") }
        pipelineVagues = try device.makeComputePipelineState(function: fv)
        file = qq
        guard let b = h.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) }) else {
            throw FeuillesPoseesErreur.metal("tampon du relief")
        }
        hauteurs = b
    }

    /// Uniformes du kernel (aussi utilisés par les tests).
    func uniformes(modele: simd_float4x4, tempsVagues: Float, temps: Float, dt: Float, nombre: Int) -> FeuillesPoseesUniformes {
        let r = reglages
        var u = FeuillesPoseesUniformes()
        u.modele = modele; u.modeleInv = modele.inverse
        u.temps = SIMD4(min(max(dt, 0), 1.0 / 20), tempsVagues, Float(nombre), temps)
        u.eau = SIMD4(r.niveauEau, r.houle, r.inclinaisonVagues, r.decalage)
        u.sable = SIMD4(r.dureeSable, r.fonduSable, r.tassement, 0)
        u.flot = SIMD4(r.dureeEauMin, max(r.dureeEauMax, r.dureeEauMin), r.partCoule, r.vitesseCoule)
        u.derive = SIMD4(r.deriveVent, r.courant.x, r.courant.y, r.rotationEau)
        u.grille = SIMD4(Float(n), taille, r.delaiCoule, 0)
        return u
    }

    /// À encoder juste APRÈS `feuilles.encodeSimulation(...)` et AVANT la passe d'ombre des feuilles et le dessin.
    /// - modele : matrice de l'île (GU.islandModel) ; tempsVagues : f.islandTime (horloge de l'océan) ; temps, dt : ceux des feuilles.
    func encoder(_ cb: MTLCommandBuffer, feuilles: FeuFeuilles, modele: simd_float4x4, tempsVagues: Float, temps: Float, dt: Float) {
        guard reglages.actif, feuilles.config.enabled else { return }
        let cap = feuilles.capacity
        if etat == nil || capaciteEtat != cap {
            etat = device.makeBuffer(length: max(cap, 1) * MemoryLayout<FeuillesPoseesEtat>.stride, options: .storageModeShared)
            if let e = etat { memset(e.contents(), 0, e.length) }
            capaciteEtat = cap
        }
        guard let etat, let e = cb.makeComputeCommandEncoder() else { return }
        e.label = "feuilles posées"
        var u = uniformes(modele: modele, tempsVagues: tempsVagues, temps: temps, dt: dt, nombre: cap)
        var fu = FeuUniforms()
        fu.camPos = SIMD4(0, 0, 0, temps)
        fu.wind = SIMD4(feuilles.config.wind, feuilles.config.gust)
        e.setComputePipelineState(pipeline)
        e.setBuffer(feuilles.feuillesPlusParticules, offset: 0, index: 0)
        e.setBuffer(etat, offset: 0, index: 1)
        e.setBytes(&u, length: MemoryLayout<FeuillesPoseesUniformes>.stride, index: 2)
        e.setBuffer(hauteurs, offset: 0, index: 3)
        e.setBytes(&fu, length: MemoryLayout<FeuUniforms>.stride, index: 4)
        let w = pipeline.threadExecutionWidth
        e.dispatchThreads(MTLSize(width: cap, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: w, height: 1, depth: 1))
        e.endEncoding()
        passes += 1
        dernieresFeuilles = feuilles
    }

    /// Copie de l'état par feuille (tests, banc d'essai). À appeler après waitUntilCompleted.
    func lireEtat() -> [FeuillesPoseesEtat] {
        guard let etat else { return [] }
        let p = etat.contents().bindMemory(to: FeuillesPoseesEtat.self, capacity: capaciteEtat)
        return Array(UnsafeBufferPointer(start: p, count: capaciteEtat))
    }

    /// Houle de l'océan évaluée par le GPU (mêmes fonctions que le kernel) : (x, z, t) -> (pente x, pente z, hauteur).
    func vagues(_ pts: [SIMD3<Float>]) -> [SIMD3<Float>] {
        guard !pts.isEmpty else { return [] }
        var n = UInt32(pts.count)
        let entree = pts.map { SIMD4<Float>($0, 0) }
        guard let bi = device.makeBuffer(bytes: entree, length: entree.count * 16, options: .storageModeShared),
              let bo = device.makeBuffer(length: entree.count * 16, options: .storageModeShared),
              let cb = file.makeCommandBuffer(), let e = cb.makeComputeCommandEncoder() else { return [] }
        e.setComputePipelineState(pipelineVagues)
        e.setBuffer(bi, offset: 0, index: 0); e.setBuffer(bo, offset: 0, index: 1); e.setBytes(&n, length: 4, index: 2)
        e.dispatchThreads(MTLSize(width: pts.count, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: 64, height: 1, depth: 1))
        e.endEncoding(); cb.commit(); cb.waitUntilCompleted()
        let o = bo.contents().bindMemory(to: SIMD4<Float>.self, capacity: pts.count)
        return (0..<pts.count).map { SIMD3(o[$0].x, o[$0].y, o[$0].z) }
    }

    /// Hauteur et normale du relief (repère île), même calcul que le kernel (triangles du maillage).
    func relief(_ x: Float, _ z: Float, hauteurs h: [Float]) -> (Float, SIMD3<Float>) {
        let nm1 = Float(n - 1), pas = taille / nm1
        let fx = (x / taille + 0.5) * nm1, fz = (z / taille + 0.5) * nm1
        if fx < 0 || fz < 0 || fx >= nm1 || fz >= nm1 { return (-30, SIMD3(0, 1, 0)) }
        let ix = Int(fx), iz = Int(fz), wx = fx - Float(ix), wz = fz - Float(iz)
        let a = h[iz * n + ix], b = h[iz * n + ix + 1], c = h[(iz + 1) * n + ix], d = h[(iz + 1) * n + ix + 1]
        var hh: Float, dx: Float, dz: Float
        if wx + wz <= 1 { hh = a + (b - a) * wx + (c - a) * wz; dx = (b - a) / pas; dz = (c - a) / pas }
        else { hh = d + (c - d) * (1 - wx) + (b - d) * (1 - wz); dx = (d - c) / pas; dz = (d - b) / pas }
        return (hh, simd_normalize(SIMD3(-dx, 1, -dz)))
    }
}

