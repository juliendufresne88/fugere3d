"""tg_chars (v3.2) — les 6 personnages de la gang, maillages polygonaux texturés, articulés par pièces.
Repère : Y haut, personnage tourné vers +Z, pieds à y = 0 ; « _g » = côté gauche du personnage (+X)."""
import numpy as np, math
import tg_kit as K
import tg_tex as X

class Part:
    def __init__(self, name, parent, pivot, translucent=False):
        self.name, self.parent, self.pivot, self.translucent = name, parent, np.asarray(pivot, float), translucent
        self.prims = []
    def add(self, *ps):
        for p in ps: self.prims.append(p)
        return self

class Char:
    def __init__(self, cid, q):
        self.id, self.q = cid, q
        self.parts = []; self.atlas = X.Atlas(); self.tiles = {}
        self.extra = {}; self.elements = []
    def note(self, *names):
        """Inventaire sémantique des éléments (vérifié par selftest-v3 via resume.json)."""
        for n in names:
            if n not in self.elements: self.elements.append(n)
    def seg(self, n): return max(6, int(round(n * self.q)))
    def rings(self, n): return max(4, int(round(n * (0.5 + 0.5 * self.q))))
    def tile(self, name, make):
        if name not in self.tiles: self.tiles[name] = self.atlas.add(name, make())
        return self.tiles[name]
    def part(self, name, parent, pivot, translucent=False):
        p = Part(name, parent, pivot, translucent); self.parts.append(p); return p
    def get(self, name): return next(p for p in self.parts if p.name == name)

# ---------------------------------------------------------------- tête
class Head:
    """Tête : lathe superelliptique (mâchoire affinée), nez, oreilles, yeux, visage peint dans la tuile."""
    def __init__(self, C, center, R=0.22, Hh=0.26, wx=1.0, wz=1.06, jaw=0.22, n=2.4):
        self.C, self.c, self.R, self.Hh, self.wx, self.wz, self.jaw, self.n = C, np.asarray(center, float), R, Hh, wx, wz, jaw, n
        rings = C.rings(22)
        ys = -Hh * np.cos(np.linspace(0, math.pi, rings + 1))
        self.prof = [(self.rr(y), y) for y in ys]
        P = np.array(self.prof); seg = np.linalg.norm(np.diff(P, axis=0), axis=1)
        self.arc = np.concatenate([[0], np.cumsum(seg)]) / seg.sum(); self.ys = ys
    def rr(self, y):
        t = min(abs(y) / self.Hh, 1.0)
        r = self.R * (1 - t ** self.n) ** (1 / self.n)
        if y < 0: r *= 1 - self.jaw * t ** 1.5
        return r
    def surf_z(self, x, y):
        r = self.rr(y); return self.wz * math.sqrt(max(r * r - (x / self.wx) ** 2, 0.0))
    def point(self, x, y, inset=0.0):
        return self.c + np.array([x, y, self.surf_z(x, y) - inset])
    def uv_of(self, x, y):
        r = max(self.rr(y) * self.wx, 1e-4)
        u = 0.5 + math.asin(max(-1, min(1, x / r))) / K.TAU
        v = float(np.interp(y, self.ys, self.arc))
        return u, v
    def px(self, x, y):
        u, v = self.uv_of(x, y); inner = X.TS - 2 * X.PAD
        return X.PAD + u * inner, X.PAD + v * inner
    def skull(self, tile):
        p = K.lathe(self.prof, self.C.seg(32), tile)
        return p.transformed(K.chain(K.T(*self.c), K.S(self.wx, 1, self.wz)))
    def nose(self, tile, y=-0.03, length=0.07, r=0.035, droop=0.015, flat=0.85):
        base = self.point(0, y, inset=0.03)
        self.nez = dict(base=base, length=length, r=r, droop=droop)   # v3.2 : narines
        P = K.bezier(base, base + [0, 0.0, length * 0.6], base + [0, -droop, length], 6)
        rs = np.array([0.55, 0.7, 0.85, 1.0, 1.05, 0.95]) * r
        return K.loft(P, rs, rs * flat, self.C.seg(16), tile, hint=(0, 1, 0), cap0=0.3, cap1=1.0)
    def ears(self, tile, y=0.0, size=0.06, out=0.025):
        res = []
        for s in (1, -1):
            x0 = s * (self.rr(y) * self.wx - 0.012)
            P = K.bezier(self.c + [x0, y + size, -0.01], self.c + [x0 + s * out, y, 0.0], self.c + [x0, y - size, 0.01], 6)
            w = np.array([0.25, 0.75, 1.0, 1.0, 0.8, 0.4]) * size * 0.55
            res.append(K.loft(P, w, w * 0 + 0.014, self.C.seg(12), tile, hint=(1, 0, 0), cap0=0.8, cap1=0.8, cap_rings=3))
        return res
    def eyes(self, tile, x=0.085, y=0.03, r=0.042, look=(0, 0)):
        self.oeil = dict(x=x, y=y, r=r)   # v3.2 : paupières et sourcils calés sur les yeux
        res = []
        for s in (1, -1):
            pos = self.point(s * x, y, inset=r * 0.55)
            yaw = math.asin(max(-1, min(1, s * x / (self.rr(y) * self.wx)))) * 0.6
            M = K.chain(K.T(*pos), K.Ry(yaw + look[0]), K.Rx(math.pi / 2 - look[1]), K.S(r))
            res.append(K.lathe(K.sphere_profile(1, self.C.rings(12)), self.C.seg(18), tile).transformed(M))
        return res
    def hair_shell(self, tile, y_front=0.10, y_back=-0.16, thick=0.025, grow=1.06, back_extra=0.0):
        """Calotte de cheveux : coque fermée au-dessus d'une ligne inclinée (front → nuque)."""
        rings = self.C.rings(14)
        y0 = min(y_front, y_back)
        ys = np.linspace(y0, self.Hh, rings)
        G = 1 + thick / self.R      # v3 : coque = crâne mis à l'échelle (pôle lisse, plus de pointe au sommet)
        outer = [(self.rr(y) * grow * G + back_extra * max(0, -y), y * G if y > 0 else y - thick * 0.5) for y in ys]
        inner = [(0.0, self.Hh * 0.98)] + [(self.rr(y) * 0.98, y) for y in ys[::-1]]
        prof = outer + inner[:-1] + [(self.rr(y0) * grow + thick * 0.5, y0 - thick * 0.5)]
        prof = [(r, y) for r, y in prof]
        # fermer la boucle : dernier point = premier
        prof.append(prof[0])
        p = K.lathe(prof, self.C.seg(32), tile)
        # coupe inclinée : on écrase vers le haut les sommets sous la ligne frontale à l'avant
        V = p.V
        for i in range(len(V)):
            x, y, z = V[i]
            front = (max(0.0, z) / (self.R * self.wz)) ** 0.6   # v3.2 : ligne du front plus haute au-dessus des sourcils
            ycut = y_back + (y_front - y_back) * front
            if y < ycut: V[i, 1] = ycut + (y - ycut) * 0.15
        p = K.Prim(V, p.UV, p.F, tile)
        return p.transformed(K.chain(K.T(*self.c), K.S(self.wx, 1, self.wz)))
    # ---- v3.2 : traits du visage en géométrie (sourcils, paupières, narines, lèvres) ----
    def eyelids(self, tile):
        """Paupières supérieures : calottes minces autour de chaque œil (pivot = centre de l'œil, rotation X = cligner)."""
        o = self.oeil; res = []
        for s in (1, -1):
            pos = self.point(s * o["x"], o["y"], inset=o["r"] * 0.55)
            yaw = math.asin(max(-1, min(1, s * o["x"] / (self.rr(o["y"]) * self.wx)))) * 0.6
            res.append((pos, eyelid_prim(self.C, tile, pos, yaw, o["r"])))
        return res
    def brows(self, tile, w=0.05, half=0.0085, depth=0.0045, arch=0.010, tilt=0.0, dy=0.050):
        """Sourcils : bandes arquées posées sur la peau au-dessus des yeux. tilt > 0 : bout extérieur plus haut."""
        o = self.oeil; res = []
        for s in (1, -1):
            yb = o["y"] + dy; pts = []
            for k in range(7):
                u = k / 6 * 2 - 1                       # −1 bout intérieur … +1 bout extérieur
                xx = s * (o["x"] + 0.004 + u * w)
                pts.append(self.point(xx, yb + arch * (1 - u * u) + tilt * u * 0.5, inset=0.0))
            wd = np.array([0.75, 0.95, 1.0, 1.0, 0.92, 0.75, 0.5]) * half
            pr = K.loft(np.array(pts), wd, np.full(7, depth), self.C.seg(10), tile, hint=(0, 0, 1), cap0=0.6, cap1=0.8, cap_rings=3)
            res.append((np.array(pts).mean(0), pr))
        return res
    def nostrils(self, tile):
        n = self.nez; b = n["base"]; res = []
        tip = b + np.array([0, -n["droop"], n["length"]])
        for s in (1, -1):
            c = b * 0.25 + tip * 0.75 + np.array([s * n["r"] * 0.5, -n["r"] * 0.78, 0])
            res.append(K.ellipsoid(c, (n["r"] * 0.27, n["r"] * 0.15, n["r"] * 0.24), tile, self.C.seg(10), self.C.rings(6)))
        return res
    def mouth(self, levres, interieur, y=-0.14, w=0.05, smile=1.0, r_haut=0.0075, r_bas=0.0095):
        """Bouche : intérieur sombre (visible entre les lèvres, et quand la lèvre inférieure descend), lèvre supérieure ;
        lèvre inférieure renvoyée à part (pièce animable levre_inf)."""
        centre = self.point(0, y)
        inter = K.ellipsoid(self.point(0, y, inset=0.0105), (w * 0.85, 0.017, 0.012), interieur, self.C.seg(16), self.C.rings(8))
        def lip(dy, r0):
            xs = np.linspace(-w, w, 9)
            pts = np.array([self.point(xx, y + dy + smile * 0.011 * (xx / w) ** 2, inset=0.0015) for xx in xs])
            rr = r0 * (0.4 + 0.6 * np.sqrt(np.maximum(0, 1 - (xs / w) ** 2)))
            return K.loft(pts, rr * 0.85, rr, self.C.seg(10), levres, hint=(0, 1, 0), cap0=0.8, cap1=0.8, cap_rings=3)
        return centre, [inter, lip(+0.0085, r_haut)], lip(-0.0095, r_bas)
    def face_parts(self, tete, peau, sourcils, levres, interieur, smile=1.0, mouth_y=-0.14, mouth_w=0.05, brow=dict(), lips=dict()):
        """Ajoute les pièces animables du visage (v3.2) : sourcil_g/d, paupiere_g/d, bouche → levre_inf ; narines dans la tête."""
        C = self.C
        tete.add(*self.nostrils(interieur))
        for (c, pr), sfx in zip(self.brows(sourcils, **brow), ("g", "d")):
            C.part(f"sourcil_{sfx}", "tete", tuple(c)).add(pr)
        for (c, pr), sfx in zip(self.eyelids(peau), ("g", "d")):
            C.part(f"paupiere_{sfx}", "tete", tuple(c)).add(pr)
        centre, haut, bas = self.mouth(levres, interieur, y=mouth_y, w=mouth_w, smile=smile, **lips)
        C.part("bouche", "tete", tuple(centre)).add(*haut)
        C.part("levre_inf", "bouche", tuple(centre)).add(bas)
        C.note("sourcils", "paupieres", "narines", "levres", "bouche_ouvrable")
        C.extra.setdefault("details", {})["traits_visage"] = ["yeux", "paupieres", "sourcils", "nez", "narines", "bouche", "levres"]

    def paint_face(self, tile_arr, brow=(0.25, 0.15, 0.1), mouth=(0.55, 0.18, 0.2), blush=(0.95, 0.55, 0.55),
                   eye_x=0.085, eye_y=0.03, smile=1.0, brow_tilt=0.0, freckles=False, lashes=False, lips=None, mouth_y=-0.12, geo=True):
        """v3.2 : geo=True → sourcils et bouche sont en géométrie ; on ne peint plus que joues, cils, taches de rousseur."""
        for s in (1, -1):
            cx, cy = self.px(s * eye_x, eye_y + 0.075)
            if not geo: X.paint_arc(tile_arr, cx, cy + s * brow_tilt * 4, 13, 3, 2.6, brow, up=False)
            bx, by = self.px(s * (eye_x + 0.035), eye_y - 0.075)
            X.paint_disc(tile_arr, bx, by, 9, 6, blush, soft=6)
            if freckles:
                for k in range(4):
                    fx, fy = self.px(s * (eye_x + 0.005 + 0.012 * k), eye_y - 0.05 - 0.008 * (k % 2))
                    X.paint_disc(tile_arr, fx, fy, 1.3, 1.3, (0.6, 0.35, 0.2), soft=1)
            if lashes:
                lx, ly = self.px(s * (eye_x + 0.04), eye_y + 0.035)
                X.paint_arc(tile_arr, lx, ly, 5, 2, 1.6, (0.08, 0.05, 0.05), up=False)
        if geo: return
        mx, my = self.px(0, mouth_y)
        if lips is not None:
            X.paint_disc(tile_arr, mx, my, 12, 4.5, lips, soft=2)
        X.paint_arc(tile_arr, mx, my + 2 * smile, 12, 4 * smile, 1.8, mouth, up=True)

# ---------------------------------------------------------------- corps humanoïde
def torso(C, sections, tile, z_off=None, cap0=0.5, cap1=0.6, radmod=None):
    ys = [s[0] for s in sections]; z = z_off or [0] * len(sections)
    P = [(0, y, zz) for y, zz in zip(ys, z)]
    return K.loft(P, [s[1] for s in sections], [s[2] for s in sections], C.seg(28), tile, hint=(0, 0, 1), cap0=cap0, cap1=cap1,
                  radmod=radmod if fin(C) else None)

# ---------------------------------------------------------------- v3.2 : détails (doigts, plis, coutures, bords, visage)
def fin(C):
    """Détails fins (plis, coutures, bords) : base (q = 1) et LOD haut ; absents des LOD moyen et bas (vus de loin)."""
    return C.q >= 0.99

def detail(C, cle, *zones):
    d = C.extra.setdefault("details", {}).setdefault(cle, [])
    for z in zones:
        if z not in d: d.append(z)

def plis_bas(n_v=5, amp_v=0.10, n_h=3, amp_h=0.10, t0=0.6, phase=0.0):
    """Plis vers la fin d'un tube (t → 1) : drapé vertical (n_v plis autour) + accordéon (n_h bourrelets)."""
    def f(t, ang):
        e = max(0.0, (t - t0) / (1 - t0))
        return 1 + amp_v * e * math.cos(n_v * ang + phase) + amp_h * e * math.sin(math.pi * n_h * e) ** 2
    return f

def plis_bande(t0, t1, n=7, amp=0.05, phase=0.3):
    """Plis verticaux sur une bande t0..t1 du tube (fronces de taille, drapé de chemise)."""
    def f(t, ang):
        if t <= t0 or t >= t1: return 1.0
        e = math.sin(math.pi * (t - t0) / (t1 - t0))
        return 1 + amp * e * math.cos(n * ang + phase)
    return f

def couture(C, pts, tile, r=0.0032):
    """Couture en relief (passepoil) le long d'une polyligne posée sur le vêtement."""
    return K.loft(np.asarray(pts, float), r, r, max(6, C.seg(6)), tile, hint=(0, 0, 1), cap0=0.5, cap1=0.5, cap_rings=2)

def couture_torse(C, sections, z_off, side, tile, radmod=None, y0=None, y1=None, n=12):
    """Couture latérale du torse (x = ±rx, là où le loft a une colonne de sommets)."""
    ys = np.array([s[0] for s in sections]); rx = np.array([s[1] for s in sections]); zo = np.array(z_off or [0] * len(sections))
    y0 = ys[0] + 0.01 if y0 is None else y0; y1 = ys[-2] if y1 is None else y1
    pts = []
    for y in np.linspace(y0, y1, n):
        t = float(np.interp(y, ys, np.linspace(0, 1, len(ys))))
        f = radmod(t, 0.0 if side > 0 else math.pi) if radmod else 1.0
        pts.append((side * (np.interp(y, ys, rx) * f + 0.0012), y, np.interp(y, ys, zo)))
    return couture(C, pts, tile)

def ligne_membre(a, b, ra, rb, direction, bulge=0.0, radmod=None, hint=(0, 0, 1), n=10, t0=0.02, t1=0.98, off=0.0012):
    """Points sur la surface d'un membre (limb a→b) du côté `direction` (couture extérieure de jambe…)."""
    a = np.asarray(a, float); b = np.asarray(b, float); Tn = K.normalize(b - a)
    Sv = K.normalize(np.cross(Tn, K.normalize(np.asarray(hint, float)))); Wv = np.cross(Sv, Tn)
    dvec = np.asarray(direction, float); dvec = K.normalize(dvec - np.dot(dvec, Tn) * Tn)
    ang = math.atan2(float(np.dot(dvec, Wv)), float(np.dot(dvec, Sv)))
    pts = []
    for t in np.linspace(t0, t1, n):
        r = ra + (rb - ra) * t + bulge * math.sin(math.pi * t)
        f = radmod(t, ang) if radmod else 1.0
        pts.append(a + (b - a) * t + dvec * (r * f + off))
    return pts

def bord_tube(C, pos, direction, R, tube, tile, rz=1.0):
    """Bord roulé (ourlet, poignet, revers) : tore perpendiculaire à `direction`."""
    return K.torus(R, tube, tile, C.seg(20), 6, M=K.S(1, 1, rz)).transformed(_align_y(pos, direction))

def eyelid_prim(C, tile, pos, yaw, r, tilt=-0.62, half_angle=88):
    """Calotte mince (paupière) autour d'une sphère d'œil de rayon r ; ouverte : bord avant ≈ 37° au-dessus de l'axe."""
    R1, R0 = r * 1.13, r * 1.05; th = math.radians(half_angle); n = C.rings(10)
    outer = [(R1 * math.sin(th * i / n), R1 * math.cos(th * i / n)) for i in range(n + 1)]
    inner = [(R0 * math.sin(th * i / n), R0 * math.cos(th * i / n)) for i in range(n, -1, -1)]
    p = K.lathe(outer + inner, C.seg(18), tile)
    return p.transformed(K.chain(K.T(*pos), K.Ry(yaw), K.Rx(tilt)))

def arm(C, side, shoulder, elbow, wrist, hand_dir, tiles, r=(0.055, 0.048, 0.046, 0.037), hand_hint=(1, 0, 0),
        hand_len=0.13, hand_w=0.05, thumb_side=(0, 0, 1), sleeve_end=None, plis_haut=None, plis_bas_=None, poignet=False, curl=0.35):
    """Bras articulé : haut (épaule→coude), bas (coude→poignet), main (v3.2 : paume + 4 doigts + pouce).
    plis_haut / plis_bas_ : plis de manche (radmod) ; poignet : bord roulé de manche au poignet."""
    sfx = "g" if side > 0 else "d"
    up, lo, hand = tiles
    pu = C.part(f"bras_{sfx}_haut", "torse", shoulder).add(K.limb(shoulder, elbow, r[0], r[1], C.seg(16), up, bulge=0.006,
                                                                  radmod=plis_haut if fin(C) else None))
    pl = C.part(f"bras_{sfx}_bas", f"bras_{sfx}_haut", elbow).add(K.limb(elbow, wrist, r[2], r[3], C.seg(16), lo,
                                                                         radmod=plis_bas_ if fin(C) else None))
    if sleeve_end is not None:   # manchette de tissu
        pu.add(K.torus(r[1] + 0.006, 0.012, up, C.seg(16), 6).transformed(_align_y(elbow, np.asarray(elbow) - np.asarray(shoulder))))
    if plis_haut is not None and fin(C): detail(C, "plis", "manches")
    if poignet and fin(C):
        fa = K.normalize(np.asarray(wrist, float) - np.asarray(elbow, float))
        pl.add(bord_tube(C, np.asarray(wrist, float) - fa * 0.014, fa, r[3] + 0.003, 0.0085, lo)); detail(C, "bords", "poignets")
    d = K.normalize(hand_dir); w = np.asarray(wrist, float)
    hh = K.normalize(np.asarray(hand_hint, float))
    wa = np.cross(d, hh)
    if np.linalg.norm(wa) < 1e-6: wa = np.cross(d, [1.0, 0, 0])
    wa = K.normalize(wa); nrm = K.normalize(np.cross(wa, d))
    palm_len = hand_len * 0.6
    P = np.array([w + d * t for t in np.array([0.0, 0.25, 0.55, 0.85, 1.0]) * palm_len])
    wr = np.array([0.8, 1.0, 1.08, 1.06, 0.95]) * hand_w
    palm = K.loft(P, wr, wr * 0.5, C.seg(16), hand, hint=hand_hint, cap0=0.4, cap1=0.6)
    ts = np.asarray(thumb_side, float); tsp = ts - np.dot(ts, d) * d
    tsn = K.normalize(tsp) if np.linalg.norm(tsp) > 1e-6 else wa
    cdir = nrm * (1.0 if np.dot(tsn, nrm) >= 0 else -1.0)            # les doigts se replient du côté du pouce (paume)
    rf = hand_w * 0.22; prims = [palm]          # doigts espacés de 0,5·hand_w > 2·rf : jamais soudés entre eux
    for o, L in zip((-0.74, -0.25, 0.25, 0.74), (0.40, 0.46, 0.43, 0.34)):
        Lk = L * hand_len
        base = w + d * palm_len * 0.86 + wa * o * hand_w
        pts = K.bezier(base, base + d * Lk * 0.6, base + d * Lk * (1 - curl * 0.3) + cdir * Lk * curl, 5)
        rr = np.array([1.0, 0.97, 0.92, 0.85, 0.74]) * rf * (0.88 if abs(o) > 0.5 and L < 0.4 else 1.0)
        prims.append(K.loft(pts, rr, rr * 0.85, C.seg(8), hand, hint=tuple(cdir), cap0=0.5, cap1=1.0, cap_rings=3))
    t0 = w + d * palm_len * 0.28 + tsn * hand_w * 0.55
    pts = K.bezier(t0, t0 + d * 0.022 + tsn * 0.02, t0 + d * 0.05 + tsn * 0.024 + cdir * 0.01, 5)
    rr = np.array([1.15, 1.1, 1.0, 0.92, 0.8]) * rf
    prims.append(K.loft(pts, rr, rr * 0.88, C.seg(8), hand, hint=tuple(cdir), cap0=0.5, cap1=1.0, cap_rings=3))
    C.part(f"main_{sfx}", f"bras_{sfx}_bas", wrist).add(*prims)
    C.extra.setdefault("details", {}).setdefault("doigts", {})[f"main_{sfx}"] = 5
    C.note("mains_a_doigts")

def _align_y(pos, direction):
    """Matrice plaçant l'axe Y local le long de `direction`, à la position pos."""
    y = K.normalize(direction); ref = np.array([0, 0, 1.0]) if abs(y[2]) < 0.9 else np.array([1.0, 0, 0])
    x = K.normalize(np.cross(y, ref)); z = np.cross(x, y)
    M = np.eye(4); M[:3, 0] = x; M[:3, 1] = y; M[:3, 2] = z; M[:3, 3] = pos; return M

def rot_between(a, b):
    a = K.normalize(a); b = K.normalize(b); v = np.cross(a, b); c = float(np.dot(a, b))
    if np.linalg.norm(v) < 1e-8: return np.eye(4)
    vx = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    R = np.eye(3) + vx + vx @ vx * (1 / (1 + c)); M = np.eye(4); M[:3, :3] = R; return M

def leg(C, side, hip, knee, ankle, tiles, r=(0.085, 0.066, 0.062, 0.046), shoe=dict(), shin_tile=None, pantalon=False, plis=None,
        revers=None, couture_ext=False):
    """v3.2 : pantalon=True → plis au bas de la jambe (plis=radmod), couture extérieure, revers (hauteur au-dessus de la cheville)."""
    sfx = "g" if side > 0 else "d"
    th, sh, shoe_t, sole_t = tiles
    st = shin_tile if shin_tile is not None else sh
    pm = (plis or plis_bas(n_v=5, amp_v=0.09, n_h=2, amp_h=0.08, t0=0.55, phase=0.4 * side)) if (pantalon and fin(C)) else None
    jh = C.part(f"jambe_{sfx}_haut", "bassin", hip).add(K.limb(hip, knee, r[0], r[1], C.seg(16), th, bulge=0.008))
    jb = C.part(f"jambe_{sfx}_bas", f"jambe_{sfx}_haut", knee).add(K.limb(knee, ankle, r[2], r[3], C.seg(16), st, radmod=pm))
    if pantalon and fin(C):
        detail(C, "plis", "bas_de_pantalon")
        if couture_ext:
            out = (side, 0, 0)
            jh.add(couture(C, ligne_membre(hip, knee, r[0], r[1], out, bulge=0.008, t0=0.08), th))
            jb.add(couture(C, ligne_membre(knee, ankle, r[2], r[3], out, radmod=pm, t1=0.9), st))
            detail(C, "coutures", "cotes_de_pantalon")
        if revers:
            a = np.asarray(ankle, float); k_ = np.asarray(knee, float); dd = K.normalize(a - k_)
            t = 1 - revers / np.linalg.norm(a - k_)
            rr = (r[2] + (r[3] - r[2]) * t) * (1.17 if pm else 1.0)   # ample : passe par-dessus les plis
            jb.add(bord_tube(C, k_ + (a - k_) * t, dd, rr + 0.004, 0.011, st)); detail(C, "bords", "revers_de_pantalon")
    a = np.asarray(ankle, float)
    L = shoe.get("len", 0.25); W = shoe.get("w", 0.065); Hs = shoe.get("h", 0.055); back = shoe.get("back", 0.06)
    P = np.array([[a[0], 0.065, a[2] - back], [a[0], 0.07, a[2] - back + L * 0.3], [a[0], 0.06, a[2] - back + L * 0.65],
                  [a[0] + side * 0.006, 0.05, a[2] - back + L]])
    body = K.loft(P, [W * 0.85, W, W * 1.05, W * 0.9], [Hs, Hs * 1.05, Hs * 0.85, Hs * 0.7], C.seg(18), shoe_t, hint=(0, 1, 0), cap0=0.8, cap1=1.0)
    Ps = P.copy(); Ps[:, 1] = 0.016
    sole = K.loft(Ps, [W * 0.95, W * 1.08, W * 1.12, W * 0.98], 0.016, C.seg(18), sole_t, hint=(0, 1, 0), cap0=0.8, cap1=1.0)
    prims = [body, sole]
    if shoe.get("shaft"):
        prims.append(K.limb(a + [0, -0.02, 0], a + [0, shoe["shaft"], 0], W * 1.05, W * 1.1, C.seg(16), shoe_t, cap0=0.4, cap1=0.3))
    C.part(f"pied_{sfx}", f"jambe_{sfx}_bas", ankle).add(*prims)

# ---------------------------------------------------------------- personnages (v3 : formes des figurines du jeu)
# Couleurs de référence = GilliganMode.drawCharacter (figurines 2D du jeu, lues sur le Mac en lecture seule).
FIG = {
    "capitaineMasterBaitLaVerge": dict(peau="#f5bf99", haut="#26409a", jambes="#e6d9b3", casquette="#f7f7f7", visiere="#0d0d1a", insigne="#f2bf33"),
    "professeurDufrane": dict(peau="#f2c7a6", haut="#f2f2f2", jambes="#4d4d59", cheveux="#bfbfc7", jello="#33d94d"),
    "ginger": dict(peau="#faccad", robe="#1a8c52", haut="#1a9959", cheveux="#d94d1f"),
    "maryAnn": dict(peau="#f2c299", haut="#f28099", jambes="#4066bf", cheveux="#66401f"),
    "danielSan": dict(peau="#d9a880", haut="#f7f7f7", jambes="#f7f7f7", ceinture="#0d0d0d", bandeau="#d91a1f"),
    "samLeToucan": dict(corps="#1f1f24", chandail="#d9261f", bavette="#fafaf2", bec="#ff991a", bout_bec="#e6331a", bob="#f7f7ed", pattes="#ff991a"),
}
VICHY_HAUT_MARY_ANN = True    # v3.1 (Julien, 26/11) : léger quadrillage blanc sur le haut rose, comme la figurine
VICHY_PAS = 16                # largeur d'une bande en pixels de tuile (256 px → 8 carreaux par tuile)
VICHY_FORCE = 0.22            # part de blanc là où deux bandes se croisent (la moitié sur une bande seule)

def vichy_masque(n):
    """Masque du quadrillage (0 = rose pur, VICHY_FORCE/2 = une bande, VICHY_FORCE = croisement), n × n."""
    g = ((np.arange(n) * 256 // n // VICHY_PAS) % 2 == 0).astype(np.float32)
    return (g[:, None] * 0.5 + g[None, :] * 0.5) * VICHY_FORCE

def capitaine(q):
    C = Char("capitaineMasterBaitLaVerge", q); F = FIG[C.id]
    peau = C.tile("peau", lambda: X.skin(X.rgb(F["peau"]), 11))
    visage = C.tile("visage", lambda: X.skin(X.rgb(F["peau"]), 11))
    tricot = C.tile("chandail_bleu", lambda: X.fabric("tricot", X.rgb(F["haut"]), zoom=0.45, contrast=1.2, seed=1))
    pant = C.tile("pantalon_beige", lambda: X.fabric("lin", X.rgb(F["jambes"]), zoom=0.45, contrast=1.0, seed=2))
    cuir = C.tile("bottes", lambda: X.fabric("cuir", X.rgb("#4a2c16"), zoom=0.4, contrast=1.4, seed=3))
    semelle = C.tile("semelle", lambda: X.plain(X.rgb("#2a1c12")))
    casq = C.tile("casquette_blanche", lambda: X.fabric("jersey", X.rgb(F["casquette"]), zoom=0.4, contrast=0.5, seed=4))
    visiere = C.tile("visiere_noire", lambda: X.fabric("cuir2", X.rgb(F["visiere"]), zoom=0.3, contrast=0.8, seed=5))
    bande = C.tile("bande_noire", lambda: X.fabric("jersey", X.rgb("#14141c"), zoom=0.4, contrast=0.8, seed=8))
    insigne = C.tile("insigne_or", lambda: X.metal(X.rgb(F["insigne"])))
    oeil = C.tile("oeil", lambda: X.eye(X.rgb("#2f5f9e")))
    ceinture = C.tile("ceinture", lambda: X.fabric("cuir2", X.rgb("#3b2414"), zoom=0.3, seed=7))
    sourcils = C.tile("sourcils", lambda: X.hair(X.rgb("#6b5242"), 12))
    levres = C.tile("levres", lambda: X.plain((0.80, 0.47, 0.44), grain=0.03))
    bouche_int = C.tile("bouche_int", lambda: X.plain((0.32, 0.07, 0.08), grain=0.03))
    hipY = 0.80
    b = C.part("bassin", None, (0, hipY, 0))
    b.add(torso(C, [(0.70, 0.21, 0.18), (0.80, 0.27, 0.24), (0.90, 0.30, 0.28)], pant, cap0=0.6, cap1=0.3))
    b.add(K.torus(0.29, 0.03, ceinture, C.seg(32), 8, c=(0, 0.9, 0.02), M=K.S(1, 1, 1.0)))
    t = C.part("torse", "bassin", (0, 0.92, 0))
    secs = [(0.86, 0.28, 0.27), (0.98, 0.33, 0.33), (1.12, 0.35, 0.36), (1.26, 0.31, 0.29), (1.37, 0.24, 0.18), (1.45, 0.11, 0.09)]
    zo = [0.02, 0.05, 0.07, 0.04, 0.0, 0.0]
    pl = plis_bande(0.0, 0.32, n=9, amp=0.025)
    t.add(torso(C, secs, tricot, z_off=zo, radmod=pl))
    if fin(C):   # v3.2 : bord côte du chandail, coutures de côté
        t.add(K.torus(0.283, 0.026, tricot, C.seg(36), 8, c=(0, 0.875, 0.02), M=K.S(1, 1, 0.97)))
        for sd in (1, -1): t.add(couture_torse(C, secs, zo, sd, tricot, radmod=pl, y0=0.92, y1=1.30))
        detail(C, "bords", "bas_du_chandail"); detail(C, "coutures", "cotes_du_chandail"); detail(C, "plis", "taille")
    t.add(K.torus(0.12, 0.035, tricot, C.seg(24), 8, c=(0, 1.44, 0)))             # col
    t.add(K.limb((0, 1.40, 0), (0, 1.56, 0.0), 0.075, 0.07, C.seg(16), peau))      # cou
    C.note("corps_rond_bleu", "pantalon_beige")
    H = Head(C, (0, 1.76, 0.0), R=0.235, Hh=0.255, wx=1.02, wz=1.05, jaw=0.12)
    tete = C.part("tete", "torse", (0, 1.52, 0))
    tete.add(H.skull(visage), H.nose(peau, y=-0.02, length=0.07, r=0.042, droop=0.01), *H.ears(peau, y=-0.01, size=0.06), *H.eyes(oeil, x=0.085, y=0.035, r=0.04))
    C.note("visage_rase")          # v3 : ni barbe ni moustache
    # vraie casquette de capitaine : bandeau noir, calotte blanche plate qui déborde, visière noire, insigne doré
    cy = H.c[1] + 0.115
    cq = C.part("casquette", "tete", (0, cy, 0))
    crown = [(0, cy - 0.01), (0.232, cy - 0.01), (0.238, cy + 0.07), (0.275, cy + 0.12), (0.305, cy + 0.15), (0.31, cy + 0.165),
             (0.30, cy + 0.18), (0.22, cy + 0.19), (0.0, cy + 0.195)]
    cq.add(K.lathe(crown, C.seg(40), casq).transformed(K.chain(K.T(0, 0, 0.005), K.S(1, 1, 1.04))))
    band = [(0.231, cy - 0.015), (0.247, cy - 0.015), (0.251, cy + 0.072), (0.237, cy + 0.075), (0.231, cy - 0.015)]
    cq.add(K.lathe(band, C.seg(40), bande).transformed(K.chain(K.T(0, 0, 0.005), K.S(1, 1, 1.04))))
    vis = K.bezier((0, cy + 0.005, 0.19), (0, cy - 0.005, 0.29), (0, cy - 0.03, 0.36), 6)
    cq.add(K.loft(vis, np.array([0.19, 0.18, 0.16, 0.13, 0.09, 0.045]), 0.012, C.seg(18), visiere, hint=(0, 1, 0), cap0=0.3, cap1=1.0))
    cq.add(K.ellipsoid((0, cy + 0.105, 0.278), (0.045, 0.035, 0.016), insigne, C.seg(16), 8))
    if fin(C):   # v3.2 : cordon doré au-dessus de la visière, piqûre du bord de la calotte
        cq.add(couture(C, [(0.252 * math.sin(f), cy + 0.052, 0.005 + 0.262 * math.cos(f)) for f in np.linspace(-1.0, 1.0, 13)], insigne, r=0.0065))
        cq.add(K.torus(0.306, 0.0035, casq, C.seg(48), 6, c=(0, cy + 0.168, 0.005), M=K.S(1, 1, 1.04)))
        detail(C, "bords", "cordon_de_casquette"); detail(C, "coutures", "calotte")
    C.note("casquette_capitaine", "calotte_blanche", "visiere_noire", "insigne_dore")
    # bras : les deux mains sur la bedaine (plus de canne à pêche)
    for s in (1, -1):
        arm(C, s, (s * 0.31, 1.33, 0.0), (s * 0.40, 1.08, 0.12), (s * 0.26, 0.98, 0.34), (-s * 0.7, -0.1, 0.4), (tricot, tricot, peau),
            r=(0.075, 0.065, 0.064, 0.05), hand_w=0.058, hand_hint=(0, 1, 0), thumb_side=(0, 1, 0),
            plis_haut=plis_bas(n_v=4, amp_v=0.07, n_h=2, amp_h=0.06, t0=0.65), plis_bas_=plis_bas(n_v=5, amp_v=0.06, n_h=2, amp_h=0.07, t0=0.6), poignet=True)
    for s in (1, -1):
        leg(C, s, (s * 0.13, 0.78, 0), (s * 0.14, 0.44, 0.02), (s * 0.14, 0.10, 0.0), (pant, pant, cuir, semelle),
            r=(0.11, 0.09, 0.085, 0.07), shoe=dict(len=0.28, w=0.075, h=0.06, shaft=0.12), pantalon=True, couture_ext=True)
    H.face_parts(tete, visage, sourcils, levres, bouche_int, smile=1.0, mouth_y=-0.14, mouth_w=0.055,
                 brow=dict(w=0.052, half=0.0105, depth=0.0055, arch=0.010))
    H.paint_face(C.atlas.tile_array(visage), brow=(0.42, 0.32, 0.26), eye_x=0.085, eye_y=0.035, smile=1.0, mouth_y=-0.14)
    C.extra["head"] = H
    return C

def professeur(q):
    C = Char("professeurDufrane", q); F = FIG[C.id]
    peau = C.tile("peau", lambda: X.skin(X.rgb(F["peau"]), 21))
    visage = C.tile("visage", lambda: X.skin(X.rgb(F["peau"]), 21))
    chemise = C.tile("chemise_blanche", lambda: X.fabric("lin", X.rgb(F["haut"]), zoom=0.4, contrast=0.55, seed=2))
    pantalon = C.tile("pantalon_fonce", lambda: X.fabric("lin", X.rgb(F["jambes"]), zoom=0.4, contrast=1.2, seed=3))
    souliers = C.tile("souliers", lambda: X.fabric("cuir2", X.rgb("#1c1816"), zoom=0.3, contrast=1.2, seed=4))
    semelle = C.tile("semelle", lambda: X.plain(X.rgb("#1a1310")))
    cheveux = C.tile("cheveux_gris", lambda: X.hair(X.rgb(F["cheveux"]), 22, curly=True))
    oeil = C.tile("oeil", lambda: X.eye(X.rgb("#4f7a33")))
    monture = C.tile("monture", lambda: X.metal(X.rgb("#1e1a18")))
    def _jello_vert():   # Jell-O vert comme dans le jeu (retint.py : 0,20 / 0,85 / 0,30), translucide
        t = X.jello(); L = t[..., :3].mean(-1, keepdims=True) / max(float(t[..., :3].mean()), 1e-3)
        t[..., :3] = np.clip(np.array([0.20, 0.85, 0.30])[None, None] * L, 0, 1); return t
    jel = C.tile("jello", _jello_vert)
    cerise = C.tile("cerise", lambda: X.plain(X.rgb("#b00a1e"), grain=0.02))
    creme = C.tile("creme", lambda: X.plain(X.rgb("#fbf7ee"), grain=0.02))
    levres = C.tile("levres", lambda: X.plain((0.78, 0.50, 0.47), grain=0.03))
    bouche_int = C.tile("bouche_int", lambda: X.plain((0.32, 0.07, 0.08), grain=0.03))
    b = C.part("bassin", None, (0, 0.86, 0))
    b.add(torso(C, [(0.80, 0.15, 0.13), (0.88, 0.18, 0.15), (0.97, 0.18, 0.145)], pantalon, cap0=0.6, cap1=0.3))
    t = C.part("torse", "bassin", (0, 0.98, 0))
    # v3.2 : silhouette un peu plus ronde au ventre (figurine : corps en œuf)
    secs = [(0.92, 0.175, 0.14), (1.05, 0.18, 0.145), (1.20, 0.20, 0.15), (1.34, 0.21, 0.13), (1.44, 0.18, 0.11), (1.50, 0.09, 0.075)]
    pl = plis_bande(0.0, 0.36, n=8, amp=0.045)
    t.add(torso(C, secs, chemise, radmod=pl))
    t.add(K.torus(0.085, 0.022, chemise, C.seg(24), 8, c=(0, 1.50, 0.0)))     # col de chemise
    ys = np.array([q[0] for q in secs]); rz = np.array([q[2] for q in secs]); tt = np.linspace(0, 1, len(secs))
    def zf(y): return float(np.interp(y, ys, rz)) * (pl(float(np.interp(y, ys, tt)), math.pi / 2) if fin(C) else 1.0)
    if fin(C):   # patte de boutonnage, coutures de côté, ceinture du pantalon
        P = np.array([(0, y, zf(y) + 0.0015) for y in np.linspace(0.95, 1.40, 10)])
        t.add(K.blade(P, np.full(10, 0.017), 0.0035, C.seg(10), chemise))
        for sd in (1, -1): t.add(couture_torse(C, secs, None, sd, chemise, radmod=pl, y0=0.97, y1=1.40))
        b.add(K.torus(0.182, 0.012, souliers, C.seg(32), 6, c=(0, 0.962, 0), M=K.S(1, 1, 0.8)))
        detail(C, "bords", "patte_de_boutonnage", "ceinture"); detail(C, "coutures", "cotes_de_chemise"); detail(C, "plis", "chemise_rentree")
    for k in range(4):
        yb = 1.37 - 0.1 * k
        t.add(K.ellipsoid((0, yb, zf(yb) + 0.005), (0.011, 0.011, 0.007), monture, 10, 6))   # boutons
    C.note("haut_blanc", "pantalon_fonce", "lunettes_rondes")
    t.add(K.limb((0, 1.46, 0), (0, 1.60, 0.0), 0.055, 0.052, C.seg(14), peau))
    H = Head(C, (0, 1.82, 0.01), R=0.20, Hh=0.27, wx=0.98, wz=1.05, jaw=0.25)
    tete = C.part("tete", "torse", (0, 1.58, 0))
    tete.add(H.skull(visage), H.nose(peau, y=-0.02, length=0.09, r=0.03, droop=0.03, flat=0.8), *H.ears(peau, y=-0.0, size=0.065),
             *H.eyes(oeil, x=0.075, y=0.035, r=0.034))
    for s in (1, -1):
        tete.add(K.ellipsoid(H.c + [s * 0.19, 0.04, -0.04], (0.06, 0.09, 0.11), cheveux, C.seg(18), C.rings(10)))
        tete.add(K.ellipsoid(H.c + [s * 0.12, 0.17, -0.1], (0.06, 0.05, 0.07), cheveux, C.seg(14), 8))
        tete.add(K.ellipsoid(H.c + [s * 0.15, 0.17, -0.035], (0.075, 0.068, 0.075), cheveux, C.seg(16), C.rings(9)))   # v3.2 : touffes hautes (figurine)
        ec = H.point(s * 0.075, 0.035) + [0, 0, 0.012]
        tete.add(K.torus(0.05, 0.008, monture, C.seg(24), 6, c=ec, M=K.Rx(math.pi / 2)))      # lunettes rondes
        tete.add(K.limb(ec + [s * 0.05, 0, 0], H.c + [s * 0.2, 0.03, -0.02], 0.005, 0.005, 6, monture, n=3))
    tete.add(K.limb(H.point(0.028, 0.04) + [0, 0, 0.012], H.point(-0.028, 0.04) + [0, 0, 0.012], 0.005, 0.005, 6, monture, n=3))
    # bras vers l'avant, paumes vers le haut : le Jell-O repose directement dans ses mains (plus d'assiette)
    for s in (1, -1):
        arm(C, s, (s * 0.22, 1.42, 0), (s * 0.27, 1.17, 0.08), (s * 0.16, 1.03, 0.34), (-s * 0.2, 0.0, 1), (chemise, chemise, peau),
            r=(0.05, 0.045, 0.044, 0.036), hand_w=0.045, hand_hint=(0, 1, 0), thumb_side=(0, 1, 0),
            plis_haut=plis_bas(n_v=4, amp_v=0.08, n_h=2, amp_h=0.06, t0=0.62), plis_bas_=plis_bas(n_v=5, amp_v=0.07, n_h=2, amp_h=0.07, t0=0.62), poignet=True)
    jy = 1.045
    j = C.part("jello", "torse", (0, jy, 0.44), translucent=True)
    prof = [(0, 0.0), (0.12, 0.0), (0.125, 0.04), (0.11, 0.05), (0.105, 0.09), (0.09, 0.10), (0.085, 0.14), (0.06, 0.155), (0, 0.16)]
    jp = K.lathe(prof, C.seg(40), jel)
    ang = np.arctan2(jp.V[:, 2], jp.V[:, 0]); f = 1 + 0.07 * np.cos(8 * ang)
    jp.V[:, 0] *= f; jp.V[:, 2] *= f
    j.add(K.Prim(jp.V, jp.UV, jp.F, jel).transformed(K.T(0, jy, 0.44)))
    ch = C.part("cerise", "jello", (0, jy + 0.16, 0.44))
    ch.add(K.ellipsoid((0, jy + 0.17, 0.44), (0.05, 0.022, 0.05), creme, C.seg(16), 8), K.ellipsoid((0, jy + 0.205, 0.44), (0.028, 0.028, 0.028), cerise, C.seg(14), 8),
           K.limb((0, jy + 0.225, 0.44), (0.01, jy + 0.265, 0.43), 0.003, 0.002, 6, monture, n=3))
    C.note("jello_dans_les_mains")
    for s in (1, -1):
        leg(C, s, (s * 0.09, 0.84, 0), (s * 0.095, 0.46, 0.01), (s * 0.095, 0.10, 0.0), (pantalon, pantalon, souliers, semelle),
            r=(0.075, 0.062, 0.058, 0.05), shoe=dict(len=0.27, w=0.058, h=0.05), pantalon=True, couture_ext=True)
    H.face_parts(tete, visage, cheveux, levres, bouche_int, smile=0.7, mouth_y=-0.15, mouth_w=0.045,
                 brow=dict(w=0.046, half=0.0095, depth=0.006, arch=0.014))
    H.paint_face(C.atlas.tile_array(visage), brow=(0.62, 0.62, 0.66), eye_x=0.075, eye_y=0.035, smile=0.7, mouth_y=-0.15)
    C.extra["head"] = H
    return C

def ginger(q):
    C = Char("ginger", q); F = FIG[C.id]
    peau = C.tile("peau", lambda: X.skin(X.rgb(F["peau"]), 31))
    visage = C.tile("visage", lambda: X.skin(X.rgb(F["peau"]), 31))
    robe = C.tile("robe_verte", lambda: X.fabric("satin", X.rgb(F["robe"]), zoom=0.4, contrast=1.2, seed=1))
    cheveux = C.tile("cheveux_roux", lambda: X.hair(X.rgb(F["cheveux"]), 32, curly=True))
    or_ = C.tile("or", lambda: X.metal(X.rgb("#f2c23a")))
    sandale = C.tile("sandale", lambda: X.fabric("cuir", X.rgb("#d9a24a"), zoom=0.3, seed=4))
    semelle = C.tile("semelle", lambda: X.plain(X.rgb("#8a5a2a")))
    oeil = C.tile("oeil", lambda: X.eye(X.rgb("#6b3a1e")))
    sourcils = C.tile("sourcils", lambda: X.hair(X.rgb("#8c3414"), 33))
    levres = C.tile("levres", lambda: X.plain((0.85, 0.25, 0.38), grain=0.03))
    bouche_int = C.tile("bouche_int", lambda: X.plain((0.32, 0.07, 0.08), grain=0.03))
    b = C.part("bassin", None, (0, 0.88, 0))
    # robe raccourcie : ourlet au-dessus du genou (y = 0,60 ; v2 : 0,42, jupe longue évasée)
    skirt = [(0, 0.585), (0.30, 0.585), (0.31, 0.60), (0.285, 0.68), (0.235, 0.80), (0.18, 0.92), (0.17, 0.95), (0.0, 0.97)]
    jupe = K.lathe(skirt, C.seg(36), robe)
    def plisse(p, k=0.035):   # v3.2 : plis verticaux de la jupe, plus marqués vers l'ourlet (ourlet toujours à y ≈ 0,59)
        a = np.arctan2(p.V[:, 0], -p.V[:, 2]); e = np.clip((0.95 - p.V[:, 1]) / (0.95 - 0.585), 0, 1) ** 1.2
        f = 1 + k * e * np.cos(16 * a); V = p.V.copy(); V[:, 0] *= f; V[:, 2] *= f
        return K.Prim(V, p.UV, p.F, p.tile)
    if fin(C): jupe = plisse(jupe)
    b.add(jupe.transformed(K.S(1, 1, 0.9)))
    if fin(C):   # ourlet roulé qui suit les plis
        o = K.torus(0.305, 0.0085, robe, C.seg(64), 6, c=(0, 0.593, 0))
        b.add(plisse(o).transformed(K.S(1, 1, 0.9)))
        detail(C, "plis", "jupe"); detail(C, "bords", "ourlet_de_robe")
    t = C.part("torse", "bassin", (0, 0.95, 0))
    secs = [(0.90, 0.17, 0.14), (0.98, 0.135, 0.11), (1.12, 0.165, 0.13), (1.25, 0.19, 0.14), (1.36, 0.17, 0.11), (1.43, 0.075, 0.065)]
    t.add(torso(C, secs, robe))
    if fin(C):   # encolure, couture de taille, coutures de côté du corsage
        t.add(K.torus(0.082, 0.009, robe, C.seg(24), 6, c=(0, 1.405, 0), M=K.S(1, 1, 0.87)))
        t.add(K.torus(0.137, 0.007, robe, C.seg(32), 6, c=(0, 0.98, 0), M=K.S(1, 1, 0.82)))
        for sd in (1, -1): t.add(couture_torse(C, secs, None, sd, robe, y0=1.0, y1=1.33))
        detail(C, "bords", "encolure"); detail(C, "coutures", "taille", "cotes_du_corsage")
    t.add(K.limb((0, 1.38, 0), (0, 1.53, 0.0), 0.05, 0.048, C.seg(14), peau))
    C.note("robe_verte_courte")
    H = Head(C, (0, 1.74, 0.01), R=0.205, Hh=0.24, wx=0.98, wz=1.05, jaw=0.3)
    tete = C.part("tete", "torse", (0, 1.52, 0))
    tete.add(H.skull(visage), H.nose(peau, y=-0.03, length=0.05, r=0.025, droop=0.006), *H.ears(peau, y=-0.01, size=0.05),
             *H.eyes(oeil, x=0.078, y=0.03, r=0.037))
    # chevelure rousse volumineuse, tête nue (plus de grand chapeau)
    tete.add(H.hair_shell(cheveux, y_front=0.13, y_back=-0.30, thick=0.04, grow=1.05, back_extra=0.30))
    vol = [((0, H.Hh * 0.68, -0.07), (0.235, 0.15, 0.22)),               # dessus gonflant
           ((0, -0.10, -0.15), (0.24, 0.22, 0.14)),                        # masse arrière
           ((0, -0.28, -0.12), (0.20, 0.12, 0.11))]                        # pointes sur la nuque
    for s in (1, -1):
        vol += [((s * 0.22, -0.07, -0.07), (0.108, 0.20, 0.135)),           # côtés jusqu'aux épaules (v3.2 : un peu plus ronds)
                ((s * 0.17, -0.24, -0.04), (0.10, 0.11, 0.11)),
                ((s * 0.185, 0.10, -0.01), (0.075, 0.085, 0.085))]         # boucles des tempes
    for c, r in vol:
        tete.add(K.ellipsoid(H.c + np.array(c), r, cheveux, C.seg(20), C.rings(12)))
    for s in (1, -1):
        tete.add(K.torus(0.032, 0.006, or_, C.seg(20), 6, c=H.c + [s * 0.205, -0.09, 0.03], M=K.Rz(math.pi / 2)))
    C.note("tete_nue", "cheveux_roux_volumineux")
    # bras : gauche sur la hanche, droit qui salue
    arm(C, +1, (0.20, 1.35, 0.0), (0.36, 1.13, -0.02), (0.20, 1.00, 0.06), (-0.6, -0.4, 0.2), (peau, peau, peau),
        r=(0.045, 0.04, 0.039, 0.032), hand_w=0.04, hand_hint=(0, 0, 1), thumb_side=(0, 1, 0))
    arm(C, -1, (-0.20, 1.35, 0.0), (-0.40, 1.48, 0.04), (-0.46, 1.72, 0.07), (-0.05, 1, 0.05), (peau, peau, peau),
        r=(0.045, 0.04, 0.039, 0.032), hand_w=0.04, hand_hint=(0, 0, 1), thumb_side=(1, 0, 0))
    for s in (1, -1):
        leg(C, s, (s * 0.09, 0.82, 0), (s * 0.09, 0.45, 0.02), (s * 0.09, 0.09, 0.0), (peau, peau, sandale, semelle),
            r=(0.07, 0.055, 0.052, 0.038), shoe=dict(len=0.22, w=0.05, h=0.03))
        p = C.get(f"pied_{'g' if s > 0 else 'd'}")
        p.add(K.torus(0.045, 0.008, sandale, C.seg(16), 6, c=(s * 0.09, 0.05, 0.08), M=K.chain(K.Rz(0.0), K.S(1, 1, 0.6))))
    tv = C.atlas.tile_array(visage)
    H.paint_face(tv, brow=(0.55, 0.2, 0.1), eye_x=0.078, eye_y=0.03, smile=0.9, lashes=True, lips=(0.85, 0.25, 0.38), mouth_y=-0.14)
    mx, my = H.px(0.075, -0.085); X.paint_disc(tv, mx, my, 2.2, 2.2, (0.25, 0.12, 0.06), soft=1)   # grain de beauté (figurine)
    H.face_parts(tete, visage, sourcils, levres, bouche_int, smile=0.9, mouth_y=-0.14, mouth_w=0.045,
                 brow=dict(w=0.045, half=0.0065, depth=0.004, arch=0.013, tilt=0.004), lips=dict(r_haut=0.0085, r_bas=0.011))
    C.extra["head"] = H
    return C

def maryAnn(q):
    C = Char("maryAnn", q); F = FIG[C.id]
    peau = C.tile("peau", lambda: X.skin(X.rgb(F["peau"]), 41))
    visage = C.tile("visage", lambda: X.skin(X.rgb(F["peau"]), 41))
    def _haut():
        t = X.fabric("jersey", X.rgb(F["haut"]), zoom=0.4, contrast=1.0, seed=1)
        if VICHY_HAUT_MARY_ANN:
            m = vichy_masque(X.TS)[..., None]
            t = t * (1 - m) + m
        return t
    haut = C.tile("haut_rose", _haut)
    jean = C.tile("jean", lambda: X.fabric("denim", X.rgb(F["jambes"]), zoom=0.5, contrast=1.2, seed=2))
    cheveux = C.tile("cheveux_bruns", lambda: X.hair(X.rgb(F["cheveux"]), 42))
    chouchou = C.tile("elastiques", lambda: X.fabric("satin", X.rgb("#f7c623"), zoom=0.3, seed=3))
    souliers = C.tile("souliers", lambda: X.fabric("cuir2", X.rgb("#c73a2e"), zoom=0.3, seed=4))
    semelle = C.tile("semelle", lambda: X.plain(X.rgb("#5a1a14")))
    oeil = C.tile("oeil", lambda: X.eye(X.rgb("#3a6bb0")))
    osier = C.tile("osier", lambda: X.fabric("osier", X.rgb("#c49455"), zoom=0.5, contrast=1.1, seed=5, keep_color=0.5))
    coco = C.tile("coco", lambda: X.hair(X.rgb("#6b4524"), 43, curly=True))
    mangue = C.tile("mangue", lambda: X.gradient_v([(0, (0.95, 0.35, 0.1)), (1, (1.0, 0.75, 0.15))]))
    banane = C.tile("banane", lambda: X.gradient_v([(0, (0.5, 0.4, 0.1)), (0.1, (1.0, 0.88, 0.3)), (0.9, (1.0, 0.88, 0.3)), (1, (0.4, 0.3, 0.1))]))
    levres = C.tile("levres", lambda: X.plain((0.86, 0.46, 0.46), grain=0.03))
    bouche_int = C.tile("bouche_int", lambda: X.plain((0.32, 0.07, 0.08), grain=0.03))
    # jean : hanches + jambes en denim bleu jusqu'aux chevilles (plus de robe ni de tablier)
    b = C.part("bassin", None, (0, 0.88, 0))
    bsecs = [(0.76, 0.16, 0.13), (0.86, 0.175, 0.145), (0.97, 0.165, 0.135)]
    b.add(torso(C, bsecs, jean, cap0=0.6, cap1=0.3))
    b.add(K.torus(0.168, 0.016, jean, C.seg(28), 6, c=(0, 0.955, 0), M=K.S(1, 1, 0.83)))      # ceinture du jean
    if fin(C):   # v3.2 : braguette piquée, coutures de côté du jean
        b.add(couture(C, [(0.0, y, float(np.interp(y, [q[0] for q in bsecs], [q[2] for q in bsecs])) + 0.0012) for y in np.linspace(0.93, 0.80, 8)], jean))
        for sd in (1, -1): b.add(couture_torse(C, bsecs, None, sd, jean, y0=0.80, y1=0.93, n=6))
        detail(C, "coutures", "braguette", "cotes_du_jean")
    t = C.part("torse", "bassin", (0, 0.95, 0))
    secs = [(0.90, 0.17, 0.14), (0.98, 0.15, 0.122), (1.12, 0.165, 0.133), (1.25, 0.18, 0.135), (1.35, 0.16, 0.11), (1.42, 0.075, 0.065)]
    pl = plis_bande(0.0, 0.30, n=7, amp=0.04)
    t.add(torso(C, secs, haut, radmod=pl))
    if fin(C):
        for sd in (1, -1): t.add(couture_torse(C, secs, None, sd, haut, radmod=pl, y0=0.97, y1=1.32))
        detail(C, "coutures", "cotes_du_haut"); detail(C, "plis", "bas_du_haut"); detail(C, "bords", "ourlet_du_haut", "encolure")
    t.add(K.torus(0.163, 0.02, haut, C.seg(28), 6, c=(0, 0.925, 0), M=K.S(1, 1, 0.84)))      # ourlet du haut sur le jean
    t.add(K.torus(0.08, 0.014, haut, C.seg(24), 6, c=(0, 1.415, 0)))                         # encolure
    t.add(K.limb((0, 1.37, 0), (0, 1.52, 0.0), 0.05, 0.048, C.seg(14), peau))
    C.note("haut_rose", "jean_bleu")
    H = Head(C, (0, 1.73, 0.01), R=0.205, Hh=0.24, wx=1.0, wz=1.04, jaw=0.25)
    tete = C.part("tete", "torse", (0, 1.51, 0))
    tete.add(H.skull(visage), H.nose(peau, y=-0.03, length=0.045, r=0.026, droop=0.004), *H.ears(peau, y=-0.01, size=0.05),
             *H.eyes(oeil, x=0.08, y=0.03, r=0.038))
    tete.add(H.hair_shell(cheveux, y_front=0.12, y_back=-0.14, thick=0.025, grow=1.04))   # v3.2 : frange un peu remontée (sourcils visibles)
    # deux couettes sur les côtés (plus de chignon)
    for s in (1, -1):
        sfx = "g" if s > 0 else "d"
        base = H.c + np.array([s * 0.225, 0.02, -0.05])
        cp = C.part(f"couette_{sfx}", "tete", tuple(base))
        P = K.bezier(base + [-s * 0.03, 0.01, 0], base + [s * 0.09, -0.03, -0.02], base + [s * 0.06, -0.30, -0.02], 8)
        rr = np.array([0.045, 0.058, 0.066, 0.068, 0.064, 0.055, 0.04, 0.015]) * 1.12   # v3.2 : couettes plus fournies (figurine)
        cp.add(K.loft(P, rr, rr * 0.85, C.seg(18), cheveux, hint=(0, 0, 1), cap0=0.6, cap1=0.9))
        d = K.normalize(P[2] - P[0])
        cp.add(K.torus(0.045, 0.014, chouchou, C.seg(20), 6).transformed(_align_y(P[1] * 0.5 + P[0] * 0.5, d)))
    C.note("couettes")
    # bras : manches courtes roses ; gauche le long du corps, droit tient le panier
    pm = plis_bas(n_v=4, amp_v=0.07, n_h=1, amp_h=0.05, t0=0.55)
    arm(C, +1, (0.19, 1.34, 0.0), (0.25, 1.10, 0.0), (0.28, 0.88, 0.05), (0.05, -1, 0.1), (haut, peau, peau),
        r=(0.05, 0.044, 0.038, 0.031), hand_w=0.04, sleeve_end=True, plis_haut=pm)
    arm(C, -1, (-0.19, 1.34, 0.0), (-0.30, 1.12, 0.08), (-0.36, 0.98, 0.25), (-0.05, -0.2, 1), (haut, peau, peau),
        r=(0.05, 0.044, 0.038, 0.031), hand_w=0.04, hand_hint=(1, 0, 0), sleeve_end=True, plis_haut=pm)
    pc = np.array([-0.37, 0.70, 0.36])
    pa = C.part("panier", "main_d", (-0.37, 0.98, 0.33))
    bowl = [(0, -0.10), (0.10, -0.10), (0.15, -0.06), (0.17, 0.0), (0.155, 0.0), (0.135, -0.05), (0.09, -0.08), (0, -0.08)]
    pa.add(K.lathe(bowl, C.seg(32), osier).transformed(K.T(*pc)))
    pa.add(K.torus(0.165, 0.016, osier, C.seg(32), 8, c=pc + [0, 0.0, 0]))
    pa.add(K.torus(0.15, 0.013, osier, C.seg(32), 6, c=pc + [0, 0.0, 0], M=K.chain(K.Ry(math.pi / 2), K.Rx(math.pi / 2), K.S(1, 1.75, 1))))
    pa.add(K.ellipsoid(pc + [0.05, 0.03, -0.03], (0.065, 0.065, 0.065), coco, C.seg(16), 10))
    pa.add(K.ellipsoid(pc + [-0.05, 0.02, 0.04], (0.05, 0.06, 0.045), mangue, C.seg(16), 10))
    bn = K.bezier(pc + [-0.09, 0.05, -0.04], pc + [0.0, 0.0, -0.02], pc + [0.1, 0.06, 0.05], 8)
    pa.add(K.loft(bn, np.array([0.008, 0.02, 0.025, 0.027, 0.027, 0.025, 0.02, 0.008]), np.array([0.008, 0.02, 0.025, 0.027, 0.027, 0.025, 0.02, 0.008]),
                  C.seg(10), banane, hint=(0, 1, 0)))
    for s in (1, -1):
        leg(C, s, (s * 0.085, 0.82, 0), (s * 0.085, 0.45, 0.02), (s * 0.085, 0.09, 0.0), (jean, jean, souliers, semelle),
            r=(0.076, 0.062, 0.056, 0.047), shoe=dict(len=0.22, w=0.052, h=0.045), pantalon=True, couture_ext=True, revers=0.055)
    H.face_parts(tete, visage, cheveux, levres, bouche_int, smile=1.1, mouth_y=-0.14, mouth_w=0.045,
                 brow=dict(w=0.045, half=0.0075, depth=0.0045, arch=0.012))
    H.paint_face(C.atlas.tile_array(visage), brow=(0.42, 0.24, 0.12), eye_x=0.08, eye_y=0.03, smile=1.1, freckles=True, mouth_y=-0.14)
    C.extra["head"] = H
    return C

def danielSan(q):
    C = Char("danielSan", q); F = FIG[C.id]
    peau = C.tile("peau", lambda: X.skin(X.rgb(F["peau"]), 51))
    visage = C.tile("visage", lambda: X.skin(X.rgb(F["peau"]), 51))
    kimono = C.tile("haut_blanc", lambda: X.fabric("lin", X.rgb(F["haut"]), zoom=0.45, contrast=0.55, seed=1))
    pantalon = C.tile("pantalon_blanc", lambda: X.fabric("jersey", X.rgb(F["jambes"]), zoom=0.4, contrast=0.5, seed=2))
    revers = C.tile("revers", lambda: X.fabric("lin", X.rgb("#e4e4e0"), zoom=0.3, contrast=0.6, seed=6))
    noir = C.tile("ceinture_noire", lambda: X.fabric("jersey", X.rgb(F["ceinture"]), zoom=0.3, contrast=0.8, seed=7))
    bandeau = C.tile("bandeau_rouge", lambda: X.fabric("jersey", X.rgb(F["bandeau"]), zoom=0.35, contrast=1.0, seed=8))
    espadrille = C.tile("espadrille", lambda: X.fabric("jersey", X.rgb("#f6f6f4"), zoom=0.35, seed=3))
    semelle = C.tile("semelle", lambda: X.plain(X.rgb("#8c8c88")))
    cheveux = C.tile("cheveux", lambda: X.hair(X.rgb("#1d1410"), 52))
    oeil = C.tile("oeil", lambda: X.eye(X.rgb("#4a2c18")))
    levres = C.tile("levres", lambda: X.plain((0.72, 0.42, 0.36), grain=0.03))
    bouche_int = C.tile("bouche_int", lambda: X.plain((0.32, 0.07, 0.08), grain=0.03))
    b = C.part("bassin", None, (0, 0.86, 0))
    b.add(torso(C, [(0.74, 0.17, 0.14), (0.84, 0.19, 0.155), (0.95, 0.185, 0.15)], pantalon, cap0=0.6, cap1=0.3))
    t = C.part("torse", "bassin", (0, 0.97, 0))
    # v3.2 : poitrine un peu plus ronde (figurine), plis du kimono au-dessus de la ceinture (la taille reste dégagée)
    secs = [(0.86, 0.19, 0.155), (1.02, 0.18, 0.135), (1.17, 0.213, 0.15), (1.30, 0.232, 0.145), (1.40, 0.19, 0.11), (1.47, 0.08, 0.07)]
    pl = plis_bande(0.28, 0.66, n=6, amp=0.04)
    t.add(torso(C, secs, kimono, radmod=pl))
    if fin(C):
        t.add(K.torus(0.19, 0.0095, kimono, C.seg(36), 6, c=(0, 0.866, 0), M=K.S(1, 1, 0.82)))       # bas du kimono
        for sd in (1, -1): t.add(couture_torse(C, secs, None, sd, kimono, radmod=pl, y0=1.0, y1=1.36))
        detail(C, "bords", "bas_du_kimono"); detail(C, "coutures", "cotes_du_kimono"); detail(C, "plis", "kimono")
    for s in (1, -1):   # revers croisés du haut blanc
        P = np.array([[s * 0.075, 1.445, 0.075], [s * 0.04, 1.36, 0.128], [0.0, 1.25, 0.15], [-s * 0.05, 1.14, 0.145], [-s * 0.085, 1.03, 0.14]])
        t.add(K.blade(P, np.array([0.022, 0.026, 0.028, 0.028, 0.024]), 0.007, C.seg(12), revers))
    t.add(K.limb((0, 1.41, 0), (0, 1.56, 0.0), 0.056, 0.054, C.seg(14), peau))
    # ceinture noire bien visible : large anneau qui déborde du kimono + nœud + deux pans
    ce = C.part("ceinture", "bassin", (0, 0.93, 0))
    ce.add(K.torus(0.20, 0.038, noir, C.seg(40), 10, c=(0, 0.93, 0), M=K.S(1, 1.15, 0.82)))
    kn = np.array([0.04, 0.93, 0.205])
    ce.add(K.ellipsoid(kn, (0.045, 0.04, 0.03), noir, C.seg(16), 10))
    for s, dx in ((1, 0.05), (-1, -0.01)):
        P = K.bezier(kn + [0, -0.02, 0.01], kn + [dx, -0.10, 0.03], kn + [dx * 1.4 + 0.01 * s, -0.22, 0.02], 6)
        ce.add(K.blade(P, np.array([0.03, 0.032, 0.032, 0.032, 0.031, 0.03]), 0.009, C.seg(12), noir, hint=(0, 0, 1)))
    C.note("haut_blanc", "pantalon_blanc_long", "ceinture_noire", "mains_libres")
    H = Head(C, (0, 1.77, 0.01), R=0.21, Hh=0.245, wx=1.0, wz=1.05, jaw=0.2)
    tete = C.part("tete", "torse", (0, 1.54, 0))
    tete.add(H.skull(visage), H.nose(peau, y=-0.03, length=0.055, r=0.03, droop=0.008), *H.ears(peau, y=-0.01, size=0.055),
             *H.eyes(oeil, x=0.08, y=0.03, r=0.038))
    tete.add(H.hair_shell(cheveux, y_front=0.12, y_back=-0.12, thick=0.018, grow=1.03))
    # bandeau rouge noué sur le front (plus de casquette)
    by = 0.14
    bd = C.part("bandeau", "tete", tuple(H.c + [0, by, 0]))
    rb = H.rr(by) * 1.03 + 0.018
    bd.add(K.torus(rb + 0.004, 0.024, bandeau, C.seg(40), 8, c=H.c + [0, by, 0], M=K.chain(K.Rx(-0.12), K.S(H.wx, 1.0, H.wz))))
    kc = H.c + np.array([0.12, by - 0.03, -0.165])
    bd.add(K.ellipsoid(kc, (0.035, 0.03, 0.03), bandeau, C.seg(14), 8))
    for k, (dy, dz) in enumerate(((0.01, -0.03), (-0.08, 0.0))):
        P = K.bezier(kc, kc + [0.08, dy * 0.5, dz * 0.5 - 0.02], kc + [0.17, dy - 0.05, dz - 0.04], 6)
        bd.add(K.blade(P, np.array([0.022, 0.026, 0.027, 0.026, 0.024, 0.02]), 0.006, C.seg(10), bandeau, hint=(0, 1, 0)))
    C.note("bandeau_rouge")
    # v3.1 (Julien, 26/11) : plus de ballon ; bras le long du corps comme la figurine, la ceinture reste dégagée
    for s in (1, -1):   # manches blanches du kimono
        arm(C, s, (s * 0.24, 1.36, 0), (s * 0.33, 1.12, 0.0), (s * 0.34, 0.90, 0.04), (0.0, -1.0, 0.15), (kimono, kimono, peau),
            r=(0.066, 0.06, 0.058, 0.05), hand_w=0.045, hand_hint=(0, 0, 1), thumb_side=(0, 0, 1), sleeve_end=True,
            plis_haut=plis_bas(n_v=4, amp_v=0.08, n_h=2, amp_h=0.06, t0=0.6), plis_bas_=plis_bas(n_v=5, amp_v=0.08, n_h=2, amp_h=0.08, t0=0.55), poignet=True)
    for s in (1, -1):   # pantalon blanc LONG jusqu'aux chevilles
        leg(C, s, (s * 0.1, 0.80, 0), (s * 0.1, 0.45, 0.02), (s * 0.1, 0.10, 0.0), (pantalon, pantalon, espadrille, semelle),
            r=(0.095, 0.082, 0.078, 0.068), shoe=dict(len=0.26, w=0.065, h=0.055), shin_tile=pantalon, pantalon=True, couture_ext=True,
            plis=plis_bas(n_v=6, amp_v=0.11, n_h=3, amp_h=0.10, t0=0.5, phase=0.5 * s))
    H.face_parts(tete, visage, cheveux, levres, bouche_int, smile=1.1, mouth_y=-0.14, mouth_w=0.048,
                 brow=dict(w=0.05, half=0.009, depth=0.005, arch=0.006, tilt=0.010))
    H.paint_face(C.atlas.tile_array(visage), brow=(0.12, 0.08, 0.06), eye_x=0.08, eye_y=0.03, smile=1.2, mouth_y=-0.14)
    C.extra["head"] = H
    return C

# ---------------------------------------------------------------- Sam le toucan
RAFT = dict(A=1.95, B=1.5, T=0.16, cy=0.24, n=4.0, m=4.0)
RAFT_TOP = RAFT["cy"] + RAFT["T"]
RIM = dict(w=0.12, h=0.10)        # demi-largeur / demi-hauteur du boudin (chandail étiré) autour du radeau
ANCHORS = [("capitaine", -1.15, -0.72), ("professeur", 0.0, -0.78), ("ginger", 1.15, -0.72), ("maryAnn", -0.62, 0.38), ("danielSan", 0.62, 0.38)]
SAM_BODY = dict(P=((0, 0.50, -0.16), (0, 0.80, -0.02), (0, 1.18, 0.06)), rx=(0.14, 0.24, 0.29, 0.3, 0.28, 0.23, 0.16), ry=(0.13, 0.22, 0.27, 0.28, 0.26, 0.21, 0.15))
SAM_HEAD = dict(c=(0, 1.34, 0.08), R=0.2, wz=1.05)

def samLeToucan(q):
    C = Char("samLeToucan", q); F = FIG[C.id]
    noir = C.tile("plumes_noires", lambda: X.feathers(X.rgb(F["corps"]), 61, rows=8, edge=0.5, hilite=0.18))
    def _bavette():   # plumes claires, moyenne recalée sur le blanc de la figurine
        t = X.feathers(X.rgb(F["bavette"]), 62, rows=9, edge=0.12, hilite=0.0)
        return np.clip(t * (X.rgb(F["bavette"]) / np.maximum(t.reshape(-1, 3).mean(0), 1e-3))[None, None], 0, 1)
    plastron = C.tile("bavette_blanche", _bavette)
    sousq = C.tile("sous_queue", lambda: X.feathers(X.rgb("#d8242a"), 63, rows=8, edge=0.3))
    bec = C.tile("bec", lambda: X.gradient_v([(0, (1.0, 0.66, 0.16)), (0.55, X.rgb(F["bec"])), (0.84, (1.0, 0.56, 0.09)), (0.9, X.rgb(F["bout_bec"])), (1, (0.78, 0.14, 0.08))]))
    becbas = C.tile("bec_bas", lambda: X.gradient_v([(0, (1.0, 0.64, 0.14)), (0.8, X.rgb(F["bec"])), (1, X.rgb(F["bout_bec"]))]))
    blanc = C.tile("tour_oeil", lambda: X.plain(X.rgb("#fbfbf8"), grain=0.03))
    oeil = C.tile("oeil", lambda: X.eye(X.rgb("#1b1b1b"), iris_r=0.3, pupil=0.2))
    pattes = C.tile("pattes", lambda: X.scales(X.rgb(F["pattes"])))
    griffes = C.tile("griffes", lambda: X.plain(X.rgb("#2b2b30")))
    chand = C.tile("chandail_rouge", lambda: X.fabric("tricot", X.rgb(F["chandail"]), zoom=0.4, contrast=1.1, seed=64))
    bobt = C.tile("bob_blanc", lambda: X.fabric("jersey", X.rgb(F["bob"]), zoom=0.4, contrast=0.5, seed=65))
    # corps : œuf incliné (noir), bavette blanche en haut de la poitrine, sous-queue
    corps = C.part("corps", None, (0, 0.62, 0))
    P = K.bezier(*SAM_BODY["P"], 7)
    corps.add(K.loft(P, np.array(SAM_BODY["rx"]), np.array(SAM_BODY["ry"]), C.seg(28), noir, hint=(0, 0, 1), cap0=0.9, cap1=0.8))
    corps.add(K.ellipsoid((0, 1.05, 0.13), (0.185, 0.165, 0.135), plastron, C.seg(24), C.rings(14)))
    corps.add(K.ellipsoid((0, 0.55, -0.05), (0.15, 0.08, 0.12), sousq, C.seg(18), C.rings(10)))
    # chandail rouge (remplace la bouée) : manchon tricoté autour du ventre ; il devient le boudin du radeau
    ch = C.part("chandail", "corps", (0, 0.80, 0))
    ts = np.linspace(0.22, 0.70, 9); tt = np.linspace(0, 1, 7)
    Pc = K.bezier(*SAM_BODY["P"], 9)
    Pc = np.array([K.bezier(*SAM_BODY["P"], 2001)[int(round(t * 2000))] for t in ts])
    rib = 1 + 0.035 * np.exp(-((ts - 0.22) / 0.03) ** 2) + 0.035 * np.exp(-((ts - 0.70) / 0.03) ** 2)
    rxc = np.interp(ts, tt, SAM_BODY["rx"]) * 1.06 * rib + 0.012; ryc = np.interp(ts, tt, SAM_BODY["ry"]) * 1.08 * rib + 0.012
    cotes = (lambda t, ang: 1 + 0.014 * math.cos(16 * ang)) if fin(C) else None   # v3.2 : côtes du tricot
    ch.add(K.loft(Pc, rxc, ryc, C.seg(32), chand, hint=(0, 0, 1), cap0=0.15, cap1=0.15, radmod=cotes))
    if fin(C): detail(C, "plis", "cotes_du_chandail")
    C.note("chandail_rouge", "bavette_blanche")
    # tête + gros bec (comme la figurine : bec épais et arrondi jusqu'au bout) — plus de huppe : le bob la remplace
    hc = np.array(SAM_HEAD["c"], float); R = SAM_HEAD["R"]; wz = SAM_HEAD["wz"]
    tete = C.part("tete", "corps", (0, 1.18, 0.05))
    tete.add(K.lathe(K.sphere_profile(R, C.rings(18)), C.seg(32), noir).transformed(K.chain(K.T(*hc), K.S(1, 1.0, wz))))
    # v3.2 : yeux sortis du crâne et dégagés de la racine du bec (en v3/v3.1 ils étaient presque enfouis derrière le bec)
    SAM_OEIL = (0.147, 0.046, 0.110, 0.95)
    for s in (1, -1):
        ec = hc + [s * SAM_OEIL[0], SAM_OEIL[1], SAM_OEIL[2]]
        yaw = s * SAM_OEIL[3]
        tete.add(K.torus(0.045, 0.016, blanc, C.seg(20), 8, c=ec, M=K.chain(K.Ry(yaw), K.Rx(math.pi / 2))))
        tete.add(K.lathe(K.sphere_profile(1, C.rings(10)), C.seg(16), oeil).transformed(K.chain(K.T(*ec), K.Ry(yaw), K.Rx(math.pi / 2), K.S(0.036))))
    up = K.bezier(hc + [0, -0.035, 0.15], hc + [0, 0.02, 0.46], hc + [0, -0.15, 0.76], 9)
    tete.add(K.loft(up, np.array([0.105, 0.118, 0.122, 0.12, 0.114, 0.104, 0.088, 0.066, 0.034]),
                    np.array([0.115, 0.125, 0.125, 0.12, 0.112, 0.10, 0.084, 0.062, 0.03]), C.seg(22), bec, hint=(1, 0, 0), cap0=0.3, cap1=0.9))
    lo = K.bezier(hc + [0, -0.11, 0.14], hc + [0, -0.14, 0.40], hc + [0, -0.19, 0.64], 8)
    tete.add(K.loft(lo, np.array([0.075, 0.078, 0.074, 0.068, 0.06, 0.05, 0.036, 0.016]), np.array([0.085, 0.088, 0.084, 0.076, 0.066, 0.054, 0.04, 0.018]),
                    C.seg(18), becbas, hint=(1, 0, 0), cap0=0.3, cap1=0.9))
    C.note("gros_bec_orange")
    # v3.2 : narines sur le bec, paupières (cligner) et sourcils de plumes au-dessus du cercle blanc
    for s in (1, -1):
        tete.add(K.ellipsoid(hc + [s * 0.034, 0.075, 0.215], (0.011, 0.006, 0.014), griffes, C.seg(10), C.rings(6)))
    for s in (1, -1):
        sfx = "g" if s > 0 else "d"
        ec = hc + [s * SAM_OEIL[0], SAM_OEIL[1], SAM_OEIL[2]]; yaw = s * SAM_OEIL[3]
        C.part(f"paupiere_{sfx}", "tete", tuple(ec)).add(eyelid_prim(C, noir, ec, yaw, 0.036))
        lat = np.array([math.cos(yaw), 0, -math.sin(yaw)]); face = np.array([math.sin(yaw), 0, math.cos(yaw)])
        pts = [ec + np.array([0, 0.066 + 0.012 * (1 - u * u), 0]) + lat * (s * u * 0.042) - face * 0.012 for u in np.linspace(-1, 1, 7)]
        wd = np.array([0.6, 0.9, 1.0, 1.0, 0.95, 0.8, 0.5]) * 0.011
        C.part(f"sourcil_{sfx}", "tete", tuple(np.mean(pts, 0))).add(
            K.loft(np.array(pts), wd, np.full(7, 0.006), C.seg(10), noir, hint=tuple(face), cap0=0.6, cap1=0.8, cap_rings=3))
    C.note("sourcils", "paupieres", "narines")
    C.extra.setdefault("details", {})["traits_visage"] = ["yeux", "paupieres", "sourcils", "bec", "narines"]
    # bob blanc posé sur la tête : le dessous épouse le crâne (≈ 4 mm au-dessus), léger basculement vers l'arrière
    bo = C.part("bob", "tete", tuple(hc + [0, 0.12, 0]))
    r0, gap = 0.155, 0.004
    under = [(r, math.sqrt(max(R * R - r * r, 0)) + gap) for r in np.linspace(0.0, r0, 9)]
    yb = under[-1][1]
    prof = under + [(0.20, yb - 0.022), (0.26, yb - 0.045), (0.305, yb - 0.062), (0.315, yb - 0.052), (0.31, yb - 0.04),
                    (0.255, yb - 0.022), (0.205, yb + 0.002), (0.19, yb + 0.05), (0.182, yb + 0.10), (0.172, yb + 0.125),
                    (0.13, yb + 0.142), (0.0, yb + 0.148)]
    prof = prof[::-1]    # du sommet (axe) vers le dessous (axe) : surface fermée
    hat = K.lathe(prof, C.seg(40), bobt)
    Mb = K.chain(K.T(*hc), K.S(1, 1, wz), K.Rx(-0.12))
    bo.add(hat.transformed(Mb))
    if fin(C):   # v3.2 : ruban du bob et piqûres concentriques du bord
        bo.add(K.torus(0.199, 0.0075, bobt, C.seg(40), 6, c=(0, yb + 0.022, 0)).transformed(Mb))
        for rr_ in (0.235, 0.275):
            yy = float(np.interp(rr_, [0.205, 0.255, 0.31], [yb + 0.002, yb - 0.022, yb - 0.04])) + 0.0015
            bo.add(K.torus(rr_, 0.0028, bobt, C.seg(48), 6, c=(0, yy, 0)).transformed(Mb))
        detail(C, "bords", "ruban_du_bob"); detail(C, "coutures", "bord_du_bob")
    C.note("bob_blanc_sur_la_tete")
    # ailes : base + 6 rémiges en éventail
    for s in (1, -1):
        sfx = "g" if s > 0 else "d"
        sh = np.array([s * 0.27, 1.08, 0.0])
        w = C.part(f"aile_{sfx}", "corps", tuple(sh))
        wb = K.bezier(sh, sh + [s * 0.06, -0.15, -0.02], sh + [s * 0.05, -0.32, -0.06], 6)
        w.add(K.loft(wb, np.array([0.07, 0.1, 0.11, 0.1, 0.08, 0.05]), np.array([0.05, 0.06, 0.06, 0.055, 0.045, 0.03]), C.seg(16), noir, hint=(1, 0, 0)))
        for k in range(6):
            t0 = sh + [s * 0.05, -0.12 - 0.04 * k, -0.02 - 0.02 * k]
            d = np.array([s * 0.05, -1.0, -0.35 - 0.12 * k]); d = d / np.linalg.norm(d)
            L = 0.26 + 0.03 * k
            P = K.bezier(t0, t0 + d * L * 0.5 + [s * 0.02, 0, 0], t0 + d * L, 6)
            w.add(K.loft(P, np.array([0.02, 0.04, 0.045, 0.042, 0.03, 0.008]), 0.007, C.seg(10), noir, hint=(1, 0, 0)))
    qp = np.array([0, 0.58, -0.22])
    qu = C.part("queue", "corps", tuple(qp))
    for k, a in enumerate((-0.2, -0.07, 0.07, 0.2)):
        d = K.normalize(np.array([math.sin(a), -0.55, -1.0]))
        P = K.bezier(qp, qp + d * 0.2, qp + d * 0.42 + [0, 0.02, 0], 6)
        qu.add(K.loft(P, np.array([0.03, 0.05, 0.055, 0.055, 0.045, 0.02]), 0.008, C.seg(10), noir, hint=(0, 1, 0)))
    # pattes orange (figurine) : cuisse emplumée, tarse écailleux, 4 doigts
    for s in (1, -1):
        sfx = "g" if s > 0 else "d"
        hip = np.array([s * 0.11, 0.6, -0.02]); knee = np.array([s * 0.12, 0.42, 0.05]); ank = np.array([s * 0.12, 0.06, 0.0])
        C.part(f"patte_{sfx}_haut", "corps", tuple(hip)).add(K.limb(hip, knee, 0.07, 0.05, C.seg(14), noir))
        C.part(f"patte_{sfx}_bas", f"patte_{sfx}_haut", tuple(knee)).add(K.limb(knee, ank, 0.03, 0.026, C.seg(12), pattes))
        pied = C.part(f"pied_{sfx}", f"patte_{sfx}_bas", tuple(ank))
        for dx, dz in ((0.03, 1), (-0.02, 1), (0.03, -1), (-0.03, -1)):
            d = K.normalize(np.array([dx * s * 3, 0, dz]))
            tip = ank + d * (0.13 if dz > 0 else 0.09) + [0, -0.04, 0]
            P = K.bezier(ank + [0, -0.01, 0], ank + d * 0.06 + [0, -0.035, 0], tip, 5)
            pied.add(K.loft(P, np.array([0.02, 0.018, 0.016, 0.014, 0.01]), np.array([0.016, 0.014, 0.012, 0.011, 0.008]), C.seg(10), pattes, hint=(0, 1, 0)))
            pied.add(K.ellipsoid(tip + d * 0.012, (0.009, 0.007, 0.009), griffes, 8, 5))
    C.extra["head_center"] = hc
    return C

def _superellipse(phi):
    """Point du bord superelliptique dans la direction polaire φ (répartition angulaire régulière) + normale horizontale."""
    A, B, n = RAFT["A"], RAFT["B"], RAFT["n"]
    c, s_ = np.cos(phi), np.sin(phi)
    r = 1.0 / ((np.abs(c) / A) ** n + (np.abs(s_) / B) ** n) ** (1 / n)
    rx = r * c; rz = r * s_
    gx = np.sign(rx) * np.abs(rx / A) ** (n - 1) / A; gz = np.sign(rz) * np.abs(rz / B) ** (n - 1) / B
    g = K.normalize(np.stack([gx, np.zeros_like(gx), gz], -1))
    return rx, rz, g

def sam_raft_target(C):
    """Cible du blend shape « radeau » (même topologie). Retourne {part: [V par prim]}."""
    A, B, Tt, cy, n, m = (RAFT[k] for k in ("A", "B", "T", "cy", "n", "m"))
    def sg(x, e): return np.sign(x) * np.abs(x) ** e
    out = {}
    bc = np.array([0, 0.86, 0.0]); br = np.array([0.3, 0.36, 0.3])
    Mtete = K.chain(K.T(0, RAFT_TOP + 0.05, B - 0.35), K.S(0.95), K.T(*(-C.extra["head_center"])))
    for p in C.parts:
        res = []
        for li, pr in enumerate(p.prims):
            V = pr.V.copy()
            if p.name == "corps":
                q = (V - bc) / br; qn = K.normalize(q)
                ct = np.clip(qn[:, 1], -1, 1); st = np.sqrt(np.maximum(0, 1 - ct ** 2))
                cf = np.where(st > 1e-6, qn[:, 0] / np.maximum(st, 1e-6), 1.0); sf = np.where(st > 1e-6, qn[:, 2] / np.maximum(st, 1e-6), 0.0)
                lay = 1 + 0.01 * li
                rad = st ** (2 / m)
                T = np.stack([A * lay * sg(cf, 2 / n) * rad, cy + Tt * lay * sg(ct, 2 / m), B * lay * sg(sf, 2 / n) * rad], -1)
                if li > 0:   # bavette et sous-queue : posées à plat sur le dessus / dessous en patch réduit
                    k = 0.36 if li == 1 else 0.55   # v3 : bavette blanche réduite (ne se confond plus avec le bob vu de haut)
                    T[:, 0] *= k; T[:, 2] = T[:, 2] * k + (0.05 if li == 1 else -0.3)
                    T[:, 1] = np.where(T[:, 1] > cy, cy + Tt + 0.012, cy - Tt - 0.012) + (T[:, 1] - cy) * 0.06
                res.append(T)
            elif p.name == "chandail":
                # paramètres du manchon : u = tour (angle φ autour du corps, 0 = +X vers +Z), v = long du manchon (bas → haut).
                # Le manchon devient un BOUDIN fermé autour du radeau : φ → position sur le bord superelliptique,
                # v → angle ψ de la section (v = 0,5 : face extérieure ; extrémités : face intérieure, cachée sous le plateau).
                phi = pr.UV[:, 0] * K.TAU; psi = (pr.UV[:, 1] * 2 - 1) * math.pi
                rx, rz, g = _superellipse(phi)
                T = np.stack([rx, np.full_like(rx, cy), rz], -1) + g * (np.cos(psi) * RIM["w"])[:, None] + np.array([0, 1.0, 0])[None] * (np.sin(psi) * RIM["h"])[:, None]
                res.append(T)
            elif p.name in ("tete", "bob", "paupiere_g", "paupiere_d", "sourcil_g", "sourcil_d"):
                res.append(V @ Mtete[:3, :3].T + Mtete[:3, 3])
            elif p.name.startswith("aile"):
                s = 1 if p.name.endswith("g") else -1
                M = K.chain(K.T(s * (A - 0.45), RAFT_TOP - 0.02, 0.15), K.Rz(s * math.pi / 2), K.S(1.15), K.T(-s * 0.27, -1.08, 0))
                res.append(V @ M[:3, :3].T + M[:3, 3])
            elif p.name == "queue":
                R = rot_between((0, -0.55, -1.0), (0, 0.05, -1.0))
                M = K.chain(K.T(0, RAFT_TOP - 0.03, -B + 0.3), R, K.S(1.2), K.T(0, -0.58, 0.22))
                res.append(V @ M[:3, :3].T + M[:3, 3])
            else:   # pattes et pieds : repliés sous le radeau
                M = K.chain(K.T(0, cy - 0.02, 0), K.S(0.3), K.T(0, -0.35, 0))
                res.append(V @ M[:3, :3].T + M[:3, 3])
        out[p.name] = res
    return out

BUILDERS = {"capitaineMasterBaitLaVerge": capitaine, "professeurDufrane": professeur, "ginger": ginger,
            "maryAnn": maryAnn, "danielSan": danielSan, "samLeToucan": samLeToucan}
