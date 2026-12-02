"""tg_kit — boîte à outils de modélisation procédurale (lofts, tours/lathes, transformations).
Chaque primitive est une surface FERMÉE (orientation vérifiée par volume signé), avec UV locales [0,1]²."""
import numpy as np, math

TAU = 2 * math.pi
DENSITY = 1.0   # densité le long des chemins / profils (LOD haut : > 1)

def _catmull(A, n):
    """Ré-échantillonne (K,d) en n points par Catmull-Rom (passe par les points d'origine)."""
    A = np.asarray(A, float); K = len(A)
    if K < 3 or n <= K: return A
    t = np.linspace(0, K - 1, n); i = np.clip(np.floor(t).astype(int), 0, K - 2); f = (t - i)[:, None]
    p0 = A[np.maximum(i - 1, 0)]; p1 = A[i]; p2 = A[i + 1]; p3 = A[np.minimum(i + 2, K - 1)]
    return 0.5 * ((2 * p1) + (-p0 + p2) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f ** 2 + (-p0 + 3 * p1 - 3 * p2 + p3) * f ** 3)

def _linear(A, n):
    A = np.asarray(A, float); K = len(A)
    if n <= K: return A
    t = np.linspace(0, K - 1, n); i = np.clip(np.floor(t).astype(int), 0, K - 2); f = (t - i)[:, None]
    return A[i] * (1 - f) + A[i + 1] * f

def normalize(v):
    v = np.asarray(v, float); n = np.linalg.norm(v, axis=-1, keepdims=True)
    return v / np.maximum(n, 1e-12)

class Prim:
    """Surface : V (n,3), UV locales (n,2) dans [0,1], F (m,3) ; tile = case de l'atlas."""
    def __init__(self, V, UV, F, tile):
        self.V = np.asarray(V, float); self.UV = np.clip(np.asarray(UV, float), 0, 1)
        self.F = np.asarray(F, np.int64); self.tile = tile
        self._clean()

    def _clean(self):
        V, F = self.V, self.F
        a, b, c = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]
        area = np.linalg.norm(np.cross(b - a, c - a), axis=1)
        self.F = F[area > 1e-11]
        if signed_volume(self.V, self.F) < 0:
            self.F = self.F[:, [0, 2, 1]]

    def transformed(self, M):
        V = self.V @ M[:3, :3].T + M[:3, 3]
        p = Prim.__new__(Prim); p.V = V; p.UV = self.UV.copy(); p.F = self.F.copy(); p.tile = self.tile
        if np.linalg.det(M[:3, :3]) < 0: p.F = p.F[:, [0, 2, 1]]
        return p

def signed_volume(V, F):
    a, b, c = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]
    return float(np.einsum('ij,ij->i', a, np.cross(b, c)).sum() / 6)

# ---------- matrices ----------
def T(x, y, z):
    M = np.eye(4); M[:3, 3] = (x, y, z); return M
def S(x, y=None, z=None):
    if y is None: y = z = x
    return np.diag([x, y, z, 1.0])
def Rx(a):
    c, s = math.cos(a), math.sin(a); M = np.eye(4); M[1, 1] = c; M[1, 2] = -s; M[2, 1] = s; M[2, 2] = c; return M
def Ry(a):
    c, s = math.cos(a), math.sin(a); M = np.eye(4); M[0, 0] = c; M[0, 2] = s; M[2, 0] = -s; M[2, 2] = c; return M
def Rz(a):
    c, s = math.cos(a), math.sin(a); M = np.eye(4); M[0, 0] = c; M[0, 1] = -s; M[1, 0] = s; M[1, 1] = c; return M
def chain(*Ms):
    R = np.eye(4)
    for M in Ms: R = R @ M
    return R

# ---------- lathe (surface de révolution autour de Y) ----------
def lathe(profile, segs, tile, u_turns=1.0):
    """profile : liste (r, y) ; les extrémités à r = 0 ferment la surface, ou profil en boucle (1er = dernier).
    x = r·sin(a), z = −r·cos(a) : u = 0,5 regarde vers +Z (l'avant)."""
    P = np.asarray(profile, float)
    if DENSITY > 1: P = _linear(P, int(round((len(P) - 1) * DENSITY)) + 1)
    K = len(P)
    a = np.linspace(0, TAU, segs + 1)
    r = P[:, 0][:, None]; y = P[:, 1][:, None]
    X = r * np.sin(a)[None, :]; Z = -r * np.cos(a)[None, :]; Y = np.repeat(y, segs + 1, axis=1)
    V = np.stack([X, Y, Z], -1).reshape(-1, 3)
    seg = np.linalg.norm(np.diff(P, axis=0), axis=1); arc = np.concatenate([[0], np.cumsum(seg)]); arc /= max(arc[-1], 1e-9)
    U = np.repeat((np.arange(segs + 1) / segs * u_turns)[None, :], K, 0) % 1.0000001
    Vv = np.repeat(arc[:, None], segs + 1, 1)
    UV = np.stack([np.minimum(U, 1), Vv], -1).reshape(-1, 2)
    F = []
    W = segs + 1
    for i in range(K - 1):
        for j in range(segs):
            p0 = i * W + j; p1 = p0 + 1; p2 = p0 + W; p3 = p2 + 1
            F.append((p0, p2, p1)); F.append((p1, p2, p3))
    return Prim(V, UV, F, tile)

def sphere_profile(R, rings, cy=0.0, ry=None):
    ry = R if ry is None else ry
    return [(R * math.sin(math.pi * i / rings), cy - ry * math.cos(math.pi * i / rings)) for i in range(rings + 1)]

def ellipsoid(c, radii, tile, segs=24, rings=14):
    p = lathe(sphere_profile(1.0, rings), segs, tile)
    return p.transformed(chain(T(*c), S(*radii)))

def torus(R, r, tile, segs=32, tube=12, c=(0, 0, 0), M=None):
    prof = [(R + r * math.cos(TAU * k / tube), r * math.sin(TAU * k / tube)) for k in range(tube + 1)]
    p = lathe(prof, segs, tile)
    return p.transformed(chain(T(*c), M if M is not None else np.eye(4)))

# ---------- loft (cylindre généralisé le long d'un chemin) ----------
def loft(path, rx, ry, segs, tile, hint=(0, 0, 1), cap0=1.0, cap1=1.0, cap_rings=5, twist=0.0, radmod=None):
    """path (K,3) ; rx, ry (K) demi-axes de la section ; rx = largeur latérale, ry = épaisseur (direction ⟂ au plan hint).
    cap0/cap1 : profondeur relative des calottes (0 = calotte plate courte).
    radmod (v3.2) : f(t, angle) → multiplicateur du rayon (plis) ; t ∈ [0,1] le long du chemin (calottes : 0 ou 1),
    angle 0 = direction S (⟂ au chemin et à hint), π/2 = direction W."""
    P = np.asarray(path, float); K = len(P)
    rx = np.broadcast_to(np.asarray(rx, float), (K,)).copy(); ry = np.broadcast_to(np.asarray(ry, float), (K,)).copy()
    if DENSITY > 1:
        n = int(round((K - 1) * DENSITY)) + 1
        A = _catmull(np.concatenate([P, rx[:, None], ry[:, None]], 1), n)
        P, rx, ry = A[:, :3], np.maximum(A[:, 3], 1e-4), np.maximum(A[:, 4], 1e-4); K = n
    cap_rings = max(cap_rings, int(round(cap_rings * DENSITY)))
    Tn = np.gradient(P, axis=0); Tn = normalize(Tn)
    h = normalize(np.asarray(hint, float))
    S0 = np.cross(Tn[0], h)
    if np.linalg.norm(S0) < 1e-6: S0 = np.cross(Tn[0], [1, 0, 0])
    S0 = normalize(S0)
    Ss = [S0]
    for k in range(1, K):
        s = Ss[-1] - np.dot(Ss[-1], Tn[k]) * Tn[k]
        Ss.append(normalize(s))
    Ss = np.array(Ss); Ws = np.cross(Ss, Tn)
    # anneaux : calotte début + corps + calotte fin
    rings = []   # (centre, S, W, rx, ry)
    def cap(k, sign, depth):
        out = []
        for i in range(cap_rings, 0, -1):
            s = i / cap_rings
            sc = math.cos(s * math.pi / 2); off = math.sin(s * math.pi / 2) * depth
            out.append((P[k] + sign * Tn[k] * off, Ss[k], Ws[k], rx[k] * sc, ry[k] * sc))
        return out
    d0 = cap0 * 0.5 * (rx[0] + ry[0]); d1 = cap1 * 0.5 * (rx[-1] + ry[-1])
    rings += cap(0, -1, d0)
    for k in range(K): rings.append((P[k], Ss[k], Ws[k], rx[k], ry[k]))
    rings += cap(K - 1, +1, d1)[::-1]
    tb = [0.0] * cap_rings + [k / max(K - 1, 1) for k in range(K)] + [1.0] * cap_rings
    a = np.linspace(0, TAU, segs + 1)
    V = []; UV = []
    cen = np.array([r[0] for r in rings]); arc = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(cen, axis=0), axis=1))])
    arc /= max(arc[-1], 1e-9)
    for i, (c, Sv, Wv, ax, ay) in enumerate(rings):
        tw = twist * arc[i]
        for j in range(segs + 1):
            ang = a[j] + tw
            f = 1.0 if radmod is None else float(radmod(tb[i], ang))
            V.append(c + f * (ax * math.cos(ang) * Sv + ay * math.sin(ang) * Wv))
            UV.append((j / segs, arc[i]))
    F = []; W = segs + 1
    for i in range(len(rings) - 1):
        for j in range(segs):
            p0 = i * W + j; p1 = p0 + 1; p2 = p0 + W; p3 = p2 + 1
            F.append((p0, p1, p2)); F.append((p1, p3, p2))
    return Prim(V, UV, F, tile)

def bezier(p0, p1, p2, n, p3=None):
    t = np.linspace(0, 1, n)[:, None]
    p0, p1, p2 = map(lambda v: np.asarray(v, float), (p0, p1, p2))
    if p3 is None:
        return (1 - t) ** 2 * p0 + 2 * (1 - t) * t * p1 + t ** 2 * p2
    p3 = np.asarray(p3, float)
    return (1 - t) ** 3 * p0 + 3 * (1 - t) ** 2 * t * p1 + 3 * (1 - t) * t ** 2 * p2 + t ** 3 * p3

def limb(a, b, ra, rb, segs, tile, hint=(0, 0, 1), n=6, bulge=0.0, flat=1.0, cap0=1.0, cap1=1.0, radmod=None):
    """Membre droit de a à b, rayon ra→rb, renflement musculaire `bulge`, section aplatie `flat` (ry = flat·rx)."""
    t = np.linspace(0, 1, n)
    P = np.asarray(a, float)[None] * (1 - t)[:, None] + np.asarray(b, float)[None] * t[:, None]
    r = ra + (rb - ra) * t + bulge * np.sin(np.pi * t)
    return loft(P, r, r * flat, segs, tile, hint=hint, cap0=cap0, cap1=cap1, radmod=radmod)

def blade(path, widths, thick, segs, tile, hint=(0, 0, 1)):
    """Lame fine (plume, oreille, visière) : section très aplatie."""
    w = np.asarray(widths, float)
    return loft(path, w, np.maximum(w * 0 + thick, 1e-4), segs, tile, hint=hint, cap0=0.6, cap1=0.6, cap_rings=3)
