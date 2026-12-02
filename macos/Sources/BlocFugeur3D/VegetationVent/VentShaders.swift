// VentShaders.swift — code Metal du vent, injecté dans globeMetalSource par le patch d'intégration :
//   ventMetalPrelude    : juste après \(eclMetalPrelude) (utilisé par globe_meshVS : cocotiers ; et par la passe d'ombre)
//   ventMetalVegetation : juste avant « // ---- GLOBE_METAL_END ---- » (utilise GU, gRep, gTile, EclU, ecl_eclairer)
// Les formules sont recopiées à l'identique dans VentModele (miroirs CPU testés).

let ventMetalPrelude = """
// ---------------------------------------------------------------- VENT (contrib/vegetation-vent)
struct VentU {
    float4 vent;     // xyz : vent moyen (m/s, monde) ; w : rafales 0..1  (= float4 wind de contrib/feuilles)
    float4 temps;    // temps (s), séisme 0..1, amplitude arbres, amplitude herbes
    float4 params;   // flottement des palmes, frémissement des folioles, distance de l'herbe (m), actif
    float4 extra;    // tempête 0..1
};

// Même rafale que feu_vent (contrib/feuilles) : feuilles qui tombent et palmes battent ensemble.
static float vent_rafale(float3 p, float t, float g) {
    return 1.0 + g * (0.6 * sin(t * 0.53 + p.x * 0.031 + p.z * 0.017) * sin(t * 0.21 + 1.3) + 0.4 * sin(t * 1.7 + p.x * 0.11));
}

static float3 vent_dir(constant VentU& v) {
    float2 wh = v.vent.xz;
    float2 n = length(wh) > 1e-4 ? normalize(wh) : float2(1.0, 0.0);
    return float3(n.x, 0.0, n.y);
}

// Déplacement (monde) d'un sommet de cocotier. w = (hauteur relative, hauteur de l'arbre, phase, flottement 0..1).
// w.y == 0 : sommet immobile (cabane, rochers...). mat 5 = foliole.
static float3 vent_arbre(constant VentU& v, float4 w, float3 wp, float mat) {
    if (v.params.w < 0.5 || w.y <= 0.0) return float3(0.0);
    float t = v.temps.x;
    float spd = length(v.vent.xyz);
    float3 dir = vent_dir(v);
    float3 side = float3(-dir.z, 0.0, dir.x);
    float g = max(vent_rafale(wp, t, v.vent.w), 0.0);
    float h = w.x, H = w.y, ph = w.z, fl = w.w;
    float om = 2.6389 * sqrt(10.0 / max(H, 0.3));              // 2 pi x 0,42 Hz pour un arbre de 10 m
    float push = (0.004 * spd + 0.0005 * spd * spd) * g;        // flexion moyenne (rad)
    float osc = sin(om * t + ph) * (0.30 * push + 0.003 * spd) + sin(om * 2.3 * t + ph * 1.7) * 0.08 * push;
    float lat = sin(om * 0.83 * t + ph * 2.1) * (0.18 * push + 0.002 * spd);
    float A = v.temps.z;
    float b = h * h * H;
    float a = (push + osc) * A;
    float3 d = dir * (b * a) + side * (b * lat * A);
    d.y -= 0.5 * b * a * a;
    d += float3(sin(t * 23.0 + ph * 3.0), 0.0, cos(t * 19.0 + ph * 5.0)) * (0.012 * v.temps.y * b);   // séisme
    float taille = clamp(H / 9.0, 0.05, 1.3);
    float f2 = fl * fl;
    float wav = sin(t * (6.6 + 1.3 * fract(ph)) + ph * 4.0 - fl * 2.5);                               // onde le long de la palme
    d.y += v.params.x * f2 * (0.10 + 0.035 * spd) * min(g, 2.0) * wav * taille;
    d += dir * (f2 * push * 4.0 * A * taille) + side * (v.params.x * f2 * 0.05 * spd * sin(t * 4.1 + ph * 2.0) * taille);
    if (mat > 4.5 && mat < 5.5) {                                                                     // folioles
        float q = sin(t * 11.0 + dot(wp, float3(2.7, 1.9, 2.3)) + ph);
        d += (float3(0.0, 0.6, 0.0) + side * 0.4) * (q * v.params.y * (0.02 + 0.006 * spd) * (0.3 + fl) * taille);
    }
    return d;
}

// Déplacement d'un sommet d'herbe / de buisson, en unités du maillage (x échelle de la plante).
static float3 vent_herbe(constant VentU& v, float3 base, float h, float souple, float ph) {
    if (v.params.w < 0.5) return float3(0.0);
    float t = v.temps.x;
    float spd = length(v.vent.xyz);
    float3 dir = vent_dir(v);
    float3 side = float3(-dir.z, 0.0, dir.x);
    float g = max(vent_rafale(base, t, v.vent.w), 0.0);
    float k = h * h * souple * v.temps.w;
    float push = (0.04 + 0.015 * spd) * g;
    float vague = dot(base.xz, dir.xz) * 0.25;                                                       // vagues qui courent sur l'herbe
    float osc = sin(t * (2.6 + 1.4 * fract(ph * 7.0)) - vague + ph) * (0.04 + 0.008 * spd) * g;
    float flick = sin(t * 7.3 + ph * 3.0 + base.x * 1.3) * (0.02 + 0.004 * spd);
    float a = push + osc;
    float3 d = dir * (k * a) + side * (k * flick);
    d.y -= 0.4 * k * a * a;
    d += float3(sin(t * 27.0 + ph), 0.0, cos(t * 21.0 + ph)) * (0.05 * v.temps.y * k);
    return d;
}
"""

let ventMetalVegetation = """
// ---------------------------------------------------------------- VENT : herbes et buissons (instanciés)
struct VentVIn { packed_float3 p; packed_float3 n; float2 w; };        // w : hauteur relative, souplesse
struct VentInst { float4 pos; float4 prm; };                            // pos : repère île + échelle ; prm : lacet, phase, genre, teinte
struct VentVOut { float4 pos [[position]]; float3 wp; float3 lb; float3 n; float h; float genre; float teinte; };

vertex VentVOut vent_vegetationVS(uint vid [[vertex_id]], uint iid [[instance_id]], const device VentVIn* v [[buffer(0)]],
                                  constant GU& u [[buffer(1)]], const device VentInst* inst [[buffer(3)]], constant VentU& vent [[buffer(6)]]) {
    VentInst I = inst[iid];
    float s = I.pos.w;
    float cy = cos(I.prm.x), sy = sin(I.prm.x);
    float3 p = float3(v[vid].p) * s;
    float3 n = float3(v[vid].n);
    float3 lp = float3(cy * p.x + sy * p.z, p.y, -sy * p.x + cy * p.z) + I.pos.xyz;
    float3 nl = float3(cy * n.x + sy * n.z, n.y, -sy * n.x + cy * n.z);
    float3 base = (u.islandModel * float4(I.pos.xyz, 1.0)).xyz;
    float3 wp = (u.islandModel * float4(lp, 1.0)).xyz;
    float fade = 1.0;
    if (I.prm.z < 0.5) {
        float dist = length(u.camPos.xyz - base);
        fade = 1.0 - smoothstep(vent.params.z * 0.7, vent.params.z, dist);
    }
    wp = base + (wp - base) * fade + vent_herbe(vent, base, v[vid].w.x, v[vid].w.y, I.prm.y) * (s * fade);
    VentVOut o;
    o.wp = wp;
    o.lb = I.pos.xyz;
    o.n = normalize((u.islandModel * float4(nl, 0.0)).xyz);
    o.h = v[vid].w.x;
    o.genre = I.prm.z;
    o.teinte = I.prm.w;
    o.pos = fade < 0.001 ? float4(0.0, 0.0, 2.0, 1.0) : u.viewProj * float4(wp, 1.0);
    return o;
}

fragment float4 vent_vegetationFS(VentVOut in [[stage_in]], constant GU& u [[buffer(0)]],
                                  texture2d_array<float> alb [[texture(0)]],
                                  constant EclU& ecl [[buffer(7)]], depth2d<float> eclCarte [[texture(7)]]) {
    float3 V = normalize(u.camPos.xyz - in.wp);
    float3 N = normalize(in.n);
    if (dot(N, V) < 0.0) N = -N;                                       // deux faces
    float3 a;
    float wrap, specK;
    if (in.genre < 0.5) {
        // herbe : même couleur que le sol herbeux au pied (gTile, couche 2), plus claire vers la pointe
        a = gTile(alb, in.lb.xz / 4.0, 2).rgb * float3(0.55, 0.95, 0.45);
        a *= mix(0.62, 1.30, in.h) * in.teinte;
        N = normalize(mix(N, float3(0.0, 1.0, 0.0), 0.55));
        wrap = 0.5; specK = 0.03;
    } else {
        // buisson : texture de feuille (couche 5), plus sombre au coeur
        float3 tx = alb.sample(gRep, in.lb.xz * 0.37 + float2(in.h * 0.8, in.teinte), 5u).rgb;
        a = mix(float3(0.075, 0.17, 0.045), tx * float3(0.55, 0.8, 0.42), 0.35) * in.teinte;   // feuillage sombre, peu tacheté
        a *= mix(0.55, 1.15, saturate(in.h * 1.1));
        wrap = 0.45; specK = 0.06;
    }
    EclLum el = ecl_eclairer(ecl, eclCarte, in.wp, N, N, V, u.sunDir.w, wrap, specK, 24.0, 0.85);
    float3 col = a * el.diffus + el.speculaire;
    float dist = length(u.camPos.xyz - in.wp);
    col = mix(col, float3(0.68, 0.80, 0.95) * 0.95, 1.0 - exp(-dist * 0.00006));
    return float4(col, 1.0);
}
"""
