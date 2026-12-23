import simd

func rgbHex(_ hex: UInt32) -> SIMD3<Float> {
    SIMD3(
        Float((hex >> 16) & 0xFF) / 255,
        Float((hex >> 8) & 0xFF) / 255,
        Float(hex & 0xFF) / 255
    )
}

/// Teintes saturées originales, inspirées du genre (puits sombre, brique, accent)
/// sans reprendre une palette publiée. Un cycle = 10 niveaux.
struct CyclePalette {
    var name: String
    var bg: SIMD3<Float>
    var motif: SIMD3<Float>
    var brick: SIMD3<Float>
    var brickLight: SIMD3<Float>
    var mortar: SIMD3<Float>
    var well: SIMD3<Float>
    var frame: SIMD3<Float>
    var text: SIMD3<Float>
    var accent: SIMD3<Float>
    var fog: SIMD3<Float>
    var panel: SIMD3<Float>

    static let cycles: [CyclePalette] = [
        CyclePalette(name: "Nuit baie", bg: rgbHex(0x0E1428), motif: rgbHex(0x1C2748), brick: rgbHex(0xD86A4E), brickLight: rgbHex(0xF0B09A), mortar: rgbHex(0x2A140F), well: rgbHex(0x070A14), frame: rgbHex(0xF4E7C8), text: rgbHex(0xF6F1E2), accent: rgbHex(0x5DFFB0), fog: rgbHex(0x12182E), panel: rgbHex(0x12182C)),
        CyclePalette(name: "Marée cuivrée", bg: rgbHex(0x1A1028), motif: rgbHex(0x3A2148), brick: rgbHex(0xE8833A), brickLight: rgbHex(0xFFC49A), mortar: rgbHex(0x2C140C), well: rgbHex(0x100816), frame: rgbHex(0xF8DCC4), text: rgbHex(0xFFF4E8), accent: rgbHex(0xFFD15A), fog: rgbHex(0x241430), panel: rgbHex(0x221432)),
        CyclePalette(name: "Sous-bois", bg: rgbHex(0x07140F), motif: rgbHex(0x143528), brick: rgbHex(0x3F9A62), brickLight: rgbHex(0xA8E0B8), mortar: rgbHex(0x0C1C12), well: rgbHex(0x04100C), frame: rgbHex(0xE5F2D4), text: rgbHex(0xF3FFE8), accent: rgbHex(0xD6FF4A), fog: rgbHex(0x0C1E16), panel: rgbHex(0x0C1C14)),
        CyclePalette(name: "Lilas", bg: rgbHex(0x160E22), motif: rgbHex(0x3A2458), brick: rgbHex(0xA15CFF), brickLight: rgbHex(0xE0C2FF), mortar: rgbHex(0x1A1024), well: rgbHex(0x0C0814), frame: rgbHex(0xF3E0FF), text: rgbHex(0xF8F0FF), accent: rgbHex(0xFF6BC8), fog: rgbHex(0x1C1230), panel: rgbHex(0x1A1230)),
        CyclePalette(name: "Ambre", bg: rgbHex(0x1A100A), motif: rgbHex(0x3A2818), brick: rgbHex(0xE08A32), brickLight: rgbHex(0xFFD0A0), mortar: rgbHex(0x241408), well: rgbHex(0x100A06), frame: rgbHex(0xF6E4C4), text: rgbHex(0xFFF6E6), accent: rgbHex(0xFFE08A), fog: rgbHex(0x24180E), panel: rgbHex(0x24160E)),
        CyclePalette(name: "Fjord", bg: rgbHex(0x07141C), motif: rgbHex(0x123044), brick: rgbHex(0x3AA4C8), brickLight: rgbHex(0xB8ECFF), mortar: rgbHex(0x0A1820), well: rgbHex(0x040C12), frame: rgbHex(0xD8F4F8), text: rgbHex(0xF0FBFF), accent: rgbHex(0x7AF0FF), fog: rgbHex(0x0C1C28), panel: rgbHex(0x0C1A26)),
        CyclePalette(name: "Braise", bg: rgbHex(0x1A0A0E), motif: rgbHex(0x3A1820), brick: rgbHex(0xE23B4A), brickLight: rgbHex(0xFFB0A8), mortar: rgbHex(0x24080C), well: rgbHex(0x100408), frame: rgbHex(0xFFD8CE), text: rgbHex(0xFFF0EC), accent: rgbHex(0xFFB15A), fog: rgbHex(0x280C12), panel: rgbHex(0x240C12)),
        CyclePalette(name: "Vigne", bg: rgbHex(0x101408), motif: rgbHex(0x2A3814), brick: rgbHex(0x8AAA38), brickLight: rgbHex(0xD8F090), mortar: rgbHex(0x141A08), well: rgbHex(0x080C04), frame: rgbHex(0xEAF2C8), text: rgbHex(0xF8FFE6), accent: rgbHex(0xE6FF6A), fog: rgbHex(0x161C0C), panel: rgbHex(0x141C0C)),
        CyclePalette(name: "Ardoise", bg: rgbHex(0x0C0C14), motif: rgbHex(0x222433), brick: rgbHex(0x7A7E98), brickLight: rgbHex(0xC8CCE0), mortar: rgbHex(0x101018), well: rgbHex(0x08080E), frame: rgbHex(0xE0E4F0), text: rgbHex(0xF4F6FF), accent: rgbHex(0xF2F4FF), fog: rgbHex(0x14141E), panel: rgbHex(0x12141E)),
        CyclePalette(name: "Aurore", bg: rgbHex(0x1A0E18), motif: rgbHex(0x402038), brick: rgbHex(0xFF5F9A), brickLight: rgbHex(0xFFC0DC), mortar: rgbHex(0x240814), well: rgbHex(0x100810), frame: rgbHex(0xFFE0F0), text: rgbHex(0xFFF0F8), accent: rgbHex(0x7AF0FF), fog: rgbHex(0x281420), panel: rgbHex(0x24101C)),
    ]

    static func forLevel(_ level: Int) -> CyclePalette {
        if MacVisualTheme.porteCrayons { return PorteCrayonsTheme.palette }
        let lv = max(level, 0)
        return cycles[(lv / 10) % cycles.count]
    }
}

/// Couleurs d'identité des 7 pièces. Décalées des primaires habituels du genre.
enum PieceTint {
    static let hex: [UInt32] = [
        0x000000,
        0x2EE6D6, // barre
        0xF0C43A, // carré
        0xC45CFF, // té
        0x3D7DFF, // crochet gauche
        0xFF7A3C, // crochet droit
        0x3DDC6E, // esse
        0xFF4D6A, // zède
    ]

    static func color(_ piece: Int) -> SIMD3<Float> {
        let i = piece >= 0 && piece < hex.count ? piece : 0
        return rgbHex(hex[i])
    }

    /// Mélange léger avec l'accent du cycle pour que le puits change tous les 10 niveaux
    /// sans perdre la lecture des pièces.
    static func graded(_ pieceRGB: SIMD3<Float>, _ pal: CyclePalette) -> SIMD3<Float> {
        simd_clamp(pieceRGB * 0.84 + pal.accent * 0.16, SIMD3(repeating: 0), SIMD3(repeating: 1.15))
    }
}
