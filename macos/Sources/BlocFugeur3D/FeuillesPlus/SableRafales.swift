// SableRafales.swift — Tetris Gilligan 3D · contrib/feuilles-plus/5-sable-rafales
// Grains de sable légers soulevés par les RAFALES du vent commun de l'app (contrib/vegetation-vent, déjà intégré) :
// mêmes fonctions Metal (vent_rafale, vent_dir de ventMetalPrelude), mêmes uniformes (VentGPU.uniformes, même horloge).
// Le sable se soulève donc là et quand les palmes et les herbes battent le plus fort, et plus pendant la tempête
// (séisme, engloutissement). Particules GPU : un kernel (avant la passe scène) + des petits points dessinés après l'océan.
// Interrupteur : `reglages.actif = false` -> rien n'est encodé ni dessiné. Préfixes : SableRafales / sab_.
import Foundation
import Metal
import simd

enum SableRafalesErreur: Error, CustomStringConvertible {
    case metal(String)
    var description: String { switch self { case .metal(let s): return "Sable : Metal \(s)" } }
}

struct SableRafalesReglages {
    var actif = true
    /// Nombre maximal de grains en l'air.
    var nombre = 4000
    /// Zone de départ autour de la caméra (m).
    var rayonMin: Float = 1.5, rayonMax: Float = 30
    /// Débit : un emplacement libre part avec la probabilité 1 - exp(-debit × excès × dt).
    var debit: Float = 5.0
    /// Rafale (facteur vent_rafale) au-delà de laquelle le sable se soulève.
    var seuilRafale: Float = 1.05
    /// Sable sec : entre ces hauteurs au-dessus de l'eau (m), pente faible (normale.y minimale).
    var hauteurMin: Float = 0.25, hauteurMax: Float = 5, normaleMin: Float = 0.92
    var niveauEau: Float = 0
    /// Durée de vie (s), taille d'un grain (m), opacité, couleur (linéaire).
    var vieMin: Float = 0.7, vieMax: Float = 2.4
    var taille: Float = 0.03
    var opacite: Float = 0.9
    var couleur = SIMD3<Float>(0.62, 0.50, 0.34)   // un peu plus sombre que le sable au sol : lisible par-dessus
}

/// Copie octet pour octet de `struct SabU`.
struct SableRafalesUniformes {
    var modele = matrix_identity_float4x4
    var modeleInv = matrix_identity_float4x4
    var viewProj = matrix_identity_float4x4
    var cam = SIMD4<Float>(repeating: 0)      // position, temps
    var droite = SIMD4<Float>(repeating: 0)   // xyz, taille d'un pixel à 1 m (m)
    var haut = SIMD4<Float>(repeating: 0)
    var p1 = SIMD4<Float>(repeating: 0)       // dt, nombre, rayon min, rayon max
    var p2 = SIMD4<Float>(repeating: 0)       // débit, seuil, hauteur min, hauteur max
    var p3 = SIMD4<Float>(repeating: 0)       // normale min, vie min, vie max, taille
    var p4 = SIMD4<Float>(repeating: 0)       // niveau de l'eau, n (relief), taille du relief, image
    var soleil = SIMD4<Float>(repeating: 0)   // direction, intensité
    var couleur = SIMD4<Float>(repeating: 0)  // rgb, opacité
}

let sableRafalesMetal = #"""
struct SabU {
    float4x4 modele; float4x4 modeleInv; float4x4 viewProj;
    float4 cam; float4 droite; float4 haut; float4 p1; float4 p2; float4 p3; float4 p4; float4 soleil; float4 couleur;
};
struct SabP { float4 pos; float4 vel; };   // pos : xyz, âge ; vel : xyz, durée de vie (<= 0 : libre)
static float sab_h(uint n) { n = (n << 13U) ^ n; n = n * (n * n * 15731U + 789221U) + 1376312589U; return float(n & 0x7fffffffU) / float(0x7fffffff); }
static float sab_r(uint id, uint f, uint k) { return sab_h(id * 1973U + f * 9277U + k * 26699U + 11U); }
// Relief de l'île (même découpage en triangles que le maillage de l'app, comme 2-posees).
static float sab_relief(const device float* H, float2 xz, float4 p4, thread float& ny) {
    uint n = uint(p4.y); float size = p4.z, nm1 = p4.y - 1.0, pas = size / nm1;
    float2 f = (xz / size + 0.5) * nm1;
    ny = 1.0;
    if (any(f < 0.0) || any(f >= nm1)) return -30.0;
    float2 i = floor(f); float2 w = f - i;
    uint ix = uint(i.x), iz = uint(i.y);
    float a = H[iz * n + ix], b = H[iz * n + ix + 1], c = H[(iz + 1) * n + ix], d = H[(iz + 1) * n + ix + 1];
    float h, dx, dz;
    if (w.x + w.y <= 1.0) { h = a + (b - a) * w.x + (c - a) * w.y; dx = (b - a) / pas; dz = (c - a) / pas; }
    else { h = d + (c - d) * (1.0 - w.x) + (b - d) * (1.0 - w.y); dx = (d - c) / pas; dz = (d - b) / pas; }
    ny = 1.0 / sqrt(1.0 + dx * dx + dz * dz);
    return h;
}
static float sab_sol(const device float* H, float3 p, constant SabU& u, thread float& ny) {
    float3 pl = (u.modeleInv * float4(p, 1.0)).xyz;
    float h = sab_relief(H, pl.xz, u.p4, ny);
    return (u.modele * float4(pl.x, h, pl.z, 1.0)).y;
}
// Excès de rafale (0 = calme) : même rafale que les palmes, les herbes et les feuilles (vent_rafale).
static float sab_exces(constant VentU& v, float3 p, constant SabU& u) {
    if (v.params.w < 0.5) return 0.0;
    float g = vent_rafale(p, v.temps.x, v.vent.w);
    return max(g - u.p2.y, 0.0) * length(v.vent.xyz) / 3.2;
}

kernel void sab_simuler(device SabP* ps [[buffer(0)]], constant SabU& u [[buffer(1)]], constant VentU& v [[buffer(2)]],
                        const device float* H [[buffer(3)]], uint id [[thread_position_in_grid]]) {
    if (id >= uint(u.p1.y)) return;
    SabP P = ps[id];
    float dt = u.p1.x, t = v.temps.x;
    uint fr = uint(u.p4.w);
    if (P.vel.w <= 0.0 || P.pos.w >= P.vel.w) {
        // emplacement libre : départ possible d'un grain sur du sable sec, selon la rafale à cet endroit
        P.vel.w = 0.0;
        float a = sab_r(id, fr, 1U) * 6.2831853;
        float rr = mix(u.p1.z, u.p1.w, sqrt(sab_r(id, fr, 2U)));
        float3 p = u.cam.xyz + float3(cos(a) * rr, 0.0, sin(a) * rr);
        float ny; float sol = sab_sol(H, p, u, ny);
        p.y = sol + 0.02;
        float hs = sol - u.p4.x;
        float ex = sab_exces(v, p, u);
        bool sec = hs > u.p2.z && hs < u.p2.w && ny > u.p3.x;
        if (sec && ex > 0.0 && sab_r(id, fr, 3U) < 1.0 - exp(-u.p2.x * ex * dt)) {
            float3 w = v.vent.xyz * vent_rafale(p, t, v.vent.w);
            P.pos = float4(p, 0.0);
            P.vel = float4(w * (0.25 + 0.3 * sab_r(id, fr, 4U)) + float3(0.0, 0.4 + (0.8 + 1.8 * sab_r(id, fr, 5U)) * sqrt(min(ex, 3.0)), 0.0),
                           mix(u.p3.y, u.p3.z, sab_r(id, fr, 6U)));
        }
        ps[id] = P; return;
    }
    // en l'air : entraîné par le vent local (rafale comprise), gravité freinée (grain léger), petite turbulence
    float3 p = P.pos.xyz, vel = P.vel.xyz;
    float3 w = v.vent.xyz * vent_rafale(p, t, v.vent.w);
    float3 turb = float3(sin(t * 7.1 + p.z * 1.3 + float(id)), sin(t * 5.3 + p.x * 1.1) * 0.6, cos(t * 6.7 + p.x * 1.7 + float(id) * 0.37)) * 0.35 * length(v.vent.xyz) / 3.2;
    float3 k = float3(min(1.0, 2.2 * dt), min(1.0, 0.8 * dt), min(1.0, 2.2 * dt));   // freinage vertical plus faible
    vel += ((w + turb) - vel) * k;
    vel.y -= 1.6 * dt;
    p += vel * dt;
    P.pos.w += dt;
    float ny; float sol = sab_sol(H, p, u, ny);
    if (p.y < sol || p.y < u.p4.x - 0.05) P.pos.w = P.vel.w;      // retombé (sable ou eau) : libre à l'image suivante
    P.pos.xyz = p; P.vel.xyz = vel;
    ps[id] = P;
}

struct SabVOut { float4 pos [[position]]; float2 q; float a [[flat]]; };
// 12 sommets : les deux faces (le mode de culling de la passe scène est laissé tel quel)
constant float2 sabCoins[12] = { float2(-1,-1), float2(1,-1), float2(1,1), float2(-1,-1), float2(1,1), float2(-1,1),
                                  float2(-1,-1), float2(1,1), float2(1,-1), float2(-1,-1), float2(-1,1), float2(1,1) };
vertex SabVOut sab_grainVS(uint vid [[vertex_id]], uint iid [[instance_id]], const device SabP* ps [[buffer(11)]], constant SabU& u [[buffer(12)]]) {
    SabVOut o; o.pos = float4(0.0, 0.0, 2.0, 1.0); o.q = 0.0; o.a = 0.0;
    SabP P = ps[iid];
    if (P.vel.w <= 0.0 || P.pos.w >= P.vel.w) return o;
    float age = P.pos.w, vie = P.vel.w;
    float f = smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(vie - 0.5, vie, age));
    float dist = length(u.cam.xyz - P.pos.xyz);
    float s = u.p3.w * (0.6 + 0.8 * sab_h(iid * 7U + 3U));
    float smin = 1.2 * dist * u.droite.w;                         // au moins ~1 pixel : pas de scintillement
    float sz = max(s, smin);
    o.a = f * u.couleur.w * (s / sz) * (s / sz) * 1.0;            // même « quantité » de sable vue de loin
    if (o.a < 0.004) return o;
    float2 c = sabCoins[vid];
    float3 wp = P.pos.xyz + (u.droite.xyz * c.x + u.haut.xyz * c.y) * sz;
    o.pos = u.viewProj * float4(wp, 1.0);
    o.q = c;
    return o;
}
fragment float4 sab_grainFS(SabVOut in [[stage_in]], constant SabU& u [[buffer(12)]]) {
    float r = length(in.q);
    float a = in.a * (1.0 - smoothstep(0.45, 1.0, r));
    if (a < 0.003) discard_fragment();
    float3 col = u.couleur.rgb * (0.35 + 0.5 * max(u.soleil.y, 0.0)) * u.soleil.w;
    return float4(col, a);
}
"""#

final class SableRafales {
    let device: MTLDevice
    var reglages: SableRafalesReglages
    let n: Int, taille: Float
    private let pSim: MTLComputePipelineState
    let pDessin: MTLRenderPipelineState
    private let ds: MTLDepthStencilState
    private let hauteurs: MTLBuffer
    private(set) var grains: MTLBuffer
    private var capacite = 0
    private var image: UInt32 = 0
    private var dernierT: Float = -1
    private var u = SableRafalesUniformes()
    private(set) var passesCalcul = 0, passesDessin = 0

    init(device: MTLDevice, hauteurs h: [Float], n: Int, taille: Float, couleur: MTLPixelFormat, profondeur: MTLPixelFormat,
         reglages: SableRafalesReglages = SableRafalesReglages()) throws {
        guard n >= 2, h.count == n * n else { throw SableRafalesErreur.metal("relief \(h.count) ≠ \(n)²") }
        self.device = device; self.reglages = reglages; self.n = n; self.taille = taille
        let src = "#include <metal_stdlib>\nusing namespace metal;\n" + ventMetalPrelude + "\n" + sableRafalesMetal
        let lib: MTLLibrary
        do { lib = try device.makeLibrary(source: src, options: nil) } catch { throw SableRafalesErreur.metal("compilation : \(error)") }
        guard let fs = lib.makeFunction(name: "sab_simuler") else { throw SableRafalesErreur.metal("sab_simuler") }
        pSim = try device.makeComputePipelineState(function: fs)
        let d = MTLRenderPipelineDescriptor()
        d.label = "sable-rafales"
        d.vertexFunction = lib.makeFunction(name: "sab_grainVS"); d.fragmentFunction = lib.makeFunction(name: "sab_grainFS")
        d.colorAttachments[0].pixelFormat = couleur
        d.colorAttachments[0].isBlendingEnabled = true
        d.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha; d.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        d.colorAttachments[0].sourceAlphaBlendFactor = .zero; d.colorAttachments[0].destinationAlphaBlendFactor = .one
        d.depthAttachmentPixelFormat = profondeur
        do { pDessin = try device.makeRenderPipelineState(descriptor: d) } catch { throw SableRafalesErreur.metal("pipeline : \(error)") }
        let dd = MTLDepthStencilDescriptor(); dd.depthCompareFunction = .less; dd.isDepthWriteEnabled = false
        ds = device.makeDepthStencilState(descriptor: dd)!
        guard let b = h.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) }) else { throw SableRafalesErreur.metal("relief") }
        hauteurs = b
        grains = device.makeBuffer(length: 32, options: .storageModeShared)!
    }

    /// Avance les grains (à encoder avant la passe scène). `vent` = VentGPU.uniformes de l'image (après vent.preparer).
    func encoder(_ cb: MTLCommandBuffer, vent: VentGPUUniforms, modele: simd_float4x4, camera: SIMD3<Float>) {
        guard reglages.actif else { return }
        let r = reglages
        let cap = max(r.nombre, 1)
        if capacite != cap {
            grains = device.makeBuffer(length: cap * 32, options: .storageModeShared)!
            memset(grains.contents(), 0, grains.length); capacite = cap
        }
        let t = vent.temps.x
        let dt: Float = dernierT < 0 || t <= dernierT ? 1.0 / 60 : min(t - dernierT, 1.0 / 20)
        dernierT = t; image &+= 1
        u.modele = modele; u.modeleInv = modele.inverse
        u.cam = SIMD4(camera, t)
        u.p1 = SIMD4(dt, Float(cap), r.rayonMin, r.rayonMax)
        u.p2 = SIMD4(r.debit, r.seuilRafale, r.hauteurMin, r.hauteurMax)
        u.p3 = SIMD4(r.normaleMin, r.vieMin, r.vieMax, r.taille)
        u.p4 = SIMD4(r.niveauEau, Float(n), taille, Float(image % 1_000_000))
        u.couleur = SIMD4(r.couleur, r.opacite)
        guard let e = cb.makeComputeCommandEncoder() else { return }
        e.label = "sable-rafales"
        var vu = vent
        e.setComputePipelineState(pSim)
        e.setBuffer(grains, offset: 0, index: 0)
        e.setBytes(&u, length: MemoryLayout<SableRafalesUniformes>.stride, index: 1)
        e.setBytes(&vu, length: MemoryLayout<VentGPUUniforms>.stride, index: 2)
        e.setBuffer(hauteurs, offset: 0, index: 3)
        e.dispatchThreads(MTLSize(width: cap, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: pSim.threadExecutionWidth, height: 1, depth: 1))
        e.endEncoding()
        passesCalcul += 1
    }

    /// Dessine les grains dans la passe scène (après l'océan). soleil = GU.sunDir (direction, intensité de l'app).
    func dessiner(_ e: MTLRenderCommandEncoder, viewProj: simd_float4x4, droite: SIMD3<Float>, haut: SIMD3<Float>,
                  fovY: Float, hauteurPixels: Int, soleil: SIMD4<Float>) {
        guard reglages.actif, capacite > 0 else { return }
        u.viewProj = viewProj
        u.droite = SIMD4(simd_normalize(droite), 2 * tan(fovY / 2) / Float(max(hauteurPixels, 1)))
        u.haut = SIMD4(simd_normalize(haut), 0)
        u.soleil = SIMD4(simd_normalize(SIMD3(soleil.x, soleil.y, soleil.z)), soleil.w * 0.6)
        e.pushDebugGroup("sable-rafales")
        e.setRenderPipelineState(pDessin)
        e.setDepthStencilState(ds)
        // tampons 11 et 12 : ceux de l'app (0, 1 = GU, 6 = VentU, 7 = EclU) et de 4-eau (8 à 10) restent en place
        e.setVertexBuffer(grains, offset: 0, index: 11)
        e.setVertexBytes(&u, length: MemoryLayout<SableRafalesUniformes>.stride, index: 12)
        e.setFragmentBytes(&u, length: MemoryLayout<SableRafalesUniformes>.stride, index: 12)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 12, instanceCount: capacite)
        e.popDebugGroup()
        passesDessin += 1
    }

    /// Grains en l'air (tests, banc d'essai) : (position, vitesse).
    func enLAir() -> [(SIMD3<Float>, SIMD3<Float>)] {
        guard capacite > 0 else { return [] }
        let p = grains.contents().bindMemory(to: SIMD4<Float>.self, capacity: capacite * 2)
        var o: [(SIMD3<Float>, SIMD3<Float>)] = []
        for i in 0..<capacite where p[i * 2 + 1].w > 0 && p[i * 2].w < p[i * 2 + 1].w {
            o.append((SIMD3(p[i * 2].x, p[i * 2].y, p[i * 2].z), SIMD3(p[i * 2 + 1].x, p[i * 2 + 1].y, p[i * 2 + 1].z)))
        }
        return o
    }
}
