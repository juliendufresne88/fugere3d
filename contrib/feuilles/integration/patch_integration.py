#!/usr/bin/env python3
"""Intègre contrib/feuilles dans la copie de travail (~/TetrisGilligan/macos) : GlobeRenderer.swift + build-gilligan.sh.
Chaque ancre doit exister exactement une fois, sinon on s'arrête SANS rien écrire."""
import sys, os
ROOT = os.path.expanduser("~/TetrisGilligan")
R = os.path.join(ROOT, "macos/Sources/BlocFugeur3D/Globe/GlobeRenderer.swift")
B = os.path.join(ROOT, "build-gilligan.sh")

def rep(s, old, new, what):
    n = s.count(old)
    if n != 1: print(f"ANCRE {what} : trouvée {n} fois (attendu 1) — arrêt, rien écrit"); sys.exit(3)
    return s.replace(old, new)

r = open(R, encoding="utf-8").read()
if "FeuFeuilles" in r: print("GlobeRenderer.swift contient déjà les feuilles — rien à faire")
else:
    r = rep(r, "    private(set) var persos: GilliganPersoGPU?\n",
"""    private(set) var persos: GilliganPersoGPU?
    /// Feuilles tropicales (contrib/feuilles). nil si désactivées (TG_FEUILLES=0) ou si Metal refuse : la scène continue sans.
    private var feu: FeuFeuilles?
    private var feuPipe: MTLRenderPipelineState?
    private var feuCouronnes: [(base: SIMD3<Float>, height: Float, lean: SIMD3<Float>, seed: Int)] = []
    private var feuDernierT: Float = -1
""", "propriétés")
    r = rep(r, "        compositeFactory = makeComposite\n    }\n",
"""        compositeFactory = makeComposite
        // Feuilles tropicales (contrib/feuilles) : 500 feuilles par défaut ; interrupteur FeuConfig.enabled / TG_FEUILLES=0
        let feuCfg = FeuConfig()
        if feuCfg.enabled {
            feu = try? FeuFeuilles(device: device, config: feuCfg)
            feuPipe = try? feu?.drawPipeline(color: hdrFormat, depth: depthFormat)
            if feuPipe == nil { feu = nil }
            feuCouronnes = GlobeRenderer.feuCocotiers(island: island, layout: layout)
        }
        tgLog("feuilles : \\(feu != nil ? "actives, \\(feuCfg.count) feuilles, \\(feuCouronnes.count) cocotiers" : "désactivées")")
    }
""", "fin de init")
    r = rep(r, "        // --- passe scène HDR\n",
"""        // --- Feuilles tropicales : simulation GPU (île seulement, avant la passe scène)
        if f.mode == .island, let feu {
            let t = f.time
            let dt: Float = feuDernierT < 0 || t <= feuDernierT ? 1.0 / 60 : min(t - feuDernierT, 1.0 / 20)
            feuDernierT = t
            feu.setEmitters(FeuFeuilles.emitters(palms: feuCouronnes, model: u.islandModel))
            feu.sunDir = f.sunDir
            feu.sunIntensity = u.sunDir.w
            feu.flash = storyFX?.fx.flashIntensity ?? 0
            feu.config.ambientShare = f.eye.y > 120 ? 0 : 0.25          // pas de feuilles « ambiantes » en altitude
            feu.config.ambientGround = 0
            feu.config.opacity = max(0, 1 - u.story.x / 15)               // l'île s'enfonce : les feuilles s'effacent
            feu.encodeSimulation(commandBuffer: cb, camera: FeuCamera(eye: f.eye, target: f.target, up: f.up, fovY: f.fovY,
                                                                      aspect: aspect, near: f.near, far: f.far), time: t, dt: dt)
        }

        // --- passe scène HDR
""", "passe scène")
    r = rep(r, """                e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: palmVertCount)
            }

            e.setRenderPipelineState(pOcean)
""", """                e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: palmVertCount)
            }

            // Feuilles tropicales (contrib/feuilles) : après les opaques, avant l'eau → cachées par les cocotiers et le relief
            if let feu, let feuPipe, feu.config.opacity > 0.001 {
                feu.encodeDraw(into: e, pipeline: feuPipe)
                e.setDepthStencilState(dsWrite); e.setCullMode(.none)
                e.setVertexBytes(&u, length: us, index: 1)                 // rétablit GU (tampon 1) pour l'océan
            }

            e.setRenderPipelineState(pOcean)
""", "dessin après cocotiers")
    r = r.rstrip("\n") + """


// MARK: - Feuilles tropicales (contrib/feuilles) : couronnes des cocotiers réellement dessinés (mêmes règles que buildIslandProps)
extension GlobeRenderer {
    static func feuCocotiers(island: GlobeIslandModel, layout L: StLayout) -> [(base: SIMD3<Float>, height: Float, lean: SIMD3<Float>, seed: Int)] {
        var out: [(base: SIMD3<Float>, height: Float, lean: SIMD3<Float>, seed: Int)] = []
        for p in island.palmSpecs {
            if simd_length(SIMD2(p.base.x - L.beach.x, p.base.z - L.beach.z)) < 16 { continue }
            if simd_length(SIMD2(p.base.x - L.hut.x, p.base.z - L.hut.z)) < 7 { continue }
            out.append(p)
        }
        for i in 0..<5 {
            let off = L.r * (Float(i) * 7 - 16) - L.f * (12 + Float(i % 2) * 6)
            var base = L.beach + off
            base.y = island.heightAt(base.x, base.z) - 0.3
            let lean = (L.f * 0.25 + L.r * (stHash(i, 3) - 0.5) * 0.3)
            out.append((base: base, height: 7.5 + 3 * stHash(i, 5), lean: lean, seed: 500 + i))
        }
        return out
    }
}
"""
    open(R, "w", encoding="utf-8").write(r)
    print("GlobeRenderer.swift : feuilles intégrées")

b = open(B, encoding="utf-8").read()
if "feuilles-build" in b: print("build-gilligan.sh contient déjà les tests des feuilles")
else:
    b = rep(b, '    grep -qE "Test run with [0-9]+ tests? .*passed" logs-gilligan/gags3d-tests.log\n',
'''    grep -qE "Test run with [0-9]+ tests? .*passed" logs-gilligan/gags3d-tests.log
    echo "=== tests du module feuilles tropicales (copie dans $S/Feuilles, banc de contrib/feuilles) ==="
    mkdir -p logs-gilligan/feuilles-build
    swiftc -swift-version 5 -O -module-name FeuBanc $S/Feuilles/*.swift contrib/feuilles/harness/main.swift -o logs-gilligan/feuilles-build/feu-banc
    ./logs-gilligan/feuilles-build/feu-banc contrib/feuilles/harness/fond-plage.png logs-gilligan/feuilles-build/captures
''', "build : après gags 3D")
    open(B, "w", encoding="utf-8").write(b)
    print("build-gilligan.sh : tests des feuilles ajoutés")
print("PATCH_OK")
