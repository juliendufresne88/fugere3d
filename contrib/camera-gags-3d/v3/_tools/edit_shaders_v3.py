# v3 : profondeur de la scène de l'app (lecture seule) pour la réfraction et les soft particles.
# Remplacements textuels EXACTS dans Sources/CameraGags3DGilligan/G3DShaders.swift (copie de la v2). Échoue si un motif manque.
import sys, pathlib
p = pathlib.Path(sys.argv[1])
s = p.read_text()
def rep(old, new, count=1):
    global s
    n = s.count(old)
    if n != count:
        sys.exit(f"motif trouvé {n} fois (attendu {count}) : {old[:70]!r}")
    s = s.replace(old, new)

rep("// G3D_V2 : réfraction complète (normales + IOR + dispersion), soft particles (profondeur de vue en tuile, color(1)).\n",
    "// G3D_V2 : réfraction complète (normales + IOR + dispersion), soft particles (profondeur de vue en tuile, color(1)).\n"
    "// G3D_V3 : profondeur de la scène de l'app (depth2d, lecture seule) : réfraction dépendante de la profondeur\n"
    "//          (objets proches de la vitre non décalés) et soft particles près de la géométrie de la scène.\n")
rep("    float4 misc4;       // soft particles : portée relative, actif (0/1), 0, 0\n};",
    "    float4 misc4;       // soft particles : portée relative, actif (0/1), 0, 0\n"
    "    float4 misc5;       // v3 : profondeur de scène fournie (0/1), A, B (D = B / (d + A), unités scène), mètres par unité\n"
    "    float4 misc6;       // v3 : portée relative du fondu « scène », 0, réfraction selon la profondeur (0/1), profondeur de la vitre (m)\n"
    "};\n\n"
    "// v3 : profondeur de VUE (m, espace des gags) de la scène de l'app au point uv (0..1), d'après sa texture de profondeur\n"
    "// (depth32Float, projection perspective Metal standard [0, 1], non inversée).\n"
    "static inline float g3dSceneZ(depth2d<float> dt, float2 uv, constant G3DU& u) {\n"
    "    uint2 sz = uint2(dt.get_width(), dt.get_height());\n"
    "    uint2 px = min(uint2(clamp(uv, 0.0, 1.0) * float2(sz)), sz - 1);\n"
    "    float d = dt.read(px);\n"
    "    return u.misc5.w * u.misc5.z / min(d + u.misc5.y, -1e-12);\n"
    "}")
# sprites : fondu près de la géométrie de la scène
rep("fragment float4 g3dSpriteFS(G3DSpriteOut in [[stage_in]], float sceneZ [[color(1)]], texture2d<float> atlas [[texture(0)]],\n"
    "                            constant G3DU& u [[buffer(2)]]) {",
    "fragment float4 g3dSpriteFS(G3DSpriteOut in [[stage_in]], float sceneZ [[color(1)]], texture2d<float> atlas [[texture(0)]],\n"
    "                            depth2d<float> appDepth [[texture(2)]], constant G3DU& u [[buffer(2)]]) {")
rep("        a *= smoothstep(0.0, 1.0, clamp((sceneZ - in.vz) / range, 0.0, 1.0));\n    }\n",
    "        a *= smoothstep(0.0, 1.0, clamp((sceneZ - in.vz) / range, 0.0, 1.0));\n"
    "        // v3 : même fondu près de l'île et de la géométrie de la scène de l'app (profondeur lue, pas écrite)\n"
    "        if (u.misc5.x > 0.5) {\n"
    "            float2 suv = in.pos.xy / float2(u.misc.z, u.misc.w);\n"
    "            float az = g3dSceneZ(appDepth, suv, u);\n"
    "            float rs = max(1e-4, u.misc6.x * in.vz);\n"
    "            a *= smoothstep(0.0, 1.0, clamp((az - in.vz) / rs, 0.0, 1.0));\n"
    "        }\n"
    "    }\n")
# vitre : textures de profondeur
rep("                           texture2d<float> atlas [[texture(0)]], texture2d<float> scene [[texture(1)]]) {",
    "                           texture2d<float> atlas [[texture(0)]], texture2d<float> scene [[texture(1)]],\n"
    "                           depth2d<float> appDepth [[texture(2)]], texture2d<float> gagZ [[texture(3)]]) {")
rep("""            float3 rgb = float3(0.0);
            for (int c = 0; c < 3; c++) {
                float ior = u.misc3.y + (float(c) - 1.0) * u.misc3.z;   // n(R) < n(G) < n(B)
                float3 T1 = refract(I, n0, 1.0 / ior);
                float3 T2 = refract(T1, Nn, ior);
                if (dot(T2, T2) < 1e-8) T2 = reflect(T1, Nn);           // réflexion totale interne
                float2 q = T2.xy / max(1e-4, -T2.z);
                float2 suv = float2(q.x / (th * ar) * 0.5 + 0.5, 0.5 - q.y / th * 0.5);
                rgb[c] = scene.sample(smp, suv)[c];
            }
""", """            float3 rgb = float3(0.0);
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
""")
# décor d'aperçu avec profondeur (bancs / tests seulement)
rep("// G3D_METAL_END", """// v3 — décor d'aperçu AVEC profondeur (remplace la passe scène de l'app dans les tests et le banc) : mer, ciel,
// et deux accessoires optionnels pour éprouver la profondeur : un rocher rayé (sphère) et un mur quadrillé.
struct G3DBackDepthU { float4 sphere; float4 wall; float4 sky; };   // sphère : centre caméra (m) + rayon ; mur : z (m) ; sky : near, far, hauteur caméra, 0
struct G3DBackDepthOut { float4 c [[color(0)]]; float depth [[depth(any)]]; };
fragment G3DBackDepthOut g3dBackDepthFS(G3DFullOut in [[stage_in]], constant G3DU& u [[buffer(2)]], constant G3DBackDepthU& b [[buffer(5)]]) {
    G3DBackDepthOut o;
    o.c = g3dBackFS(in, u);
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
// G3D_METAL_END""")
p.write_text(s)
print("G3DShaders.swift : modifications v3 appliquées")

# 2e temps : MSL interdit d'appeler une fonction fragment → corps du décor dans une fonction inline commune.
s = p.read_text()
rep("fragment float4 g3dBackFS(G3DFullOut in [[stage_in]], constant G3DU& u [[buffer(2)]]) {\n    float aspect = u.misc.y;",
    "static inline float4 g3dBackColor(G3DFullOut in, constant G3DU& u) {\n    float aspect = u.misc.y;")
rep("    c *= u.lightColor.rgb * 0.5 + 0.5;\n    return float4(c, 1.0);\n}\n",
    "    c *= u.lightColor.rgb * 0.5 + 0.5;\n    return float4(c, 1.0);\n}\n"
    "fragment float4 g3dBackFS(G3DFullOut in [[stage_in]], constant G3DU& u [[buffer(2)]]) { return g3dBackColor(in, u); }\n")
rep("    o.c = g3dBackFS(in, u);", "    o.c = g3dBackColor(in, u);")
p.write_text(s)
print("G3DShaders.swift : décor commun (g3dBackColor)")
