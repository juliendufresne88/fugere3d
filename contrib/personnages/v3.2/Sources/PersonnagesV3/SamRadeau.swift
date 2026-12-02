// SamRadeau.swift — Sam le toucan : sa peau élastique s'étire en radeau plat qui porte les 5 autres,
// puis se « dés-étire » en toucan debout. Déformation CONTINUE des sommets, MÊME topologie :
//   pos(p) = repos + (cible − repos) ⊙ (e_h, e_v, e_h)
//   e_h(p) = smootherstep(p) + 0,12·sin(πp)·sin(3πp)   (étirement horizontal élastique, petit dépassement)
//   e_v(p) = smoothstep(p)                               (aplatissement vertical)
//   normale(p) = normalise(lerp(n_repos, n_cible, e_v))
// p = 0 : toucan debout (maillage de repos) ; p = 1 : radeau (cible du fichier, pièce « corps » = plateau).
// Les ancres des passagers sont (triangle, barycentriques) sur le dessus du plateau : elles suivent
// la surface pour TOUTE valeur de p.

import Foundation

public struct SamAncre: Sendable {
    public var nom: String
    public var passager: PersoID
    public var position: PVec3        // repère modèle de Sam
    public var normale: PVec3
    /// Repère local : Y = normale, Z ≈ avant (+Z) projeté dans le plan, origine = position.
    public var repere: PMat4
}

public struct SamPassager: Sendable {
    public var id: PersoID
    /// Matrice modèle du passager dans le repère de Sam (à multiplier par la matrice monde de Sam).
    public var matrice: PMat4
    /// 0 = absent (à ne pas dessiner), 1 = posé sur le radeau.
    public var presence: Float
}

public struct SamRadeau: Sendable {
    public let modele: TGModele
    /// Phases du cycle 0…1 : montée 0→montee (p 0→1), palier, descente (1−montee)→1 (p 1→0).
    public var montee: Float = 0.3
    /// Échelle des passagers (radeau ≈ 3,9 × 3,0 unités, personnages ≈ 1,7 de haut).
    public var echellePassagers: Float = 0.8

    public init(modele: TGModele) throws {
        guard let c = modele.cible, c.count == modele.nombreSommets * TGModele.flottantsParCible else {
            throw TGErreur.incoherent("Sam : cible de morph absente")
        }
        guard modele.ancres.count == 5 else { throw TGErreur.incoherent("Sam : 5 ancres attendues, \(modele.ancres.count) trouvées") }
        self.modele = modele
    }

    // MARK: courbes
    @inlinable public static func eH(_ p: Float) -> Float {
        let x = pClamp01(p); return PersoEase.smootherstep.apply(x) + 0.12 * sin(Float.pi * x) * sin(3 * Float.pi * x)
    }
    @inlinable public static func eV(_ p: Float) -> Float { PersoEase.smoothstep.apply(p) }

    /// Progression p 0→1→0 sur un cycle `c` (modulo 1).
    public func progression(cycle c0: Float) -> Float {
        let c = c0 - floor(c0)
        if c < montee { return c / montee }
        if c > 1 - montee { return (1 - c) / montee }
        return 1
    }

    // MARK: déformation
    /// Sommets entrelacés (8 flottants) à la progression p. UV inchangées.
    public func sommets(progression p: Float) -> [Float] {
        var out = modele.sommets; deformer(progression: p, dans: &out); return out
    }

    /// Variante sans allocation : `sortie` doit avoir la taille de `modele.sommets` (UV déjà en place).
    public func deformer(progression p: Float, dans sortie: inout [Float]) {
        precondition(sortie.count == modele.sommets.count)
        if p <= 0 { sortie = modele.sommets; return }               // exactement le toucan de repos
        let h = SamRadeau.eH(p), v = SamRadeau.eV(p)                 // p ≥ 1 : e_h = e_v = 1 → exactement la cible
        let src = modele.sommets, tg = modele.cible!
        let n = modele.nombreSommets
        sortie.withUnsafeMutableBufferPointer { o in
            src.withUnsafeBufferPointer { s in
                tg.withUnsafeBufferPointer { t in
                    for i in 0..<n {
                        let b = i * 8, c = i * 6
                        o[b] = s[b] + (t[c] - s[b]) * h
                        o[b + 1] = s[b + 1] + (t[c + 1] - s[b + 1]) * v
                        o[b + 2] = s[b + 2] + (t[c + 2] - s[b + 2]) * h
                        var nx = s[b + 3] + (t[c + 3] - s[b + 3]) * v
                        var ny = s[b + 4] + (t[c + 4] - s[b + 4]) * v
                        var nz = s[b + 5] + (t[c + 5] - s[b + 5]) * v
                        let l = (nx * nx + ny * ny + nz * nz).squareRoot()
                        if l > 1e-6 { nx /= l; ny /= l; nz /= l } else { nx = t[c + 3]; ny = t[c + 4]; nz = t[c + 5] }
                        o[b + 3] = nx; o[b + 4] = ny; o[b + 5] = nz
                        o[b + 6] = s[b + 6]; o[b + 7] = s[b + 7]
                    }
                }
            }
        }
    }

    // MARK: ancres
    public static func passager(pourAncre nom: String) -> PersoID? {
        switch nom {
        case "capitaine": return .capitaine
        case "professeur": return .professeur
        case "ginger": return .ginger
        case "maryAnn": return .maryAnn
        case "danielSan": return .danielSan
        default: return nil
        }
    }

    /// Ancres évaluées sur des sommets déjà déformés (évite de recalculer la déformation).
    public func ancres(sommets v: [Float]) -> [SamAncre] {
        modele.ancres.map { a in
            let i0 = Int(modele.indices[a.triangle * 3]), i1 = Int(modele.indices[a.triangle * 3 + 1]), i2 = Int(modele.indices[a.triangle * 3 + 2])
            func P(_ i: Int) -> PVec3 { PVec3(v[i * 8], v[i * 8 + 1], v[i * 8 + 2]) }
            func N(_ i: Int) -> PVec3 { PVec3(v[i * 8 + 3], v[i * 8 + 4], v[i * 8 + 5]) }
            let p0 = P(i0), p1 = P(i1), p2 = P(i2)
            let pos = p0 * a.bary.x + p1 * a.bary.y + p2 * a.bary.z
            var n = pNormalize(pCross(p1 - p0, p2 - p0))
            let nv = N(i0) * a.bary.x + N(i1) * a.bary.y + N(i2) * a.bary.z
            if pDot(n, nv) < 0 { n = -n }
            var z = PVec3(0, 0, 1) - n * n.z
            if pLength(z) < 1e-4 { z = PVec3(0, -1, 0) - n * -n.y }
            z = pNormalize(z); let x = pCross(n, z)
            let R = PMat4(PVec4(x.x, x.y, x.z, 0), PVec4(n.x, n.y, n.z, 0), PVec4(z.x, z.y, z.z, 0), PVec4(pos.x, pos.y, pos.z, 1))
            return SamAncre(nom: a.nom, passager: SamRadeau.passager(pourAncre: a.nom) ?? .capitaine, position: pos, normale: n, repere: R)
        }
    }

    public func ancres(progression p: Float) -> [SamAncre] { ancres(sommets: sommets(progression: p)) }

    // MARK: passagers
    /// Présence des passagers sur un cycle : ils « tombent » sur le radeau pendant la fin de la montée,
    /// restent pendant le palier et repartent au début de la descente (0 hors de [0,25 ; 0,75]).
    public func presence(cycle c0: Float) -> Float {
        let c = c0 - floor(c0)
        let a0 = montee * 0.83, a1 = montee * 1.25, d0 = 1 - montee * 1.25, d1 = 1 - montee * 0.83
        if c <= a0 || c >= d1 { return 0 }
        if c < a1 { return PersoEase.smoothstep.apply((c - a0) / (a1 - a0)) }
        if c > d0 { return PersoEase.smoothstep.apply((d1 - c) / (d1 - d0)) }
        return 1
    }

    /// Passagers posés aux ancres ; ils descendent de 0,9 unité au-dessus du plateau quand presence → 1.
    public func passagers(cycle c: Float, sommets v: [Float]) -> [SamPassager] {
        let pr = presence(cycle: c)
        return ancres(sommets: v).map { a in
            let chute = (1 - pr) * 0.9
            let M = a.repere * PMat4.translation(PVec3(0, chute, 0)) * PMat4.scale(PVec3(repeating: echellePassagers * (0.6 + 0.4 * pr)))
            return SamPassager(id: a.passager, matrice: M, presence: pr)
        }
    }

    /// État complet à un instant : progression, sommets déformés, matrices de pièces de Sam, passagers.
    public struct Etat: Sendable {
        public var progression: Float
        public var sommets: [Float]
        public var matricesSam: [PMat4]
        public var passagers: [SamPassager]
    }

    /// `cycle` 0…1 (boucle) ; `temps` pilote l'idle de Sam, atténué par (1 − p) pour que le radeau reste plat.
    public func etat(cycle c: Float, temps t: Float) -> Etat {
        let p = progression(cycle: c)
        let v = sommets(progression: p)
        let mats = PersoAnimation.matrices(modele, .sam, temps: t, poids: 1 - p)
        return Etat(progression: p, sommets: v, matricesSam: mats, passagers: passagers(cycle: c, sommets: v))
    }
}
