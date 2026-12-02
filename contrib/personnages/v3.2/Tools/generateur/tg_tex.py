"""tg_tex — tuiles de texture 256×256 pour l'atlas 1024×1024 (4×4 tuiles) de chaque personnage.
Sources CC0 (Poly Haven, ambientCG, pack mardamanger) teintées, et motifs procéduraux originaux (CC0)."""
import numpy as np, math, os
from PIL import Image, ImageFilter

TS = 256           # taille d'une tuile
GRID = 4           # 4×4 tuiles → 1024
PAD = 8            # marge en pixels (anti-bavure du filtrage)
SRC = os.environ.get("TG_TEX_SRC", "/workspace/tg-v2-src/tex-src")
PACK = os.environ.get("TG_PACK", "/workspace/textures-incoming/mardamanger")

SOURCES = {   # clé → (fichier, banque, page, licence)
    "jersey":   ("cotton_jersey_diff_1k.jpg", "Poly Haven", "https://polyhaven.com/a/cotton_jersey"),
    "tricot":   ("knitted_fleece_diff_1k.jpg", "Poly Haven", "https://polyhaven.com/a/knitted_fleece"),
    "denim":    ("denim_fabric_diff_1k.jpg", "Poly Haven", "https://polyhaven.com/a/denim_fabric"),
    "lin":      ("rough_linen_diff_1k.jpg", "Poly Haven", "https://polyhaven.com/a/rough_linen"),
    "chevrons": ("poly_wool_herringbone_diff_1k.jpg", "Poly Haven", "https://polyhaven.com/a/poly_wool_herringbone"),
    "satin":    ("crepe_satin_diff_1k.jpg", "Poly Haven", "https://polyhaven.com/a/crepe_satin"),
    "cuir":     ("brown_leather_diff_1k.jpg", "Poly Haven", "https://polyhaven.com/a/brown_leather"),
    "boucle":   ("curly_teddy_natural_diff_1k.jpg", "Poly Haven", "https://polyhaven.com/a/curly_teddy_natural"),
    "bois":     ("fine_grained_wood_diff_1k.jpg", "Poly Haven", "https://polyhaven.com/a/fine_grained_wood"),
    "osier":    ("Wicker004/Wicker004_1K-JPG_Color.jpg", "ambientCG", "https://ambientcg.com/a/Wicker004"),
    "cuir2":    ("Leather026/Leather026_1K-JPG_Color.jpg", "ambientCG", "https://ambientcg.com/a/Leather026"),
    "paille":   ("@PACK/ferme/foin-chaume_albedo.jpg", "Pack mardamanger (Poly Haven Thatch Roof Angled)", "https://polyhaven.com/a/thatch_roof_angled"),
}
USED = set()
_cache = {}

def _load(key):
    if key not in _cache:
        f = SOURCES[key][0]
        path = f.replace("@PACK", PACK) if f.startswith("@PACK") else os.path.join(SRC, f)
        _cache[key] = np.asarray(Image.open(path).convert("RGB"), np.float32) / 255
    USED.add(key)
    return _cache[key]

def rgb(h):
    h = h.lstrip("#"); return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)], np.float32)

def _rng(seed): return np.random.default_rng(seed)

def noise(seed, scale, size=TS):
    """Bruit de valeur lissé, périodique (tuilable)."""
    r = _rng(seed); n = max(2, int(size / scale))
    g = r.random((n, n)).astype(np.float32)
    im = Image.fromarray((g * 255).astype(np.uint8)).resize((size, size), Image.BICUBIC)
    return np.asarray(im, np.float32) / 255

def fabric(key, tint, zoom=0.5, contrast=1.3, seed=0, keep_color=0.0):
    """Détail d'une texture CC0 réelle (luminance) teinté. zoom = fraction de l'image source utilisée."""
    src = _load(key); H, W, _ = src.shape
    cs = int(min(H, W) * zoom); r = _rng(seed); x0 = r.integers(0, W - cs + 1); y0 = r.integers(0, H - cs + 1)
    crop = src[y0:y0 + cs, x0:x0 + cs]
    im = np.asarray(Image.fromarray((crop * 255).astype(np.uint8)).resize((TS, TS), Image.LANCZOS), np.float32) / 255
    L = im @ np.array([0.299, 0.587, 0.114], np.float32)
    d = L / max(L.mean(), 1e-3)
    out = np.asarray(tint, np.float32)[None, None, :] * (1 + contrast * (d - 1))[..., None]
    if keep_color: out = out * (1 - keep_color) + im * keep_color
    return np.clip(out, 0, 1)

def skin(tint, seed=1, blush=None):
    n1 = noise(seed, 24); n2 = noise(seed + 1, 4)
    out = np.asarray(tint)[None, None] * (0.94 + 0.08 * n1[..., None] + 0.04 * n2[..., None])
    return np.clip(out, 0, 1)

def hair(tint, seed=2, curly=False):
    """Mèches le long de v (bruit fin en u, lisse en v)."""
    r = _rng(seed)
    g = r.random((TS // 10, TS)).astype(np.float32)
    st = np.asarray(Image.fromarray((g * 255).astype(np.uint8)).resize((TS, TS), Image.BICUBIC), np.float32) / 255
    base = np.asarray(tint)[None, None] * (0.65 + 0.6 * st[..., None])
    if curly:
        base = base * 0.45 + fabric("boucle", tint, zoom=0.35, contrast=1.6, seed=seed) * 0.55
    return np.clip(base, 0, 1)

def feathers(tint, seed=3, rows=7, edge=0.55, hilite=0.25):
    """Plumes imbriquées (écailles arrondies + barbes), motif original."""
    y, x = np.mgrid[0:TS, 0:TS].astype(np.float32) / TS
    out = np.zeros((TS, TS), np.float32)
    cell = 1.0 / rows
    ry = (y / cell); row = np.floor(ry); fy = ry - row
    fx = (x / cell + 0.5 * (row % 2)) % 1.0
    d = np.sqrt((fx - 0.5) ** 2 * 1.2 + (fy - 0.05) ** 2)
    scal = np.clip(d / 0.62, 0, 1)
    shade = 1 - edge * scal ** 3
    barbs = 0.5 + 0.5 * np.sin((fx - 0.5) * 40 + fy * 6)
    out = shade * (0.92 + 0.08 * barbs) + hilite * np.exp(-((fx - 0.5) ** 2 + (fy - 0.25) ** 2) / 0.02)
    n = noise(seed, 16)
    c = np.asarray(tint)[None, None] * (out * (0.9 + 0.2 * n))[..., None]
    return np.clip(c, 0, 1)

def gradient_v(stops, seed=4, grain=0.05):
    """Dégradé le long de v (bec : base → pointe). stops = [(v, couleur), ...]."""
    v = np.linspace(0, 1, TS)
    cols = np.zeros((TS, 3), np.float32)
    vs = [s[0] for s in stops]; cs = np.array([s[1] for s in stops])
    for k in range(3): cols[:, k] = np.interp(v, vs, cs[:, k])
    out = np.repeat(cols[:, None, :], TS, 1)
    n = noise(seed, 8)
    return np.clip(out * (1 - grain + 2 * grain * n[..., None]), 0, 1)

def stripes_u(colors, seed=5, soft=0.01):
    u = np.linspace(0, 1, TS, endpoint=False)
    k = (u * len(colors)).astype(int) % len(colors)
    row = np.array(colors, np.float32)[k]
    return np.repeat(row[None], TS, 0) * (0.95 + 0.05 * noise(seed, 32))[..., None]

def eye(iris, seed=6, pupil=0.10, iris_r=0.19):
    """Œil (lathe dont v = 1 est le pôle avant) : sclère, iris, pupille, reflet."""
    v = np.linspace(0, 1, TS)[:, None] * np.ones((1, TS)); u = np.ones((TS, 1)) * np.linspace(0, 1, TS)[None, :]
    out = np.ones((TS, TS, 3), np.float32) * np.array([0.97, 0.97, 0.95])
    m_ir = v > 1 - iris_r; m_pu = v > 1 - pupil
    ir = np.asarray(iris)[None, None] * (0.75 + 0.35 * np.sin(u * 60)[..., None] * 0.3 + 0.25 * ((v - (1 - iris_r)) / iris_r)[..., None])
    out[m_ir] = ir[m_ir]; out[m_pu] = (0.03, 0.03, 0.04)
    hl = (np.abs(u - 0.62) < 0.05) & (np.abs(v - (1 - iris_r * 0.55)) < 0.025)
    out[hl] = (1, 1, 1)
    return np.clip(out, 0, 1)

def jello(seed=7):
    y, x = np.mgrid[0:TS, 0:TS].astype(np.float32) / TS
    base = np.array([0.92, 0.10, 0.28]) * (0.75 + 0.35 * (1 - y))[..., None]
    hl = 0.35 * np.exp(-((x * 8) % 1 - 0.5) ** 2 / 0.01) * (y < 0.7)
    c = np.clip(base + hl[..., None], 0, 1)
    a = np.full((TS, TS, 1), 0.78, np.float32)
    return np.concatenate([c, a], -1)

def ceramic(rim=(0.2, 0.4, 0.8), seed=8):
    v = np.linspace(0, 1, TS)[:, None] * np.ones((1, TS))
    out = np.ones((TS, TS, 3), np.float32) * 0.96
    band = (np.abs(v - 0.5) < 0.05)
    out[band] = rim
    return np.clip(out * (0.97 + 0.03 * noise(seed, 32))[..., None], 0, 1)

def metal(tint, seed=9):
    v = np.linspace(0, 1, TS)[:, None] * np.ones((1, TS))
    s = 0.6 + 0.4 * np.abs(np.sin(v * 9))
    return np.clip(np.asarray(tint)[None, None] * s[..., None] + 0.15 * (s > 0.97)[..., None], 0, 1)

def scales(tint, seed=10):
    y, x = np.mgrid[0:TS, 0:TS].astype(np.float32) / TS
    gy = (y * 16); row = np.floor(gy); fx = (x * 12 + 0.5 * (row % 2)) % 1; fy = gy - row
    e = np.minimum(np.minimum(fx, 1 - fx), np.minimum(fy, 1 - fy))
    s = 0.75 + 0.25 * np.clip(e * 8, 0, 1)
    return np.clip(np.asarray(tint)[None, None] * s[..., None], 0, 1)

def plain(tint, seed=11, grain=0.04):
    return np.clip(np.asarray(tint)[None, None] * (1 - grain + 2 * grain * noise(seed, 16))[..., None], 0, 1)

# ---------- atlas ----------
class Atlas:
    def __init__(self):
        self.img = np.zeros((TS * GRID, TS * GRID, 4), np.float32); self.img[..., 3] = 1; self.n = 0; self.names = {}
    def add(self, name, tile):
        if self.n >= GRID * GRID: raise RuntimeError("atlas plein")
        t = tile if tile.shape[2] == 4 else np.concatenate([tile, np.ones((TS, TS, 1), np.float32)], -1)
        r, c = divmod(self.n, GRID)
        self.img[r * TS:(r + 1) * TS, c * TS:(c + 1) * TS] = t
        self.names[name] = self.n; self.n += 1
        return self.n - 1
    def tile_array(self, idx):
        r, c = divmod(idx, GRID); return self.img[r * TS:(r + 1) * TS, c * TS:(c + 1) * TS]
    def uv(self, idx, uv):
        """UV locales [0,1]² → UV d'atlas (v = 0 en HAUT de l'image, convention Metal)."""
        r, c = divmod(idx, GRID)
        inner = (TS - 2 * PAD) / TS
        u = (c + PAD / TS + uv[:, 0] * inner) / GRID
        v = (r + PAD / TS + uv[:, 1] * inner) / GRID
        return np.stack([u, v], -1)
    def save(self, path, size=1024):
        im = Image.fromarray((np.clip(self.img, 0, 1) * 255).astype(np.uint8), "RGBA")
        if size != TS * GRID: im = im.resize((size, size), Image.LANCZOS)
        im.save(path, optimize=True)

def paint_disc(tile, cx, cy, rx, ry, color, soft=1.5):
    """Peint une ellipse douce (coordonnées pixel dans la tuile)."""
    y, x = np.mgrid[0:TS, 0:TS].astype(np.float32)
    d = np.sqrt(((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2)
    a = np.clip((1 - d) * max(rx, ry) / soft, 0, 1)[..., None]
    tile[..., :3] = tile[..., :3] * (1 - a) + np.asarray(color)[None, None] * a

def paint_arc(tile, cx, cy, w, h, thick, color, up=False):
    """Arc (sourire / sourcil) : parabole y = cy ± h·(1 − (dx/w)²)."""
    y, x = np.mgrid[0:TS, 0:TS].astype(np.float32)
    dx = (x - cx) / w
    curve = cy + (-1 if up else 1) * h * (1 - dx ** 2)
    a = np.clip(1 - np.abs(y - curve) / thick, 0, 1) * (np.abs(dx) <= 1)
    a = a[..., None]
    tile[..., :3] = tile[..., :3] * (1 - a) + np.asarray(color)[None, None] * a
