#!/usr/bin/env python3
# generer_patch.py — Tetris Gilligan · contrib/eclairage
# Lit (SANS LES MODIFIER) macos/Sources/BlocFugeur3D/Globe/GlobeRenderer.swift et GlobeShaders.swift,
# et écrit dans contrib/eclairage/ :
#   apercu-integration/original/  copie des fichiers actuels de l'app (référence)
#   apercu-integration/patche/    les mêmes fichiers avec l'éclairage branché
#   patches/*.diff                diff -u original -> patché (à appliquer par Master-Bait)
# S'arrête avec une erreur claire si un des points d'ancrage a changé dans l'app.
import difflib, os, sys

ICI = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RACINE = os.path.dirname(os.path.dirname(ICI))
GLOBE = os.path.join(RACINE, "macos", "Sources", "BlocFugeur3D", "Globe")

class Ancre(Exception):
    pass

def remplacer(s, vieux, neuf, fichier):
    n = s.count(vieux)
    if n != 1:
        raise Ancre("%s : point d'ancrage trouvé %d fois (attendu 1) :\n---\n%s\n---" % (fichier, n, vieux[:300]))
    return s.replace(vieux, neuf)

SHADERS = [
    ('constant float2 gCorners[6] = { float2(-1,-1), float2(1,-1), float2(1,1), float2(-1,-1), float2(1,1), float2(-1,1) };\n',
     'constant float2 gCorners[6] = { float2(-1,-1), float2(1,-1), float2(1,1), float2(-1,-1), float2(1,1), float2(-1,1) };\n\n\\(eclMetalPrelude)\n'),
    ('fragment float4 globe_islandSkyFS(FsOut in [[stage_in]], constant GU& u [[buffer(0)]]) {\n    return float4(gIslandSky(gRay(in.uv, u), u), 1.0);',
     'fragment float4 globe_islandSkyFS(FsOut in [[stage_in]], constant GU& u [[buffer(0)]], constant EclU& ecl [[buffer(7)]]) {\n    float3 d = gRay(in.uv, u);\n    return float4(ecl_ciel(ecl, d, gIslandSky(d, u)), 1.0);   // ECL : cendres, lueur de lave, éclairs'),
    ('fragment float4 globe_terrainFS(TOut in [[stage_in]], constant GU& u [[buffer(0)]],\n                                texture2d_array<float> alb [[texture(0)]], texture2d_array<float> nrm [[texture(1)]]) {',
     'fragment float4 globe_terrainFS(TOut in [[stage_in]], constant GU& u [[buffer(0)]],\n                                texture2d_array<float> alb [[texture(0)]], texture2d_array<float> nrm [[texture(1)]],\n                                constant EclU& ecl [[buffer(7)]], depth2d<float> eclCarte [[texture(7)]]) {'),
    ('    float3 S = u.sunDir.xyz;\n    float diff = max(dot(n, S), 0.0);\n    float3 amb = mix(float3(0.30, 0.26, 0.20), float3(0.45, 0.6, 0.85), n.y * 0.5 + 0.5) * 0.24;\n    float3 col = a * (float3(1.0, 0.95, 0.85) * diff * u.sunDir.w + amb);\n    // sable mouillé : reflet spéculaire ; sable sec : paillettes\n    float3 V = normalize(u.camPos.xyz - in.wp);\n    float3 Hh = normalize(V + S);\n    col += float3(1.0, 0.95, 0.85) * pow(max(dot(n, Hh), 0.0), 90.0) * wetK * 0.8 * u.sunDir.w;\n    float glint = step(0.985, gHash2(floor(lp.xz * 40.0))) * (1.0 - wetK) * (1.0 - grassK) * (1.0 - rockK);\n    col += float3(1.2) * glint * pow(max(dot(n, Hh), 0.0), 8.0) * 0.6;',
     "    float3 S = u.sunDir.xyz;\n    float3 V = normalize(u.camPos.xyz - in.wp);\n    // ECL : soleil ombré + ciel + lave + éclairs (ambiance 0,8 × 0,30 = 0,24 comme avant)\n    EclLum el = ecl_eclairer(ecl, eclCarte, in.wp, n0, n, V, u.sunDir.w, 0.0, 0.0, 1.0, 0.8);\n    float3 col = a * el.diffus;\n    // sable mouillé : reflet spéculaire ; sable sec : paillettes (éteints dans l'ombre)\n    float3 Hh = normalize(V + S);\n    col += ecl.soleilCouleur.rgb * pow(max(dot(n, Hh), 0.0), 90.0) * wetK * 0.8 * u.sunDir.w * el.ombre;\n    float glint = step(0.985, gHash2(floor(lp.xz * 40.0))) * (1.0 - wetK) * (1.0 - grassK) * (1.0 - rockK);\n    col += float3(1.2) * glint * pow(max(dot(n, Hh), 0.0), 8.0) * 0.6 * el.ombre;"),
    ('fragment float4 globe_oceanFS(OOut in [[stage_in]], constant GU& u [[buffer(0)]], texture2d<float> isl [[texture(0)]]) {',
     'fragment float4 globe_oceanFS(OOut in [[stage_in]], constant GU& u [[buffer(0)]], texture2d<float> isl [[texture(0)]],\n                              constant EclU& ecl [[buffer(7)]], depth2d<float> eclCarte [[texture(7)]]) {'),
    ('    float3 sky = gIslandSky(R, u);',
     '    float3 sky = ecl_ciel(ecl, R, gIslandSky(R, u));'),
    ('    float3 body = mix(float3(0.0, 0.035, 0.11), float3(0.04, 0.50, 0.52), sh) * (u.sunDir.w * 0.35 * max(S.y, 0.0) + 0.15);\n    float3 col = mix(body, sky, fres);\n    col += float3(1.0, 0.92, 0.8) * pow(max(dot(R, S), 0.0), 600.0) * 30.0;',
     "    float shO = mix(1.0, ecl_ombre(eclCarte, ecl, in.wp, float3(0.0, 1.0, 0.0)), ecl.soleil.w);   // ECL : ombre du radeau sur l'eau\n    float3 body = mix(float3(0.0, 0.035, 0.11), float3(0.04, 0.50, 0.52), sh) * (u.sunDir.w * 0.35 * max(S.y, 0.0) * shO + 0.15)\n                + (ecl_lave(ecl, in.wp, n) + ecl_eclair(ecl, n)) * 0.08;\n    float3 col = mix(body, sky, fres);\n    col += float3(1.0, 0.92, 0.8) * pow(max(dot(R, S), 0.0), 600.0) * 30.0 * shO;"),
    ('fragment float4 globe_palmFS(POut in [[stage_in]], constant GU& u [[buffer(0)]], bool front [[front_facing]]) {\n    float3 n = normalize(in.n);\n    float3 S = u.sunDir.xyz;\n    float diff = abs(dot(n, S)) * 0.8 + 0.2 * max(dot(n, S), 0.0);\n    float3 amb = float3(0.45, 0.6, 0.85) * 0.16;\n    float3 col = in.c * (float3(1.0, 0.95, 0.85) * diff * u.sunDir.w + amb);',
     'fragment float4 globe_palmFS(POut in [[stage_in]], constant GU& u [[buffer(0)]], bool front [[front_facing]],\n                             constant EclU& ecl [[buffer(7)]], depth2d<float> eclCarte [[texture(7)]]) {\n    float3 n = normalize(in.n);\n    float3 V = normalize(u.camPos.xyz - in.wp);\n    float3 S = u.sunDir.xyz;\n    if (dot(n, S) < 0.0) n = -n;                      // feuilles translucides : éclairées des deux côtés (comme avant)\n    EclLum el = ecl_eclairer(ecl, eclCarte, in.wp, n, n, V, u.sunDir.w, 0.25, 0.0, 1.0, 0.55);\n    float3 col = in.c * el.diffus;'),
    ('fragment float4 globe_meshFS(SOut in [[stage_in]], constant GU& u [[buffer(0)]], bool front [[front_facing]],\n                             texture2d_array<float> alb [[texture(0)]], texture2d_array<float> nrm [[texture(1)]]) {',
     'fragment float4 globe_meshFS(SOut in [[stage_in]], constant GU& u [[buffer(0)]], bool front [[front_facing]],\n                             texture2d_array<float> alb [[texture(0)]], texture2d_array<float> nrm [[texture(1)]],\n                             constant EclU& ecl [[buffer(7)]], depth2d<float> eclCarte [[texture(7)]]) {'),
    ('    float3 S = u.sunDir.xyz;\n    float diff = max((dot(N, S) + wrap) / (1.0 + wrap), 0.0);\n    float3 amb = mix(float3(0.32, 0.27, 0.2), float3(0.45, 0.6, 0.85), N.y * 0.5 + 0.5) * 0.28;\n    float3 H = normalize(V + S);\n    float spec = pow(max(dot(N, H), 0.0), shin) * specK * (shin + 8.0) / 8.0;\n    float rim = pow(1.0 - saturate(dot(N, V)), 3.0) * 0.12;\n    float3 col = a * (float3(1.0, 0.95, 0.85) * diff * u.sunDir.w + amb + rim) + float3(1.0, 0.95, 0.85) * spec * u.sunDir.w;',
     '    float rim = pow(1.0 - saturate(dot(N, V)), 3.0) * 0.12;\n    float3 ng = normalize(in.n);\n    if (dot(ng, V) < 0.0 && m == 5u) ng = -ng;\n    EclLum el = ecl_eclairer(ecl, eclCarte, in.wp, ng, N, V, u.sunDir.w, wrap, specK, shin, 0.93);   // ECL\n    float3 col = a * (el.diffus + rim) + el.speculaire;'),
    ('fragment float4 globe_persoFS(PVOut in [[stage_in]], constant GU& u [[buffer(0)]], texture2d<float> atlas [[texture(0)]]) {',
     'fragment float4 globe_persoFS(PVOut in [[stage_in]], constant GU& u [[buffer(0)]], texture2d<float> atlas [[texture(0)]],\n                              constant EclU& ecl [[buffer(7)]], depth2d<float> eclCarte [[texture(7)]]) {'),
    ('    float3 S = u.sunDir.xyz;\n    float wrap = 0.3;\n    float diff = max((dot(N, S) + wrap) / (1.0 + wrap), 0.0);\n    float3 amb = mix(float3(0.32, 0.27, 0.2), float3(0.45, 0.6, 0.85), N.y * 0.5 + 0.5) * 0.30;\n    float3 H = normalize(V + S);\n    float gloss = in.alpha < 0.99 ? 0.5 : 0.06;         // Jell-O brillant\n    float shin = in.alpha < 0.99 ? 120.0 : 28.0;\n    float spec = pow(max(dot(N, H), 0.0), shin) * gloss * (shin + 8.0) / 8.0;\n    float rim = pow(1.0 - saturate(dot(N, V)), 3.0) * 0.15;\n    float3 col = a * (float3(1.0, 0.95, 0.85) * diff * u.sunDir.w + amb + rim) + float3(1.0, 0.95, 0.85) * spec * u.sunDir.w;',
     '    float wrap = 0.3;\n    float gloss = in.alpha < 0.99 ? 0.5 : 0.06;         // Jell-O brillant\n    float shin = in.alpha < 0.99 ? 120.0 : 28.0;\n    float rim = pow(1.0 - saturate(dot(N, V)), 3.0) * 0.15;\n    EclLum el = ecl_eclairer(ecl, eclCarte, in.wp, N, N, V, u.sunDir.w, wrap, gloss, shin, 1.0);   // ECL\n    float3 col = a * (el.diffus + rim) + el.speculaire;')
]

RENDERER = [
    ('    private(set) var persos: GilliganPersoGPU?\n',
     '    private(set) var persos: GilliganPersoGPU?\n    /// ECL (contrib/eclairage) : soleil ombré, ciel, lave, éclairs.\n    let ecl: EclairageGPU\n'),
    ('        let compositeBGRA = try makeComposite(.bgra8Unorm)\n',
     '        let compositeBGRA = try makeComposite(.bgra8Unorm)\n        // ECL : pipelines « profondeur seule » sur les vertex shaders de l\'île (passe d\'ombre du soleil).\n        do { ecl = try EclairageGPU(device: device, library: lib, fonctionsSommet: ["globe_meshVS", "globe_persoVS", "globe_palmVS"]) }\n        catch { throw GlobeError.metal("éclairage : \\(error)") }\n'),
    ("                u.sunDir.w *= 1 + 1.4 * sfx.fx.flashIntensity       // éclairs : la scène s'illumine",
     "                u.sunDir.w *= 1 + ecl.reglages.eclairDansSoleil * sfx.fx.flashIntensity   // ECL : le reste de l'éclair = lumière bleutée à part"),
    ('        // --- passe scène HDR\n',
     '        // --- ECL : état d\'éclairage + passe d\'ombre du soleil (avant la scène, même command buffer)\n        if f.mode == .island {\n            ecl.preparer(EclEntrees(frame: f, cratere: layout.crater, fx: storyFX?.fx))\n            if let st = f.story {\n                for d in st.draws { _ = protoRange(d.key) }\n                if protoDirty { uploadProtos() }\n                if let pg = persos, !st.persos.isEmpty { pg.prepare(st.persos, cam: f.eye) }\n            }\n            var su = u\n            ecl.encoderOmbres(cb) { e, passe in\n                su.viewProj = passe.lumiereVP\n                e.setVertexBytes(&su, length: MemoryLayout<GlobeGPUUniforms>.stride, index: 1)\n                if let p = passe.pipeline("globe_meshVS") {\n                    e.setRenderPipelineState(p)\n                    if let staticVB {\n                        var du = GlobeRenderer.drawUniforms(su.islandModel, SIMD3(1, 1, 1), -1, 0)\n                        e.setVertexBuffer(staticVB, offset: 0, index: 0)\n                        e.setVertexBytes(&du, length: MemoryLayout<StDrawGPU>.stride, index: 2)\n                        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: staticCount)\n                    }\n                    if let st = f.story, let pvb = protoVB {\n                        e.setVertexBuffer(pvb, offset: 0, index: 0)\n                        for d in st.draws {\n                            guard let r = protoRanges[d.key] else { continue }\n                            var du = GlobeRenderer.drawUniforms(d.model, d.tint, d.mat, d.emis)\n                            e.setVertexBytes(&du, length: MemoryLayout<StDrawGPU>.stride, index: 2)\n                            e.drawPrimitives(type: .triangle, vertexStart: r.start, vertexCount: r.count)\n                        }\n                    }\n                }\n                if let st = f.story, let pg = persos, !st.persos.isEmpty, let p = passe.pipeline("globe_persoVS") {\n                    e.setRenderPipelineState(p)\n                    pg.draw(e, persos: st.persos, cam: f.eye, translucent: false)   // personnages + radeau-Sam\n                }\n                if let palmVB, let p = passe.pipeline("globe_palmVS") {\n                    e.setRenderPipelineState(p)\n                    e.setVertexBuffer(palmVB, offset: 0, index: 0)\n                    e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: palmVertCount)\n                }\n            }\n        }\n\n        // --- passe scène HDR\n'),
    ('        } else {\n            e.setRenderPipelineState(pIslandSky); e.setDepthStencilState(dsOff)',
     '        } else {\n            ecl.lier(e)                                   // ECL : EclU (tampon 7) + shadow map (texture 7)\n            e.setRenderPipelineState(pIslandSky); e.setDepthStencilState(dsOff)'),
    ('                if let pg = persos, !st.persos.isEmpty {\n                    pg.prepare(st.persos, cam: f.eye)\n                    e.setRenderPipelineState(pPerso)',
     "                if let pg = persos, !st.persos.isEmpty {\n                    // ECL : pg.prepare(...) est maintenant appelé avant la passe d'ombre\n                    e.setRenderPipelineState(pPerso)")
]

def appliquer(s, regles, fichier):
    for vieux, neuf in regles:
        s = remplacer(s, vieux, neuf, fichier)
    return s

def main():
    os.makedirs(os.path.join(ICI, "apercu-integration", "original"), exist_ok=True)
    os.makedirs(os.path.join(ICI, "apercu-integration", "patche"), exist_ok=True)
    os.makedirs(os.path.join(ICI, "patches"), exist_ok=True)
    ok = True
    for nom, regles in (("GlobeShaders.swift", SHADERS), ("GlobeRenderer.swift", RENDERER)):
        src = open(os.path.join(GLOBE, nom), encoding="utf-8").read()
        try:
            dst = appliquer(src, regles, nom)
        except Ancre as e:
            print("ÉCHEC", e); ok = False; continue
        open(os.path.join(ICI, "apercu-integration", "original", nom), "w", encoding="utf-8").write(src)
        open(os.path.join(ICI, "apercu-integration", "patche", nom), "w", encoding="utf-8").write(dst)
        d = difflib.unified_diff(src.splitlines(True), dst.splitlines(True),
                                 "macos/Sources/BlocFugeur3D/Globe/" + nom, "macos/Sources/BlocFugeur3D/Globe/" + nom)
        txt = "".join(d)
        open(os.path.join(ICI, "patches", nom + ".diff"), "w", encoding="utf-8").write(txt)
        print("OK  %-20s %d règles appliquées, diff de %d lignes -> patches/%s.diff" % (nom, len(regles), txt.count("\n"), nom))
    sys.exit(0 if ok else 1)

if __name__ == "__main__":
    main()
