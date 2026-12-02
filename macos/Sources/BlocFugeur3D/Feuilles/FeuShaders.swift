// FeuShaders.swift — Tetris Gilligan 3D, décor de feuilles tropicales (prototype contrib/feuilles).
// Source Metal compilée à l'exécution (MTLDevice.makeLibrary(source:)), comme globeMetalSource.
// Tous les symboles commencent par « feu »/« Feu » pour éviter les collisions.
let feuMetalSource = #"""
#include <metal_stdlib>
using namespace metal;

struct FeuU {
    float4x4 viewProj;
    float4 camPos;    // xyz, temps (s)
    float4 camRight;  // xyz
    float4 camUp;     // xyz
    float4 camFwd;    // xyz, hauteur du sol pour les feuilles « ambiantes »
    float4 sunDir;    // xyz vers le soleil, intensité
    float4 wind;      // xyz vent moyen (m/s), force des rafales 0..1
    float4 params;    // dt, échelle des feuilles, opacité globale, nombre de feuilles
    float4 params2;   // nombre d'émetteurs, part ambiante, durée de vie min, max
    float4 ambient;   // distance min, max, tan(demi-champ X), tan(demi-champ Y)
    float4 skyCol;    // rgb ciel (linéaire), densité du brouillard
    float4 sunCol;    // rgb soleil (linéaire), éclair/flash additionnel
};

// pos: xyz, âge · vel: xyz, durée de vie · rot: quaternion · info: type, taille, variation, génération
// angv: vitesse angulaire xyz, phase · ext: sol y, âge à l'atterrissage (-1 = en vol), opacité, -
struct FeuP { float4 pos; float4 vel; float4 rot; float4 info; float4 angv; float4 ext; };

static float feu_h(uint n) {
    n = (n << 13U) ^ n; n = n * (n * n * 15731U + 789221U) + 1376312589U;
    return float(n & 0x7fffffffU) / float(0x7fffffff);
}
static float feu_r(uint seed, uint gen, uint k) { return feu_h(seed * 1973U + gen * 9277U + k * 26699U + 7U); }
static float3 feu_qrot(float4 q, float3 v) { float3 t = 2.0 * cross(q.xyz, v); return v + q.w * t + cross(q.xyz, t); }
static float4 feu_qmul(float4 a, float4 b) { return float4(a.w * b.xyz + b.w * a.xyz + cross(a.xyz, b.xyz), a.w * b.w - dot(a.xyz, b.xyz)); }
static float4 feu_qrand(float a, float b, float c) {
    float s1 = sqrt(1.0 - a), s2 = sqrt(a), t1 = 2.0 * M_PI_F * b, t2 = 2.0 * M_PI_F * c;
    return float4(s1 * sin(t1), s1 * cos(t1), s2 * sin(t2), s2 * cos(t2));
}

// Vent : moyenne + rafales lentes + turbulence (sommes de sinus, pas de texture).
static float3 feu_vent(float3 p, float t, constant FeuU& u) {
    float g = u.wind.w;
    float gust = 1.0 + g * (0.6 * sin(t * 0.53 + p.x * 0.031 + p.z * 0.017) * sin(t * 0.21 + 1.3) + 0.4 * sin(t * 1.7 + p.x * 0.11));
    float3 turb = float3(sin(p.y * 0.37 + t * 1.3) + sin(p.z * 0.23 - t * 0.9),
                         0.7 * sin(p.x * 0.29 + t * 1.1) * cos(p.z * 0.31 + t * 0.7),
                         sin(p.x * 0.27 - t * 1.2) + cos(p.y * 0.41 + t * 0.8));
    return u.wind.xyz * gust + turb * (0.55 + 0.6 * g) * length(u.wind.xyz) * 0.35;
}

static void feu_naitre(thread FeuP& P, uint id, constant FeuU& u, constant float4* em) {
    uint gen = uint(P.info.w) + 1U;
    float3 pos; float gy;
    bool amb = feu_r(id, gen, 0) < u.params2.y || u.params2.x < 1.0;
    if (!amb) {
        uint n = uint(u.params2.x);
        uint e = min(uint(feu_r(id, gen, 1) * float(n)), n - 1U);
        float4 E = em[e];
        float a = feu_r(id, gen, 2) * 2.0 * M_PI_F, rr = sqrt(feu_r(id, gen, 3)) * 3.2;
        pos = E.xyz + float3(cos(a) * rr, (feu_r(id, gen, 4) - 0.3) * 1.6, sin(a) * rr);
        gy = E.w;
    } else {
        float d = mix(u.ambient.x, u.ambient.y, pow(feu_r(id, gen, 5), 0.8));
        float sv = dot(u.wind.xyz, u.camRight.xyz) >= 0.0 ? 1.0 : -1.0;    // côté de l'écran d'où vient le vent
        float x = (feu_r(id, gen, 6) * 2.6 - 1.6) * d * u.ambient.z * sv;
        float y = d * u.ambient.w + 1.0 + feu_r(id, gen, 7) * 5.0;
        pos = u.camPos.xyz + u.camFwd.xyz * d + u.camRight.xyz * x + float3(0.0, y, 0.0);
        gy = u.camFwd.w;
    }
    float r = feu_r(id, gen, 8);
    float type = r < 0.34 ? 0.0 : (r < 0.54 ? 1.0 : (r < 0.74 ? 2.0 : 3.0));
    float life = mix(u.params2.z, u.params2.w, feu_r(id, gen, 9));
    P.pos = float4(pos, 0.0);
    P.vel = float4(feu_vent(pos, u.camPos.w, u) * 0.4 + (float3(feu_r(id, gen, 10), feu_r(id, gen, 11), feu_r(id, gen, 12)) - 0.5) * 0.6, life);
    P.rot = feu_qrand(feu_r(id, gen, 13), feu_r(id, gen, 14), feu_r(id, gen, 15));
    P.info = float4(type, (0.75 + 0.5 * feu_r(id, gen, 16)) * u.params.y, feu_r(id, gen, 17), float(gen));
    P.angv = float4((float3(feu_r(id, gen, 18), feu_r(id, gen, 19), feu_r(id, gen, 20)) - 0.5) * 3.0, feu_r(id, gen, 21) * 6.2832);
    P.ext = float4(gy, -1.0, 0.0, 0.0);
}

kernel void feu_simuler(device FeuP* ps [[buffer(0)]], constant FeuU& u [[buffer(1)]],
                        constant float4* em [[buffer(2)]], uint id [[thread_position_in_grid]]) {
    if (id >= uint(u.params.w)) return;
    FeuP P = ps[id];
    float dt = u.params.x, t = u.camPos.w;
    if (P.vel.w <= 0.0) {                       // première image : départs étalés dans le temps
        feu_naitre(P, id, u, em);
        P.pos.w = -feu_r(id, 0U, 30U) * P.vel.w;
    }
    P.pos.w += dt;
    if (P.pos.w < 0.0) { P.ext.z = 0.0; ps[id] = P; return; }
    bool landed = P.ext.y >= 0.0;
    // recyclage : fin de vie, posée depuis 2,5 s, ou trop loin de la caméra (la caméra du jeu bouge beaucoup)
    bool loin = length(P.pos.xyz - u.camPos.xyz) > u.ambient.y * 4.0;
    if (P.pos.w > P.vel.w || (landed && P.pos.w - P.ext.y > 2.5) || loin) {
        feu_naitre(P, id, u, em); landed = false;
    }
    uint type = uint(P.info.x);
    if (!landed) {
        // Coefficients par type : traînée normale (kn), tangentielle (kt), alignement (ka), culbute (kf)
        float kn = type == 0U ? 5.0 : (type == 1U ? 7.0 : (type == 2U ? 5.5 : 9.0));
        float kt = 0.22, ka = 3.5, kf = type == 3U ? 7.0 : 3.0, damp = 1.1;
        float3 v = P.vel.xyz, w = P.angv.xyz, p = P.pos.xyz; float4 q = P.rot;
        float h = dt * 0.5;
        for (int s = 0; s < 2; s++) {
            float ts = t + float(s) * h;
            float3 n = feu_qrot(q, float3(0, 0, 1)), L = feu_qrot(q, float3(0, 1, 0));
            float3 vr = v - feu_vent(p, ts, u);
            float vn = dot(vr, n); float3 vt = vr - vn * n;
            float3 acc = float3(0, -9.81, 0) - kn * vn * fabs(vn) * n - kt * vt * length(vt);
            float sp = length(vr) + 1e-4; float3 d = vr / sp;
            float sg = vn >= 0.0 ? 1.0 : -1.0;
            // la feuille cherche à se mettre de face au flux, avec dépassement -> balancement « feuille morte »
            float3 alpha = cross(n, sg * d) * ka * min(sp * sp, 30.0) - damp * w;
            // culbute autour de l'axe long + bruit (vrille)
            alpha += L * kf * sin(ts * (2.3 + 1.7 * P.info.z) + P.angv.w)
                   + float3(sin(ts * 3.1 + P.info.z * 40.0), sin(ts * 2.7 + P.info.z * 17.0), cos(ts * 3.7 + P.info.z * 29.0)) * 1.5;
            w += alpha * h;
            float wl = length(w); if (wl > 14.0) w *= 14.0 / wl;
            q = normalize(q + 0.5 * h * feu_qmul(float4(w, 0.0), q));
            v += acc * h;
            float vl = length(v); if (vl > 25.0) v *= 25.0 / vl;
            p += v * h;
        }
        if (p.y <= P.ext.x) { p.y = P.ext.x; P.ext.y = P.pos.w; v = 0.0; w = 0.0; }
        P.pos.xyz = p; P.vel.xyz = v; P.angv.xyz = w; P.rot = q;
    }
    float age = P.pos.w, life = P.vel.w;
    float op = smoothstep(0.0, 0.6, age) * (1.0 - smoothstep(life - 1.5, life, age));
    if (P.ext.y >= 0.0) op *= 1.0 - smoothstep(0.3, 2.5, age - P.ext.y);
    P.ext.z = op;
    ps[id] = P;
}

// ---------- Rendu ----------
constant uint FEU_NX = 4U, FEU_NY = 8U;     // 4 × 8 cases = 64 triangles par feuille (courbure + battement)

struct FeuVOut {
    float4 pos [[position]];
    float2 uv; float3 n; float3 wp;
    float type [[flat]]; float fade [[flat]]; float var [[flat]];
};

static float2 feu_dims(uint t) {
    return t == 0U ? float2(0.50, 1.55) : (t == 1U ? float2(0.80, 1.00) : (t == 2U ? float2(0.62, 1.70) : float2(0.26, 0.38)));
}

vertex FeuVOut feu_feuilleVS(uint vid [[vertex_id]], uint iid [[instance_id]],
                             const device FeuP* ps [[buffer(0)]], constant FeuU& u [[buffer(1)]]) {
    FeuP P = ps[iid]; FeuVOut o;
    uint cell = vid / 6U, c = vid % 6U, cx = cell % FEU_NX, cy = cell / FEU_NX;
    uint2 k = c == 0U ? uint2(0, 0) : ((c == 1U || c == 3U) ? uint2(1, 0) : (c == 4U ? uint2(1, 1) : uint2(0, 1)));
    float uu = float(cx + k.x) / float(FEU_NX), vv = float(cy + k.y) / float(FEU_NY);
    uint t = uint(P.info.x);
    float2 dim = feu_dims(t) * P.info.y;
    float curl = t == 0U ? 0.30 : (t == 1U ? 0.10 : (t == 2U ? 0.32 : 0.22));
    float cup = t == 1U ? 0.22 : 0.30;
    curl *= (0.6 + 0.8 * P.info.z);
    float speed = min(length(P.vel.xyz), 3.0) / 3.0;
    float fl = sin(vv * 5.0 + u.camPos.w * (7.0 + 3.0 * P.info.z) + P.angv.w) * 0.05 * dim.y * speed * vv;
    float x = (uu - 0.5) * dim.x, y = (vv - 0.5) * dim.y;
    float z = curl * dim.y * 2.0 * (vv - 0.5) * (vv - 0.5) + cup * dim.x * 2.0 * (uu - 0.5) * (uu - 0.5) + fl;
    float3 ln = normalize(float3(-4.0 * cup * (uu - 0.5), -4.0 * curl * (vv - 0.5), 1.0));
    float3 wp = P.pos.xyz + feu_qrot(P.rot, float3(x, y, z));
    o.wp = wp; o.n = feu_qrot(P.rot, ln);
    o.uv = float2(uu - 0.5, vv);
    o.type = float(t); o.fade = P.ext.z * u.params.z; o.var = P.info.z;
    float dcam = length(wp - u.camPos.xyz);
    o.fade *= smoothstep(1.5, 4.0, dcam);
    o.pos = (o.fade <= 0.002 || P.pos.w < 0.0) ? float4(2.0, 2.0, 2.0, 1.0) : u.viewProj * float4(wp, 1.0);
    return o;
}

// Forme de la feuille dans (x ∈ [-0.5, 0.5] en travers, y ∈ [0, 1] de la tige à la pointe).
// Renvoie le masque (1 = dedans) ; nerv = force des nervures (assombrit/éclaircit).
static float feu_forme(uint t, float2 uv, float var, thread float& nerv, thread float& bord) {
    float x = uv.x, y = uv.y, ax = fabs(x);
    nerv = 0.0; bord = 0.0;
    if (t == 0U) {                     // fragment de palme de cocotier : rachis + folioles en peigne
        if (ax < 0.028 && y < 0.99) { nerv = 1.0; return 1.0; }
        float e = 0.5 * smoothstep(0.03, 0.16, y) * (1.0 - 0.72 * y);
        float s = y * 15.0 - ax * 4.5 + var * 3.0;
        float f = fract(s);
        float tip = 1.0 - 0.35 * f;      // pointe de chaque foliole
        if (ax < e * tip && f < 0.66 && y > 0.04) { nerv = smoothstep(0.03, 0.0, fabs(f - 0.33)) * 0.6; bord = ax / max(e, 1e-3); return 1.0; }
        return 0.0;
    } else if (t == 1U) {              // monstera : cœur pointu, fentes profondes et trous
        float2 p = float2(x / 0.5, (y - 0.42) / 0.58);
        float r = length(p), th = atan2(p.x, p.y);         // th = 0 vers la pointe
        float R = (0.64 + 0.36 * pow(cos(th * 0.5), 6.0)) * (1.0 - 0.45 * smoothstep(2.6, 3.14, fabs(th)));
        if (r > R) return 0.0;
        float q = fract(fabs(th) / M_PI_F * 5.0 + 0.1 + var * 0.1);
        if (q < 0.10 && r > 0.40 * R && fabs(th) > 0.3 && fabs(th) < 2.7) return 0.0;      // fentes
        if (var > 0.3 && fabs(q - 0.55) < 0.07 && fabs(r - 0.33 * R) < 0.06 && fabs(th) > 0.5 && fabs(th) < 2.4) return 0.0; // trous
        if (fabs(p.x) < 0.035 && p.y > -0.7) nerv = 1.0;
        else nerv = smoothstep(0.03, 0.0, fabs(q - 0.55)) * 0.6 * step(0.12, r);
        bord = r / R;
        return 1.0;
    } else if (t == 2U) {              // bananier : grand ovale, nervure centrale, déchirures latérales
        float e = 0.5 * pow(sin(M_PI_F * clamp(y * 0.96 + 0.02, 0.0, 1.0)), 0.55);
        if (ax > e) return 0.0;
        if (ax < 0.035) { nerv = 1.0; return 1.0; }
        float li = floor(y * 17.0), lf = fract(y * 17.0 - ax * 1.2);
        float hh = fract(sin(li * 12.9898 + var * 78.233) * 43758.5453);
        if (hh < 0.5 && lf < 0.07 && ax > 0.06 + 0.3 * fract(hh * 7.13)) return 0.0;
        nerv = (0.5 + 0.5 * sin(y * 150.0 - ax * 40.0)) * 0.25;
        bord = ax / e;
        return 1.0;
    } else {                           // petite feuille ovale dentelée (verte, jaune ou séchée)
        float e = 0.5 * sin(M_PI_F * pow(clamp(y, 0.0, 1.0), 0.8)) * (1.0 - 0.25 * y) * (0.93 + 0.07 * sin(y * 40.0));
        if (ax > e || y < 0.05) { if (ax < 0.03) { nerv = 1.0; return 1.0; } return 0.0; }
        if (ax < 0.03) nerv = 1.0; else nerv = smoothstep(0.05, 0.0, fabs(fract(y * 6.0 - ax * 2.0) - 0.5)) * 0.4;
        bord = ax / max(e, 1e-3);
        return 1.0;
    }
}

static float3 feu_couleur(uint t, float var) {
    if (t == 0U) return var > 0.78 ? float3(0.55, 0.40, 0.12) : mix(float3(0.13, 0.34, 0.04), float3(0.27, 0.46, 0.06), var);
    if (t == 1U) return mix(float3(0.05, 0.22, 0.035), float3(0.09, 0.32, 0.05), var);
    if (t == 2U) return var > 0.85 ? float3(0.36, 0.33, 0.08) : mix(float3(0.22, 0.48, 0.06), float3(0.34, 0.56, 0.08), var);
    if (var < 0.45) return mix(float3(0.10, 0.30, 0.04), float3(0.22, 0.42, 0.05), var / 0.45);
    if (var < 0.75) return float3(0.62, 0.48, 0.05);
    return float3(0.45, 0.18, 0.04);
}

static float4 feu_ombrer(FeuVOut in, bool front, constant FeuU& u) {
    uint t = uint(in.type);
    float nerv, bord;
    if (feu_forme(t, in.uv, in.var, nerv, bord) < 0.5) discard_fragment();
    // fondu tramé (garde l'écriture de profondeur, pas de tri)
    float2 sp = in.pos.xy;
    float dith = fract(52.9829189 * fract(dot(sp, float2(0.06711056, 0.00583715))));
    if (dith > in.fade) discard_fragment();
    float3 base = feu_couleur(t, in.var);
    base = mix(base, base * float3(1.25, 1.35, 0.55) + float3(0.04, 0.03, 0.0), nerv * 0.55);   // nervures plus claires
    base = mix(base, base * 0.75 + float3(0.05, 0.03, 0.0), smoothstep(0.75, 1.0, bord) * 0.5);    // bord légèrement bruni
    float3 N = normalize(front ? in.n : -in.n);
    float3 L = normalize(u.sunDir.xyz), V = normalize(u.camPos.xyz - in.wp);
    if (!front) base = mix(base, float3(dot(base, float3(0.33))), 0.2) * 1.12;                     // envers plus pâle
    float diff = max(dot(N, L), 0.0);
    float trans = max(dot(-N, L), 0.0) * 0.55;                                                     // lumière à travers la feuille
    float spec = pow(max(dot(reflect(-L, N), V), 0.0), t == 1U ? 28.0 : 14.0) * (t == 1U ? 0.35 : 0.12);
    float3 col = base * (u.sunCol.rgb * u.sunDir.w * (diff + trans * float3(1.1, 1.3, 0.5)) + u.skyCol.rgb * 0.55)
               + u.sunCol.rgb * spec * u.sunDir.w + base * u.sunCol.w;
    float fog = 1.0 - exp(-length(u.camPos.xyz - in.wp) * u.skyCol.w);
    col = mix(col, u.skyCol.rgb, fog);
    return float4(col, 1.0);
}

// Cible HDR linéaire (rgba16Float de GlobeRenderer).
fragment float4 feu_feuilleFS(FeuVOut in [[stage_in]], bool front [[front_facing]], constant FeuU& u [[buffer(1)]]) {
    return feu_ombrer(in, front, u);
}
// Variante pour une cible sRGB non linéaire (banc d'essai : fond = capture PNG).
fragment float4 feu_feuilleFS_srgb(FeuVOut in [[stage_in]], bool front [[front_facing]], constant FeuU& u [[buffer(1)]]) {
    float4 c = feu_ombrer(in, front, u);
    return float4(pow(clamp(c.rgb, 0.0, 1.0), float3(1.0 / 2.2)), 1.0);
}
"""#
