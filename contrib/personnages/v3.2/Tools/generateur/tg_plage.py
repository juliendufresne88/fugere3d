#!/usr/bin/env python3
"""tg_plage — scène de plage OPTIONNELLE haute densité : sable (relief), eau (grille animable), palmiers, noix de coco, rochers.
Écrit plage_base.tgm (décor de base, q = 1) et plage_haute.tgm (≥ 8× les triangles du décor de base),
plage_haute.obj/.mtl et 4 textures répétables 1024 (CC0).
Usage : python3 tg_plage.py <dossier_sortie>"""
import sys, os, math, json, struct
import numpy as np
from PIL import Image
import tg_kit as K
from generer_personnages import vertex_normals

SRC = os.environ.get("TG_TEX_SRC", "/workspace/tg-v2-src/tex-src")
PACK = os.environ.get("TG_PACK", "/workspace/textures-incoming/mardamanger")
TEXTURES = ["plage_sable.png", "plage_eau.png", "plage_tronc.png", "plage_palme.png"]   # index = (flags >> 8) & 0xFF
SABLE, EAU, TRONC, PALME = range(4)
NIVEAU_EAU = -0.25
Q_HAUTE = 3.0

# ------------------------------------------------------------------ textures (répétables)
def _seamless(im, size):
    """Rend une image tuilable : fondu croisé avec sa version décalée d'une demi-période."""
    a = np.asarray(im.convert("RGB").resize((size, size), Image.LANCZOS), np.float32) / 255
    b = np.roll(np.roll(a, size // 2, 0), size // 2, 1)
    t = np.linspace(0, 1, size); w1 = np.minimum(t, 1 - t) * 2          # 0 au bord, 1 au centre
    w = np.minimum(w1[:, None], w1[None, :]) ** 0.8
    return a * w[..., None] + b * (1 - w[..., None])

def textures(outdir):
    def save(arr, name):
        Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8), "RGB").save(os.path.join(outdir, name), optimize=True)
    sable = _seamless(Image.open(os.path.join(SRC, "coast_sand_01.jpg")), 1024)
    save(np.clip(sable * np.array([1.08, 1.02, 0.92]) + 0.04, 0, 1), TEXTURES[SABLE])
    eau = _seamless(Image.open(os.path.join(PACK, "eau/eau-lac_albedo.jpg")), 1024)
    L = eau @ np.array([0.3, 0.59, 0.11]); L = L / L.mean()
    save(np.array([0.10, 0.52, 0.62])[None, None] * (0.75 + 0.35 * L)[..., None], TEXTURES[EAU])
    tr = Image.open(os.path.join(SRC, "palm_tree_bark.jpg")); tr = tr.crop((0, 0, 1024, 1024))
    save(_seamless(tr, 1024), TEXTURES[TRONC])
    lf = Image.open(os.path.join(PACK, "feuillage/feuille-arbre_albedo.jpg")).convert("RGB")
    W, H = lf.size; crop = lf.crop((int(W * 0.38), int(H * 0.38), int(W * 0.62), int(H * 0.62)))
    a = _seamless(crop, 1024); L = a @ np.array([0.3, 0.59, 0.11]); L = L / max(L.mean(), 1e-3)
    v = np.linspace(0, 1, 1024)[None, :]                                # nervure le long de u = 0,5 → veinure claire
    vein = np.exp(-((v - 0.5) / 0.02) ** 2)
    leaf = np.array([0.20, 0.50, 0.14])[None, None] * (0.8 + 0.3 * L)[..., None] + vein[..., None] * np.array([0.25, 0.25, 0.08])
    save(leaf, TEXTURES[PALME])
    return [("Poly Haven — Coast Sand 01", "https://polyhaven.com/a/coast_sand_01", TEXTURES[SABLE]),
            ("Pack mardamanger — eau-lac (procédural CC0)", "pack eau/eau-lac_albedo.jpg", TEXTURES[EAU]),
            ("Poly Haven — Palm Tree Bark", "https://polyhaven.com/a/palm_tree_bark", TEXTURES[TRONC]),
            ("Pack mardamanger — feuille-arbre (ambientCG Leaf001)", "https://ambientcg.com/a/Leaf001", TEXTURES[PALME])]

# ------------------------------------------------------------------ géométrie
def open_prim(V, UV, F, tex):
    p = K.Prim.__new__(K.Prim); p.V = np.asarray(V, float); p.UV = np.asarray(UV, float); p.F = np.asarray(F, np.int64); p.tile = tex
    return p

def grid_faces(nx, nz):
    W = nx + 1; i, j = np.mgrid[0:nz, 0:nx]; p0 = (i * W + j).reshape(-1)
    p1 = p0 + 1; p2 = p0 + W; p3 = p2 + 1
    return np.concatenate([np.stack([p0, p2, p1], 1), np.stack([p1, p2, p3], 1)])   # normale +Y

def hauteur_sable(x, z):
    dunes = 0.55 * np.clip((z - 4) / 10, 0, 1) ** 1.5 * (1 + 0.35 * np.sin(x * 0.45) * np.cos(z * 0.6 + 1.3))
    rides = 0.035 * np.sin(x * 2.1 + z * 0.7) * np.sin(z * 1.7)
    plage = -0.95 * np.clip((-z - 1.5) / 9, 0, 1) ** 1.2
    plat = np.exp(-(x * x + z * z) / 30)                                 # aire de jeu quasi plate
    return (dunes + rides) * (1 - 0.8 * plat) + plage

def sable(q):
    nx, nz = int(48 * q), int(26 * q)
    x = np.linspace(-24, 24, nx + 1); z = np.linspace(-12, 14, nz + 1); X, Z = np.meshgrid(x, z)
    V = np.stack([X, hauteur_sable(X, Z), Z], -1).reshape(-1, 3)
    UV = np.stack([X / 4, Z / 4], -1).reshape(-1, 2) - [-6, -3]          # UV ≥ 0, répétition tous les 4 m
    return open_prim(V, UV, grid_faces(nx, nz), SABLE)

def eau(q):
    nx, nz = int(40 * q), int(22 * q)
    x = np.linspace(-40, 40, nx + 1); z = np.linspace(-60, -2, nz + 1); X, Z = np.meshgrid(x, z)
    V = np.stack([X, np.full_like(X, NIVEAU_EAU), Z], -1).reshape(-1, 3)
    UV = np.stack([X / 8 + 5, Z / 8 + 7.5], -1).reshape(-1, 2)
    return open_prim(V, UV, grid_faces(nx, nz), EAU)

def palmier(q, base, h, lean, yaw, seed):
    r = np.random.default_rng(seed)
    n = max(8, int(14 * q))
    d = np.array([math.sin(yaw), 0, math.cos(yaw)])
    top = np.asarray(base, float) + [0, h, 0] + d * lean
    P = K.bezier(base, np.asarray(base) + [0, h * 0.55, 0] + d * lean * 0.1, top, n)
    t = np.linspace(0, 1, n)
    rad = 0.24 - 0.09 * t
    tronc = K.loft(P, rad, rad, int(14 * q), TRONC, hint=(1, 0, 0), cap0=0.3, cap1=0.3)
    anneaux = []
    for k in range(int(5 + 3 * q)):                                      # bourrelets du stipe
        tt = (k + 0.5) / int(5 + 3 * q); c = K.bezier(base, np.asarray(base) + [0, h * 0.55, 0] + d * lean * 0.1, top, 3)
        p = (1 - tt) ** 2 * c[0] + 2 * (1 - tt) * tt * c[1] + tt ** 2 * c[2]
        rr = 0.245 - 0.09 * tt
        anneaux.append(K.torus(rr, 0.018, TRONC, segs=int(14 * q), tube=max(6, int(4 * q)), c=p))
    couronne = []
    nf = 9
    for f in range(nf):
        a = f / nf * K.TAU + r.uniform(-0.15, 0.15); droop = r.uniform(0.6, 1.1); L = r.uniform(1.9, 2.5)
        out = np.array([math.sin(a), 0, math.cos(a)])
        p0 = top; p1 = top + out * L * 0.5 + [0, 0.45, 0]; p2 = top + out * L + [0, -droop, 0]
        m = max(8, int(10 * q))
        rib = K.bezier(p0, p1, p2, m)
        couronne.append(K.loft(rib, np.linspace(0.03, 0.008, m), np.linspace(0.025, 0.006, m), max(6, int(5 * q)), PALME, hint=(0, 1, 0)))
        side = np.cross(out, [0, 1, 0])
        nl = max(6, int(9 * q))
        for k in range(1, nl):
            tt = k / nl; c = (1 - tt) ** 2 * p0 + 2 * (1 - tt) * tt * p1 + tt ** 2 * p2
            ll = 0.55 * math.sin(math.pi * (0.15 + 0.85 * tt)) + 0.1
            for s in (1, -1):
                tip = c + side * s * ll + [0, -0.18 * ll, 0] + out * 0.12 * ll
                path = K.bezier(c, c + side * s * ll * 0.5 + [0, 0.05, 0], tip, 4)
                w = np.array([0.05, 0.07, 0.05, 0.01]) * (0.6 + 0.6 * ll)
                couronne.append(K.blade(path, w, 0.006, max(4, int(4 * q)), PALME, hint=(0, 1, 0)))
    for k in range(4):                                                   # noix de coco
        a = k * K.TAU / 4 + 0.4
        c = top + [0.17 * math.cos(a), -0.2, 0.17 * math.sin(a)]
        couronne.append(K.ellipsoid(c, (0.13, 0.15, 0.13), TRONC, segs=int(12 * q), rings=max(6, int(7 * q))))
    return [tronc] + anneaux, couronne, top

def rocher(q, c, s, seed):
    r = np.random.default_rng(seed)
    p = K.ellipsoid((0, 0, 0), (1, 0.6, 0.8), SABLE, segs=int(14 * q), rings=max(6, int(8 * q)))
    V = p.V; dirs = K.normalize(V + 1e-9)
    bumps = sum(r.uniform(0.04, 0.1) * np.sin(dirs @ K.normalize(r.normal(size=3)) * r.uniform(3, 7) + r.uniform(0, 6)) for _ in range(5))
    p.V = V * (1 + bumps)[:, None] * s + np.asarray(c)
    p.UV = np.stack([p.V[:, 0] + p.V[:, 2] * 0.5, p.V[:, 1]], -1) / 2 + 10
    return p

PALMIERS = [((-9, None, -1.0), 5.2, 1.3, -0.6, 1), ((-6.5, None, 3.5), 4.3, 0.9, 0.3, 2), ((8.5, None, -0.5), 5.6, 1.5, 0.8, 3),
            ((11.5, None, 4.5), 4.6, 1.0, 2.6, 4), ((-15, None, 7.0), 5.0, 1.2, -2.2, 5), ((16, None, 9.5), 5.4, 1.1, 2.9, 6)]
ROCHERS = [((-4.5, -0.15, -4.2), 0.7, 11), ((5.2, -0.2, -4.6), 0.55, 12), ((13, 0.0, -2.5), 0.9, 13), ((-12.5, 0.0, -3.0), 0.8, 14)]

def scene(q):
    parts = []   # (name, parent, pivot, prims, flags)
    parts.append(("sable", -1, (0, 0, 0), [sable(q)], 0 | (SABLE << 8)))
    parts.append(("rochers", -1, (0, 0, 0), [rocher(q, c, s, sd) for c, s, sd in ROCHERS], 0 | (SABLE << 8)))
    parts.append(("eau", -1, (0, NIVEAU_EAU, 0), [eau(q)], 1 | (EAU << 8)))
    for i, (b, h, lean, yaw, sd) in enumerate(PALMIERS):
        base = (b[0], float(hauteur_sable(np.array(b[0]), np.array(b[2]))) - 0.1, b[2])
        tr, cour, top = palmier(q, base, h, lean, yaw, sd)
        it = len(parts)
        parts.append((f"palmier{i}_tronc", -1, base, tr, TRONC << 8))
        parts.append((f"palmier{i}_couronne", it, tuple(top), cour, PALME << 8))
    return parts

def assemble_scene(parts):
    pos, nrm, uv, idx, table = [], [], [], [], []
    vb = ib = 0
    for name, parent, pivot, prims, flags in parts:
        v0, i0 = vb, ib
        for pr in prims:
            pos.append(pr.V); nrm.append(vertex_normals(pr.V, pr.F)); uv.append(pr.UV); idx.append(pr.F + vb)
            vb += len(pr.V); ib += pr.F.size
        table.append(dict(name=name, parent=parent, pivot=[float(x) for x in pivot], istart=i0, icount=ib - i0, vstart=v0, vcount=vb - v0, flags=flags))
    return dict(pos=np.concatenate(pos), nrm=np.concatenate(nrm), uv=np.concatenate(uv), idx=np.concatenate(idx).reshape(-1), parts=table)

def write_tgm(path, M, lod):
    names = ",".join(TEXTURES); assert len(names) < 64
    with open(path, "wb") as f:
        f.write(b"TGM1"); f.write(struct.pack("<7I", 1, len(M["pos"]), len(M["idx"]), len(M["parts"]), 0, 0, lod))
        f.write(names.encode().ljust(64, b"\0"))
        f.write(np.concatenate([M["pos"], M["nrm"], M["uv"]], 1).astype("<f4").tobytes())
        f.write(M["idx"].astype("<u4").tobytes())
        for p in M["parts"]:
            f.write(p["name"].encode().ljust(32, b"\0")); f.write(struct.pack("<i3f5I", p["parent"], *p["pivot"], p["istart"], p["icount"], p["vstart"], p["vcount"], p["flags"]))

def write_obj(path, M):
    mats = ["sable", "eau", "tronc", "palme"]
    with open(path[:-4] + ".mtl", "w") as f:
        for k, m in enumerate(mats):
            f.write(f"newmtl {m}\nKd 1 1 1\nKs {0.5 if m == 'eau' else 0.03} 0.03 0.03\nNs {90 if m == 'eau' else 10}\nd {0.8 if m == 'eau' else 1}\nmap_Kd {TEXTURES[k]}\n\n")
    with open(path, "w") as f:
        f.write(f"# Tetris Gilligan v2 — scène de plage optionnelle (générée par code ; textures CC0, voir CREDITS.md)\nmtllib {os.path.basename(path)[:-4]}.mtl\n")
        np.savetxt(f, M["pos"], fmt="v %.4f %.4f %.4f")
        U = M["uv"].copy(); U[:, 1] = 1 - U[:, 1]; np.savetxt(f, U, fmt="vt %.4f %.4f")
        np.savetxt(f, M["nrm"], fmt="vn %.3f %.3f %.3f")
        I = M["idx"].reshape(-1, 3) + 1
        for p in M["parts"]:
            f.write(f"o {p['name']}\nusemtl {mats[(p['flags'] >> 8) & 0xFF]}\n")
            T = I[p["istart"] // 3:(p["istart"] + p["icount"]) // 3]
            np.savetxt(f, np.repeat(T, 3, axis=1), fmt="f %d/%d/%d %d/%d/%d %d/%d/%d")

def main(outdir):
    os.makedirs(outdir, exist_ok=True)
    credits = textures(outdir)
    res = {}
    for nom, q, lod in (("plage_base", 1.0, 1), ("plage_haute", Q_HAUTE, 0)):
        K.DENSITY = 1.0
        M = assemble_scene(scene(q))
        write_tgm(os.path.join(outdir, nom + ".tgm"), M, lod)
        if nom == "plage_haute": write_obj(os.path.join(outdir, nom + ".obj"), M)
        res[nom] = dict(q=q, sommets=len(M["pos"]), triangles=len(M["idx"]) // 3,
                        pieces={p["name"]: p["icount"] // 3 for p in M["parts"]})
    res["facteur"] = round(res["plage_haute"]["triangles"] / res["plage_base"]["triangles"], 2)
    res["textures"] = credits
    json.dump(res, open(os.path.join(outdir, "plage_resume.json"), "w"), indent=1, ensure_ascii=False)
    print(res["plage_base"]["triangles"], res["plage_haute"]["triangles"], "x", res["facteur"])

if __name__ == "__main__":
    main(sys.argv[1])
