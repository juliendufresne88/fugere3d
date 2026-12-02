// PersoShaderSource.swift — GÉNÉRÉ depuis Shaders/PersonnagesV3.metal (identique, vérifié par selftest-v3).

public enum PersoShaderSource {
    public static let fonctionsSommet = "persoV3VS", fonctionFragment = "persoV3PS", fonctionOmbre = "persoV3ShadowVS"
    public static let metal = #"""
// PersonnagesV3.metal — shader texturé SUPPLÉMENTAIRE pour contrib/personnages/v3 (Renderer.swift non modifié).
// Compilé à l'exécution par PersoMetalV3 (makeLibrary(source:)) ; ce fichier est la copie de référence.
// Sommet (stride 32) : position float3 @0, normale float3 @12, uv float2 @24.
// buffer(1) = PersoV3Frame, buffer(2) = PersoV3Piece ; texture(0) = atlas / texture du matériau, sampler(0).
#include <metal_stdlib>
using namespace metal;

struct PersoV3In {
    float3 position [[attribute(0)]];
    float3 normal   [[attribute(1)]];
    float2 uv       [[attribute(2)]];
};

struct PersoV3Frame {
    float4x4 viewProj;
    float4x4 lightViewProj;
    float4   lightDir;      // xyz : direction de la lumière (du soleil vers la scène)
    float4   lightColor;    // rgb : couleur × intensité
    float4   ambient;       // rgb : ambiance
    float4   cameraPos;     // xyz
    float4   fogColor;      // rgb
    float4   fogParams;     // x : début, y : fin, z : force 0…1
};

struct PersoV3Piece {
    float4x4 model;         // monde · pièce
    float4x4 normalMat;     // inverse transposée (bloc 3×3)
    float4   tint;          // multiplicateur de couleur (rgb) et d'alpha (a)
    float4   params;        // x : spéculaire, y : brillance, z : lumière de bord, w : réservé
};

struct PersoV3Out {
    float4 position [[position]];
    float3 wpos;
    float3 normal;
    float2 uv;
};

vertex PersoV3Out persoV3VS(PersoV3In in [[stage_in]],
                            constant PersoV3Frame& F [[buffer(1)]],
                            constant PersoV3Piece& P [[buffer(2)]]) {
    PersoV3Out o;
    float4 w = P.model * float4(in.position, 1.0);
    o.position = F.viewProj * w;
    o.wpos = w.xyz;
    o.normal = (P.normalMat * float4(in.normal, 0.0)).xyz;
    o.uv = in.uv;
    return o;
}

fragment float4 persoV3PS(PersoV3Out i [[stage_in]],
                          constant PersoV3Frame& F [[buffer(1)]],
                          constant PersoV3Piece& P [[buffer(2)]],
                          texture2d<float> albedoTex [[texture(0)]],
                          sampler smp [[sampler(0)]]) {
    float4 albedo = albedoTex.sample(smp, i.uv) * P.tint;
    float3 n = normalize(i.normal);
    float3 l = normalize(-F.lightDir.xyz);
    float3 v = normalize(F.cameraPos.xyz - i.wpos);
    float ndl = dot(n, l);
    float diffuse = saturate(ndl * 0.75 + 0.25);                // éclairage enveloppant, doux
    float3 h = normalize(l + v);
    float spec = pow(saturate(dot(n, h)), max(P.params.y, 1.0)) * P.params.x * step(0.0, ndl);
    float rim = pow(1.0 - saturate(dot(n, v)), 3.0) * P.params.z;
    float3 c = albedo.rgb * (F.ambient.rgb + F.lightColor.rgb * diffuse) + F.lightColor.rgb * spec + F.ambient.rgb * rim;
    float d = distance(F.cameraPos.xyz, i.wpos);
    float fog = saturate((d - F.fogParams.x) / max(F.fogParams.y - F.fogParams.x, 1e-3)) * F.fogParams.z;
    c = mix(c, F.fogColor.rgb, fog);
    return float4(c, albedo.a);
}

// Passe d'ombre : profondeur seule, depuis la lumière.
vertex float4 persoV3ShadowVS(PersoV3In in [[stage_in]],
                              constant PersoV3Frame& F [[buffer(1)]],
                              constant PersoV3Piece& P [[buffer(2)]]) {
    return F.lightViewProj * (P.model * float4(in.position, 1.0));
}
"""#
}
