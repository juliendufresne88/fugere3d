// EclairageShaders.swift — fonctions Metal du module, en texte (compilées à l'exécution avec
// makeLibrary(source:), comme GlobeShaders.swift). Deux façons de s'en servir :
//  • dans l'app : insérer `\(eclMetalPrelude)` dans globeMetalSource, juste après la ligne `constant float2 gCorners[6] = …;`
//    (les fonctions globe_* de l'île appellent alors ecl_eclairer / ecl_ombre / ecl_ciel) ;
//  • seul (tests) : `eclMetalAutonome` = en-tête Metal + prélude.
// Liaisons (fragment) : EclU au tampon 7, shadow map (depth2d) à la texture 7 — libres dans le rendu de l'île.

let eclMetalPrelude = """
// ---- ECLAIRAGE_METAL_BEGIN ---- (contrib/eclairage)
struct EclU {
    float4x4 lumiereVP;   // vue × projection orthographique du soleil
    float4 soleil;        // direction vers le soleil, force des ombres
    float4 soleilCouleur; // rgb
    float4 cielHaut;      // rgb, force de l'ambiance
    float4 cielBas;       // rgb (sable + reflet de lave), assombrissement du ciel
    float4 lave;          // position monde, demi-portée (m)
    float4 laveCouleur;   // rgb × intensité, portée max (m)
    float4 eclair;        // direction, intensité
    float4 eclairCouleur; // rgb × intensité, part du flash dans le ciel
    float4 ombre;         // taille d'un texel (m), biais normale (texels), biais constant, pénombre (texels)
    float4 ombreZone;     // centre (monde), rayon (m)
    float4 ombreCarte;    // 1/taille, nombre d'échantillons
    float4 teinteCiel;    // couleur des cendres, part du mélange
};
constexpr sampler eclCmp(coord::normalized, filter::linear, address::clamp_to_edge, compare_func::less_equal);
constant float2 eclPoisson[12] = {
    float2(-0.326, -0.406), float2(-0.840, -0.074), float2(-0.696,  0.457), float2(-0.203,  0.621),
    float2( 0.962, -0.195), float2( 0.473, -0.480), float2( 0.519,  0.767), float2( 0.185, -0.893),
    float2( 0.507,  0.064), float2( 0.896,  0.412), float2(-0.322, -0.933), float2(-0.792, -0.598)
};
struct EclLum { float3 diffus; float3 speculaire; float ombre; };

/// 1 = au soleil, 0 = dans l'ombre. ng : normale géométrique (monde).
static float ecl_ombre(depth2d<float> carte, constant EclU& e, float3 wp, float3 ng) {
    float ndl = dot(ng, e.soleil.xyz);
    float3 p = wp + ng * (e.ombre.y * e.ombre.x * (0.5 + saturate(1.0 - ndl)));
    float4 c = e.lumiereVP * float4(p, 1.0);
    float3 q = c.xyz / c.w;
    float bord = max(abs(q.x), abs(q.y));
    if (bord >= 1.0 || q.z >= 1.0 || q.z <= 0.0) return 1.0;
    float2 uv = float2(q.x * 0.5 + 0.5, 0.5 - q.y * 0.5);
    float z = q.z - e.ombre.z;
    float r = e.ombre.w * e.ombreCarte.x;
    int n = clamp(int(e.ombreCarte.y + 0.5), 1, 12);
    float s = 0.0;
    for (int i = 0; i < n; i++) s += carte.sample_compare(eclCmp, uv + eclPoisson[i] * r, z);
    return mix(1.0, s / float(n), smoothstep(1.0, 0.8, bord));
}
static float3 ecl_ambiance(constant EclU& e, float3 N) {
    return mix(e.cielBas.rgb, e.cielHaut.rgb, N.y * 0.5 + 0.5) * e.cielHaut.w;
}
static float3 ecl_lave(constant EclU& e, float3 wp, float3 N) {
    float3 d = e.lave.xyz - wp;
    float L = max(length(d), 1e-3);
    d /= L;
    float w = saturate(1.0 - (L / e.laveCouleur.w) * (L / e.laveCouleur.w));
    float att = w * w / (1.0 + (L / e.lave.w) * (L / e.lave.w));
    return e.laveCouleur.rgb * att * max((dot(N, d) + 0.4) / 1.4, 0.0);
}
static float3 ecl_eclair(constant EclU& e, float3 N) {
    return e.eclairCouleur.rgb * max((dot(N, e.eclair.xyz) + 0.25) / 1.25, 0.0);
}
/// Éclairage complet d'un point : soleil ombré + ciel + lave + éclairs.
/// sunI = u.sunDir.w de l'app ; wrap/specK/shin = réglages du matériau ; ambK = échelle d'ambiance du shader.
static EclLum ecl_eclairer(constant EclU& e, depth2d<float> carte, float3 wp, float3 ng, float3 N, float3 V,
                           float sunI, float wrap, float specK, float shin, float ambK) {
    EclLum o;
    float3 S = e.soleil.xyz;
    o.ombre = mix(1.0, ecl_ombre(carte, e, wp, ng), e.soleil.w);
    float diff = max((dot(N, S) + wrap) / (1.0 + wrap), 0.0);
    float3 sol = e.soleilCouleur.rgb * sunI;
    o.diffus = sol * diff * o.ombre + ecl_ambiance(e, N) * ambK + ecl_lave(e, wp, N) + ecl_eclair(e, N);
    float3 H = normalize(V + S);
    o.speculaire = sol * (pow(max(dot(N, H), 0.0), shin) * specK * (shin + 8.0) / 8.0) * o.ombre;
    return o;
}
/// Ciel : cendres (assombri, teinté), lueur de lave à l'horizon côté volcan, flash des éclairs.
static float3 ecl_ciel(constant EclU& e, float3 d, float3 c) {
    float l = dot(c, float3(0.3, 0.5, 0.2));
    c = mix(c, e.teinteCiel.rgb * l * 1.15, e.teinteCiel.w) * (1.0 - e.cielBas.w);
    float2 dh = d.xz, lh = e.lave.xz - e.ombreZone.xz;
    float hz = 0.0;
    if (length(dh) > 1e-4 && length(lh) > 1e-4)
        hz = pow(max(dot(normalize(dh), normalize(lh)), 0.0), 4.0) * (1.0 - smoothstep(0.0, 0.35, d.y));
    c += e.laveCouleur.rgb * 0.035 * hz;
    c += e.eclairCouleur.rgb * e.eclairCouleur.w * (0.4 + 0.6 * max(dot(d, e.eclair.xyz), 0.0));
    return c;
}
// ---- ECLAIRAGE_METAL_END ----
"""

let eclMetalAutonome = """
#include <metal_stdlib>
using namespace metal;
""" + "\n" + eclMetalPrelude
