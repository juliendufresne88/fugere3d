import CBlocFugeur
import simd

/// Thème Mac « Porte-Crayons Jaunes » : fond ambre, accents crayon, pièces très lisibles.
enum PorteCrayonsTheme {
    static let palette = CyclePalette(
        name: "Porte-Crayons Jaunes",
        bg: rgbHex(0x3A2410),
        motif: rgbHex(0x6A4318),
        brick: rgbHex(0xE0A020),
        brickLight: rgbHex(0xFFE08A),
        mortar: rgbHex(0x3A2208),
        well: rgbHex(0x1A1006),
        frame: rgbHex(0xFFF4C4),
        text: rgbHex(0xFFF8DC),
        accent: rgbHex(0xFFE14A),
        fog: rgbHex(0x4A3014),
        panel: rgbHex(0x2A1A0A)
    )

    /// Pièces saturées, assez éloignées du fond ambre pour rester lisibles.
    static func piece(_ piece: Int) -> SIMD3<Float> {
        switch piece {
        case 1: return rgbHex(0x2EF0FF) // barre
        case 2: return rgbHex(0xFFE14A) // carré
        case 3: return rgbHex(0xE070FF) // té
        case 4: return rgbHex(0x4D8CFF) // crochet gauche
        case 5: return rgbHex(0xFF8A2A) // crochet droit
        case 6: return rgbHex(0x3DFF7A) // esse
        case 7: return rgbHex(0xFF4D6A) // zède
        case Int(BF_CELL_DEBRIS): return rgbHex(0xFF6A1A)
        case Int(BF_CELL_SCAFFOLD): return rgbHex(0xC8D0DC)
        default: return rgbHex(0xFFF4C4)
        }
    }

    static let debris = rgbHex(0xFF6A1A)
    static let scaffold = rgbHex(0xB7C2D0)
    static let spark = SIMD3<Float>(1.0, 0.86, 0.22)
    /// Accent des consignes : même jaune crayon que le reste du thème.
    static let consigne = rgbHex(0xFFE14A)
}

/// Drapeau lu par la palette et le rendu. Le choix est sauvé avec le chantier.
enum MacVisualTheme {
    nonisolated(unsafe) static var porteCrayons = false

    static func apply(_ theme: Int32) {
        porteCrayons = theme == BF_THEME_PORTE_CRAYONS
    }
}
