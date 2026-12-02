#!/usr/bin/env python3
"""Génère les 6 personnages v3 (formes des figurines du jeu) : .tgm (format simple pour Swift), .obj/.mtl, atlas PNG 1024, 3 niveaux de détail.
Usage : python3 generer_personnages.py <dossier_sortie>"""
import sys, os, struct, json, math
import numpy as np
import tg_kit as K, tg_tex as X, tg_chars as CH

# (lod, q, densité le long des chemins). LOD haut : ≥ 8× les triangles du plan initial (q = 1, densité 1).
LODS = [(0, 2.7, 2.7), (1, 0.6, 1.0), (2, 0.36, 1.0)]
REFERENCE = (1.0, 1.0)   # « triangles prévus » avant la demande ×8

def vertex_normals(V, F):
    N = np.zeros_like(V)
    a, b, c = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]
    fn = np.cross(b - a, c - a)
    for k in range(3): np.add.at(N, F[:, k], fn)
    # soudure des doublons de couture (même position) : normales moyennées
    key = np.round(V / 1e-5).astype(np.int64)
    _, inv = np.unique(key, axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    acc = np.zeros((inv.max() + 1, 3)); np.add.at(acc, inv, N)
    N = acc[inv]
    # sommets inutilisés (pôles dont tous les triangles dégénérés ont été retirés) : normale radiale
    ln = np.linalg.norm(N, axis=1); bad = ln < 1e-12
    if bad.any(): N[bad] = V[bad] - V.mean(0)
    ln = np.linalg.norm(N, axis=1); N[ln < 1e-12] = (0, 1, 0)
    return K.normalize(N)

def assemble(C, targets=None):
    """Fusionne les pièces : sommets (pos, nrm, uv), indices, table des pièces, cible morph."""
    pos, nrm, uv, idx, parts, tpos, tnrm = [], [], [], [], [], [], []
    names = [p.name for p in C.parts]
    vbase = 0; ibase = 0
    for p in C.parts:
        pv0, pi0 = vbase, ibase
        for li, pr in enumerate(p.prims):
            n = vertex_normals(pr.V, pr.F)
            pos.append(pr.V); nrm.append(n); uv.append(C.atlas.uv(pr.tile, pr.UV)); idx.append(pr.F + vbase)
            if targets is not None:
                tv = targets[p.name][li]; tpos.append(tv); tnrm.append(vertex_normals(tv, pr.F))
            vbase += len(pr.V); ibase += pr.F.size
        parts.append(dict(name=p.name, parent=(names.index(p.parent) if p.parent else -1), pivot=p.pivot.tolist(),
                          istart=pi0, icount=ibase - pi0, vstart=pv0, vcount=vbase - pv0, flags=1 if p.translucent else 0))
    out = dict(pos=np.concatenate(pos), nrm=np.concatenate(nrm), uv=np.concatenate(uv), idx=np.concatenate(idx).reshape(-1), parts=parts)
    if targets is not None: out["tpos"] = np.concatenate(tpos); out["tnrm"] = np.concatenate(tnrm)
    return out

def find_anchors(M):
    """Ancres : triangle du dessus du radeau (pièce corps) + barycentriques (recherche vectorisée en XZ)."""
    P = M["tpos"]; I = M["idx"].reshape(-1, 3)
    corps = next(p for p in M["parts"] if p["name"] == "corps")
    tris = np.arange(corps["istart"] // 3, (corps["istart"] + corps["icount"]) // 3)
    A, B, Cc = P[I[tris, 0]], P[I[tris, 1]], P[I[tris, 2]]
    fn = np.cross(B - A, Cc - A); ln = np.linalg.norm(fn, axis=1)
    up = (ln > 1e-12) & (fn[:, 1] / np.maximum(ln, 1e-12) > 0.7)
    v0 = (Cc - A)[:, [0, 2]]; v1 = (B - A)[:, [0, 2]]
    d00 = (v0 * v0).sum(1); d01 = (v0 * v1).sum(1); d11 = (v1 * v1).sum(1); den = d00 * d11 - d01 * d01
    res = []
    for name, x, z in CH.ANCHORS:
        v2 = np.array([x, z])[None] - A[:, [0, 2]]
        d20 = (v2 * v0).sum(1); d21 = (v2 * v1).sum(1)
        with np.errstate(divide="ignore", invalid="ignore"):
            w2 = (d11 * d20 - d01 * d21) / den; w1 = (d00 * d21 - d01 * d20) / den
        w0 = 1 - w1 - w2
        ok = up & (np.abs(den) > 1e-14) & (w0 >= -1e-9) & (w1 >= -1e-9) & (w2 >= -1e-9)
        if not ok.any(): raise RuntimeError(f"ancre {name} hors du radeau")
        y = w0 * A[:, 1] + w1 * B[:, 1] + w2 * Cc[:, 1]; y[~ok] = -1e9
        k = int(np.argmax(y))
        res.append((name, int(tris[k]), (float(w0[k]), float(w1[k]), float(w2[k]))))
    return res

def write_tgm(path, M, atlas_name, lod, anchors=()):
    nv = len(M["pos"]); ni = len(M["idx"]); has_m = "tpos" in M
    with open(path, "wb") as f:
        f.write(b"TGM1"); f.write(struct.pack("<7I", 1, nv, ni, len(M["parts"]), len(anchors), 1 if has_m else 0, lod))
        f.write(atlas_name.encode().ljust(64, b"\0"))
        vb = np.concatenate([M["pos"], M["nrm"], M["uv"]], 1).astype("<f4"); f.write(vb.tobytes())
        f.write(M["idx"].astype("<u4").tobytes())
        for p in M["parts"]:
            f.write(p["name"].encode().ljust(32, b"\0")); f.write(struct.pack("<i3f5I", p["parent"], *p["pivot"], p["istart"], p["icount"], p["vstart"], p["vcount"], p["flags"]))
        if has_m:
            f.write(np.concatenate([M["tpos"], M["tnrm"]], 1).astype("<f4").tobytes())
        for name, tri, bary in anchors:
            f.write(name.encode().ljust(32, b"\0")); f.write(struct.pack("<I3f", tri, *bary))

def write_obj(path, M, atlas_name, mtl_name, key="pos"):
    base = os.path.basename(path)[:-4]
    with open(path, "w") as f:
        f.write(f"# Tetris Gilligan v3.2 — {base} (généré par code ; textures CC0, voir CREDITS.md)\nmtllib {mtl_name}\n")
        P, N, U = M[key], M["nrm" if key == "pos" else "tnrm"], M["uv"]
        for p in P: f.write(f"v {p[0]:.4f} {p[1]:.4f} {p[2]:.4f}\n")
        for t in U: f.write(f"vt {t[0]:.4f} {1 - t[1]:.4f}\n")
        for n in N: f.write(f"vn {n[0]:.3f} {n[1]:.3f} {n[2]:.3f}\n")
        I = M["idx"].reshape(-1, 3) + 1
        for p in M["parts"]:
            f.write(f"o {p['name']}\nusemtl {'translucide' if p['flags'] & 1 else 'atlas'}\n")
            for a, b, c in I[p["istart"] // 3:(p["istart"] + p["icount"]) // 3]:
                f.write(f"f {a}/{a}/{a} {b}/{b}/{b} {c}/{c}/{c}\n")

def write_mtl(path, atlas_name):
    with open(path, "w") as f:
        f.write(f"newmtl atlas\nKd 1 1 1\nKa 0 0 0\nKs 0.05 0.05 0.05\nNs 20\nd 1\nmap_Kd {atlas_name}\n\n")
        f.write(f"newmtl translucide\nKd 1 1 1\nKs 0.4 0.4 0.4\nNs 80\nd 0.78\nmap_Kd {atlas_name}\nmap_d -imfchan m {atlas_name}\n")

def main(outdir):
    os.makedirs(outdir, exist_ok=True)
    summary = {}
    for cid, build in CH.BUILDERS.items():
        info = {}
        K.DENSITY = REFERENCE[1]
        ref = build(REFERENCE[0]); info["reference_triangles"] = sum(len(pr.F) for p in ref.parts for pr in p.prims)
        for lod, q, dens in LODS:
            K.DENSITY = dens
            C = build(q)
            targets = CH.sam_raft_target(C) if cid == "samLeToucan" else None
            M = assemble(C, targets)
            atlas = f"{cid}_atlas.png"
            anchors = find_anchors(M) if targets is not None else []
            write_tgm(os.path.join(outdir, f"{cid}_lod{lod}.tgm"), M, atlas, lod, anchors)
            if lod == 0:
                C.atlas.save(os.path.join(outdir, atlas), 1024)
                write_mtl(os.path.join(outdir, f"{cid}.mtl"), atlas)
                write_obj(os.path.join(outdir, f"{cid}.obj"), M, atlas, f"{cid}.mtl")
                if targets is not None:
                    write_obj(os.path.join(outdir, f"{cid}_radeau.obj"), M, atlas, f"{cid}.mtl", key="tpos")
                info["tuiles"] = list(C.atlas.names)
                info["pieces"] = [p["name"] for p in M["parts"]]
                info["elements"] = list(C.elements)
                info["details"] = C.extra.get("details", {})   # v3.2 : doigts, traits du visage, plis, coutures, bords
                if "head" in C.extra:
                    Hd = C.extra["head"]; info["tete"] = dict(centre=[float(x) for x in Hd.c], rayon=Hd.R, demi_hauteur=Hd.Hh)
                if cid == "samLeToucan":
                    info["tete"] = dict(centre=[float(x) for x in CH.SAM_HEAD["c"]], rayon=CH.SAM_HEAD["R"], echelle_z=CH.SAM_HEAD["wz"])
            info[f"lod{lod}"] = dict(sommets=len(M["pos"]), triangles=len(M["idx"]) // 3)
            if anchors: info["ancres"] = [a[0] for a in anchors]
        summary[cid] = info
        info["facteur_lod0"] = round(info["lod0"]["triangles"] / info["reference_triangles"], 2)
        print(cid, info["reference_triangles"], {k: v for k, v in info.items() if k.startswith("lod")}, "x", info["facteur_lod0"])
    json.dump(dict(version="3.2.0", personnages=summary, sources_utilisees=sorted(X.USED)), open(os.path.join(outdir, "resume.json"), "w"), indent=1, ensure_ascii=False)
    print("sources :", sorted(X.USED))

if __name__ == "__main__":
    main(sys.argv[1])
