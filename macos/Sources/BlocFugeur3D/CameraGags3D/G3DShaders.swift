// G3DShaders.swift — source Metal des gags 3D, compilée À L'EXÉCUTION (device.makeLibrary(source:)),
// car l'outil `metal` en ligne de commande est absent sur ce Mac. Copie lisible : shaders/CameraGags3D.metal
// (extraite entre les marqueurs par _tools/02_build.command). Préfixe g3d / G3D sur tous les noms.

enum G3DShaderSource {
    static let metal = #"""
// G3D_METAL_BEGIN
// G3D_V2 : réfraction complète (normales + IOR + dispersion), soft particles (profondeur de vue en tuile, color(1)).
// G3D_V3 : profondeur de la scène de l'app (depth2d, lecture seule) : réfraction dépendante de la profondeur
//          (objets proches de la vitre non décalés) et soft particles près de la géométrie de la scène.
#include <metal_stdlib>
using namespace metal;

struct G3DU {
    float4x4 proj;
    float4 lightDir;    // xyz : vers la lumière (espace caméra), w : intensité
    float4 lightColor;
    float4 ambSky;
    float4 ambGround;
    float4 flash;       // rgb·intensité (éclair de ParticulesGilligan), w : intensité
    float4 lava;        // rgb·intensité (lueur de lave)
    float4 lavaDir;     // xyz : vers la lave (espace caméra)
    float4 misc;        // temps, aspect, largeur px, hauteur px
    float4 misc2;       // profondeur NDC de la vitre, scène fournie (0/1), force de réfraction, flash plein écran
    float4 misc3;       // 0, IOR de la vitre, dispersion (écart d'IOR R/B), échelle des normales des craques
    float4 misc4;       // soft particles : portée relative, actif (0/1), 0, 0
    float4 misc5;       // v3 : profondeur de scène fournie (0/1), A, B (D = B / (d + A), unités scène), mètres par unité
    float4 misc6;       // v3 : portée relative du fondu « scène », 0, réfraction selon la profondeur (0/1), profondeur de la vitre (m)
};

// v3 : profondeur de VUE (m, espace des gags) de la scène de l'app au point uv (0..1), d'après sa texture de profondeur
// (depth32Float, projection perspective Metal standard [0, 1], non inversée).
static inline float g3dSceneZ(depth2d<float> dt, float2 uv, constant G3DU& u) {
    uint2 sz = uint2(dt.get_width(), dt.get_height());
    uint2 px = min(uint2(clamp(uv, 0.0, 1.0) * float2(sz)), sz - 1);
    float d = dt.read(px);
    return u.misc5.w * u.misc5.z / min(d + u.misc5.y, -1e-12);
}

struct G3DInst {
    float4x4 model;
    float4x4 normalM;
    float4 tint;
    float4 params;      // émissif, amplitude battement, phase battement, 0
};

struct G3DLitOut {
    float4 pos [[position]];
    float3 cpos;
    float3 n;
    float2 uv;
    float4 col;
    float gloss;
    float emis;
};

vertex G3DLitOut g3dLitVS(uint vid [[vertex_id]], uint iid [[instance_id]],
                          const device float* V [[buffer(0)]],
                          const device G3DInst* I [[buffer(1)]],
                          constant G3DU& u [[buffer(2)]]) {
    const device float* v = V + vid * 12;
    float3 p = float3(v[0], v[1], v[2]);
    float3 n = float3(v[3], v[4], v[5]);
    G3DInst inst = I[iid];
    if (inst.params.y > 0.0) {
        // battement de plume : flexion le long de x (plus fort au bout), petite torsion.
        float k = clamp((p.x + 1.0) / 2.15, 0.0, 1.0);
        float w = sin(inst.params.z + p.x * 2.2);
        p.z += inst.params.y * w * k * k;
        p.y += inst.params.y * 0.25 * cos(inst.params.z * 0.7 + p.x) * k * p.y;
        n = normalize(n + float3(-inst.params.y * 2.2 * cos(inst.params.z + p.x * 2.2) * k * k, 0.0, 0.0));
    }
    float4 wp = inst.model * float4(p, 1.0);
    G3DLitOut o;
    o.pos = u.proj * wp;
    o.cpos = wp.xyz;
    o.n = normalize((inst.normalM * float4(n, 0.0)).xyz);
    o.uv = float2(v[6], v[7]);
    o.col = float4(float3(v[8], v[9], v[10]) * inst.tint.rgb, inst.tint.a);
    o.gloss = v[11];
    o.emis = inst.params.x;
    return o;
}

struct G3DLitFrag { float4 c [[color(0)]]; float z [[color(1)]]; };    // color(1) : profondeur de vue (soft particles)

fragment G3DLitFrag g3dLitFS(G3DLitOut in [[stage_in]], constant G3DU& u [[buffer(2)]]) {
    float3 V = normalize(-in.cpos);
    float3 N = normalize(in.n);
    if (dot(N, V) < 0.0) N = -N;                       // maillages ouverts / miroirs : éclairage double face
    float3 L = normalize(u.lightDir.xyz);
    float3 H = normalize(L + V);
    float wrap = max(0.0, (dot(N, L) + 0.3) / 1.3);
    float3 amb = mix(u.ambGround.rgb, u.ambSky.rgb, N.y * 0.5 + 0.5);
    float sp = pow(max(dot(N, H), 0.0), 12.0 + in.gloss * 90.0) * in.gloss * 0.7;
    float rim = pow(1.0 - max(dot(N, V), 0.0), 3.0) * 0.22;
    float3 base = in.col.rgb;
    float3 c = base * (amb + u.lightColor.rgb * u.lightDir.w * wrap);
    c += u.lightColor.rgb * u.lightDir.w * sp;
    c += rim * u.ambSky.rgb;
    c += base * u.flash.rgb * (0.35 + 0.65 * max(dot(N, V), 0.0));
    c += base * u.lava.rgb * max(0.0, dot(N, normalize(u.lavaDir.xyz + float3(0.0, 0.0, 1e-4))));
    c += base * in.emis * 1.6;
    c = c / (1.0 + max(0.0, max(c.r, max(c.g, c.b)) - 1.0) * 0.5);   // compression douce des hautes lumières
    G3DLitFrag o;
    o.c = float4(c * in.col.a, in.col.a);             // alpha prémultiplié
    o.z = -in.cpos.z;
    return o;
}

// ── Sprites texturés (atlas 4×4 CC0) ──────────────────────────────────────────
struct G3DSpriteInst { float4 center; float4 ext; float4 color; };    // center.w = rotation ; ext.xy = demi-taille ; ext.z = case ; ext.w = additif
struct G3DSpriteOut { float4 pos [[position]]; float2 uv; float4 col; float additive; float vz; };

vertex G3DSpriteOut g3dSpriteVS(uint vid [[vertex_id]], uint iid [[instance_id]],
                                const device G3DSpriteInst* S [[buffer(1)]], constant G3DU& u [[buffer(2)]]) {
    const float2 corners[6] = { float2(-1,-1), float2(1,-1), float2(1,1), float2(-1,-1), float2(1,1), float2(-1,1) };
    G3DSpriteInst s = S[iid];
    float2 c = corners[vid];
    float cr = cos(s.center.w), sr = sin(s.center.w);
    float2 q = float2(c.x * s.ext.x, c.y * s.ext.y);
    q = float2(q.x * cr - q.y * sr, q.x * sr + q.y * cr);
    float3 p = s.center.xyz + float3(q, 0.0);
    G3DSpriteOut o;
    o.pos = u.proj * float4(p, 1.0);
    int cell = int(s.ext.z + 0.5);
    float2 cuv = c * 0.5 + 0.5;
    cuv.y = 1.0 - cuv.y;
    o.uv = (float2(cell % 4, cell / 4) + 0.02 + cuv * 0.96) / 4.0;
    o.col = s.color;
    o.additive = s.ext.w;
    o.vz = -p.z;
    return o;
}

fragment float4 g3dSpriteFS(G3DSpriteOut in [[stage_in]], float sceneZ [[color(1)]], texture2d<float> atlas [[texture(0)]],
                            depth2d<float> appDepth [[texture(2)]], constant G3DU& u [[buffer(2)]]) {
    constexpr sampler smp(filter::linear, address::clamp_to_edge);
    float a = atlas.sample(smp, in.uv).a * in.col.a;
    // soft particles : fondu quand le sprite approche d'un objet opaque des gags (profondeur lue en mémoire de tuile)
    if (u.misc4.y > 0.5) {
        float range = max(1e-4, u.misc4.x * in.vz);
        a *= smoothstep(0.0, 1.0, clamp((sceneZ - in.vz) / range, 0.0, 1.0));
        // v3 : même fondu près de l'île et de la géométrie de la scène de l'app (profondeur lue, pas écrite)
        if (u.misc5.x > 0.5) {
            float2 suv = in.pos.xy / float2(u.misc.z, u.misc.w);
            float az = g3dSceneZ(appDepth, suv, u);
            float rs = max(1e-4, u.misc6.x * in.vz);
            a *= smoothstep(0.0, 1.0, clamp((az - in.vz) / rs, 0.0, 1.0));
        }
    }
    float3 c = in.col.rgb;
    if (in.additive < 0.5) {
        // bouffée de sable : éclairée par le soleil / l'ambiance
        c *= (u.ambSky.rgb + u.lightColor.rgb * u.lightDir.w * 0.7) + u.flash.rgb;
        return float4(c * a, a);
    }
    return float4(c * a, 0.0);                       // additif
}

// ── Vitre de l'objectif : craques (décalque à normales), réfraction, taches, mousse, reflet ──
struct G3DGlassU { float4 a; int4 counts; float4 impact; };          // a : aspect, craque, reflet, réfraction
struct G3DFullOut { float4 pos [[position]]; float2 uv; };

vertex G3DFullOut g3dGlassVS(uint vid [[vertex_id]], constant G3DU& u [[buffer(2)]]) {
    const float2 P[3] = { float2(-1, -1), float2(3, -1), float2(-1, 3) };
    G3DFullOut o;
    o.pos = float4(P[vid], u.misc2.x, 1.0);
    o.uv = float2(P[vid].x * 0.5 + 0.5, 0.5 - P[vid].y * 0.5);
    return o;
}

fragment float4 g3dGlassFS(G3DFullOut in [[stage_in]], float4 dst [[color(0)]], constant G3DU& u [[buffer(2)]], constant G3DGlassU& g [[buffer(3)]],
                           const device float4* D [[buffer(4)]],
                           texture2d<float> atlas [[texture(0)]], texture2d<float> scene [[texture(1)]],
                           depth2d<float> appDepth [[texture(2)]], texture2d<float> gagZ [[texture(3)]]) {
    constexpr sampler smp(filter::linear, address::clamp_to_edge);
    float aspect = g.a.x;
    float2 uv = in.pos.xy / float2(u.misc.z, u.misc.w);
    float2 p = float2(uv.x * aspect, uv.y);
    int nSeg = g.counts.x, nSm = g.counts.y, nW = g.counts.z;
    const int segStride = g.counts.x;              // les taches et la mousse suivent TOUS les segments dans D[]
    float line = 0.0, halo = 0.0, near = 0.0;
    float2 offs = float2(0.0);
    // v2 (perf) : hors du disque englobant des craques (impact.w, marge 12 × largeur), toutes les contributions
    // des segments sont < 1e-10 : on saute la boucle (la vitre couvre tout l'écran, les craques une petite zone).
    if (length(p - g.impact.xy) > g.impact.w) nSeg = 0;
    for (int i = 0; i < nSeg; i++) {
        float4 s = D[i * 2];
        float4 sp = D[i * 2 + 1];
        float2 a = s.xy, b = s.zw;
        float2 pa = p - a, ba = b - a;
        float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-9), 0.0, 1.0);
        float2 q = pa - ba * h;
        float d = length(q);
        float w = sp.x;
        line = max(line, sp.y * (1.0 - smoothstep(w * 0.3, w * 0.85, d)));
        halo = max(halo, sp.y * (1.0 - smoothstep(w * 0.9, w * 2.4, d)));
        float gss = exp(-(d * d) / (w * w * 4.0));
        offs += (d > 1e-6 ? q / d : float2(0.0)) * gss * w * sp.y;
        near = max(near, gss * sp.y);
    }
    // micro-rayures autour de l'impact (texture CC0 « scratch »), proportionnelles à la craque
    float crack = g.a.y;
    if (crack > 0.001) {
        float2 l = (p - g.impact.xy) / (0.16 * crack + 1e-4);
        if (abs(l.x) < 1.0 && abs(l.y) < 1.0) {
            float2 tuv = (float2(2.0, 0.0) + 0.02 + (l * 0.5 + 0.5) * 0.96) / 4.0;
            float sc = atlas.sample(smp, tuv).a * (1.0 - smoothstep(0.6, 1.0, length(l)));
            line = max(line, sc * 0.55 * crack);
        }
    }
    float3 N = normalize(float3(-offs * 260.0, 1.0));
    float3 L = normalize(u.lightDir.xyz);
    float3 H = normalize(L + float3(0.0, 0.0, 1.0));
    float spec = pow(max(dot(N, H), 0.0), 40.0) * 1.2;

    float3 col = float3(0.0);
    float alpha = 0.0;
    // réfraction : l'image de la scène est déplacée le long des craques
    // seulement le long des craques (quelques pixels) : ailleurs on voit les objets 3D derrière la vitre
    if (u.misc2.y > 1.5) {
        // v2 — VRAIE réfraction. `scene` = copie de la cible APRÈS la scène ET les objets des gags (tout ce qui est
        // derrière la vitre) : plus besoin du test « framebuffer fetch » de la v1. Deux interfaces : face intérieure
        // plane (air → verre), face extérieure déformée par les craques, la cuvette d'impact, les taches et le film
        // de savon (verre → air), loi de Snell (refract) avec un IOR par canal (dispersion), Fresnel de Schlick.
        // Approximation : ce qu'on voit à travers est supposé loin (direction réfractée → coordonnée écran).
        float2 nt = -offs * u.misc3.w;
        float2 dI = p - g.impact.xy;
        float rI = length(dI);
        if (crack > 0.001 && rI > 1e-5) nt += (dI / rI) * crack * 0.05 * exp(-rI / 0.06);
        for (int i = 0; i < nSm; i++) {
            float4 s = D[segStride * 2 + i * 2];
            float4 sp = D[segStride * 2 + i * 2 + 1];
            float2 l = (p - s.xy) / s.zw;
            float l2 = dot(l, l);
            if (l2 < 1.0) nt += l * sp.x * 0.05 * (1.0 - l2);
        }
        for (int i = 0; i < nW; i++) {
            float4 b = D[segStride * 2 + nSm * 2 + i * 2];
            float4 bp = D[segStride * 2 + nSm * 2 + i * 2 + 1];
            if (p.x >= b.x && p.x <= b.z && p.y >= b.y && p.y <= b.w)
                nt += float2(sin(p.y * 95.0 + p.x * 21.0), cos(p.x * 73.0 - p.y * 31.0)) * bp.x * 0.07;
        }
        float tilt = length(nt);
        if (tilt > 2e-4) {
            float th = 1.0 / u.proj[1][1];
            float ar = u.misc.y;
            float2 ndc = float2(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0);
            float3 I = normalize(float3(ndc.x * th * ar, ndc.y * th, -1.0));
            float3 Nn = normalize(float3(nt.x, -nt.y, 1.0));            // lentille : y vers le bas → caméra : y vers le haut
            float3 n0 = float3(0.0, 0.0, 1.0);
            float3 rgb = float3(0.0);
            float2 far3[3];
            for (int c = 0; c < 3; c++) {
                float ior = u.misc3.y + (float(c) - 1.0) * u.misc3.z;   // n(R) < n(G) < n(B)
                float3 T1 = refract(I, n0, 1.0 / ior);
                float3 T2 = refract(T1, Nn, ior);
                if (dot(T2, T2) < 1e-8) T2 = reflect(T1, Nn);           // réflexion totale interne
                float2 q = T2.xy / max(1e-4, -T2.z);
                far3[c] = float2(q.x / (th * ar) * 0.5 + 0.5, 0.5 - q.y / th * 0.5);
            }
            float k = 1.0;
            if (u.misc6.z > 0.5) {
                // v3 — réfraction selon la profondeur. Un point à la distance Z derrière une vitre (à g = misc6.w) est vu
                // décalé de k = 1 − g/Z fois le décalage « lointain » (k → 0 contre la vitre, → 1 à l'infini).
                // Z = min(profondeur des objets des gags, profondeur de la scène de l'app), au pixel ET à l'échantillon
                // réfracté (1re estimation) : on garde le plus petit k (masque) → un objet proche n'est ni décalé ni
                // « tiré » dans l'image réfractée d'un fond lointain voisin (rejet de l'échantillon).
                float g = u.misc6.w;
                float zp = min(gagZ.read(uint2(in.pos.xy)).r, g3dSceneZ(appDepth, uv, u));
                float kp = clamp(1.0 - g / max(zp, g), 0.0, 1.0);
                float2 s1 = mix(uv, far3[1], kp);
                uint2 gz = uint2(gagZ.get_width(), gagZ.get_height());
                uint2 p1 = min(uint2(clamp(s1, 0.0, 1.0) * float2(gz)), gz - 1);
                float zs = min(gagZ.read(p1).r, g3dSceneZ(appDepth, s1, u));
                float ks = clamp(1.0 - g / max(zs, g), 0.0, 1.0);
                k = min(kp, ks);
            }
            for (int c = 0; c < 3; c++) {
                float2 suv = k < 1.0 ? mix(uv, far3[c], k) : far3[c];
                rgb[c] = scene.sample(smp, suv)[c];
            }
            float cosT = clamp(dot(-I, Nn), 0.0, 1.0);
            float f0 = pow((u.misc3.y - 1.0) / (u.misc3.y + 1.0), 2.0);
            float F = f0 + (1.0 - f0) * pow(1.0 - cosT, 5.0);
            float3 refl = u.ambSky.rgb * 1.4 + u.lightColor.rgb * u.lightDir.w
                        * pow(max(dot(reflect(I, Nn), normalize(u.lightDir.xyz)), 0.0), 60.0);
            float m = smoothstep(2e-4, 0.006, tilt);
            col = mix(rgb, refl, clamp(F * 1.5, 0.0, 0.5)) * m;
            alpha = m;
        }
    } else {
        float refrMask = clamp(near * 1.1, 0.0, 1.0) * (1.0 - line * 0.5);
        if (u.misc2.y > 0.5 && refrMask > 0.001) {
            // lecture du pixel courant (framebuffer fetch, GPU Apple) : si un objet des gags le couvre déjà,
            // l'image de la scène n'est plus ce qu'on voit derrière la vitre → pas de réfraction de la scène ici.
            float3 here = scene.sample(smp, uv).rgb;
            refrMask *= 1.0 - smoothstep(0.03, 0.10, length(dst.rgb - here));
        }
        if (u.misc2.y > 0.5 && refrMask > 0.001) {
            float2 duv = offs * g.a.w * float2(1.0 / aspect, 1.0);
            float3 sc = scene.sample(smp, uv + duv * 1.0).rgb;
            float3 sc2 = scene.sample(smp, uv + duv * 1.25).rgb;           // légère dispersion
            col = float3(sc.r, mix(sc.g, sc2.g, 0.5), sc2.b) * refrMask * 0.97;
            alpha = refrMask;
        }
    }
    // taches (texture CC0 « dirt »), éclairées
    float3 lightAmt = u.ambSky.rgb + u.lightColor.rgb * u.lightDir.w * 0.6 + u.flash.rgb;
    for (int i = 0; i < nSm; i++) {
        float4 s = D[segStride * 2 + i * 2];
        float4 sp = D[segStride * 2 + i * 2 + 1];
        float2 l = (p - s.xy) / s.zw;
        if (dot(l, l) < 1.6) {
            float rr = sp.z * 1.7;
            float2 lr = float2(l.x * cos(rr) - l.y * sin(rr), l.x * sin(rr) + l.y * cos(rr)) / 1.25;
            int cell = int(sp.y + 0.5);
            float2 tuv = (float2(cell % 4, cell / 4) + 0.02 + clamp(lr * 0.5 + 0.5, 0.0, 1.0) * 0.96) / 4.0;
            float da = atlas.sample(smp, tuv).a * sp.x * 2.2 * (1.0 - smoothstep(0.7, 1.25, length(l)));
            da = clamp(da, 0.0, 0.85);
            float3 dc = float3(0.48, 0.45, 0.40) * lightAmt;
            col = dc * da + col * (1.0 - da);
            alpha = da + alpha * (1.0 - da);
        }
    }
    // mousse savonneuse derrière la raclette
    for (int i = 0; i < nW; i++) {
        float4 b = D[segStride * 2 + nSm * 2 + i * 2];
        float4 bp = D[segStride * 2 + nSm * 2 + i * 2 + 1];
        if (p.x >= b.x && p.x <= b.z && p.y >= b.y && p.y <= b.w) {
            float2 tuv = (float2(3.0, 2.0) + 0.02 + fract(p * float2(3.0, 3.0)) * 0.96) / 4.0;
            float wa = bp.x * (0.6 + 0.8 * atlas.sample(smp, tuv).a);
            float3 wc = float3(0.7, 0.85, 1.0) * lightAmt;
            col = wc * wa + col * (1.0 - wa);
            alpha = wa + alpha * (1.0 - wa);
        }
    }
    // craques : liseré sombre + arête vive éclairée (spéculaire selon la normale du décalque)
    float ha = halo * 0.35 * (1.0 - line);
    col = float3(0.1, 0.12, 0.15) * ha + col * (1.0 - ha);
    alpha = ha + alpha * (1.0 - ha);
    float la = line * 0.9;
    float3 lc = float3(0.92, 0.96, 1.0) * (0.55 + 0.45 * lightAmt) + u.lightColor.rgb * spec * u.lightDir.w;
    col = lc * la + col * (1.0 - la);
    alpha = la + alpha * (1.0 - la);
    // reflet « ding »
    if (g.a.z >= 0.0) {
        float x = mix(-0.3, aspect + 0.3, g.a.z);
        float left = x - 0.05 - 0.2 * p.y, right = x + 0.05 - 0.2 * p.y;
        float inside = smoothstep(left - 0.01, left + 0.01, p.x) * (1.0 - smoothstep(right - 0.01, right + 0.01, p.x));
        float ga = 0.3 * sin(3.14159265 * g.a.z) * inside;
        col = float3(1.0) * ga + col * (1.0 - ga);
        alpha = ga + alpha * (1.0 - ga);
    }
    return float4(col, alpha);
}

// ── Plein écran : flash blanc du bonk, fondu au noir ──────────────────────────
vertex G3DFullOut g3dFullVS(uint vid [[vertex_id]]) {
    const float2 P[3] = { float2(-1, -1), float2(3, -1), float2(-1, 3) };
    G3DFullOut o;
    o.pos = float4(P[vid], 0.0, 1.0);
    o.uv = float2(P[vid].x * 0.5 + 0.5, 0.5 - P[vid].y * 0.5);
    return o;
}
fragment float4 g3dFullFS(G3DFullOut in [[stage_in]], constant float4& c [[buffer(0)]]) {
    return float4(c.rgb * c.a, c.a);
}

// ── Décor de prévisualisation (remplace la scène de l'app dans les aperçus hors écran) ──
static inline float4 g3dBackColor(G3DFullOut in, constant G3DU& u) {
    float aspect = u.misc.y;
    float th = 1.0 / u.proj[1][1];
    float3 r = normalize(float3((in.uv.x * 2.0 - 1.0) * th * aspect, (1.0 - in.uv.y * 2.0) * th - 0.06, -1.0));
    float3 L = normalize(u.lightDir.xyz);
    float3 c;
    float phi = atan2(r.x, -r.z);
    float isl = 0.07 * max(0.0, 1.0 - pow(phi / 0.32, 2.0)) + 0.012 * sin(phi * 40.0) * step(abs(phi), 0.3);
    float palm = step(abs(phi - 0.1), 0.006) * step(r.y, 0.15) + step(length(float2(phi - 0.1, r.y - 0.15)), 0.035);
    if (r.y > 0.0) {
        c = mix(float3(0.62, 0.8, 0.95), float3(0.2, 0.45, 0.85), pow(r.y, 0.6));
        float sd = max(dot(r, L), 0.0);
        c += float3(1.0, 0.9, 0.7) * (pow(sd, 400.0) * 4.0 + pow(sd, 12.0) * 0.25);
        if (r.y < isl) c = mix(float3(0.16, 0.42, 0.18), float3(0.85, 0.78, 0.55), step(r.y, 0.008));
        if (palm > 0.5 && r.y > 0.0) c = float3(0.12, 0.3, 0.1);
    } else {
        float f = pow(1.0 + r.y, 6.0);
        c = mix(float3(0.02, 0.22, 0.35), float3(0.35, 0.6, 0.75), f);
        float3 rr = reflect(r, float3(0.0, 1.0, 0.0));
        c += float3(1.0, 0.9, 0.7) * pow(max(dot(rr, L), 0.0), 60.0) * 0.8 * (0.6 + 0.4 * sin(r.x * 300.0 + r.y * 900.0));
    }
    c *= u.lightColor.rgb * 0.5 + 0.5;
    return float4(c, 1.0);
}
fragment float4 g3dBackFS(G3DFullOut in [[stage_in]], constant G3DU& u [[buffer(2)]]) { return g3dBackColor(in, u); }
// v3 — décor d'aperçu AVEC profondeur (remplace la passe scène de l'app dans les tests et le banc) : mer, ciel,
// et deux accessoires optionnels pour éprouver la profondeur : un rocher rayé (sphère) et un mur quadrillé.
struct G3DBackDepthU { float4 sphere; float4 wall; float4 sky; };   // sphère : centre caméra (m) + rayon ; mur : z (m) ; sky : near, far, hauteur caméra, 0
struct G3DBackDepthOut { float4 c [[color(0)]]; float depth [[depth(any)]]; };
fragment G3DBackDepthOut g3dBackDepthFS(G3DFullOut in [[stage_in]], constant G3DU& u [[buffer(2)]], constant G3DBackDepthU& b [[buffer(5)]]) {
    G3DBackDepthOut o;
    o.c = g3dBackColor(in, u);
    float aspect = u.misc.y;
    float th = 1.0 / u.proj[1][1];
    float3 rr = normalize(float3((in.uv.x * 2.0 - 1.0) * th * aspect, (1.0 - in.uv.y * 2.0) * th, -1.0));
    float3 rt = normalize(float3(rr.x, rr.y - 0.06, rr.z));
    float nearZ = b.sky.x, farZ = b.sky.y;
    float z = farZ;
    if (rt.y < 0.0) z = min(farZ, b.sky.z / -rt.y * -rt.z);
    float3 L = normalize(u.lightDir.xyz);
    if (b.wall.x > 0.0 && b.wall.x < z) {
        z = b.wall.x;
        float3 hp = rr * (z / -rr.z);
        float ch = fmod(floor(hp.x * 40.0) + floor(hp.y * 40.0), 2.0);
        o.c = float4(mix(float3(0.85, 0.3, 0.2), float3(0.95, 0.9, 0.8), abs(ch)), 1.0);
    }
    if (b.sphere.w > 0.0) {
        float3 c = b.sphere.xyz;
        float bq = dot(rr, c), cq = dot(c, c) - b.sphere.w * b.sphere.w;
        float disc = bq * bq - cq;
        if (disc > 0.0) {
            float t = bq - sqrt(disc);
            float zt = t * -rr.z;
            if (t > 0.0 && zt < z) {
                z = zt;
                float3 hp = rr * t, n = normalize(hp - c);
                float stripes = step(0.5, fract((hp.x + hp.y) * 30.0));
                float3 base = mix(float3(0.35, 0.3, 0.26), float3(0.9, 0.85, 0.2), stripes);
                o.c = float4(base * (0.35 + 0.75 * max(dot(n, L), 0.0)), 1.0);
            }
        }
    }
    z = max(z, nearZ);
    float A = farZ / (nearZ - farZ), B = farZ * nearZ / (nearZ - farZ);
    o.depth = z >= farZ ? 1.0 : clamp(-A + B / z, 0.0, 1.0);
    return o;
}
// G3D_METAL_END
"""#
}
