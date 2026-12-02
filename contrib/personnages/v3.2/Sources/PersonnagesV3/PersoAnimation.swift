// PersoAnimation.swift — identités, pose articulée par pièces, animation de repos (« idle », boucle de 12 s)
// et réactions à clés (v3.2 : Tetris, Jell-O, séisme).
// Chaque pièce rigide tourne autour de son pivot, dans le repère de sa pièce parente :
//   M_pièce = M_parent · T(pivot) · R(euler XYZ) · Extra · T(−pivot)
// Les matrices obtenues sont en repère MODÈLE ; le monde s'applique ensuite (M_monde · M_pièce).

import Foundation

public enum PersoID: String, CaseIterable, Sendable {
    case capitaine = "capitaineMasterBaitLaVerge"
    case professeur = "professeurDufrane"
    case ginger
    case maryAnn
    case danielSan
    case sam = "samLeToucan"

    public var nomAffiche: String {
        switch self {
        case .capitaine: return "Capitaine Master-Bait LaVerge"
        case .professeur: return "Professeur Dufrane"
        case .ginger: return "Ginger"
        case .maryAnn: return "Mary Ann"
        case .danielSan: return "Daniel San"
        case .sam: return "Sam le toucan"
        }
    }
    /// Nom de base des fichiers : `<fichier>_lod{0,1,2}.tgm`, `<fichier>_atlas.png`, `<fichier>.obj`.
    public var fichier: String { rawValue }
    /// Les 5 passagers du radeau, dans l'ordre des ancres.
    public static let passagers: [PersoID] = [.capitaine, .professeur, .ginger, .maryAnn, .danielSan]
}

/// Transformation locale d'une pièce pour une pose.
public struct PersoArticulation: Sendable {
    public var rotation: PVec3 = .zero      // euler XYZ (radians)
    public var translation: PVec3 = .zero
    public var extra: PMat4 = .identity     // cisaillement / écrasement (Jell-O)
    public init(rotation: PVec3 = .zero, translation: PVec3 = .zero, extra: PMat4 = .identity) {
        self.rotation = rotation; self.translation = translation; self.extra = extra
    }
}

public enum PersoPose {
    /// Matrices modèle de toutes les pièces à partir d'articulations nommées (pièces absentes = repos).
    public static func matrices(_ m: TGModele, _ art: [String: PersoArticulation]) -> [PMat4] {
        var out = [PMat4](repeating: .identity, count: m.pieces.count)
        for (i, p) in m.pieces.enumerated() {
            var local = PMat4.identity
            if let a = art[p.nom] {
                local = PMat4.translation(a.translation + p.pivot) * PMat4.rotationEuler(a.rotation) * a.extra * PMat4.translation(-p.pivot)
            }
            out[i] = p.parent >= 0 && p.parent < i ? out[p.parent] * local : local
        }
        return out
    }

    /// Applique les matrices de pièces aux sommets entrelacés (export OBJ, tests, rendu CPU).
    public static func appliquer(_ m: TGModele, _ mats: [PMat4], sommets src: [Float]? = nil) -> [Float] {
        var v = src ?? m.sommets
        for (pi, p) in m.pieces.enumerated() {
            let M = mats[pi]; if M == .identity { continue }
            let (n0, n1, n2) = M.normalMatrix3
            for s in p.sommetDebut..<(p.sommetDebut + p.sommetNombre) {
                let b = s * 8
                let q = M.transformPoint(PVec3(v[b], v[b + 1], v[b + 2]))
                let n = pNormalize(n0 * v[b + 3] + n1 * v[b + 4] + n2 * v[b + 5])
                v[b] = q.x; v[b + 1] = q.y; v[b + 2] = q.z; v[b + 3] = n.x; v[b + 4] = n.y; v[b + 5] = n.z
            }
        }
        return v
    }
}

public enum PersoAnimation {
    /// v3.2 : l'idle boucle exactement toutes les `periodeRepos` secondes (toutes les fréquences sont des harmoniques de 1/12 Hz).
    public static let periodeRepos: Float = 12

    /// Instants (s, dans la boucle de 12 s) des clignements ; décalés par personnage pour ne pas cligner tous ensemble.
    public static let clignements: [Float] = [2.6, 6.9, 7.3, 10.8]
    static let dureeClignement: Float = 0.18

    /// Fermeture des paupières 0…1 à l'instant `t` (boucle de 12 s).
    public static func fermeturePaupieres(_ id: PersoID, temps t: Float) -> Float {
        let P = periodeRepos, dec = Float(PersoID.allCases.firstIndex(of: id) ?? 0) * 1.37
        var f: Float = 0
        for c in clignements {
            var d = (t - c - dec).truncatingRemainder(dividingBy: P); if d < 0 { d += P }
            if d > P / 2 { d -= P }
            let x = d / (dureeClignement / 2)
            if abs(x) < 1 { f = max(f, 0.5 * (1 + cos(Float.pi * x))) }
        }
        return f
    }

    /// Articulations de repos animées à l'instant `t` (secondes). `poids` 0…1 atténue tout (0 = pose neutre).
    public static func repos(_ id: PersoID, temps t0: Float, poids w: Float = 1) -> [String: PersoArticulation] {
        let tau = 2 * Float.pi, P = periodeRepos
        var t = t0.truncatingRemainder(dividingBy: P); if t < 0 { t += P }
        // s(n, phase) : sinusoïde de n cycles par boucle de 12 s
        func s(_ n: Float, _ phase: Float = 0) -> Float { sin(tau * (n * t / P + phase)) }
        var a: [String: PersoArticulation] = [:]
        func rot(_ nom: String, _ r: PVec3) { a[nom, default: PersoArticulation()].rotation += r * w }
        func tr(_ nom: String, _ v: PVec3) { a[nom, default: PersoArticulation()].translation += v * w }
        if id != .sam {
            let souffle = s(3)
            tr("bassin", PVec3(0, 0.008 * souffle, 0))
            rot("torse", PVec3(0.025 * souffle, 0.04 * s(2), 0))
            rot("tete", PVec3(0.04 * s(2, 0.2), 0.18 * s(1), 0.04 * s(2, 0.6)))
            rot("bras_g_haut", PVec3(0.05 * s(3, 0.1), 0, 0.03 * souffle))
            rot("bras_d_haut", PVec3(0.05 * s(3, 0.6), 0, -0.03 * souffle))
            // v3.2 : visage vivant — sourcils et lèvre inférieure bougent un peu
            tr("sourcil_g", PVec3(0, 0.0025 * s(4, 0.3), 0)); tr("sourcil_d", PVec3(0, 0.0025 * s(4, 0.35), 0))
            tr("levre_inf", PVec3(0, -0.0015 * (1 + s(2, 0.1)), 0))
        }
        // v3.2 : clignements (rotation X des paupières autour du centre de l'œil)
        let cl = 0.95 * fermeturePaupieres(id, temps: t)
        rot("paupiere_g", PVec3(cl, 0, 0)); rot("paupiere_d", PVec3(cl, 0, 0))
        switch id {
        case .capitaine:
            // v3 : plus de canne à pêche ; les deux mains reposent sur la bedaine, la casquette suit la tête.
            rot("bras_d_bas", PVec3(0.04 * s(5), 0, 0))
            rot("bras_g_bas", PVec3(0.04 * s(5, 0.5), 0, 0))
        case .professeur:
            // Jell-O : cisaillement + écrasement autour du pivot (v3 : base posée directement dans les mains, plus d'assiette).
            let k = 0.10 * s(13) * w, sq = 0.06 * s(27, 0.25) * w
            let shear = PMat4(PVec4(1 - sq * 0.5, 0, 0, 0), PVec4(k, 1 + sq, k * 0.6, 0), PVec4(0, 0, 1 - sq * 0.5, 0), PVec4(0, 0, 0, 1))
            a["jello", default: PersoArticulation()].extra = shear
            rot("cerise", PVec3(0, 0, 0.05 * s(13, 0.1)))
            rot("tete", PVec3(0.06 * s(7), 0, 0))           // il couve son dessert du regard
        case .ginger:
            rot("bras_d_haut", PVec3(0, 0, 0.06 * s(5)))     // salue (v3 : plus de chapeau)
            rot("tete", PVec3(0, 0, 0.06 * s(3)))
            rot("bassin", PVec3(0, 0.08 * s(3), 0))
        case .maryAnn:
            rot("bras_d_bas", PVec3(0.10 * s(6), 0, 0))
            rot("panier", PVec3(0.12 * s(6, 0.12), 0, 0.05 * s(3)))
            rot("couette_g", PVec3(0, 0, 0.04 * s(3, 0.2))); rot("couette_d", PVec3(0, 0, -0.04 * s(3, 0.25)))
        case .danielSan:
            // v3.1 : plus de ballon ; garde, petit balancement des bras et de la tête
            rot("bras_g_bas", PVec3(-0.08 * s(8), 0, 0))
            rot("bras_d_bas", PVec3(-0.08 * s(8, 0.5), 0, 0))
            rot("tete", PVec3(0, 0.05 * s(4), 0))
        case .sam:
            rot("corps", PVec3(0.03 * s(4), 0, 0.03 * s(2)))
            rot("tete", PVec3(0.08 * s(8), 0.15 * s(2), 0))
            rot("aile_g", PVec3(0, 0, 0.12 * s(11)))
            rot("aile_d", PVec3(0, 0, -0.12 * s(11)))
            rot("queue", PVec3(0.05 * s(9), 0.12 * s(5), 0))
            rot("sourcil_g", PVec3(0, 0, 0.05 * s(4))); rot("sourcil_d", PVec3(0, 0, -0.05 * s(4)))
            // v3 : la bouée est remplacée par le chandail rouge (pièce « chandail », suit le corps) ; le bob suit la tête.
        }
        return a
    }

    /// Matrices modèle des pièces pour l'animation de repos.
    public static func matrices(_ m: TGModele, _ id: PersoID, temps t: Float, poids w: Float = 1) -> [PMat4] {
        PersoPose.matrices(m, repos(id, temps: t, poids: w))
    }

    // ------------------------------------------------------------------ v3.2 : réactions
    /// Repos + réaction en cours (`depuis` = secondes écoulées depuis le déclenchement ; hors de [0, durée] : repos seul).
    public static func articulations(_ id: PersoID, temps t: Float, reaction r: PersoReaction?, depuis tr: Float, poids w: Float = 1) -> [String: PersoArticulation] {
        var a = repos(id, temps: t, poids: w)
        guard let r, tr > 0, tr < r.duree else { return a }
        for (nom, b) in clip(id, r).articulations(temps: tr, poids: w) {
            var x = a[nom] ?? PersoArticulation()
            x.rotation += b.rotation; x.translation += b.translation; x.extra = x.extra * b.extra
            a[nom] = x
        }
        return a
    }

    /// Matrices modèle : repos + réaction. Après `r.duree` secondes, le personnage est revenu exactement au repos.
    public static func matrices(_ m: TGModele, _ id: PersoID, temps t: Float, reaction r: PersoReaction?, depuis tr: Float, poids w: Float = 1) -> [PMat4] {
        PersoPose.matrices(m, articulations(id, temps: t, reaction: r, depuis: tr, poids: w))
    }

    /// L'idle décrit par des clés (une toutes les 0,25 s sur la boucle de 12 s ; rotations et translations seulement —
    /// le cisaillement du Jell-O reste procédural). Sert aux outils et aux tests ; `repos` reste la référence.
    public static func clipRepos(_ id: PersoID, pas: Float = 0.25) -> PersoClip {
        let n = Int((periodeRepos / pas).rounded())
        var pistes: [String: [PersoCle]] = [:]
        for k in 0...n {
            let t = Float(k) * pas
            for (nom, a) in repos(id, temps: k == n ? 0 : t) {
                pistes[nom, default: []].append(PersoCle(t: t, rotation: a.rotation, translation: a.translation))
            }
        }
        return PersoClip(nom: "idle", id: id, duree: periodeRepos, boucle: true,
                         pistes: pistes.keys.sorted().map { PersoPiste(piece: $0, cles: pistes[$0]!) })
    }

    /// Clip à clés d'une réaction (construit à la demande, déterministe).
    public static func clip(_ id: PersoID, _ r: PersoReaction) -> PersoClip { PersoReactions.construire(id, r) }
}
