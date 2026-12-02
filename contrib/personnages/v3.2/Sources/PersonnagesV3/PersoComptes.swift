// PersoComptes.swift — GÉNÉRÉ par Tools/generateur (ne pas éditer) : comptes de triangles « avant / après » la demande ×8 (v3.2).
// avant = plan initial (q = 1, densité 1) ; haut/moyen/bas = fichiers livrés dans Resources/personnages.

public struct PersoComptes: Sendable {
    public let avant: Int, haut: Int, moyen: Int, bas: Int
    public var facteurHaut: Double { Double(haut) / Double(avant) }

    public static let personnages: [String: PersoComptes] = [
        "capitaineMasterBaitLaVerge": PersoComptes(avant: 21444, haut: 191634, moyen: 11168, bas: 7156),
        "professeurDufrane": PersoComptes(avant: 21740, haut: 197944, moyen: 11896, bas: 8008),
        "ginger": PersoComptes(avant: 23280, haut: 242172, moyen: 12132, bas: 7462),
        "maryAnn": PersoComptes(avant: 23784, haut: 219912, moyen: 12928, bas: 8288),
        "danielSan": PersoComptes(avant: 22372, haut: 209232, moyen: 11976, bas: 7892),
        "samLeToucan": PersoComptes(avant: 21160, haut: 188216, moyen: 11366, bas: 8698),
    ]

    /// Scène de plage optionnelle : décor de base (q = 1) et version haute densité.
    public static let plageBase = 87216
    public static let plageHaute = 791160
}
