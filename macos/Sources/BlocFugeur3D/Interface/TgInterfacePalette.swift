import CoreGraphics

/// Couleurs de l'île — mêmes teintes que `GilliganView.pieceColors`
/// (lagon, banane, hibiscus, mer profonde, mangue, lime, corail, Jell-O).
public enum TgIslandColor {
    public static let lagoon: (CGFloat, CGFloat, CGFloat) = (0.10, 0.80, 0.95)
    public static let banana: (CGFloat, CGFloat, CGFloat) = (1.00, 0.85, 0.15)
    public static let hibiscus: (CGFloat, CGFloat, CGFloat) = (0.85, 0.30, 0.85)
    public static let deepSea: (CGFloat, CGFloat, CGFloat) = (0.20, 0.45, 0.95)
    public static let mango: (CGFloat, CGFloat, CGFloat) = (1.00, 0.55, 0.15)
    public static let lime: (CGFloat, CGFloat, CGFloat) = (0.45, 0.85, 0.20)
    public static let coral: (CGFloat, CGFloat, CGFloat) = (1.00, 0.35, 0.35)
    public static let jello: (CGFloat, CGFloat, CGFloat) = (0.30, 0.95, 0.35)

    /// Index 0 = vide, 1…7 = pièces, 8 = Jell-O. Identique à `GilliganView.pieceColors`.
    public static let pieceColors: [(CGFloat, CGFloat, CGFloat)] = [
        (0, 0, 0),
        lagoon,
        banana,
        hibiscus,
        deepSea,
        mango,
        lime,
        coral,
        jello,
    ]

    /// Palette Okabe-Ito (sRGB), sûre pour le daltonisme. 1…7 = pièces NES, 8 = Jell-O
    /// (menthe distincte du vert bleuâtre de l'Esse et du bleu ciel de la Barre ; extension
    /// de la série pour la 8ᵉ teinte, pas un 8ᵉ ton officiel Okabe-Ito).
    public static let pieceColorsDalton: [(CGFloat, CGFloat, CGFloat)] = [
        (0, 0, 0),
        (0.337, 0.706, 0.914),  // Barre : bleu ciel
        (0.941, 0.894, 0.259),  // Carré : jaune
        (0.800, 0.475, 0.655),  // Té : pourpre
        (0.000, 0.447, 0.698),  // Crochet gauche : bleu
        (0.902, 0.624, 0.000),  // Crochet droit : orange
        (0.000, 0.620, 0.451),  // Esse : vert bleuâtre
        (0.835, 0.369, 0.000),  // Zède : vermillon
        (0.400, 0.850, 0.720),  // Jell-O : menthe (contraste I / S)
    ]

    public static func piece(_ id: Int, daltonien: Bool = false) -> (CGFloat, CGFloat, CGFloat) {
        let i = max(0, min(8, id))
        return (daltonien ? pieceColorsDalton : pieceColors)[i]
    }

    public static var jelloDalton: (CGFloat, CGFloat, CGFloat) { pieceColorsDalton[8] }

    public static let names = ["", "Barre", "Carré", "Té", "Crochet gauche", "Crochet droit", "Esse", "Zède", "Jell-O"]

    public static func name(_ id: Int) -> String {
        let i = max(0, min(8, id))
        return names[i]
    }

    /* Décor de l'île */
    public static let skyTop: (CGFloat, CGFloat, CGFloat) = (0.12, 0.18, 0.38)
    public static let skyHorizon: (CGFloat, CGFloat, CGFloat) = (0.95, 0.55, 0.32)
    public static let seaDeep: (CGFloat, CGFloat, CGFloat) = (0.04, 0.22, 0.32)
    public static let seaShallow: (CGFloat, CGFloat, CGFloat) = (0.12, 0.48, 0.55)
    public static let sand: (CGFloat, CGFloat, CGFloat) = (0.86, 0.72, 0.45)
    public static let bamboo: (CGFloat, CGFloat, CGFloat) = (0.55, 0.42, 0.18)
    public static let bambooDark: (CGFloat, CGFloat, CGFloat) = (0.35, 0.25, 0.08)
    public static let well: (CGFloat, CGFloat, CGFloat) = (0.02, 0.12, 0.20)
    public static let panel: (CGFloat, CGFloat, CGFloat) = (0.05, 0.20, 0.30)
    public static let gold: (CGFloat, CGFloat, CGFloat) = (1.00, 0.80, 0.20)
    public static let cyan: (CGFloat, CGFloat, CGFloat) = (0.30, 1.00, 0.85)
    public static let text: (CGFloat, CGFloat, CGFloat) = (1, 1, 1)
    public static let muted: (CGFloat, CGFloat, CGFloat) = (0.80, 0.80, 0.80)
    public static let veil: (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0.55)
    public static let wreck: (CGFloat, CGFloat, CGFloat) = (1.00, 0.50, 0.30)
}

public enum TgScoreRules {
    public static let cap = 999_999
    public static let tableMax = 10
    public static let lineBase = [0, 40, 100, 300, 1200]

    public static func points(lines: Int, level: Int) -> Int {
        guard lines >= 0, lines <= 4, level >= 0 else { return 0 }
        return lineBase[lines] * (level + 1)
    }

    public static func format(_ score: Int) -> String {
        String(format: "%06d", max(0, min(cap, score)))
    }
}

/// Tables de rotation NES (y vers le bas dans la table, comme `kShapes` dans gilligan.c).
public enum TgPieceShape {
    /* 1 Barre, 2 Carré, 3 Té, 4 J, 5 L, 6 S, 7 Z — 4 rotations × 4 cellules (x,y) */
    public static let shapes: [[[(Int, Int)]]] = [
        [],
        [[(-2, 0), (-1, 0), (0, 0), (1, 0)], [(0, -2), (0, -1), (0, 0), (0, 1)], [(-2, 0), (-1, 0), (0, 0), (1, 0)], [(0, -2), (0, -1), (0, 0), (0, 1)]],
        [[(-1, 0), (0, 0), (-1, 1), (0, 1)], [(-1, 0), (0, 0), (-1, 1), (0, 1)], [(-1, 0), (0, 0), (-1, 1), (0, 1)], [(-1, 0), (0, 0), (-1, 1), (0, 1)]],
        [[(-1, 0), (0, 0), (1, 0), (0, 1)], [(0, -1), (-1, 0), (0, 0), (0, 1)], [(-1, 0), (0, 0), (1, 0), (0, -1)], [(0, -1), (0, 0), (1, 0), (0, 1)]],
        [[(-1, 0), (0, 0), (1, 0), (1, 1)], [(0, -1), (0, 0), (-1, 1), (0, 1)], [(-1, -1), (-1, 0), (0, 0), (1, 0)], [(0, -1), (1, -1), (0, 0), (0, 1)]],
        [[(-1, 0), (0, 0), (1, 0), (-1, 1)], [(-1, -1), (0, -1), (0, 0), (0, 1)], [(1, -1), (-1, 0), (0, 0), (1, 0)], [(0, -1), (0, 0), (0, 1), (1, 1)]],
        [[(0, 0), (1, 0), (-1, 1), (0, 1)], [(0, -1), (0, 0), (1, 0), (1, 1)], [(0, 0), (1, 0), (-1, 1), (0, 1)], [(0, -1), (0, 0), (1, 0), (1, 1)]],
        [[(-1, 0), (0, 0), (0, 1), (1, 1)], [(1, -1), (0, 0), (1, 0), (0, 1)], [(-1, 0), (0, 0), (0, 1), (1, 1)], [(1, -1), (0, 0), (1, 0), (0, 1)]],
    ]

    /// Même convention que `tg_piece_cells` : y du plateau vers le haut (`py - tableY`).
    public static func cells(piece: Int, rot: Int, px: Int = 0, py: Int = 0) -> [(Int, Int)] {
        guard piece >= 1, piece <= 7 else { return [] }
        let r = rot & 3
        return shapes[piece][r].map { (px + $0.0, py - $0.1) }
    }
}
