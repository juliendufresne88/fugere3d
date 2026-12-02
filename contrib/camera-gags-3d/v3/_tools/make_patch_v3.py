# Fabrique v3/integration.patch (se SUBSTITUE au patch v2 : arbre actuel → v3) et v3/integration-sur-v2.patch
# (arbre actuel + patch v2 → v3). Lit macos/ en LECTURE SEULE ; tout s'écrit dans v3/_tmp/patch-v3/ puis v3/.
import os, sys, shutil, subprocess, pathlib
TG = pathlib.Path.home() / "TetrisGilligan"
V3 = TG / "contrib/camera-gags-3d/v3"
V2 = TG / "contrib/camera-gags-3d/v2"
W = V3 / "_tmp/patch-v3"
REL = ["macos/Sources/BlocFugeur3D/CameraGags3D", "macos/Sources/BlocFugeur3D/Globe/GlobeScene.swift",
       "macos/Sources/BlocFugeur3D/Globe/GlobeView.swift", "macos/Sources/BlocFugeur3D/Globe/GlobeRenderer.swift"]
if W.exists():
    W = V3 / ("_tmp/patch-v3-" + subprocess.check_output(["date", "+%H%M%S"]).decode().strip())
def copy_base(dst):
    for r in REL:
        s, d = TG / r, dst / r
        d.parent.mkdir(parents=True, exist_ok=True)
        if s.is_dir(): shutil.copytree(s, d)
        else: shutil.copy2(s, d)
def edit(path, pairs):
    s = path.read_text()
    for old, new in pairs:
        if s.count(old) != 1: sys.exit(f"{path.name} : motif {s.count(old)}× : {old[:80]!r}")
        s = s.replace(old, new)
    path.write_text(s)
a, a2, b = W / "a", W / "a2", W / "b"
copy_base(a); copy_base(a2)
r = subprocess.run(["patch", "-p1", "-d", str(a2), "-i", str(V2 / "integration.patch")], capture_output=True, text=True)
print("patch v2 sur a2 :", r.returncode, r.stdout.strip().replace("\n", " | "))
if r.returncode != 0: sys.exit("le patch v2 ne s'applique plus sur l'arbre actuel")
shutil.copytree(a2, b)
G = b / "macos/Sources/BlocFugeur3D"
for f in (V3 / "Sources/CameraGags3DGilligan").glob("*.swift"):
    shutil.copy2(f, G / "CameraGags3D" / f.name)
edit(G / "Globe/GlobeRenderer.swift", [
    ("    private var hdr: MTLTexture?, depth: MTLTexture?\n",
     "    private var hdr: MTLTexture?, depth: MTLTexture?\n"
     "    /// Gags 3D v3 (contrib/camera-gags-3d) : garder la profondeur de la passe scène (storeAction .store) pour la leur\n"
     "    /// prêter en LECTURE SEULE, même quand le module de particules est absent.\n"
     "    var keepDepthForGags = false\n"
     "    /// Profondeur de la passe scène (depth32Float, usage renderTarget + shaderRead, private, taille de la cible).\n"
     "    /// Contenu valide après `encode` d'une image de l'histoire, dans le même command buffer, si `keepDepthForGags`\n"
     "    /// ou si le module de particules est actif (sinon storeAction .dontCare : contenu indéfini).\n"
     "    var sceneDepth: MTLTexture? { depth }\n"),
    ("        rp.depthAttachment.storeAction = f.story != nil && storyFX != nil ? .store : .dontCare\n",
     "        rp.depthAttachment.storeAction = f.story != nil && (storyFX != nil || keepDepthForGags) ? .store : .dontCare   // gags 3D v3 : profondeur lue\n"),
])
edit(G / "Globe/GlobeScene.swift", [
    ("    private var gags3DPathLogged = false\n",
     "    private var gags3DPathLogged = false\n"
     "    /// Gags 3D v3 : la profondeur de la scène (GlobeRenderer, depth32Float) leur est passée en LECTURE SEULE (réfraction selon\n"
     "    /// la profondeur, soft particles près de l'île). TG_GAGS3D_PROFONDEUR=0 → comportement v2 exact.\n"
     "    private let gags3DDepth: Bool\n"
     "    private var gags3DDepthLogged = false\n"),
    ("        } else {\n            gags3DSons = nil\n        }\n    }\n",
     "        } else {\n            gags3DSons = nil\n        }\n"
     "        gags3DDepth = gags3D != nil && ProcessInfo.processInfo.environment[\"TG_GAGS3D_PROFONDEUR\"] != \"0\"\n"
     "        renderer.keepDepthForGags = gags3DDepth\n"
     "        if gags3D != nil { tgLog(\"gags 3D : profondeur de la scène \\(gags3DDepth ? \"prêtée (v3)\" : \"non prêtée (TG_GAGS3D_PROFONDEUR=0, v2)\")\") }\n"
     "    }\n"),
    ("            do {\n                try g.encode(commandBuffer: commandBuffer, target: target, sceneColor: nil, t: lt,\n"
     "                             view: g3dLookAt(eye: f.eye, target: f.target, up: f.up), lighting: li)\n",
     "            // v3 : profondeur de la passe scène, en lecture seule (île : 1 unité = 1 m ; même projection que la scène)\n"
     "            let sd: G3DSceneDepth? = gags3DDepth && f.mode == .island\n"
     "                ? renderer.sceneDepth.map { G3DSceneDepth(texture: $0, near: f.near, far: f.far, metersPerUnit: 1) } : nil\n"
     "            do {\n                try g.encode(commandBuffer: commandBuffer, target: target, sceneColor: nil, t: lt,\n"
     "                             view: g3dLookAt(eye: f.eye, target: f.target, up: f.up), lighting: li, sceneDepth: sd)\n"
     "                if !gags3DDepthLogged, sd != nil {\n"
     "                    gags3DDepthLogged = true\n"
     "                    tgLog(\"gags 3D : profondeur de la scène = \\(g.lastStats.sceneDepth.rawValue)\")\n"
     "                }\n"),
])
def diff(x, y, out):
    with open(out, "w") as fh:
        r = subprocess.run(["diff", "-ruN", x, y], cwd=W, stdout=fh)
    print(f"{out.name} : diff {x}→{y} code {r.returncode} ({out.stat().st_size} octets)")
diff("a", "b", V3 / "integration.patch")
diff("a2", "b", V3 / "integration-sur-v2.patch")
print("dossier de travail :", W)

# Optionnel : build-gilligan.sh → tests v3 (au lieu de ceux de la v1 / _harness), patch séparé.
ba, bb = W / "bg/a", W / "bg/b"
ba.mkdir(parents=True); bb.mkdir(parents=True)
shutil.copy2(TG / "build-gilligan.sh", ba / "build-gilligan.sh")
shutil.copy2(TG / "build-gilligan.sh", bb / "build-gilligan.sh")
edit(bb / "build-gilligan.sh", [
    ('    echo "=== tests du module camera-gags-3d (swift-testing de contrib/camera-gags-3d/_harness, build dans logs-gilligan) ==="\n',
     '    echo "=== tests du module camera-gags-3d v3 (swift-testing de contrib/camera-gags-3d/v3, build dans logs-gilligan) ==="\n'),
    ('    (cd contrib/camera-gags-3d/_harness && swift test --scratch-path "$OLDPWD/logs-gilligan/gags3d-build" ',
     '    (cd contrib/camera-gags-3d/v3 && swift test --scratch-path "$OLDPWD/logs-gilligan/gags3d-v3-build" '),
])
with open(V3 / "integration-build-gilligan.patch", "w") as fh:
    r = subprocess.run(["diff", "-ruN", "a/build-gilligan.sh", "b/build-gilligan.sh"], cwd=W / "bg", stdout=fh)
print("integration-build-gilligan.patch : code", r.returncode)
