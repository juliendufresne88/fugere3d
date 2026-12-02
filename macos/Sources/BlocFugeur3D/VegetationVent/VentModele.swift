// VentModele.swift — calculs CPU du vent (purs, testables sans GPU) :
// état du vent selon l'histoire, poids par sommet des cocotiers, semis d'herbes et de buissons, maillages.
// Les fonctions « miroir » reproduisent EXACTEMENT les formules Metal de VentShaders.swift (vérifié par les tests).
import simd

enum VentModele {
    // MARK: état du vent

    /// Intensité de tempête visée (0…1) d'après l'histoire, avant lissage.
    static func tempeteCible(_ e: VentEntrees, _ r: VentReglages) -> Float {
        let engl = min(max(e.enfoncement / 8, 0), 1)
        let calme = 1 - ventSmooth(r.finEngloutissement, r.finEngloutissement + r.accalmie, e.tempsHistoire)
        return min(1, max(0, 0.55 * e.seisme + 0.45 * engl * calme + 0.10 * e.eruption * calme))
    }

    /// État complet. `precedent` (facultatif) sert au lissage montée/retombée ; dt <= 0 ou > 1 s = pas de lissage (saut).
    static func calculer(_ e: VentEntrees, _ r: VentReglages, precedent: VentEtat? = nil) -> VentEtat {
        var cible = tempeteCible(e, r)
        if let p = precedent {
            let dt = e.temps - p.temps
            if dt > 0 && dt <= 1 {
                let tau = cible > p.tempete ? r.montee : r.retombee
                cible = p.tempete + (cible - p.tempete) * (1 - exp(-dt / max(tau, 1e-3)))
            }
        }
        var s = VentEtat()
        s.tempete = cible
        let ang = r.rotationTempete * cible
        let c = cos(ang), si = sin(ang)
        let v = r.ventMoyen
        let tourne = SIMD3<Float>(v.x * c - v.z * si, v.y, v.x * si + v.z * c)
        s.vitesse = tourne * (1 + r.renfort * cible)
        s.rafales = r.rafales + (r.rafalesTempete - r.rafales) * cible
        s.temps = e.temps
        s.seisme = e.seisme
        return s
    }

    static func uniformes(_ s: VentEtat, _ r: VentReglages) -> VentGPUUniforms {
        var u = VentGPUUniforms()
        u.vent = SIMD4(s.vitesse, s.rafales)
        u.temps = SIMD4(s.temps, s.seisme, r.amplitudeArbres, r.amplitudeHerbes)
        u.params = SIMD4(r.flottementPalmes, r.fremissementFolioles, r.distanceHerbe, r.actif ? 1 : 0)
        u.extra = SIMD4(s.tempete, 0, 0, 0)
        return u
    }

    // MARK: miroirs CPU des shaders

    /// Même formule que feu_vent de contrib/feuilles (partie rafale) : feuilles et palmes battent en rythme.
    static func rafale(_ p: SIMD3<Float>, _ t: Float, _ g: Float) -> Float {
        1 + g * (0.6 * sin(t * 0.53 + p.x * 0.031 + p.z * 0.017) * sin(t * 0.21 + 1.3) + 0.4 * sin(t * 1.7 + p.x * 0.11))
    }

    private static func axes(_ u: VentGPUUniforms) -> (dir: SIMD3<Float>, cote: SIMD3<Float>, spd: Float) {
        let spd = simd_length(SIMD3(u.vent.x, u.vent.y, u.vent.z))
        let wh = SIMD2(u.vent.x, u.vent.z)
        let n = simd_length(wh) > 1e-4 ? simd_normalize(wh) : SIMD2<Float>(1, 0)
        let dir = SIMD3<Float>(n.x, 0, n.y)
        return (dir, SIMD3(-dir.z, 0, dir.x), spd)
    }

    /// Miroir de vent_arbre (Metal). w = (hauteur relative, hauteur de l'arbre, phase, flottement).
    static func deplacementArbre(_ u: VentGPUUniforms, _ w: SIMD4<Float>, _ wp: SIMD3<Float>, _ mat: Float) -> SIMD3<Float> {
        if u.params.w < 0.5 || w.y <= 0 { return .zero }
        let t = u.temps.x
        let (dir, side, spd) = axes(u)
        let g = max(rafale(wp, t, u.vent.w), 0)
        let h = w.x, H = w.y, ph = w.z, fl = w.w
        let om = 2.6389 * (10 / max(H, 0.3)).squareRoot()
        let push = (0.004 * spd + 0.0005 * spd * spd) * g
        let o1: Float = sin(om * t + ph) * (0.30 * push + 0.003 * spd)
        let o2: Float = sin(om * 2.3 * t + ph * 1.7) * 0.08 * push
        let osc: Float = o1 + o2
        let lat: Float = sin(om * 0.83 * t + ph * 2.1) * (0.18 * push + 0.002 * spd)
        let A = u.temps.z
        let b = h * h * H
        let a = (push + osc) * A
        var d: SIMD3<Float> = dir * (b * a)
        d += side * (b * lat * A)
        d.y -= 0.5 * b * a * a
        let qx: Float = sin(t * 23 + ph * 3), qz: Float = cos(t * 19 + ph * 5)
        d += SIMD3<Float>(qx, 0, qz) * (0.012 * u.temps.y * b)
        let taille = min(max(H / 9, 0.05), 1.3)
        let f2 = fl * fl
        let fr = ph - ph.rounded(.down)
        let wav: Float = sin(t * (6.6 + 1.3 * fr) + ph * 4 - fl * 2.5)
        let amp: Float = u.params.x * f2 * (0.10 + 0.035 * spd)
        d.y += amp * min(g, 2) * wav * taille
        let tr: Float = f2 * push * 4 * A * taille
        let s4: Float = sin(t * 4.1 + ph * 2)
        let la: Float = u.params.x * f2 * 0.05 * spd * s4 * taille
        d += dir * tr
        d += side * la
        if mat > 4.5 && mat < 5.5 {
            let q: Float = sin(t * 11 + simd_dot(wp, SIMD3<Float>(2.7, 1.9, 2.3)) + ph)
            let k: Float = q * u.params.y * (0.02 + 0.006 * spd) * (0.3 + fl) * taille
            let axe: SIMD3<Float> = SIMD3<Float>(0, 0.6, 0) + side * 0.4
            d += axe * k
        }
        return d
    }

    /// Miroir de vent_herbe (Metal), en unités du maillage (à multiplier par l'échelle de la plante).
    static func deplacementHerbe(_ u: VentGPUUniforms, _ base: SIMD3<Float>, _ h: Float, _ souple: Float, _ ph: Float) -> SIMD3<Float> {
        if u.params.w < 0.5 { return .zero }
        let t = u.temps.x
        let (dir, side, spd) = axes(u)
        let g = max(rafale(base, t, u.vent.w), 0)
        let k = h * h * souple * u.temps.w
        let push = (0.04 + 0.015 * spd) * g
        let f7 = ph * 7 - (ph * 7).rounded(.down)
        let vague = simd_dot(SIMD2(base.x, base.z), SIMD2(dir.x, dir.z)) * 0.25
        let so: Float = sin(t * (2.6 + 1.4 * f7) - vague + ph)
        let osc: Float = so * (0.04 + 0.008 * spd) * g
        let flick: Float = sin(t * 7.3 + ph * 3 + base.x * 1.3) * (0.02 + 0.004 * spd)
        let a: Float = push + osc
        var d: SIMD3<Float> = dir * (k * a)
        d += side * (k * flick)
        d.y -= 0.4 * k * a * a
        let qx: Float = sin(t * 27 + ph), qz: Float = cos(t * 21 + ph)
        d += SIMD3<Float>(qx, 0, qz) * (0.05 * u.temps.y * k)
        return d
    }

    // MARK: poids des cocotiers

    static func phase(_ graine: Int) -> Float { ventHash(graine, 977) * 6.2831853 + Float(graine % 7) * 0.37 }

    /// Poids par sommet (float4) pour un tampon de sommets de 12 floats (p, n, uv, c, mat) de StMeshBuilder.
    /// Sommets hors arbres : (0, 0, 0, 0) = immobiles.
    static func poids(sommets v: [Float], arbres: [VentArbre], flottants: Int = 12) -> [SIMD4<Float>] {
        let n = v.count / flottants
        var w = [SIMD4<Float>](repeating: .zero, count: n)
        let up = SIMD3<Float>(0, 1, 0)
        for a in arbres {
            let H = max(a.hauteur, 1e-3), s = a.echelle
            let top = a.base + up * H + a.inclinaison * H
            let ph = phase(a.graine)
            let fin = min(a.debut + a.nombre, n)
            guard a.debut < fin else { continue }
            for i in a.debut..<fin {
                let p = SIMD3(v[i * flottants], v[i * flottants + 1], v[i * flottants + 2])
                let t = min(max((p.y - a.base.y) / H, 0), 1)
                let axe = a.base + up * (H * t) + a.inclinaison * (H * t * t)
                let dh = SIMD2(p.x - axe.x, p.z - axe.z)
                let tronc = p.y < top.y + 0.1 * s && simd_length(dh) < 0.6 * s
                if tronc {
                    w[i] = SIMD4(t, H, ph, 0)
                } else {
                    w[i] = SIMD4(1, H, ph, min(max(simd_length(p - top) / (6.5 * s), 0), 1))
                }
            }
        }
        return w
    }

    // MARK: semis

    /// Répartit herbes et buissons dans les zones, sur le sol herbeux peu pentu, hors des exclusions (centre, rayon).
    static func semer(zones: [VentZone], exclusions: [(SIMD2<Float>, Float)], graine: Int = 1,
                      hauteur: (Float, Float) -> Float) -> [VentPlante] {
        var out: [VentPlante] = []
        var k = graine &* 7919
        func pente(_ x: Float, _ z: Float) -> Float {
            let sx = hauteur(x + 1.5, z) - hauteur(x - 1.5, z), sz = hauteur(x, z + 1.5) - hauteur(x, z - 1.5)
            return (sx * sx + sz * sz).squareRoot() / 3
        }
        func libre(_ p: SIMD2<Float>, _ marge: Float) -> Bool {
            for (c, r) in exclusions where simd_length(p - c) < r + marge { return false }
            return true
        }
        for z in zones {
            for (genre, cible) in [(VentPlante.Genre.herbe, z.herbes), (.buisson, z.buissons)] {
                var places = 0, essais = 0
                while places < cible && essais < cible * 8 {
                    essais += 1; k &+= 1
                    let ang = ventHash(k, 3) * 6.2831853
                    let rr = ventHash(k, 5).squareRoot() * z.rayon
                    let p = z.centre + SIMD2(cos(ang), sin(ang)) * rr
                    let h = hauteur(p.x, p.y)
                    let (hmin, hmax, pmax): (Float, Float, Float) = genre == .herbe ? (3.2, 95, 0.42) : (3.6, 120, 0.55)
                    if h < hmin || h > hmax { continue }
                    if pente(p.x, p.y) > pmax { continue }
                    if !libre(p, genre == .herbe ? 0.6 : 1.5) { continue }
                    // touffes groupées : densité modulée par un bruit lent (prairies et clairières)
                    let amas = 0.5 + 0.5 * sin(p.x * 0.045 + 1.7) * sin(p.y * 0.052 + 0.4)
                    let seuil: Float = genre == .herbe ? 0.35 + 0.65 * amas : 0.05 + 0.95 * amas * amas   // buissons : en bosquets
                    if ventHash(k, 7) > seuil { continue }
                    places += 1
                    let e: Float = genre == .herbe ? 0.45 + 0.45 * ventHash(k, 11) : 0.8 + 1.1 * ventHash(k, 11)
                    out.append(VentPlante(pos: SIMD3(p.x, h - (genre == .herbe ? 0.05 : 0.25), p.y), echelle: e,
                                          lacet: ventHash(k, 13) * 6.2831853, phase: ventHash(k, 17) * 6.2831853,
                                          genre: genre, teinte: 0.8 + 0.4 * ventHash(k, 19)))
                }
            }
        }
        return out
    }

    // MARK: maillages (8 floats par sommet : p.xyz, n.xyz, hauteur relative, souplesse)

    /// Touffe d'herbe : 7 brins effilés (2 segments), hauteur 1, rayon ~0,25 (unités du maillage).
    static func maillageHerbe() -> [Float] {
        var v: [Float] = []
        func add(_ p: SIMD3<Float>, _ n: SIMD3<Float>, _ h: Float) { v += [p.x, p.y, p.z, n.x, n.y, n.z, h, 1] }
        let brins = 7
        for i in 0..<brins {
            let a = Float(i) / Float(brins) * 6.2831853 + ventHash(i, 23) * 0.9
            let d = SIMD3<Float>(cos(a), 0, sin(a))
            let cote = SIMD3<Float>(-d.z, 0, d.x)
            let r0 = 0.04 + 0.12 * ventHash(i, 29)
            let H = 0.65 + 0.35 * ventHash(i, 31)
            let pen = 0.18 + 0.28 * ventHash(i, 37)
            let larg: Float = 0.045
            func c(_ s: Float) -> SIMD3<Float> { d * (r0 + pen * H * s * s) + SIMD3(0, H * s, 0) }
            let n = simd_normalize(simd_cross(cote, c(1) - c(0)) + SIMD3(0, 0.6, 0))
            let p0a = c(0) - cote * larg, p0b = c(0) + cote * larg
            let p1a = c(0.55) - cote * (larg * 0.6), p1b = c(0.55) + cote * (larg * 0.6)
            let p2 = c(1)
            let h1: Float = 0.55 * H, h2 = H
            add(p0a, n, 0); add(p0b, n, 0); add(p1b, n, h1)
            add(p0a, n, 0); add(p1b, n, h1); add(p1a, n, h1)
            add(p1a, n, h1); add(p1b, n, h1); add(p2, n, h2)
        }
        return v
    }

    /// Buisson : dôme de 30 feuilles en losange orientées vers l'extérieur, hauteur ~1.
    static func maillageBuisson() -> [Float] {
        var v: [Float] = []
        func add(_ p: SIMD3<Float>, _ n: SIMD3<Float>, _ souple: Float) { v += [p.x, p.y, p.z, n.x, n.y, n.z, max(p.y, 0), souple] }
        let cartes = 30
        let centre = SIMD3<Float>(0, 0.42, 0)
        for i in 0..<cartes {
            // points répartis sur une demi-sphère aplatie (spirale de Fibonacci)
            let y = 1 - (Float(i) + 0.5) / Float(cartes) * 1.15
            let r = max(1 - y * y, 0).squareRoot()
            let a = Float(i) * 2.39996
            let o = simd_normalize(SIMD3<Float>(cos(a) * r, y, sin(a) * r) + SIMD3(ventHash(i, 41) - 0.5, 0, ventHash(i, 43) - 0.5) * 0.3)
            let bosse: Float = 0.85 + 0.3 * ventHash(i, 59)
            let p = centre + SIMD3(o.x * 0.62, o.y * 0.46, o.z * 0.62) * bosse
            var t = simd_cross(o, SIMD3(0, 1, 0)); if simd_length(t) < 1e-3 { t = SIMD3(1, 0, 0) }
            t = simd_normalize(t)
            let b = simd_normalize(simd_cross(t, o))
            let L: Float = 0.5 + 0.16 * ventHash(i, 47), W: Float = 0.24
            let rot = ventHash(i, 53) * 3.1416
            let ax = t * cos(rot) + b * sin(rot), ay = simd_cross(o, ax)
            let q0 = p - ax * (L * 0.5), q2 = p + ax * (L * 0.5)
            let q1 = p + ay * (W * 0.5) + o * 0.04, q3 = p - ay * (W * 0.5) + o * 0.04
            let souple: Float = 0.35 + 0.4 * max(o.y, 0) + 0.2 * r
            add(q0, o, souple); add(q1, o, souple); add(q2, o, souple)
            add(q0, o, souple); add(q2, o, souple); add(q3, o, souple)
        }
        return v
    }
}

@inline(__always) func ventSmooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
    let t = min(max((x - a) / max(b - a, 1e-6), 0), 1)
    return t * t * (3 - 2 * t)
}

/// Hash déterministe 0…1 (indépendant de stHash de l'app).
@inline(__always) func ventHash(_ i: Int, _ k: Int) -> Float {
    var x = UInt32(truncatingIfNeeded: i &* 374_761_393 &+ k &* 668_265_263)
    x = (x ^ (x >> 13)) &* 1_274_126_177
    x ^= x >> 16
    return Float(x & 0xFFFFFF) / Float(0x1000000)
}
