// GlobeShaders.swift (COPIE CORRIGÉE contrib/ecume — écume sans damier) — source Metal compilée à l'exécution (makeLibrary(source:)),
// comme Renderer.swift de l'app. Copie lisible : shaders/GlobeShaders.metal (générée).
// Toutes les fonctions sont préfixées « globe_ ».

let globeMetalSource = """
// ---- GLOBE_METAL_BEGIN ----
#include <metal_stdlib>
using namespace metal;

struct GU {
    float4x4 viewProj;
    float4x4 invViewProj;
    float4 camPos;
    float4 sunDir;
    float4 earth;
    float4 height;
    float4 sunScreen;
    float4 post;
    float4 island;
    float4 wfTop;
    float4 wfBottom;
    float4 camRight;
    float4 camUp;
    float4x4 islandModel;
    float4 story;     // enfoncement (m), séisme, éruption, ouverture de la faille
    float4 volcano;   // cratère (repère île)
    float4 fissure;   // point de la faille (x, z), direction du large (x, z)
};
constexpr sampler gRep(filter::linear, mip_filter::linear, address::repeat, max_anisotropy(16));

constexpr sampler gLin(filter::linear, mip_filter::linear, s_address::repeat, t_address::clamp_to_edge, max_anisotropy(8));
constexpr sampler gLin0(filter::linear, s_address::repeat, t_address::clamp_to_edge);
constexpr sampler gClamp(filter::linear, address::clamp_to_edge);

constant float2 gCorners[6] = { float2(-1,-1), float2(1,-1), float2(1,1), float2(-1,-1), float2(1,1), float2(-1,1) };

\(eclMetalPrelude)

\(ventMetalPrelude)

struct FsOut { float4 pos [[position]]; float2 uv; };

vertex FsOut globe_fsVS(uint vid [[vertex_id]]) {
    float2 p = float2(float((vid << 1) & 2u), float(vid & 2u));
    FsOut o;
    o.pos = float4(p * 2.0 - 1.0, 0.0, 1.0);
    o.uv = float2(p.x, 1.0 - p.y);
    return o;
}

static float3 gRay(float2 uv, constant GU& u) {
    float4 w = u.invViewProj * float4(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 0.5, 1.0);
    return normalize(w.xyz / w.w - u.camPos.xyz);
}

static float gHash3(float3 p) {
    p = fract(p * float3(0.1031, 0.1030, 0.0973));
    p += dot(p, p.yxz + 33.33);
    return fract((p.x + p.y) * p.z);
}
static float gHash2(float2 p) {
    float3 p3 = fract(float3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}
static float gNoise2(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 w = f * f * (3.0 - 2.0 * f);
    float a = gHash2(i), b = gHash2(i + float2(1, 0)), c = gHash2(i + float2(0, 1)), d = gHash2(i + float2(1, 1));
    return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}
static float gFbm2(float2 p) {
    float s = 0.0, a = 0.5;
    for (int i = 0; i < 5; i++) { s += a * gNoise2(p); p = p * 2.03 + 17.1; a *= 0.5; }
    return s;
}
static float gNoise3(float3 p) {
    float3 i = floor(p);
    float3 f = fract(p);
    float3 w = f * f * (3.0 - 2.0 * f);
    float n000 = gHash3(i), n100 = gHash3(i + float3(1,0,0)), n010 = gHash3(i + float3(0,1,0)), n110 = gHash3(i + float3(1,1,0));
    float n001 = gHash3(i + float3(0,0,1)), n101 = gHash3(i + float3(1,0,1)), n011 = gHash3(i + float3(0,1,1)), n111 = gHash3(i + float3(1,1,1));
    float x00 = mix(n000, n100, w.x), x10 = mix(n010, n110, w.x), x01 = mix(n001, n101, w.x), x11 = mix(n011, n111, w.x);
    return mix(mix(x00, x10, w.y), mix(x01, x11, w.y), w.z);
}
static float gFbm3(float3 p) {
    float s = 0.0, a = 0.5;
    for (int i = 0; i < 4; i++) { s += a * gNoise3(p); p = p * 2.07 + 5.3; a *= 0.5; }
    return s;
}

static float2 gRaySphere(float3 ro, float3 rd, float r) {
    float b = dot(ro, rd);
    float c = dot(ro, ro) - r * r;
    float h = b * b - c;
    if (h < 0.0) return float2(1e9, -1e9);
    h = sqrt(h);
    return float2(-b - h, -b + h);
}

// ---------------------------------------------------------------- ciel étoilé
static float3 gStarLayer(float3 d, float res, float thr, float gain) {
    float3 p = d * res;
    float3 c = floor(p);
    float3 f = p - c;
    float h = gHash3(c);
    if (h < thr) return float3(0.0);
    float3 sp = float3(gHash3(c + 1.7), gHash3(c + 3.1), gHash3(c + 5.3)) * 0.7 + 0.15;
    float dd = length(f - sp);
    float b = (pow(gHash3(c + 7.7), 8.0) * 8.0 + 0.25) * gain;
    float3 tint = mix(float3(1.0, 0.78, 0.6), float3(0.7, 0.82, 1.0), gHash3(c + 9.1));
    return tint * b * exp(-dd * dd / 0.018);
}

fragment float4 globe_skyFS(FsOut in [[stage_in]], constant GU& u [[buffer(0)]]) {
    float3 d = gRay(in.uv, u);
    float3 S = u.sunDir.xyz;
    float3 c = gStarLayer(d, 260.0, 0.90, 1.0) + gStarLayer(d, 620.0, 0.93, 0.45);
    float3 nb = normalize(float3(0.35, 0.88, -0.32));
    float band = exp(-pow(dot(d, nb) / 0.22, 2.0));
    float neb = gFbm3(d * 6.0);
    c += band * (0.010 + 0.035 * neb * neb) * float3(0.8, 0.78, 1.0);
    float n2 = gFbm3(d * 3.0 + 4.0);
    c += float3(0.020, 0.010, 0.028) * n2 * n2 * n2;
    float sd = dot(d, S);
    c += float3(1.0, 0.96, 0.9) * (smoothstep(0.99990, 0.99994, sd) * 60.0
        + pow(max(sd, 0.0), 3000.0) * 6.0 + pow(max(sd, 0.0), 400.0) * 0.10 + pow(max(sd, 0.0), 40.0) * 0.015);
    return float4(c, 1.0);
}

// ---------------------------------------------------------------- Terre
struct EOut { float4 pos [[position]]; float3 wpos; float2 uv; float lat; float lonW; };

static float3 gSph(float lon, float lat) { float c = cos(lat); return float3(c * cos(lon), sin(lat), -c * sin(lon)); }
static float2 gUV(float lon, float lat) { return float2((lon + M_PI_F) / (2.0 * M_PI_F), (0.5 * M_PI_F - lat) / M_PI_F); }
static float gHeightM(texture2d<float> t, float2 uv, constant GU& u) {
    return u.height.x + t.sample(gLin0, uv, level(0.0)).r * (u.height.y - u.height.x);
}

vertex EOut globe_earthVS(uint vid [[vertex_id]], const device float2* ll [[buffer(0)]],
                          constant GU& u [[buffer(1)]], texture2d<float> hTex [[texture(0)]]) {
    float2 g = ll[vid];
    EOut o;
    o.uv = gUV(g.x, g.y);
    float h = max(gHeightM(hTex, o.uv, u), 0.0);
    float r = 1.0 + h * u.earth.x;
    o.lonW = g.x + u.earth.y;
    o.lat = g.y;
    o.wpos = gSph(o.lonW, o.lat) * r;
    o.pos = u.viewProj * float4(o.wpos, 1.0);
    return o;
}

fragment float4 globe_earthFS(EOut in [[stage_in]], constant GU& u [[buffer(0)]],
                              texture2d<float> albedo [[texture(0)]], texture2d<float> hTex [[texture(1)]],
                              texture2d<float> water [[texture(2)]], texture2d<float> clouds [[texture(3)]]) {
    float lon = in.lonW, lat = in.lat;
    float3 n0 = gSph(lon, lat);
    float3 east = float3(-sin(lon), 0.0, -cos(lon));
    float3 north = float3(-sin(lat) * cos(lon), cos(lat), sin(lat) * sin(lon));
    float2 ts = 1.0 / float2(hTex.get_width(), hTex.get_height());
    float hE = max(gHeightM(hTex, in.uv + float2(ts.x, 0.0), u), 0.0);
    float hW = max(gHeightM(hTex, in.uv - float2(ts.x, 0.0), u), 0.0);
    float hN = max(gHeightM(hTex, in.uv - float2(0.0, ts.y), u), 0.0);
    float hS = max(gHeightM(hTex, in.uv + float2(0.0, ts.y), u), 0.0);
    float dx = 2.0 * ts.x * 2.0 * M_PI_F * max(cos(lat), 0.05);
    float dy = 2.0 * ts.y * M_PI_F;
    float se = (hE - hW) * u.earth.x / dx;
    float sn = (hN - hS) * u.earth.x / dy;
    float3 n = normalize(n0 - east * se - north * sn);

    float3 L = u.sunDir.xyz;
    float sunI = u.sunDir.w;
    float3 V = normalize(u.camPos.xyz - in.wpos);
    float3 alb = albedo.sample(gLin, in.uv).rgb;
    float w = water.sample(gLin, in.uv).r;
    float2 cuv = float2(in.uv.x - u.earth.z / (2.0 * M_PI_F), in.uv.y);
    float cl = clouds.sample(gLin, cuv).r;
    float ndl0 = dot(n0, L);
    float3 nl = normalize(mix(n, n0, w));
    float diff = max(dot(nl, L), 0.0);
    float dayMask = smoothstep(-0.1, 0.1, ndl0);
    float shadow = 1.0 - 0.55 * smoothstep(0.1, 0.8, cl);
    float3 col = alb * diff * sunI * shadow * dayMask;
    float3 Hh = normalize(L + V);
    float nh = max(dot(n0, Hh), 0.0);
    float fres = 0.02 + 0.98 * pow(1.0 - max(dot(n0, V), 0.0), 5.0);
    float spec = (pow(nh, 220.0) * 6.0 + pow(nh, 30.0) * 0.25) * (0.3 + fres);
    col += w * spec * sunI * float3(1.0, 0.93, 0.8) * shadow * smoothstep(0.0, 0.15, ndl0);
    col += w * fres * float3(0.10, 0.22, 0.45) * 0.25 * sunI * dayMask;
    col += alb * 0.0025;
    return float4(col, 1.0);
}

// ---------------------------------------------------------------- nuages
struct COut { float4 pos [[position]]; float3 wpos; float3 n; float2 uv; };

vertex COut globe_cloudVS(uint vid [[vertex_id]], const device float2* ll [[buffer(0)]], constant GU& u [[buffer(1)]]) {
    float2 g = ll[vid];
    COut o;
    float lonW = g.x + u.earth.y + u.earth.z;
    o.n = gSph(lonW, g.y);
    o.wpos = o.n * u.earth.w;
    o.uv = gUV(g.x, g.y);
    o.pos = u.viewProj * float4(o.wpos, 1.0);
    return o;
}

fragment float4 globe_cloudFS(COut in [[stage_in]], constant GU& u [[buffer(0)]], texture2d<float> clouds [[texture(0)]]) {
    float c = clouds.sample(gLin, in.uv).r;
    float a = smoothstep(0.12, 0.85, c) * 0.92;
    float3 n = normalize(in.n);
    float ndl = dot(n, u.sunDir.xyz);
    float lit = smoothstep(-0.12, 0.3, ndl) * (0.35 + 0.65 * max(ndl, 0.0));
    float3 col = float3(1.0, 0.98, 0.95) * u.sunDir.w * 0.85 * lit + float3(0.01, 0.012, 0.02);
    float dist = length(u.camPos.xyz - in.wpos);
    a *= smoothstep(0.0, 0.004, dist);
    return float4(col * a, a);
}

// ---------------------------------------------------------------- atmosphère (diffusion simple Rayleigh + Mie)
fragment float4 globe_atmoFS(FsOut in [[stage_in]], constant GU& u [[buffer(0)]]) {
    float3 ro = u.camPos.xyz;
    float3 rd = gRay(in.uv, u);
    float Ra = u.height.z;
    float2 ta = gRaySphere(ro, rd, Ra);
    if (ta.y < 0.0 || ta.x > ta.y) return float4(0.0);
    float2 tp = gRaySphere(ro, rd, 1.0);
    float t0 = max(ta.x, 0.0), t1 = ta.y;
    if (tp.x > 0.0 && tp.x < t1) t1 = tp.x;
    if (t1 <= t0) return float4(0.0);
    float3 S = u.sunDir.xyz;
    float shell = Ra - 1.0;
    float HR = shell * 0.25, HM = shell * 0.08;
    float k = 0.035 / shell;
    float3 bR = float3(5.8, 13.5, 33.1) * 0.4 * k;
    float bM = 2.0 * k;
    const int N = 16;
    float ds = (t1 - t0) / float(N);
    float odR = 0.0, odM = 0.0;
    float3 sumR = float3(0.0), sumM = float3(0.0);
    for (int i = 0; i < N; i++) {
        float3 p = ro + rd * (t0 + (float(i) + 0.5) * ds);
        float h = max(length(p) - 1.0, 0.0);
        float dR = exp(-h / HR) * ds, dM = exp(-h / HM) * ds;
        odR += dR; odM += dM;
        float2 tps = gRaySphere(p, S, 1.0);
        if (tps.x > 0.0) continue;
        float2 tl = gRaySphere(p, S, Ra);
        float ls = tl.y / 6.0;
        float lR = 0.0, lM = 0.0;
        for (int j = 0; j < 6; j++) {
            float3 q = p + S * ((float(j) + 0.5) * ls);
            float hq = max(length(q) - 1.0, 0.0);
            lR += exp(-hq / HR) * ls; lM += exp(-hq / HM) * ls;
        }
        float3 tau = bR * (odR + lR) + bM * 1.1 * (odM + lM);
        float3 att = exp(-tau);
        sumR += att * dR; sumM += att * dM;
    }
    float mu = dot(rd, S);
    float pR = 3.0 / (16.0 * M_PI_F) * (1.0 + mu * mu);
    float g = 0.76;
    float pM = 3.0 / (8.0 * M_PI_F) * ((1.0 - g * g) * (1.0 + mu * mu)) / ((2.0 + g * g) * pow(1.0 + g * g - 2.0 * g * mu, 1.5));
    float3 col = u.sunDir.w * 6.0 * u.height.w * (sumR * bR * pR + sumM * bM * pM);
    float3 T = exp(-(bR * odR + bM * 1.1 * odM));
    float a = saturate(1.0 - (T.r + T.g + T.b) / 3.0);
    return float4(col, a);
}

// ---------------------------------------------------------------- post-traitement
fragment float4 globe_brightFS(FsOut in [[stage_in]], texture2d<float> src [[texture(0)]]) {
    float3 c = min(src.sample(gClamp, in.uv).rgb, float3(12.0));
    float l = max(c.r, max(c.g, c.b));
    float k = max(l - 1.0, 0.0) / max(l, 1e-4);
    return float4(c * k, 1.0);
}

fragment float4 globe_blurFS(FsOut in [[stage_in]], texture2d<float> src [[texture(0)]], constant float2& dir [[buffer(0)]]) {
    const float w[5] = { 0.227027, 0.1945946, 0.1216216, 0.054054, 0.016216 };
    float3 c = src.sample(gClamp, in.uv).rgb * w[0];
    for (int i = 1; i < 5; i++) {
        c += src.sample(gClamp, in.uv + dir * float(i)).rgb * w[i];
        c += src.sample(gClamp, in.uv - dir * float(i)).rgb * w[i];
    }
    return float4(c, 1.0);
}

fragment float4 globe_raysFS(FsOut in [[stage_in]], texture2d<float> src [[texture(0)]], constant GU& u [[buffer(0)]]) {
    if (u.sunScreen.z <= 0.0) return float4(0.0, 0.0, 0.0, 1.0);
    float2 delta = (in.uv - u.sunScreen.xy) * (0.92 / 64.0);
    float2 uv = in.uv;
    float3 sum = float3(0.0);
    float decay = 1.0;
    for (int i = 0; i < 64; i++) {
        uv -= delta;
        sum += src.sample(gClamp, uv).rgb * decay;
        decay *= 0.968;
    }
    return float4(sum * (u.sunScreen.z / 64.0), 1.0);
}

fragment float4 globe_compositeFS(FsOut in [[stage_in]], texture2d<float> scene [[texture(0)]],
                                  texture2d<float> bloom [[texture(1)]], texture2d<float> rays [[texture(2)]],
                                  constant GU& u [[buffer(0)]]) {
    float3 c = scene.sample(gClamp, in.uv).rgb
             + bloom.sample(gClamp, in.uv).rgb * u.post.z
             + rays.sample(gClamp, in.uv).rgb * u.post.w;
    c *= u.island.w;
    c = (c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14);
    c = saturate(c);
    float2 q = in.uv - 0.5;
    c *= 1.0 - dot(q, q) * 0.35;
    c = pow(c, float3(1.0 / 2.2));
    float3 fc = u.post.y > 0.5 ? float3(1.0) : float3(0.0);
    c = mix(c, fc, saturate(u.post.x));
    return float4(c, 1.0);
}

// ---------------------------------------------------------------- île
static float3 gIslandSky(float3 d, constant GU& u) {
    float3 S = u.sunDir.xyz;
    float y = max(d.y, 0.0);
    float3 zen = float3(0.16, 0.36, 0.85), hor = float3(0.68, 0.80, 0.95);
    float3 c = mix(hor, zen, pow(y, 0.45)) * 0.95;
    float sd = max(dot(d, S), 0.0);
    c += float3(1.0, 0.9, 0.75) * (pow(sd, 900.0) * 30.0 + pow(sd, 10.0) * 0.2);
    if (d.y > 0.01) {
        float2 cp = d.xz / (d.y + 0.08) * 0.8 + float2(u.island.x * 0.004, 0.0);
        float n = gFbm2(cp * 1.7);
        float cov = smoothstep(0.52, 0.78, n) * smoothstep(0.01, 0.15, d.y);
        c = mix(c, float3(1.15, 1.13, 1.1) * (0.8 + 0.2 * sd), cov * 0.8);
    }
    return c;
}

fragment float4 globe_islandSkyFS(FsOut in [[stage_in]], constant GU& u [[buffer(0)]], constant EclU& ecl [[buffer(7)]]) {
    float3 d = gRay(in.uv, u);
    return float4(ecl_ciel(ecl, d, gIslandSky(d, u)), 1.0);   // ECL : cendres, lueur de lave, éclairs
}

struct TIn { packed_float3 p; packed_float3 n; };
struct TOut { float4 pos [[position]]; float3 wp; float3 lp; float3 n; };

vertex TOut globe_terrainVS(uint vid [[vertex_id]], const device TIn* v [[buffer(0)]], constant GU& u [[buffer(1)]]) {
    TOut o;
    o.lp = float3(v[vid].p);
    o.wp = (u.islandModel * float4(o.lp, 1.0)).xyz;
    o.n = normalize((u.islandModel * float4(float3(v[vid].n), 0.0)).xyz);
    o.pos = u.viewProj * float4(o.wp, 1.0);
    return o;
}

// Échantillonnage anti-répétition : deux échelles tournées, mélangées par un bruit lent.
static float4 gTile(texture2d_array<float> t, float2 p, uint layer) {
    float2 q = float2(p.x * 0.8 - p.y * 0.6, p.x * 0.6 + p.y * 0.8) * 0.31 + 0.37;
    float k = smoothstep(0.35, 0.65, gNoise2(p * 0.11));
    return mix(t.sample(gRep, p, layer), t.sample(gRep, q, layer), k * 0.6);
}
// Normale de texture (OpenGL, Y+) appliquée à une surface mappée en plan XZ.
static float3 gPlanarNormal(texture2d_array<float> t, float2 p, uint layer, float3 n, float strength) {
    float3 ts = t.sample(gRep, p, layer).xyz * 2.0 - 1.0;
    float3 T = normalize(float3(1, 0, 0) - n * n.x);
    float3 B = normalize(cross(T, n));
    return normalize(n + (T * ts.x + B * ts.y) * strength);
}
static float3 gLava(float2 p, float time) {
    float n = gFbm2(p * 0.08 + float2(time * 0.05, -time * 0.03));
    float c = smoothstep(0.35, 0.8, n);
    return mix(float3(0.9, 0.12, 0.01), float3(5.0, 2.2, 0.4), c);
}

fragment float4 globe_terrainFS(TOut in [[stage_in]], constant GU& u [[buffer(0)]],
                                texture2d_array<float> alb [[texture(0)]], texture2d_array<float> nrm [[texture(1)]],
                                constant EclU& ecl [[buffer(7)]], depth2d<float> eclCarte [[texture(7)]]) {
    float3 n0 = normalize(in.n);
    float3 lp = in.lp;
    float h = lp.y;
    float slope = 1.0 - n0.y;
    float nz = gNoise2(lp.xz * 0.15) * 0.6 + gNoise2(lp.xz * 0.9) * 0.4;
    // Textures CC0 (Poly Haven) : sable sec, sable mouillé, sol de jungle, roche volcanique.
    float2 p = lp.xz / 3.2;
    float3 sand = gTile(alb, p, 0).rgb * float3(1.22, 1.12, 0.98);
    float3 wet  = gTile(alb, p * 1.1, 1).rgb * float3(0.95, 0.92, 0.88);
    float3 grass = gTile(alb, lp.xz / 4.0, 2).rgb * float3(0.55, 0.95, 0.45);
    float3 rx = alb.sample(gRep, lp.zy / 9.0, 3).rgb, ry = alb.sample(gRep, lp.xz / 9.0, 3).rgb, rz = alb.sample(gRep, lp.xy / 9.0, 3).rgb;
    float3 w3 = pow(abs(n0), float3(4.0)); w3 /= (w3.x + w3.y + w3.z);
    float3 rock = (rx * w3.x + ry * w3.y + rz * w3.z) * 1.15;
    float wetK = 1.0 - smoothstep(-0.2, 0.9, h + (gNoise2(lp.xz * 0.35) - 0.5) * 0.5);
    float3 a = mix(sand, wet, wetK);
    float grassK = smoothstep(2.0, 4.5, h + nz * 1.5) * (1.0 - smoothstep(110.0, 150.0, h));
    a = mix(a, grass, grassK);
    float rockK = saturate(smoothstep(0.30, 0.55, slope + nz * 0.15) + smoothstep(105.0, 140.0, h + nz * 20.0));
    a = mix(a, rock, rockK);
    if (h < 0.0) a = mix(a, sand * 0.95, 0.55);
    float3 wf = (u.wfTop.xyz + u.wfBottom.xyz) * 0.5;
    float wd = length(lp.xz - wf.xz);
    a *= mix(0.55, 1.0, smoothstep(6.0, 22.0, wd));
    uint nl = rockK > 0.5 ? 3u : (grassK > 0.5 ? 2u : (wetK > 0.5 ? 1u : 0u));
    float3 n = gPlanarNormal(nrm, nl == 3u ? lp.xz / 9.0 : (nl == 2u ? lp.xz / 4.0 : p), nl, n0, 0.9);
    float3 S = u.sunDir.xyz;
    float3 V = normalize(u.camPos.xyz - in.wp);
    // ECL : soleil ombré + ciel + lave + éclairs (ambiance 0,8 × 0,30 = 0,24 comme avant)
    EclLum el = ecl_eclairer(ecl, eclCarte, in.wp, n0, n, V, u.sunDir.w, 0.0, 0.0, 1.0, 0.8);
    float3 col = a * el.diffus;
    // sable mouillé : reflet spéculaire ; sable sec : paillettes (éteints dans l'ombre)
    float3 Hh = normalize(V + S);
    col += ecl.soleilCouleur.rgb * pow(max(dot(n, Hh), 0.0), 90.0) * wetK * 0.8 * u.sunDir.w * el.ombre;
    float glint = step(0.985, gHash2(floor(lp.xz * 40.0))) * (1.0 - wetK) * (1.0 - grassK) * (1.0 - rockK);
    col += float3(1.2) * glint * pow(max(dot(n, Hh), 0.0), 8.0) * 0.6 * el.ombre;
    // faille qui s'ouvre derrière la plage + lave du cratère
    float2 fc = u.fissure.xy, fd = u.fissure.zw;
    float across = dot(lp.xz - fc, fd) + 25.0 + (gNoise2(lp.xz * 0.05) - 0.5) * 30.0;
    float fw = 7.0 * u.story.w;
    float crack = (1.0 - smoothstep(0.0, fw + 0.01, abs(across))) * step(0.2, h) * u.story.w;
    col = mix(col, gLava(lp.xz, u.island.x) * 1.5, crack);
    col *= 1.0 - 0.6 * (1.0 - smoothstep(fw, fw * 2.5 + 0.01, abs(across))) * u.story.w * (1.0 - crack);
    float cd = length(lp.xz - u.volcano.xz);
    float lavaLake = (1.0 - smoothstep(14.0, 32.0, cd)) * step(u.volcano.y - 70.0, h);
    col = mix(col, gLava(lp.xz, u.island.x) * (0.6 + 1.6 * u.story.z), lavaLake);
    float dist = length(u.camPos.xyz - in.wp);
    float fog = 1.0 - exp(-dist * 0.00006);
    col = mix(col, float3(0.68, 0.80, 0.95) * 0.95, fog);
    return float4(col, 1.0);
}

struct OOut { float4 pos [[position]]; float3 wp; };

vertex OOut globe_oceanVS(uint vid [[vertex_id]], const device float2* g [[buffer(0)]], constant GU& u [[buffer(1)]]) {
    OOut o;
    o.wp = float3(g[vid].x, 0.0, g[vid].y);
    o.pos = u.viewProj * float4(o.wp, 1.0);
    return o;
}

static float2 gWaveGrad(float2 p, float t) {
    float2 grad = float2(0.0);
    float2 k0 = float2(0.21, 0.07), k1 = float2(-0.12, 0.19), k2 = float2(0.45, -0.31), k3 = float2(0.9, 0.6);
    grad += 0.35 * k0 * cos(dot(k0, p) - sqrt(9.8 * length(k0)) * t);
    grad += 0.25 * k1 * cos(dot(k1, p) - sqrt(9.8 * length(k1)) * t);
    grad += 0.08 * k2 * cos(dot(k2, p) - sqrt(9.8 * length(k2)) * t);
    grad += 0.03 * k3 * cos(dot(k3, p) - sqrt(9.8 * length(k3)) * t);
    float e = 0.15;
    float2 q = p * 1.3 + t * 0.4;
    float n0 = gNoise2(q), nx = gNoise2(q + float2(e * 1.3, 0.0)), nz = gNoise2(q + float2(0.0, e * 1.3));
    grad += float2(nx - n0, nz - n0) / e * 0.06;
    return grad;
}

// ---- correctif écume (contrib/ecume) ----
// Hauteur de l'île sous un point monde, interpolée à la main (4 read()).
// Alignée sur la grille des sommets (sommet i en x = -size/2 + i*size/(n-1)), comme heightAt() côté CPU.
// Ne dépend pas du filtrage matériel des textures r32Float.
static float gIslandH(texture2d<float> isl, float2 xz, float size) {
    float nm1 = float(isl.get_width() - 1);
    float2 f = (xz / size + 0.5) * nm1;
    if (any(f < 0.0) || any(f > nm1)) return -40.0;
    float2 i = min(floor(f), nm1 - 1.0);
    float2 w = f - i;
    uint2 c = uint2(i);
    float a = isl.read(c).r, b = isl.read(c + uint2(1, 0)).r;
    float d = isl.read(c + uint2(0, 1)).r, e = isl.read(c + uint2(1, 1)).r;
    return mix(mix(a, b, w.x), mix(d, e, w.x), w.y);
}
// fbm de bruit de valeur dont chaque octave (et l'entrée) est tournée d'environ 37° :
// casse l'alignement sur la grille entière du bruit, qui donnait le damier. Sortie ~[0, 1].
static float gFoamFbm(float2 p) {
    const float2x2 m = float2x2(float2(0.80, 0.60), float2(-0.60, 0.80));
    float s = 0.0, a = 0.5;
    p = m * p;
    for (int i = 0; i < 4; i++) { s += a * gNoise2(p); p = m * p * 2.03 + float2(13.7, 7.1); a *= 0.5; }
    return s * (1.0 / 0.9375);
}

fragment float4 globe_oceanFS(OOut in [[stage_in]], constant GU& u [[buffer(0)]], texture2d<float> isl [[texture(0)]],
                              constant EclU& ecl [[buffer(7)]], depth2d<float> eclCarte [[texture(7)]]) {
    float t = u.island.x;
    float dist = length(u.camPos.xyz - in.wp);
    float2 g = gWaveGrad(in.wp.xz, t) / (1.0 + dist * 0.0015);
    float3 n = normalize(float3(-g.x, 1.0, -g.y));
    float th = gIslandH(isl, in.wp.xz, u.island.z);
    float th0 = th;
    th -= u.story.x;
    float depth = max(-th, 0.0);
    float3 V = normalize(u.camPos.xyz - in.wp);
    float3 R = reflect(-V, n);
    R.y = abs(R.y);
    float3 sky = ecl_ciel(ecl, R, gIslandSky(R, u));
    float fres = 0.02 + 0.98 * pow(1.0 - saturate(dot(n, V)), 5.0);
    float sh = exp(-depth * 0.22);
    float3 S = u.sunDir.xyz;
    float shO = mix(1.0, ecl_ombre(eclCarte, ecl, in.wp, float3(0.0, 1.0, 0.0)), ecl.soleil.w);   // ECL : ombre du radeau sur l'eau
    float3 body = mix(float3(0.0, 0.035, 0.11), float3(0.04, 0.50, 0.52), sh) * (u.sunDir.w * 0.35 * max(S.y, 0.0) * shO + 0.15)
                + (ecl_lave(ecl, in.wp, n) + ecl_eclair(ecl, n)) * 0.08;
    float3 col = mix(body, sky, fres);
    col += float3(1.0, 0.92, 0.8) * pow(max(dot(R, S), 0.0), 600.0) * 30.0 * shO;
    // écume du rivage : bandes qui suivent la profondeur (vagues qui lèchent la plage), déformées
    // par un fbm tourné à faible gain, dentelle continue, anticrénelage par fwidth().
    float2 fp = in.wp.xz;
    float2 warp = float2(gFoamFbm(fp * 0.07 + float2(0.0, t * 0.05)), gFoamFbm(fp * 0.07 + float2(5.2, 1.3) - t * 0.04)) - 0.5;
    float ph = t * 1.3 - depth * 14.0 + (gFoamFbm(fp * 0.11 + warp * 3.0) - 0.5) * 3.0;
    float band = mix(0.5, 0.5 + 0.5 * sin(ph), saturate(1.5 - fwidth(ph) * 0.8));
    float lace = smoothstep(0.30, 0.72, gFoamFbm(fp * 0.45 + warp * 4.0 + t * float2(0.03, -0.02)));
    lace = mix(0.6, lace, saturate(1.0 - dist / 900.0));
    float foam = smoothstep(0.35, 0.02, depth) * (0.3 + 0.7 * band) * (0.35 + 0.65 * lace) * 0.75;
    col = mix(col, float3(1.1), saturate(foam));
    // remous au-dessus de l'île engloutie : eau boueuse continue + traînées d'écume (fbm tourné et déformé)
    float churn = smoothstep(-6.0, 2.0, th0) * saturate(u.story.x / 20.0) * (1.0 - saturate((u.story.x - 300.0) / 40.0));
    float2 cp = in.wp.xz * 0.05;
    float2 cw = float2(gFoamFbm(cp * 0.5 + float2(t * 0.07, 3.1)), gFoamFbm(cp * 0.5 + float2(8.3, -t * 0.05))) - 0.5;
    float n1 = gFoamFbm(cp + cw * 1.6 + float2(t * 0.35, -t * 0.21));
    float n2 = gFoamFbm(cp * 2.3 + cw * 2.2 + float2(-t * 0.27, t * 0.31) + 4.7);
    // adouci (Julien 11 h 57) : seuil plus haut et plus étroit, plus de poids à l'octave fine, blanc < 1 (le bloom
    // ne l'étale plus), opacité réduite, atténuation au loin ; ondulations et normales inchangées
    float cf = smoothstep(0.62, 0.80, 0.45 * n1 + 0.55 * n2) * churn * (1.0 - 0.5 * saturate(dist / 800.0));
    float silt = smoothstep(0.25, 0.75, gFoamFbm(cp * 0.6 + cw * 0.8 + 2.0));
    col = mix(col, float3(0.25, 0.2, 0.12), churn * (0.15 + 0.25 * silt));
    col = mix(col, float3(0.88), cf * 0.5);
    foam = max(foam, cf * 0.6);
    float alpha = mix(0.45, 1.0, 1.0 - sh);
    alpha = max(max(alpha, saturate(foam)), fres);
    float fog = 1.0 - exp(-dist * 0.00006);
    col = mix(col, float3(0.68, 0.80, 0.95) * 0.95, fog);
    return float4(col, alpha);
}

struct WIn { packed_float3 p; float s; float t; };
struct WOut { float4 pos [[position]]; float3 wp; float s; float t; };

vertex WOut globe_wfVS(uint vid [[vertex_id]], const device WIn* v [[buffer(0)]], constant GU& u [[buffer(1)]]) {
    WOut o;
    o.wp = (u.islandModel * float4(float3(v[vid].p), 1.0)).xyz;
    o.s = v[vid].s;
    o.t = v[vid].t;
    o.pos = u.viewProj * float4(o.wp, 1.0);
    return o;
}

fragment float4 globe_wfFS(WOut in [[stage_in]], constant GU& u [[buffer(0)]]) {
    float time = u.island.x;
    float streak = gNoise2(float2(in.t * 14.0, in.s * 5.0 - time * 3.2)) * 0.6
                 + gNoise2(float2(in.t * 37.0, in.s * 11.0 - time * 5.5)) * 0.4;
    float edge = smoothstep(0.0, 0.18, in.t) * smoothstep(1.0, 0.82, in.t);
    float a = edge * (0.45 + 0.55 * smoothstep(0.3, 0.8, streak));
    a *= smoothstep(0.0, 0.04, in.s);
    float3 col = mix(float3(0.75, 0.85, 0.9), float3(1.0), streak) * (u.sunDir.w * 0.45 + 0.35);
    a = saturate(a) * 0.9;
    return float4(col * a, a);
}

struct MOut { float4 pos [[position]]; float2 q; float a; };

vertex MOut globe_mistVS(uint vid [[vertex_id]], uint iid [[instance_id]], constant GU& u [[buffer(1)]]) {
    float2 c = gCorners[vid];
    float fi = float(iid);
    float h1 = gHash2(float2(fi, 1.3)), h2 = gHash2(float2(fi, 7.1)), h3 = gHash2(float2(fi, 3.7));
    float life = fract(u.island.x * (0.25 + 0.2 * h3) + h1);
    float ang = h2 * 6.2831853;
    float rad = (0.5 + 4.0 * life) * (0.4 + h3);
    float3 p = (u.islandModel * float4(u.wfBottom.xyz, 1.0)).xyz + float3(cos(ang) * rad, 0.3 + life * 5.0, sin(ang) * rad);
    float size = 0.8 + life * 3.5;
    p += (u.camRight.xyz * c.x + u.camUp.xyz * c.y) * size;
    MOut o;
    o.pos = u.viewProj * float4(p, 1.0);
    o.q = c;
    o.a = (1.0 - life) * smoothstep(0.0, 0.1, life) * 0.22 * saturate(1.0 - u.story.x / 12.0);
    return o;
}

fragment float4 globe_mistFS(MOut in [[stage_in]], constant GU& u [[buffer(0)]]) {
    float r = dot(in.q, in.q);
    float a = in.a * saturate(1.0 - r);
    float3 col = float3(1.0) * (u.sunDir.w * 0.5 + 0.4);
    return float4(col * a, a);
}
struct PIn { packed_float3 p; packed_float3 n; packed_float3 c; };
struct POut { float4 pos [[position]]; float3 wp; float3 n; float3 c; };

vertex POut globe_palmVS(uint vid [[vertex_id]], const device PIn* v [[buffer(0)]], constant GU& u [[buffer(1)]]) {
    POut o;
    o.wp = float3(v[vid].p);
    o.n = float3(v[vid].n);
    o.c = float3(v[vid].c);
    o.pos = u.viewProj * float4(o.wp, 1.0);
    return o;
}

fragment float4 globe_palmFS(POut in [[stage_in]], constant GU& u [[buffer(0)]], bool front [[front_facing]],
                             constant EclU& ecl [[buffer(7)]], depth2d<float> eclCarte [[texture(7)]]) {
    float3 n = normalize(in.n);
    float3 V = normalize(u.camPos.xyz - in.wp);
    float3 S = u.sunDir.xyz;
    if (dot(n, S) < 0.0) n = -n;                      // feuilles translucides : éclairées des deux côtés (comme avant)
    EclLum el = ecl_eclairer(ecl, eclCarte, in.wp, n, n, V, u.sunDir.w, 0.25, 0.0, 1.0, 0.55);
    float3 col = in.c * el.diffus;
    float dist = length(u.camPos.xyz - in.wp);
    col = mix(col, float3(0.68, 0.80, 0.95) * 0.95, 1.0 - exp(-dist * 0.00006));
    return float4(col, 1.0);
}

// ---------------------------------------------------------------- jalon D : maillages texturés
struct SIn { packed_float3 p; packed_float3 n; packed_float2 uv; packed_float3 c; float mat; };
struct DU { float4x4 model; float4x4 nrm; float4 tint; float4 params; };   // params : matériau forcé (-1 = sommet), émissif
struct SOut { float4 pos [[position]]; float3 wp; float3 lp; float3 n; float2 uv; float3 c; float mat; float emis; };

vertex SOut globe_meshVS(uint vid [[vertex_id]], const device SIn* v [[buffer(0)]], constant GU& u [[buffer(1)]], constant DU& d [[buffer(2)]],
                         const device float4* ventPoids [[buffer(5)]], constant VentU& vent [[buffer(6)]]) {
    SOut o;
    o.lp = float3(v[vid].p);
    o.wp = (d.model * float4(o.lp, 1.0)).xyz;
    o.wp += vent_arbre(vent, ventPoids[vid], o.wp, v[vid].mat);   // VENT : cocotiers (poids nuls = immobile)
    o.n = normalize((d.nrm * float4(float3(v[vid].n), 0.0)).xyz);
    o.uv = float2(v[vid].uv);
    o.c = float3(v[vid].c) * d.tint.rgb;
    o.mat = d.params.x >= 0.0 ? d.params.x : v[vid].mat;
    o.emis = d.params.y;
    o.pos = u.viewProj * float4(o.wp, 1.0);
    return o;
}

fragment float4 globe_meshFS(SOut in [[stage_in]], constant GU& u [[buffer(0)]], bool front [[front_facing]],
                             texture2d_array<float> alb [[texture(0)]], texture2d_array<float> nrm [[texture(1)]],
                             constant EclU& ecl [[buffer(7)]], depth2d<float> eclCarte [[texture(7)]]) {
    uint m = uint(in.mat + 0.5);
    float3 N = normalize(in.n);
    float3 V = normalize(u.camPos.xyz - in.wp);
    if (dot(N, V) < 0.0 && (m == 5u)) N = -N;     // feuilles : deux faces
    float3 a; float specK = 0.04; float shin = 16.0; float wrap = 0.0; float3 emis = float3(0.0);
    if (m == 10u) {
        a = float3(0.05); emis = gLava(in.lp.xz * 4.0, u.island.x) * 1.5;
    } else if (m == 11u) {
        a = in.c; specK = 0.45; shin = 90.0;
    } else {
        float2 uv = m <= 3u ? in.lp.xz / 3.2 : in.uv;
        float4 t = alb.sample(gRep, uv, m);
        a = (m == 6u || m == 7u || m == 8u) ? t.rgb * 2.0 * in.c : t.rgb * in.c;
        if (m == 0u) a *= float3(1.22, 1.12, 0.98);
        float3 ts = nrm.sample(gRep, uv, m).xyz * 2.0 - 1.0;
        float3 dp1 = dfdx(in.wp), dp2 = dfdy(in.wp);
        float2 du1 = dfdx(uv), du2 = dfdy(uv);
        float3 dp2perp = cross(dp2, N), dp1perp = cross(N, dp1);
        float3 T = dp2perp * du1.x + dp1perp * du2.x;
        float3 B = dp2perp * du1.y + dp1perp * du2.y;
        float inv = rsqrt(max(dot(T, T), dot(B, B)) + 1e-12);
        float bumpK = (m == 8u) ? 0.8 : ((m == 7u) ? 0.35 : 1.0);
        N = normalize(N + (T * inv * ts.x + B * inv * ts.y) * bumpK);
        if (m == 7u) { specK = 0.05; shin = 24.0; wrap = 0.35; }
        if (m == 5u) { specK = 0.08; shin = 30.0; wrap = 0.45; }
        if (m == 6u || m == 8u) { specK = 0.02; shin = 8.0; wrap = 0.2; }
    }
    float rim = pow(1.0 - saturate(dot(N, V)), 3.0) * 0.12;
    float3 ng = normalize(in.n);
    if (dot(ng, V) < 0.0 && m == 5u) ng = -ng;
    EclLum el = ecl_eclairer(ecl, eclCarte, in.wp, ng, N, V, u.sunDir.w, wrap, specK, shin, 0.93);   // ECL
    float3 col = a * (el.diffus + rim) + el.speculaire;
    col += emis + a * in.emis * 2.0;
    float dist = length(u.camPos.xyz - in.wp);
    col = mix(col, float3(0.68, 0.80, 0.95) * 0.95, 1.0 - exp(-dist * 0.00006));
    return float4(col, 1.0);
}

// ---------------------------------------------------------------- jalon E : personnages v2 (TGM1, 32 octets, atlas)
struct PVIn { packed_float3 p; packed_float3 n; float2 uv; };
struct PVOut { float4 pos [[position]]; float3 wp; float3 n; float2 uv; float alpha; };
constexpr sampler gAtlas(filter::linear, mip_filter::linear, address::clamp_to_edge, max_anisotropy(8));

vertex PVOut globe_persoVS(uint vid [[vertex_id]], const device PVIn* v [[buffer(0)]], constant GU& u [[buffer(1)]], constant DU& d [[buffer(2)]]) {
    PVOut o;
    o.wp = (d.model * float4(float3(v[vid].p), 1.0)).xyz;
    o.n = normalize((d.nrm * float4(float3(v[vid].n), 0.0)).xyz);
    o.uv = v[vid].uv;
    o.alpha = d.params.x;
    o.pos = u.viewProj * float4(o.wp, 1.0);
    return o;
}

fragment float4 globe_persoFS(PVOut in [[stage_in]], constant GU& u [[buffer(0)]], texture2d<float> atlas [[texture(0)]],
                              constant EclU& ecl [[buffer(7)]], depth2d<float> eclCarte [[texture(7)]]) {
    float4 t = atlas.sample(gAtlas, in.uv);
    float3 a = t.rgb;
    float3 N = normalize(in.n);
    float3 V = normalize(u.camPos.xyz - in.wp);
    if (dot(N, V) < 0.0) N = -N;                       // coques fines (vêtements, palmes) : deux faces
    float wrap = 0.3;
    float gloss = in.alpha < 0.99 ? 0.5 : 0.06;         // Jell-O brillant
    float shin = in.alpha < 0.99 ? 120.0 : 28.0;
    float rim = pow(1.0 - saturate(dot(N, V)), 3.0) * 0.15;
    EclLum el = ecl_eclairer(ecl, eclCarte, in.wp, N, N, V, u.sunDir.w, wrap, gloss, shin, 1.0);   // ECL
    float3 col = a * (el.diffus + rim) + el.speculaire;
    float dist = length(u.camPos.xyz - in.wp);
    col = mix(col, float3(0.68, 0.80, 0.95) * 0.95, 1.0 - exp(-dist * 0.00006));
    float alpha = in.alpha * (in.alpha < 0.99 ? t.a : 1.0);
    return float4(col * alpha, alpha);                  // prémultiplié
}

// Fumée / cendres / bombes de lave du volcan (placeholder ; contrib/particules les remplacera).
struct KOut { float4 pos [[position]]; float2 q; float a; float hot; };
vertex KOut globe_smokeVS(uint vid [[vertex_id]], uint iid [[instance_id]], constant GU& u [[buffer(1)]]) {
    float2 c = gCorners[vid];
    float fi = float(iid);
    float h1 = gHash2(float2(fi, 2.3)), h2 = gHash2(float2(fi, 5.1)), h3 = gHash2(float2(fi, 9.7));
    float3 crater = (u.islandModel * float4(u.volcano.xyz, 1.0)).xyz;
    KOut o;
    float3 p; float size; float a;
    if (iid < 60u) {      // bombes de lave
        float life = fract(u.island.x * (0.35 + 0.3 * h3) + h1);
        float ang = h2 * 6.2831853;
        float3 v0 = float3(cos(ang) * (20.0 + 40.0 * h3), 90.0 + 60.0 * h1, sin(ang) * (20.0 + 40.0 * h3));
        float tt = life * 5.0;
        p = crater + v0 * tt + float3(0.0, -9.8 * 0.5 * tt * tt * 1.6, 0.0);
        size = 2.5 + 2.0 * h2;
        a = (1.0 - life) * 0.9;
        o.hot = 1.0;
    } else {              // panache
        float life = fract(u.island.x * (0.04 + 0.03 * h3) + h1);
        float ang = h2 * 6.2831853;
        float rad = (10.0 + 90.0 * life) * (0.4 + h3);
        p = crater + float3(cos(ang) * rad + life * 160.0, 10.0 + life * 520.0, sin(ang) * rad + life * 60.0);
        size = 25.0 + life * 140.0;
        a = (1.0 - life) * smoothstep(0.0, 0.08, life) * 0.42;
        o.hot = 0.0;
    }
    a *= u.story.z;
    p += (u.camRight.xyz * c.x + u.camUp.xyz * c.y) * size;
    o.pos = u.viewProj * float4(p, 1.0);
    o.q = c;
    o.a = a;
    return o;
}
fragment float4 globe_smokeFS(KOut in [[stage_in]], constant GU& u [[buffer(0)]]) {
    float r = dot(in.q, in.q);
    if (in.hot > 0.5) {
        float a = in.a * saturate(1.0 - r) ;
        return float4(float3(6.0, 2.2, 0.5) * a, a);
    }
    float n = gNoise2(in.q * 2.0 + in.a * 10.0);
    float a = in.a * saturate(1.0 - r) * (0.6 + 0.4 * n);
    float3 col = mix(float3(0.10, 0.09, 0.085), float3(0.38, 0.36, 0.34), n) * (u.sunDir.w * 0.45 + 0.25);
    return float4(col * a, a);
}
\(ventMetalVegetation)
// ---- GLOBE_METAL_END ----
"""
