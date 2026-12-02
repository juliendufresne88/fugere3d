// EnglFXShaders.swift — source Metal compilée à l'exécution (l'outil `metal` est absent du Mac,
// même approche que GlobeShaders.swift). Copie lisible : shaders/ParticulesShaders.metal (générée).
// Mélange unique prémultiplié (src = one, dst = 1 − srcAlpha) : une particule « alpha » sort
// (rgb·a, a), une particule additive sort (rgb·a, 0). Pas de tri : voir README (« transparence »).

let englMetalSource = #"""
// PARTICULES_METAL_BEGIN
#include <metal_stdlib>
using namespace metal;

struct EFrame {
    float4x4 viewProj;
    float4x4 invViewProj;
    float4 camPos;    // xyz, w = temps (s)
    float4 camRight;  // xyz, w = dt
    float4 camUp;     // xyz, w = flash éclair 0..1
    float4 camFwd;    // xyz, w = 1 si profondeur de scène disponible
    float4 wind;      // xyz m/s, w = distance de fondu doux
    float4 island;    // x = centre.x, y = centre.z, z = rayon, w = hauteur
    float4 volcano;   // x, y = centre xz, z = rayon, w = hauteur
    float4 world;     // x = niveau d'eau, y = enfoncement, z = rayon du cratère, w = lueur de lave 0..1
    float4 viewport;  // largeur, hauteur, 1/largeur, 1/hauteur
    float4 shimmer;   // xyz = cratère, w = force du miroitement
    float4 counts;    // x = nb fissures, y = taille du miroitement (m), z = fond de mer, w = inutilisé
};
struct ELayer {
    float4 origin;    // inutilisé côté GPU (l'origine vient de ESpawn)
    float4 dirSpread; // xyz direction, w = ouverture 0..1
    float4 speed;     // x min, y max, z vitesse radiale, w traînée (1/s)
    float4 life;      // x min, y max (s), z taille min, w taille max (m)
    float4 shape;     // x croissance (taille fin / début), y rotation max (rad/s), z turbulence, w facteur vent
    float4 color0;    // rgb, opacité au début
    float4 color1;    // rgb, opacité à la fin
    float4 misc;      // x additif 0..1, y émissif, z collision (0 aucune, 1 sol+eau, 2 gouttes, 3 à plat sur l'eau), w restitution
    float4 misc2;     // x gravité (×9.81), y mode d'émission, z étirement vitesse, w fondu d'entrée (fraction de vie)
    uint4  cells;     // x première case, y nb cases, z orientation (0 face caméra, 1 à plat, 2 selon vitesse), w id couche
};
struct EPart  { float4 posAge; float4 velLife; float4 sizeRot; uint4 info; };   // info : couche, case, graine, 0
struct ESpawn { uint4 a; float4 origin; };                                        // a : case mémoire, couche, graine ; origin : xyz + rayon
struct ECrack { float4 a; float4 b; };  // a : centre x, z, rayon max, début ; b : durée de croissance, graine, début du fondu, intensité
struct ESeg   { float4 a; float4 b; };  // a : point A + largeur ; b : point B + intensité

static inline uint englHash(uint x) { x ^= x >> 16; x *= 0x7feb352du; x ^= x >> 15; x *= 0x846ca68bu; x ^= x >> 16; return x; }
static inline float englRand(thread uint& s) { s = englHash(s + 0x9E3779B9u); return float(s >> 8) * (1.0 / 16777216.0); }

static float englSurface(float2 xz, constant EFrame& f) {
    float r = length(xz - f.island.xy) / f.island.z;
    float h = (r < 1.0) ? f.island.w * (1.0 - r * r) : -f.island.w * 2.0 * (r - 1.0);
    float rv = length(xz - f.volcano.xy) / f.volcano.z;
    float cr = f.world.z / f.volcano.z;
    float cone;
    if (rv > cr) cone = f.volcano.w * max(0.0, 1.0 - rv);
    else { float q = rv / cr; cone = f.volcano.w * (1.0 - cr) - f.volcano.w * 0.12 * (1.0 - q * q); }
    return max(h + cone, f.counts.z) - f.world.y;
}

static float3 englTurb(float3 p, float t, float seed) {
    return float3(sin(p.y * 0.31 + t * 0.9 + seed * 6.2) + 0.5 * sin(p.z * 0.73 - t * 1.3),
                  0.6 * sin(p.x * 0.27 + t * 0.7 + seed * 3.1) + 0.3 * sin(p.z * 0.5 + t),
                  sin(p.x * 0.29 - t * 0.8 + seed * 4.7) + 0.5 * sin(p.y * 0.61 + t * 1.1));
}

// Profondeur de vue (le long de l'axe caméra) de la scène hôte au pixel `pix`.
static float englSceneZ(float2 pix, depth2d<float> dep, constant EFrame& f) {
    uint2 ip = uint2(clamp(pix, float2(0.0), float2(dep.get_width() - 1, dep.get_height() - 1)));
    float d = dep.read(ip);
    float2 ndc = float2(pix.x * f.viewport.z * 2.0 - 1.0, 1.0 - pix.y * f.viewport.w * 2.0);
    float4 w = f.invViewProj * float4(ndc, d, 1.0);
    w /= w.w;
    return dot(w.xyz - f.camPos.xyz, f.camFwd.xyz);
}

// ---------------------------------------------------------------- calcul : émission + mise à jour
kernel void englSpawn(device EPart* parts [[buffer(0)]], constant ELayer* layers [[buffer(1)]],
                      constant ESpawn* items [[buffer(2)]], constant EFrame& f [[buffer(3)]],
                      constant uint& count [[buffer(4)]], uint id [[thread_position_in_grid]]) {
    if (id >= count) return;
    ESpawn it = items[id];
    uint s = it.a.z;
    ELayer L = layers[it.a.y];
    float3 o = it.origin.xyz; float R = it.origin.w;
    int mode = int(L.misc2.y);
    float a = englRand(s) * 6.2831853;
    float rr = sqrt(englRand(s)) * R;
    float3 radial = float3(cos(a), 0.0, sin(a));
    float3 p;
    if (mode == 0) {            // disque posé sur la surface de l'île
        p = float3(o.x + radial.x * rr, 0.0, o.z + radial.z * rr);
        p.y = max(englSurface(p.xz, f), f.world.x) + 0.3;
    } else if (mode == 2) {     // anneau sur la ligne d'eau (rayon R autour de o)
        float j = (englRand(s) - 0.5) * 2.0;
        p = float3(o.x + radial.x * (R + j), f.world.x + 0.05, o.z + radial.z * (R + j));
    } else if (mode == 3) {     // volume au-dessus de o
        p = float3(o.x + radial.x * rr, o.y + englRand(s) * max(R, 1.0) * 0.5, o.z + radial.z * rr);
    } else {                    // 1 : petit volume autour du point o
        p = o + float3(radial.x * rr, (englRand(s) - 0.5) * R * 0.4, radial.z * rr);
    }
    float3 dir = normalize(L.dirSpread.xyz);
    float3 rnd = float3(englRand(s), englRand(s), englRand(s)) * 2.0 - 1.0;
    float3 vdir = normalize(dir + rnd * L.dirSpread.w * 1.5 + 1e-5);
    float spd = mix(L.speed.x, L.speed.y, englRand(s));
    float3 v = vdir * spd + radial * L.speed.z * (0.4 + 0.8 * englRand(s));
    float life = mix(L.life.x, L.life.y, englRand(s));
    float size = mix(L.life.z, L.life.w, englRand(s));
    float rot = englRand(s) * 6.2831853;
    float rotv = (englRand(s) - 0.5) * 2.0 * L.shape.y;
    uint cell = L.cells.x + min(uint(englRand(s) * float(L.cells.y)), L.cells.y - 1u);
    EPart P;
    P.posAge = float4(p, 0.0);
    P.velLife = float4(v, life);
    P.sizeRot = float4(size, englRand(s), rot, rotv);
    P.info = uint4(it.a.y, cell, it.a.z, 0u);
    parts[it.a.x] = P;
}

kernel void englUpdate(device EPart* parts [[buffer(0)]], constant ELayer* layers [[buffer(1)]],
                       constant EFrame& f [[buffer(3)]], constant uint& total [[buffer(4)]],
                       uint id [[thread_position_in_grid]]) {
    if (id >= total) return;
    EPart P = parts[id];
    if (P.velLife.w <= 0.0) return;
    float dt = f.camRight.w;
    ELayer L = layers[P.info.x];
    float age = P.posAge.w + dt;
    if (age >= P.velLife.w) { P.velLife.w = 0.0; P.posAge.w = age; parts[id] = P; return; }
    float3 p = P.posAge.xyz, v = P.velLife.xyz;
    v.y -= 9.81 * L.misc2.x * dt;
    float3 wv = f.wind.xyz * L.shape.w;
    float k = exp(-L.speed.w * dt);
    v = wv + (v - wv) * k;
    v += englTurb(p, f.camPos.w, P.sizeRot.y) * L.shape.z * dt;
    p += v * dt;
    int col = int(L.misc.z);
    float wl = f.world.x;
    if (col == 1 || col == 2) {
        float gh = englSurface(p.xz, f);
        if (gh > wl && p.y < gh) {
            p.y = gh;
            if (col == 2) { P.velLife.w = 0.0; }                 // goutte qui touche la roche : disparaît
            if (v.y < 0.0) v.y = -v.y * L.misc.w;
            v.xz *= 0.7;
            P.sizeRot.w *= 0.8;
        }
        if (p.y < wl && v.y < 0.0) P.velLife.w = 0.0;          // tombe dans l'eau : disparaît
    } else if (col == 3) {
        float gh = englSurface(p.xz, f);
        p.y = max(wl, gh) + 0.06;
        v.y = 0.0;
    }
    P.posAge = float4(p, age);
    P.velLife.xyz = v;
    P.sizeRot.z += P.sizeRot.w * dt;
    parts[id] = P;
}

// ---------------------------------------------------------------- rendu des particules
struct EVOut {
    float4 pos [[position]];
    float2 uv;
    float4 col;
    float add;
    float viewZ;
    float softK;
};

constant float2 englCorners[6] = { float2(-1, -1), float2(1, -1), float2(1, 1), float2(-1, -1), float2(1, 1), float2(-1, 1) };

vertex EVOut englPartVS(uint vid [[vertex_id]], uint iid [[instance_id]],
                        const device EPart* parts [[buffer(0)]], constant ELayer* layers [[buffer(1)]],
                        constant EFrame& f [[buffer(2)]], constant uint& base [[buffer(3)]]) {
    EVOut o;
    EPart P = parts[base + iid];
    if (P.velLife.w <= 0.0) { o.pos = float4(0.0, 0.0, -2.0, 1.0); o.uv = 0; o.col = 0; o.add = 0; o.viewZ = 0; o.softK = 0; return o; }
    ELayer L = layers[P.info.x];
    float t = clamp(P.posAge.w / P.velLife.w, 0.0, 1.0);
    float size = P.sizeRot.x * mix(1.0, L.shape.x, sqrt(t));
    float2 c = englCorners[vid];
    float cs = cos(P.sizeRot.z), sn = sin(P.sizeRot.z);
    float2 rc = float2(c.x * cs - c.y * sn, c.x * sn + c.y * cs);
    uint orient = L.cells.z;
    float3 wp;
    if (orient == 1u) {
        wp = P.posAge.xyz + float3(rc.x, 0.0, rc.y) * size;
    } else if (orient == 2u) {
        float3 v = P.velLife.xyz; float sp = length(v);
        float3 axis = sp > 1e-3 ? v / sp : f.camUp.xyz;
        float3 side = cross(axis, f.camFwd.xyz);
        side = length(side) > 1e-4 ? normalize(side) : f.camRight.xyz;
        float len = size * (1.0 + sp * L.misc2.z);
        wp = P.posAge.xyz + side * c.x * size + axis * c.y * len;
    } else {
        wp = P.posAge.xyz + (f.camRight.xyz * rc.x + f.camUp.xyz * rc.y) * size;
    }
    o.pos = f.viewProj * float4(wp, 1.0);
    uint cell = P.info.y;
    float2 cuv = clamp(float2(c.x * 0.5 + 0.5, 0.5 - c.y * 0.5), 0.004, 0.996);
    o.uv = (float2(float(cell % 4u), float(cell / 4u)) + cuv) * 0.25;
    float fin = L.misc2.w;
    float fadeIn = fin > 0.0 ? clamp(t / fin, 0.0, 1.0) : 1.0;
    float fadeOut = clamp((1.0 - t) / 0.3, 0.0, 1.0);
    float4 col = mix(L.color0, L.color1, t);
    col.a *= fadeIn * fadeOut;
    float addK = L.misc.x;
    float3 lit = col.rgb * (1.0 + f.camUp.w * 1.8 * (1.0 - addK));                       // flash des éclairs
    float dCr = length(P.posAge.xyz - f.shimmer.xyz);
    lit += col.rgb * float3(1.0, 0.35, 0.08) * f.world.w * 2.5 * exp(-dCr / 16.0) * (1.0 - addK);  // lave sous la fumée
    o.col = float4(lit * max(L.misc.y, 1.0), col.a);
    o.add = addK;
    o.viewZ = dot(P.posAge.xyz - f.camPos.xyz, f.camFwd.xyz);
    o.softK = orient == 1u ? 0.15 : 1.0;
    return o;
}

fragment float4 englPartFS(EVOut in [[stage_in]], texture2d<float> atlas [[texture(0)]],
                           depth2d<float> dep [[texture(1)]], constant EFrame& f [[buffer(0)]]) {
    constexpr sampler smp(filter::linear, mip_filter::linear, address::clamp_to_edge);
    float4 tx = atlas.sample(smp, in.uv);
    float a = tx.a * in.col.a;
    if (a < 0.002) discard_fragment();
    float3 rgb = tx.rgb * in.col.rgb;
    if (f.camFwd.w > 0.5) {   // particules douces + occlusion par la scène (remplace le test de profondeur)
        float sz = englSceneZ(in.pos.xy, dep, f);
        float soft = clamp((sz - in.viewZ) / max(f.wind.w * in.softK, 0.05), 0.0, 1.0);
        a *= soft;
    }
    return float4(rgb * a, a * (1.0 - in.add));
}

// ---------------------------------------------------------------- fissures (décalque sur la surface)
struct ECOut { float4 pos [[position]]; float2 xz; float viewZ; uint crack [[flat]]; };

static float2 englHash2(float2 p, float seed) {
    uint h = englHash(uint(int(p.x) * 73856093) ^ uint(int(p.y) * 19349663) ^ uint(seed * 1000.0));
    uint h2 = englHash(h);
    return float2(float(h >> 8), float(h2 >> 8)) * (1.0 / 16777216.0);
}
// distance au bord de cellule de Voronoï (F2 - F1 approché)
static float englVoronoiEdge(float2 x, float seed) {
    float2 n = floor(x), fr = x - n;
    float2 mg = 0, mr = 0; float md = 8.0;
    for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
        float2 g = float2(i, j);
        float2 r = g + englHash2(n + g, seed) - fr;
        float d = dot(r, r);
        if (d < md) { md = d; mr = r; mg = g; }
    }
    md = 8.0;
    for (int j = -2; j <= 2; j++) for (int i = -2; i <= 2; i++) {
        float2 g = mg + float2(i, j);
        float2 r = g + englHash2(n + g, seed) - fr;
        if (dot(mr - r, mr - r) > 1e-5) md = min(md, dot(0.5 * (mr + r), normalize(r - mr)));
    }
    return md;
}

constant uint englCrackGrid = 96u;

vertex ECOut englCrackVS(uint vid [[vertex_id]], uint iid [[instance_id]], constant ECrack* cracks [[buffer(0)]],
                         constant EFrame& f [[buffer(1)]]) {
    ECrack C = cracks[iid];
    uint q = vid / 6u, k = vid % 6u;
    uint gx = q % englCrackGrid, gy = q / englCrackGrid;
    uint2 offs[6] = { uint2(0, 0), uint2(1, 0), uint2(1, 1), uint2(0, 0), uint2(1, 1), uint2(0, 1) };
    float2 g = (float2(gx, gy) + float2(offs[k])) / float(englCrackGrid) * 2.0 - 1.0;
    float2 xz = C.a.xy + g * C.a.z;
    float y = englSurface(xz, f) + 0.06;
    ECOut o;
    o.pos = f.viewProj * float4(xz.x, y, xz.y, 1.0);
    o.xz = xz;
    o.viewZ = dot(float3(xz.x, y, xz.y) - f.camPos.xyz, f.camFwd.xyz);
    o.crack = iid;
    return o;
}

fragment float4 englCrackFS(ECOut in [[stage_in]], constant ECrack* cracks [[buffer(0)]], constant EFrame& f [[buffer(1)]],
                            depth2d<float> dep [[texture(1)]]) {
    ECrack C = cracks[in.crack];
    float now = f.camPos.w;
    float t = (now - C.a.w) / max(C.b.x, 0.01);
    if (t <= 0.0) discard_fragment();
    if (englSurface(in.xz, f) < f.world.x) discard_fragment();       // sous l'eau
    float2 d2 = in.xz - C.a.xy;
    float d = length(d2);
    float grow = 1.0 - pow(1.0 - clamp(t, 0.0, 1.0), 3.0);
    float R = C.a.z * grow;
    // bord irrégulier du front de fissure
    float ang = atan2(d2.y, d2.x);
    float front = R * (0.8 + 0.2 * sin(ang * 5.0 + C.b.y * 7.0) * sin(ang * 3.0 + C.b.y));
    if (d > front) discard_fragment();
    float e1 = englVoronoiEdge(in.xz / 3.2 + C.b.y * 13.0, C.b.y);
    float e2 = englVoronoiEdge(in.xz / 1.1 + C.b.y * 29.0, C.b.y + 1.0);
    float w1 = 0.10 * (1.0 - 0.6 * d / max(C.a.z, 0.01));
    float m1 = 1.0 - smoothstep(0.0, w1, e1 * 3.2 / 3.2);
    float m2 = (1.0 - smoothstep(0.0, 0.035, e2)) * (1.0 - smoothstep(0.3, 0.7, d / max(front, 0.01)));
    float m = max(m1, m2 * 0.7);
    float fade = 1.0 - smoothstep(C.b.z, C.b.z + 2.0, now);
    float edgeFade = 1.0 - smoothstep(front * 0.85, front, d);
    m *= fade * edgeFade;
    if (m < 0.01) discard_fragment();
    if (f.camFwd.w > 0.5) {
        float sz = englSceneZ(in.pos.xy, dep, f);
        if (sz < in.viewZ - 0.8) discard_fragment();
    }
    float core = 1.0 - smoothstep(0.0, w1 * 0.45, e1);
    float pulse = 0.75 + 0.25 * sin(now * 3.0 + d * 0.8);
    float glowAmt = C.b.w * smoothstep(0.15, 0.6, t) * core * pulse * fade;
    float3 emis = float3(1.0, 0.32, 0.05) * glowAmt * 2.2;
    float a = m * 0.92;
    return float4(float3(0.05, 0.035, 0.025) * a + emis, a);
}

// ---------------------------------------------------------------- éclairs (rubans additifs)
struct ELOut { float4 pos [[position]]; float across; float inten; float viewZ; };

vertex ELOut englBoltVS(uint vid [[vertex_id]], uint iid [[instance_id]], constant ESeg* segs [[buffer(0)]],
                        constant EFrame& f [[buffer(1)]]) {
    ESeg S = segs[iid];
    float2 c = englCorners[vid];
    float3 A = S.a.xyz, B = S.b.xyz;
    float3 mid = (A + B) * 0.5;
    float3 side = cross(B - A, f.camPos.xyz - mid);
    side = length(side) > 1e-5 ? normalize(side) : f.camRight.xyz;
    float w = S.a.w * 6.0;
    float3 axisDir = normalize(B - A + 1e-6);
    float3 P = (c.y < 0.0 ? A - axisDir * S.a.w : B + axisDir * S.a.w) + side * c.x * w;
    ELOut o;
    o.pos = f.viewProj * float4(P, 1.0);
    o.across = c.x * 6.0;
    o.inten = S.b.w;
    o.viewZ = dot(P - f.camPos.xyz, f.camFwd.xyz);
    return o;
}

fragment float4 englBoltFS(ELOut in [[stage_in]], depth2d<float> dep [[texture(1)]], constant EFrame& f [[buffer(1)]]) {
    if (f.camFwd.w > 0.5) {
        float sz = englSceneZ(in.pos.xy, dep, f);
        if (sz < in.viewZ - 1.0) discard_fragment();
    }
    float x = in.across;
    float core = exp(-x * x * 2.5);
    float halo = exp(-abs(x) * 0.9) * 0.35;
    float3 rgb = float3(1.0, 1.0, 1.0) * core * 1.6 + float3(0.55, 0.65, 1.0) * halo;
    return float4(rgb * in.inten, 0.0);
}

// ---------------------------------------------------------------- miroitement de chaleur au-dessus du cratère
struct ESOut { float4 pos [[position]]; float2 q; float viewZ; };

vertex ESOut englShimmerVS(uint vid [[vertex_id]], constant EFrame& f [[buffer(1)]]) {
    float2 c = englCorners[vid];
    float s = f.counts.y;
    float3 ctr = f.shimmer.xyz + float3(0.0, s * 0.55, 0.0);
    float3 P = ctr + (f.camRight.xyz * c.x * 0.7 + f.camUp.xyz * c.y) * s;
    ESOut o;
    o.pos = f.viewProj * float4(P, 1.0);
    o.q = c;
    o.viewZ = dot(ctr - f.camPos.xyz, f.camFwd.xyz);
    return o;
}

fragment float4 englShimmerFS(ESOut in [[stage_in]], texture2d<float> scene [[texture(0)]], depth2d<float> dep [[texture(1)]],
                              constant EFrame& f [[buffer(1)]]) {
    float r = length(in.q * float2(1.0, 0.8));
    float mask = (1.0 - smoothstep(0.35, 1.0, r)) * smoothstep(-1.0, -0.6, in.q.y) * f.shimmer.w;
    if (mask < 0.01) discard_fragment();
    if (f.camFwd.w > 0.5) {
        float sz = englSceneZ(in.pos.xy, dep, f);
        if (sz < in.viewZ - 6.0) discard_fragment();
    }
    float t = f.camPos.w;
    float2 uv = in.pos.xy * f.viewport.zw;
    float2 off = float2(sin(uv.y * 160.0 + t * 9.0) + 0.5 * sin(uv.y * 310.0 - t * 13.0 + uv.x * 40.0),
                        sin(uv.x * 140.0 + t * 7.0)) * 0.0022 * mask;
    constexpr sampler smp(filter::linear, address::clamp_to_edge);
    float3 c = scene.sample(smp, uv + off).rgb;
    return float4(c * mask, mask);
}

// ---------------------------------------------------------------- décor de prévisualisation (ciel, mer, île, volcan)
struct EBOut { float4 pos [[position]]; float2 ndc; };
struct EBFrag { float4 color [[color(0)]]; float depth [[depth(any)]]; };

vertex EBOut englBackVS(uint vid [[vertex_id]]) {
    float2 p = float2(float((vid << 1) & 2u), float(vid & 2u)) * 2.0 - 1.0;
    EBOut o; o.pos = float4(p, 0.0, 1.0); o.ndc = p; return o;
}

static float englVN(float2 p) {
    float2 i = floor(p), fr = p - i;
    float2 u = fr * fr * (3.0 - 2.0 * fr);
    float a = englHash2(i, 3.0).x, b = englHash2(i + float2(1, 0), 3.0).x;
    float c = englHash2(i + float2(0, 1), 3.0).x, d = englHash2(i + float2(1, 1), 3.0).x;
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}
static float englFbm(float2 p) { float s = 0, a = 0.5; for (int i = 0; i < 5; i++) { s += a * englVN(p); p = p * 2.03 + 17.1; a *= 0.5; } return s; }

fragment EBFrag englBackFS(EBOut in [[stage_in]], constant EFrame& f [[buffer(1)]]) {
    float4 p0 = f.invViewProj * float4(in.ndc, 0.0, 1.0); p0 /= p0.w;
    float4 p1 = f.invViewProj * float4(in.ndc, 1.0, 1.0); p1 /= p1.w;
    float3 ro = f.camPos.xyz, rd = normalize(p1.xyz - p0.xyz);
    float wl = f.world.x;
    float flash = f.camUp.w;
    float3 sunDir = normalize(float3(-0.4, 0.55, -0.7));
    // ciel orageux
    float hy = clamp(rd.y, -0.05, 1.0);
    float3 sky = mix(float3(0.42, 0.38, 0.36), float3(0.10, 0.11, 0.14), pow(max(hy, 0.0), 0.6));
    float2 cp = rd.xz / max(rd.y + 0.12, 0.05) * 1.3 + f.camPos.w * 0.02;
    float cl = englFbm(cp);
    sky = mix(sky, float3(0.16, 0.15, 0.15), smoothstep(0.45, 0.75, cl) * smoothstep(-0.02, 0.15, rd.y));
    sky += float3(0.6, 0.65, 0.8) * flash * 0.5 * smoothstep(0.0, 0.3, rd.y);
    float3 col = sky; float tHit = 1e9; bool hitLand = false;
    float tSea = (rd.y < -1e-4) ? (wl - ro.y) / rd.y : 1e9;
    if (tSea < 0.0) tSea = 1e9;
    float maxH = f.island.w + f.volcano.w + 2.0 - f.world.y;
    float t = 0.5;
    float tEnd = min(tSea, 900.0);
    if (!(ro.y > maxH && rd.y >= 0.0)) {
        for (int i = 0; i < 220 && t < tEnd; i++) {
            float3 p = ro + rd * t;
            float h = englSurface(p.xz, f);
            float dh = p.y - h;
            if (dh < 0.02 * t * 0.01 + 0.02) { hitLand = true; break; }
            t += max(dh * 0.45, 0.05 + t * 0.002);
        }
        if (hitLand) {   // raffinement par dichotomie
            float ta = max(t - 1.0, 0.0), tb = t;
            for (int i = 0; i < 6; i++) { float tm = 0.5 * (ta + tb); float3 p = ro + rd * tm; if (p.y - englSurface(p.xz, f) > 0.0) ta = tm; else tb = tm; }
            t = tb; tHit = t;
        }
    }
    if (hitLand && t < tSea) {
        float3 p = ro + rd * t;
        float e = 0.25;
        float3 n = normalize(float3(englSurface(p.xz - float2(e, 0), f) - englSurface(p.xz + float2(e, 0), f), 2.0 * e,
                                    englSurface(p.xz - float2(0, e), f) - englSurface(p.xz + float2(0, e), f)));
        float hAbove = p.y - wl;
        float rv = length(p.xz - f.volcano.xy) / f.volcano.z;
        float noiseG = englFbm(p.xz * 0.15);
        float3 alb = float3(0.72, 0.64, 0.45);                                       // sable
        alb = mix(alb, float3(0.16, 0.30, 0.12) * (0.7 + 0.6 * noiseG), smoothstep(0.9, 2.2, hAbove + f.world.y * 0.0)); // végétation
        alb = mix(alb, float3(0.22, 0.19, 0.18) * (0.8 + 0.4 * noiseG), smoothstep(0.85, 0.6, rv));                    // roche volcanique
        float dif = max(dot(n, sunDir), 0.0) * 0.8 + 0.25;
        col = alb * dif * float3(0.95, 0.9, 0.85);
        float crater = smoothstep(f.world.z / f.volcano.z * 1.1, 0.0, rv);
        col += float3(1.0, 0.3, 0.05) * crater * f.world.w * 3.0;                   // lave au cratère
        col += float3(1.0, 0.35, 0.08) * f.world.w * 0.5 * exp(-length(p - f.shimmer.xyz) / 10.0);
        col *= 1.0 + flash * 1.2;
    } else if (tSea < 1e8) {
        t = tSea; tHit = t;
        float3 p = ro + rd * t;
        float2 w = p.xz * 0.35 + f.camPos.w * float2(0.4, 0.25);
        float3 n = normalize(float3((englVN(w) - 0.5) * 0.35, 1.0, (englVN(w + 31.0) - 0.5) * 0.35));
        float fres = 0.04 + 0.96 * pow(1.0 - max(dot(-rd, n), 0.0), 5.0);
        float3 deep = float3(0.03, 0.10, 0.13);
        float3 refl = mix(float3(0.35, 0.34, 0.34), float3(0.12, 0.13, 0.16), 0.5);
        col = mix(deep, refl, fres);
        float shoreH = englSurface(p.xz, f) - wl;
        col = mix(col, float3(0.55, 0.62, 0.6), smoothstep(-1.2, 0.0, shoreH) * 0.5);  // eau peu profonde près de l'île
        col += float3(1.0, 0.35, 0.08) * f.world.w * 0.6 * exp(-length(p.xz - f.shimmer.xz) / 25.0);
        col *= 1.0 + flash * 0.8;
    }
    if (tHit < 1e8) {   // brume atmosphérique
        float fog = 1.0 - exp(-tHit * 0.0035);
        col = mix(col, float3(0.36, 0.34, 0.33), fog);
    }
    EBFrag o;
    o.color = float4(col, 1.0);
    if (tHit < 1e8) {
        float4 c = f.viewProj * float4(ro + rd * tHit, 1.0);
        o.depth = clamp(c.z / c.w, 0.0, 1.0);
    } else { o.depth = 1.0; }
    return o;
}
// PARTICULES_METAL_END
"""#
