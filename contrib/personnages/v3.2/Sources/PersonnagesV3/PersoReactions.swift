// PersoReactions.swift — v3.2 : clips à clés (réactions à une ligne complétée « Tetris », au Jell-O et au séisme).
// Une piste = une pièce + des clés {t, rotation, translation, écrasement} ; interpolation smoothstep entre deux clés
// (vitesse nulle sur chaque clé : pas d'à-coup). Plusieurs pistes peuvent viser la même pièce : elles s'additionnent.
// Toute réaction commence ET finit au repos (toutes les clés de t = 0 et t = durée sont nulles).

import Foundation

public enum PersoReaction: String, CaseIterable, Sendable {
    /// Ligne complétée : petit saut de joie, bras en l'air, sourcils levés, bouche ouverte.
    case tetris
    /// Secoué comme du Jell-O : le corps ondule et s'amortit, bras écartés pour l'équilibre.
    case jello
    /// Séisme : genoux fléchis, tremblement rapide du bassin, bras écartés, regard inquiet.
    case seisme

    public var duree: Float {
        switch self { case .tetris: return 1.6; case .jello: return 2.0; case .seisme: return 2.4 }
    }
    public var nomAffiche: String {
        switch self { case .tetris: return "Ligne complétée (Tetris)"; case .jello: return "Jell-O"; case .seisme: return "Séisme" }
    }
}

public struct PersoCle: Sendable, Equatable {
    public var t: Float
    public var rotation: PVec3
    public var translation: PVec3
    /// Écrasement + cisaillement autour du pivot (Jell-O) : 0 = aucun.
    public var ecrasement: Float
    public init(t: Float, rotation: PVec3 = .zero, translation: PVec3 = .zero, ecrasement: Float = 0) {
        self.t = t; self.rotation = rotation; self.translation = translation; self.ecrasement = ecrasement
    }
    public var estRepos: Bool { rotation == .zero && translation == .zero && ecrasement == 0 }
    public var estFinie: Bool { t.isFinite && ecrasement.isFinite && (rotation + translation).x.isFinite && (rotation + translation).y.isFinite && (rotation + translation).z.isFinite }
    /// Matrice « extra » (écrasement vertical + cisaillement) appliquée autour du pivot de la pièce.
    public static func matriceEcrasement(_ e: Float) -> PMat4 {
        e == 0 ? .identity : PMat4(PVec4(1 - e * 0.5, 0, 0, 0), PVec4(0.6 * e, 1 + e, 0, 0), PVec4(0, 0, 1 - e * 0.5, 0), PVec4(0, 0, 0, 1))
    }
}

public struct PersoPiste: Sendable {
    public let piece: String
    public let cles: [PersoCle]
    public init(piece: String, cles: [PersoCle]) { self.piece = piece; self.cles = cles }

    /// Valeur interpolée à l'instant t (bornée aux clés extrêmes).
    public func valeur(_ t: Float) -> PersoCle {
        guard let f = cles.first, let l = cles.last else { return PersoCle(t: t) }
        if t <= f.t { return PersoCle(t: t, rotation: f.rotation, translation: f.translation, ecrasement: f.ecrasement) }
        if t >= l.t { return PersoCle(t: t, rotation: l.rotation, translation: l.translation, ecrasement: l.ecrasement) }
        var lo = 0, hi = cles.count - 1
        while hi - lo > 1 { let m = (lo + hi) / 2; if cles[m].t <= t { lo = m } else { hi = m } }
        let a = cles[lo], b = cles[hi]
        let x = PersoEase.smoothstep.apply((t - a.t) / max(b.t - a.t, 1e-6))
        return PersoCle(t: t, rotation: pLerp(a.rotation, b.rotation, x), translation: pLerp(a.translation, b.translation, x),
                        ecrasement: pLerp(a.ecrasement, b.ecrasement, x))
    }
}

public struct PersoClip: Sendable {
    public let nom: String
    public let id: PersoID
    public let duree: Float
    public let boucle: Bool
    public let pistes: [PersoPiste]
    public init(nom: String, id: PersoID, duree: Float, boucle: Bool, pistes: [PersoPiste]) {
        self.nom = nom; self.id = id; self.duree = duree; self.boucle = boucle; self.pistes = pistes
    }
    /// Pièces animées (sans doublon, triées).
    public var pieces: [String] { Array(Set(pistes.map(\.piece))).sorted() }
    public var nombreCles: Int { pistes.reduce(0) { $0 + $1.cles.count } }

    /// Articulations à l'instant t (0…durée ; boucle : modulo durée). Les pistes d'une même pièce s'additionnent.
    public func articulations(temps t0: Float, poids w: Float = 1) -> [String: PersoArticulation] {
        var t = t0
        if boucle { t = t0.truncatingRemainder(dividingBy: duree); if t < 0 { t += duree } }
        var a: [String: PersoArticulation] = [:]
        var ecr: [String: Float] = [:]
        for p in pistes {
            let v = p.valeur(t)
            a[p.piece, default: PersoArticulation()].rotation += v.rotation * w
            a[p.piece, default: PersoArticulation()].translation += v.translation * w
            ecr[p.piece, default: 0] += v.ecrasement * w
        }
        for (n, e) in ecr where e != 0 { a[n]!.extra = PersoCle.matriceEcrasement(e) }
        return a
    }

    /// Contrôles de cohérence (vide = clip valide) : clés triées de 0 à la durée, finies, départ et retour au repos
    /// (ou boucle fermée), au moins un mouvement.
    public func erreurs() -> [String] {
        var e: [String] = []
        if pistes.isEmpty { e.append("\(nom) : aucune piste") }
        if !(duree > 0) { e.append("\(nom) : durée \(duree)") }
        var bouge = false
        for p in pistes {
            let c = p.cles
            if c.count < 2 { e.append("\(nom).\(p.piece) : moins de 2 clés"); continue }
            if !c.allSatisfy(\.estFinie) { e.append("\(nom).\(p.piece) : valeur non finie") }
            if zip(c, c.dropFirst()).contains(where: { $0.t >= $1.t }) { e.append("\(nom).\(p.piece) : clés non triées") }
            if abs(c.first!.t) > 1e-6 { e.append("\(nom).\(p.piece) : première clé à t = \(c.first!.t)") }
            if abs(c.last!.t - duree) > 1e-4 { e.append("\(nom).\(p.piece) : dernière clé à t = \(c.last!.t) ≠ durée") }
            if boucle {
                let a = c.first!, b = c.last!
                if pLength(a.rotation - b.rotation) > 1e-4 || pLength(a.translation - b.translation) > 1e-4 || abs(a.ecrasement - b.ecrasement) > 1e-4 {
                    e.append("\(nom).\(p.piece) : boucle non fermée")
                }
            } else {
                if !c.first!.estRepos { e.append("\(nom).\(p.piece) : ne part pas du repos") }
                if !c.last!.estRepos { e.append("\(nom).\(p.piece) : ne revient pas au repos") }
            }
            if c.contains(where: { !$0.estRepos }) { bouge = true }
        }
        if !bouge { e.append("\(nom) : aucun mouvement") }
        return e
    }
}

// ---------------------------------------------------------------- construction des clips
/// Petit constructeur : couches additives, chacune devient une piste (clés à 0 et à la durée ajoutées au repos).
struct ConstructeurClip {
    let id: PersoID
    let reaction: PersoReaction
    var couches: [(String, [PersoCle])] = []
    var duree: Float { reaction.duree }

    mutating func piste(_ piece: String, _ cles: [PersoCle]) {
        var c = cles.filter { $0.t > 1e-6 && $0.t < duree - 1e-6 }.sorted { $0.t < $1.t }
        c.insert(PersoCle(t: 0), at: 0); c.append(PersoCle(t: duree))
        couches.append((piece, c))
    }
    /// Rotation clé par clé : [(t, rotation)].
    mutating func rot(_ piece: String, _ k: [(Float, PVec3)]) { piste(piece, k.map { PersoCle(t: $0.0, rotation: $0.1) }) }
    mutating func trans(_ piece: String, _ k: [(Float, PVec3)]) { piste(piece, k.map { PersoCle(t: $0.0, translation: $0.1) }) }
    /// Oscillation amortie entre t0 et t1 : n demi-périodes, valeur = centre ± amplitude·amort^k (centre tenu, puis retour à 0).
    mutating func oscille(_ piece: String, _ t0: Float, _ t1: Float, n: Int, centre: PVec3 = .zero, amp: PVec3, amort: Float = 0.8,
                          translation: Bool = false, ecrasement: Float = 0) {
        var k: [PersoCle] = []
        let pas = (t1 - t0) / Float(n + 1)
        for i in 0..<n {
            let sgn: Float = i % 2 == 0 ? 1 : -1, f = pow(amort, Float(i))
            let v = centre + amp * (sgn * f)
            let t = t0 + pas * Float(i + 1)
            k.append(translation ? PersoCle(t: t, translation: v) : PersoCle(t: t, rotation: v, ecrasement: ecrasement * sgn * f))
        }
        if centre != .zero {   // le centre est tenu jusqu'à t1 puis relâché par la clé finale
            k.insert(translation ? PersoCle(t: t0, translation: centre) : PersoCle(t: t0, rotation: centre), at: 0)
            k.append(translation ? PersoCle(t: t1, translation: centre) : PersoCle(t: t1, rotation: centre))
        }
        piste(piece, k)
    }
    /// Genoux fléchis (sans faire passer les pieds sous le sol) : profil [(t, angle)], L = longueur cuisse + tibia.
    mutating func flexion(_ k: [(Float, Float)], L: Float, prefixe: String = "jambe", cotes: [String] = ["g", "d"]) {
        for c in cotes {
            rot("\(prefixe)_\(c)_haut", k.map { ($0.0, PVec3(-$0.1, 0, 0)) })
            rot("\(prefixe)_\(c)_bas", k.map { ($0.0, PVec3(2 * $0.1, 0, 0)) })
            rot("pied_\(c)", k.map { ($0.0, PVec3(-$0.1, 0, 0)) })
        }
        let racine = id == .sam ? "corps" : "bassin"
        trans(racine, k.map { ($0.0, PVec3(0, -L * (1 - cos($0.1)), 0)) })
    }
    /// Visage : [(t, sourcils↑, paupières (− = grands yeux), bouche ouverte)].
    mutating func visage(_ k: [(Float, Float, Float, Float)], froncer: Float = 0) {
        for c in ["g", "d"] {
            trans("sourcil_\(c)", k.map { ($0.0, PVec3(0, $0.1, 0)) })
            rot("paupiere_\(c)", k.map { ($0.0, PVec3($0.2, 0, 0)) })
            if froncer != 0 { rot("sourcil_\(c)", k.map { ($0.0, PVec3(0, 0, (c == "g" ? -1 : 1) * froncer * min(1, abs($0.1) / 0.006))) }) }
        }
        if id != .sam { trans("levre_inf", k.map { ($0.0, PVec3(0, -$0.3, 0.001 * ($0.3 / 0.012))) }) }
    }
    func construire() -> PersoClip {
        PersoClip(nom: reaction.rawValue, id: id, duree: duree, boucle: false, pistes: couches.map { PersoPiste(piece: $0.0, cles: $0.1) })
    }
}

enum PersoReactions {
    static let jambeHumaine: Float = 0.72
    static let patteSam: Float = 0.54

    static func construire(_ id: PersoID, _ r: PersoReaction) -> PersoClip {
        var b = ConstructeurClip(id: id, reaction: r)
        switch r {
        case .tetris: tetris(&b)
        case .jello: jello(&b)
        case .seisme: seisme(&b)
        }
        return b.construire()
    }

    // ---- ligne complétée : accroupi → saut → réception → salut
    static func tetris(_ b: inout ConstructeurClip) {
        let id = b.id
        if id == .sam {
            b.flexion([(0.14, 0.30), (0.30, 0), (0.62, 0), (0.74, 0.22), (0.95, 0)], L: patteSam, prefixe: "patte")
            b.trans("corps", [(0.18, .zero), (0.42, PVec3(0, 0.14, 0)), (0.66, .zero)])
            b.oscille("aile_g", 0.2, 1.35, n: 8, centre: PVec3(0, 0, 0.65), amp: PVec3(0, 0, 0.45), amort: 0.92)
            b.oscille("aile_d", 0.2, 1.35, n: 8, centre: PVec3(0, 0, -0.65), amp: PVec3(0, 0, -0.45), amort: 0.92)
            b.rot("queue", [(0.3, PVec3(0.35, 0, 0)), (0.9, PVec3(0.2, 0, 0))])
            b.rot("tete", [(0.3, PVec3(-0.22, 0, 0)), (0.9, PVec3(-0.1, 0.2, 0)), (1.25, PVec3(0, -0.1, 0))])
            b.visage([(0.2, 0.008, -0.15, 0), (1.2, 0.008, -0.15, 0)])
            return
        }
        b.flexion([(0.14, 0.33), (0.30, 0), (0.62, 0), (0.74, 0.22), (0.92, 0)], L: jambeHumaine)
        let saut: Float = id == .professeur ? 0.06 : 0.12
        b.trans("bassin", [(0.18, .zero), (0.42, PVec3(0, saut, 0)), (0.66, .zero)])
        b.rot("torse", [(0.14, PVec3(0.10, 0, 0)), (0.42, PVec3(-0.10, 0, 0)), (0.9, PVec3(-0.05, 0, 0))])
        b.rot("tete", [(0.42, PVec3(-0.16, 0, 0)), (0.95, PVec3(-0.08, 0.15, 0)), (1.25, PVec3(0, -0.08, 0))])
        b.visage([(0.22, 0.010, -0.14, 0.012), (1.15, 0.010, -0.14, 0.012), (1.4, 0.004, -0.05, 0.004)])
        let haut: [(Float, Float)] = [(0.3, 2.2), (0.55, 2.5), (0.95, 2.3), (1.3, 0.6)]
        func brasHaut(_ c: String) { let s: Float = c == "g" ? 1 : -1; b.rot("bras_\(c)_haut", haut.map { ($0.0, PVec3(0, 0, s * $0.1)) }) }
        switch id {
        case .professeur:   // il garde le Jell-O : le dessert gigote à la réception
            b.oscille("jello", 0.6, 1.5, n: 7, amp: .zero, amort: 0.72, ecrasement: 0.14)
            b.oscille("cerise", 0.6, 1.5, n: 7, amp: PVec3(0, 0, 0.12), amort: 0.72)
        case .ginger:       // le bras droit salue déjà : il s'agite ; le gauche monte
            brasHaut("g")
            b.oscille("bras_d_haut", 0.25, 1.4, n: 6, amp: PVec3(0, 0, -0.28), amort: 0.85)
        case .maryAnn:      // le bras droit tient le panier : seul le gauche monte, le panier balance
            brasHaut("g")
            b.rot("bras_d_haut", [(0.42, PVec3(-0.25, 0, 0)), (1.0, PVec3(-0.1, 0, 0))])
            b.oscille("panier", 0.5, 1.5, n: 6, amp: PVec3(0.3, 0, 0.08), amort: 0.75)
            b.oscille("couette_g", 0.55, 1.5, n: 6, amp: PVec3(0, 0, 0.32), amort: 0.75)
            b.oscille("couette_d", 0.55, 1.5, n: 6, amp: PVec3(0, 0, -0.32), amort: 0.75)
        default:            // capitaine, Daniel San : les deux bras en l'air
            brasHaut("g"); brasHaut("d")
            if id == .danielSan { b.rot("bras_g_bas", [(0.55, PVec3(0, 0, 0.3))]); b.rot("bras_d_bas", [(0.55, PVec3(0, 0, -0.3))]) }
        }
    }

    // ---- Jell-O : ondulation amortie du corps
    static func jello(_ b: inout ConstructeurClip) {
        let id = b.id
        if id == .sam {
            b.oscille("corps", 0.1, 1.8, n: 8, amp: PVec3(0, 0, 0.14), amort: 0.78)
            b.oscille("tete", 0.2, 1.9, n: 8, amp: PVec3(0, 0, -0.2), amort: 0.78)
            b.oscille("aile_g", 0.1, 1.8, n: 8, centre: PVec3(0, 0, 0.7), amp: PVec3(0, 0, 0.2), amort: 0.85)
            b.oscille("aile_d", 0.1, 1.8, n: 8, centre: PVec3(0, 0, -0.7), amp: PVec3(0, 0, -0.2), amort: 0.85)
            b.oscille("queue", 0.15, 1.85, n: 8, amp: PVec3(0, 0.3, 0), amort: 0.8)
            b.flexion([(0.15, 0.12), (1.7, 0.12)], L: patteSam, prefixe: "patte")
            b.visage([(0.15, 0.008, -0.12, 0), (1.6, 0.008, -0.12, 0)])
            return
        }
        b.flexion([(0.15, 0.15), (1.7, 0.15)], L: jambeHumaine)
        b.oscille("torse", 0.1, 1.8, n: 8, amp: PVec3(0, 0, 0.16), amort: 0.78)
        b.oscille("bassin", 0.1, 1.8, n: 8, amp: PVec3(0, 0, -0.06), amort: 0.78)
        b.oscille("tete", 0.2, 1.9, n: 8, amp: PVec3(0, 0, -0.2), amort: 0.78)
        b.visage([(0.15, 0.008, -0.12, 0.008), (1.6, 0.008, -0.12, 0.008)])
        switch id {
        case .professeur:   // le Jell-O lui-même tremble fort ; les bras le tiennent
            b.oscille("jello", 0.05, 1.9, n: 10, amp: .zero, amort: 0.8, ecrasement: 0.18)
            b.oscille("cerise", 0.05, 1.9, n: 10, amp: PVec3(0, 0, 0.15), amort: 0.8)
        case .ginger:       // le bras droit levé s'agite, le gauche s'écarte
            b.oscille("bras_g_haut", 0.1, 1.8, n: 8, centre: PVec3(0, 0, 0.55), amp: PVec3(0, 0, 0.2), amort: 0.8)
            b.oscille("bras_d_haut", 0.15, 1.85, n: 8, amp: PVec3(0, 0, 0.22), amort: 0.8)
        case .maryAnn:
            b.oscille("bras_g_haut", 0.1, 1.8, n: 8, centre: PVec3(0, 0, 0.55), amp: PVec3(0, 0, 0.2), amort: 0.8)
            b.oscille("panier", 0.15, 1.85, n: 8, amp: PVec3(0, 0, 0.18), amort: 0.8)
            b.oscille("couette_g", 0.2, 1.9, n: 8, amp: PVec3(0, 0, 0.35), amort: 0.8)
            b.oscille("couette_d", 0.2, 1.9, n: 8, amp: PVec3(0, 0, -0.35), amort: 0.8)
        default:
            b.oscille("bras_g_haut", 0.1, 1.8, n: 8, centre: PVec3(0, 0, 0.55), amp: PVec3(0, 0, 0.2), amort: 0.8)
            b.oscille("bras_d_haut", 0.1, 1.8, n: 8, centre: PVec3(0, 0, -0.55), amp: PVec3(0, 0, 0.2), amort: 0.8)
        }
    }

    // ---- séisme : genoux fléchis, tremblement, bras écartés, regard inquiet
    static func seisme(_ b: inout ConstructeurClip) {
        let id = b.id
        let regard: [(Float, PVec3)] = [(0.3, PVec3(0, 0.45, 0)), (0.8, PVec3(0, -0.45, 0)), (1.3, PVec3(0, 0.35, 0)), (1.8, PVec3(0, -0.2, 0))]
        if id == .sam {
            b.flexion([(0.2, 0.28), (2.0, 0.28)], L: patteSam, prefixe: "patte")
            b.oscille("corps", 0.05, 2.2, n: 18, amp: PVec3(0.02, 0, 0), amort: 0.93, translation: true)
            b.oscille("aile_g", 0.3, 2.1, n: 10, centre: PVec3(0, 0, 0.85), amp: PVec3(0, 0, 0.12), amort: 0.95)
            b.oscille("aile_d", 0.3, 2.1, n: 10, centre: PVec3(0, 0, -0.85), amp: PVec3(0, 0, -0.12), amort: 0.95)
            b.rot("tete", regard)
            b.visage([(0.2, 0.006, -0.15, 0), (2.0, 0.006, -0.15, 0)], froncer: 0.3)
            return
        }
        if id == .danielSan {   // posture de la grue : genou gauche levé, bras en l'air
            b.rot("jambe_g_haut", [(0.35, PVec3(-1.1, 0, 0)), (1.9, PVec3(-1.1, 0, 0))])
            b.rot("jambe_g_bas", [(0.35, PVec3(1.3, 0, 0)), (1.9, PVec3(1.3, 0, 0))])
            b.rot("pied_g", [(0.35, PVec3(0.5, 0, 0)), (1.9, PVec3(0.5, 0, 0))])
            b.rot("bras_g_haut", [(0.35, PVec3(0, 0, 1.9)), (1.9, PVec3(0, 0, 1.9))])
            b.rot("bras_d_haut", [(0.35, PVec3(0, 0, -1.9)), (1.9, PVec3(0, 0, -1.9))])
            b.oscille("bassin", 0.4, 2.0, n: 10, amp: PVec3(0, 0, 0.05), amort: 0.9)   // il tient l'équilibre
        } else {
            b.flexion([(0.2, 0.30), (2.0, 0.30)], L: jambeHumaine)
            b.oscille("bassin", 0.05, 2.2, n: 20, amp: PVec3(0.03, 0, 0), amort: 0.93, translation: true)
        }
        b.rot("torse", [(0.25, PVec3(0.12, 0, 0)), (2.0, PVec3(0.12, 0, 0))])
        b.oscille("torse", 0.1, 2.1, n: 16, amp: PVec3(0, 0, 0.07), amort: 0.93)
        b.rot("tete", regard)
        b.visage([(0.2, 0.006, -0.15, 0.010), (2.0, 0.006, -0.15, 0.010)], froncer: 0.25)
        switch id {
        case .professeur:
            b.oscille("jello", 0.05, 2.2, n: 20, amp: .zero, amort: 0.9, ecrasement: 0.12)
        case .maryAnn:
            b.rot("bras_g_haut", [(0.3, PVec3(0, 0, 1.1)), (2.0, PVec3(0, 0, 1.1))])
            b.oscille("panier", 0.1, 2.2, n: 14, amp: PVec3(0.35, 0, 0), amort: 0.9)
            b.oscille("couette_g", 0.1, 2.2, n: 14, amp: PVec3(0, 0, 0.3), amort: 0.9)
            b.oscille("couette_d", 0.1, 2.2, n: 14, amp: PVec3(0, 0, -0.3), amort: 0.9)
        case .ginger:
            b.rot("bras_g_haut", [(0.3, PVec3(0, 0, 1.1)), (2.0, PVec3(0, 0, 1.1))])
            b.rot("bras_d_haut", [(0.3, PVec3(0, 0, 0.45)), (2.0, PVec3(0, 0, 0.45))])   // le bras levé s'écarte pour l'équilibre
        case .danielSan:
            break
        default:
            b.rot("bras_g_haut", [(0.3, PVec3(0, 0, 1.1)), (2.0, PVec3(0, 0, 1.1))])
            b.rot("bras_d_haut", [(0.3, PVec3(0, 0, -1.1)), (2.0, PVec3(0, 0, -1.1))])
        }
    }
}
