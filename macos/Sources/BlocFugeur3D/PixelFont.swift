import simd

/// Police pixel originale « Fugère » : 5×7, empattement coupé, pas une grille du genre.
/// Les accents se posent au-dessus (ou la cédille en dessous) : aucun glyphe emprunté.
enum PixelFont {
    static let cols = 5
    static let rows = 7
    static let advance = 6
    static let lineRows = 12

    struct UV {
        var u0: Float
        var v0: Float
        var u1: Float
        var v1: Float
    }

    final class Atlas {
        let width: Int
        let height: Int
        let pixels: [UInt8]
        let uv: [String: UV]
        init(width: Int, height: Int, pixels: [UInt8], uv: [String: UV]) {
            self.width = width
            self.height = height
            self.pixels = pixels
            self.uv = uv
        }
    }

    private static let raw = """
    A
    01110
    10001
    10001
    11111
    10001
    10001
    10001
    B
    11110
    10001
    10001
    11110
    10001
    10001
    11110
    C
    01111
    10000
    10000
    10000
    10000
    10000
    01111
    D
    11110
    10001
    10001
    10001
    10001
    10001
    11110
    E
    11111
    10000
    10000
    11110
    10000
    10000
    11111
    F
    11111
    10000
    10000
    11110
    10000
    10000
    10000
    G
    01110
    10001
    10000
    10111
    10001
    10001
    01111
    H
    10001
    10001
    10001
    11111
    10001
    10001
    10001
    I
    11111
    00100
    00100
    00100
    00100
    00100
    11111
    J
    00111
    00010
    00010
    00010
    10010
    10010
    01100
    K
    10001
    10010
    10100
    11000
    10100
    10010
    10001
    L
    10000
    10000
    10000
    10000
    10000
    10000
    11111
    M
    10001
    11011
    10101
    10101
    10001
    10001
    10001
    N
    10001
    11001
    10101
    10011
    10001
    10001
    10001
    O
    01110
    10001
    10001
    10001
    10001
    10001
    01110
    P
    11110
    10001
    10001
    11110
    10000
    10000
    10000
    Q
    01110
    10001
    10001
    10001
    10101
    10010
    01101
    R
    11110
    10001
    10001
    11110
    10100
    10010
    10001
    S
    01111
    10000
    10000
    01110
    00001
    00001
    11110
    T
    11111
    00100
    00100
    00100
    00100
    00100
    00100
    U
    10001
    10001
    10001
    10001
    10001
    10001
    01110
    V
    10001
    10001
    10001
    10001
    10001
    01010
    00100
    W
    10001
    10001
    10001
    10101
    10101
    10101
    01010
    X
    10001
    10001
    01010
    00100
    01010
    10001
    10001
    Y
    10001
    10001
    01010
    00100
    00100
    00100
    00100
    Z
    11111
    00001
    00010
    00100
    01000
    10000
    11111
    a
    00000
    00000
    01110
    00001
    01111
    10001
    01111
    b
    10000
    10000
    11110
    10001
    10001
    10001
    11110
    c
    00000
    00000
    01111
    10000
    10000
    10000
    01111
    d
    00001
    00001
    01111
    10001
    10001
    10001
    01111
    e
    00000
    00000
    01110
    10001
    11111
    10000
    01110
    f
    00110
    01001
    01000
    11100
    01000
    01000
    01000
    g
    00000
    01111
    10001
    10001
    01111
    00001
    01110
    h
    10000
    10000
    11110
    10001
    10001
    10001
    10001
    i
    00100
    00000
    01100
    00100
    00100
    00100
    01110
    j
    00010
    00000
    00110
    00010
    00010
    10010
    01100
    k
    10000
    10000
    10010
    10100
    11000
    10100
    10010
    l
    01100
    00100
    00100
    00100
    00100
    00100
    01110
    m
    00000
    00000
    11010
    10101
    10101
    10001
    10001
    n
    00000
    00000
    11110
    10001
    10001
    10001
    10001
    o
    00000
    00000
    01110
    10001
    10001
    10001
    01110
    p
    00000
    11110
    10001
    10001
    11110
    10000
    10000
    q
    00000
    01111
    10001
    10001
    01111
    00001
    00001
    r
    00000
    00000
    10110
    11000
    10000
    10000
    10000
    s
    00000
    00000
    01111
    10000
    01110
    00001
    11110
    t
    00100
    00100
    11111
    00100
    00100
    00101
    00010
    u
    00000
    00000
    10001
    10001
    10001
    10011
    01101
    v
    00000
    00000
    10001
    10001
    10001
    01010
    00100
    w
    00000
    00000
    10001
    10001
    10101
    10101
    01010
    x
    00000
    00000
    10001
    01010
    00100
    01010
    10001
    y
    00000
    10001
    10001
    01111
    00001
    00001
    01110
    z
    00000
    00000
    11111
    00010
    00100
    01000
    11111
    0
    01110
    10001
    10011
    10101
    11001
    10001
    01110
    1
    00100
    01100
    00100
    00100
    00100
    00100
    01110
    2
    01110
    10001
    00001
    00110
    01000
    10000
    11111
    3
    11110
    00001
    00001
    01110
    00001
    00001
    11110
    4
    00010
    00110
    01010
    10010
    11111
    00010
    00010
    5
    11111
    10000
    11110
    00001
    00001
    10001
    01110
    6
    00110
    01000
    10000
    11110
    10001
    10001
    01110
    7
    11111
    00001
    00010
    00100
    01000
    01000
    01000
    8
    01110
    10001
    10001
    01110
    10001
    10001
    01110
    9
    01110
    10001
    10001
    01111
    00001
    00010
    01100
    .
    00000
    00000
    00000
    00000
    00000
    01100
    01100
    ,
    00000
    00000
    00000
    00000
    00110
    00010
    00100
    !
    00100
    00100
    00100
    00100
    00100
    00000
    00100
    ?
    01110
    10001
    00001
    00010
    00100
    00000
    00100
    '
    00100
    00100
    01000
    00000
    00000
    00000
    00000
    :
    00000
    01100
    01100
    00000
    01100
    01100
    00000
    ;
    00000
    00110
    00110
    00000
    00110
    00010
    00100
    -
    00000
    00000
    00000
    11111
    00000
    00000
    00000
    (
    00010
    00100
    01000
    01000
    01000
    00100
    00010
    )
    01000
    00100
    00010
    00010
    00010
    00100
    01000
    /
    00001
    00010
    00010
    00100
    01000
    01000
    10000
    +
    00000
    00100
    00100
    11111
    00100
    00100
    00000
    =
    00000
    00000
    11111
    00000
    11111
    00000
    00000
    *
    00000
    10101
    01110
    00100
    01110
    10101
    00000
    #
    01010
    01010
    11111
    01010
    11111
    01010
    01010
    %
    11001
    11010
    00010
    00100
    01000
    01011
    10011
    &
    01100
    10010
    10100
    01000
    10101
    10010
    01101
    _
    00000
    00000
    00000
    00000
    00000
    00000
    11111
    "
    01010
    01010
    10100
    00000
    00000
    00000
    00000
    <
    00010
    00100
    01000
    10000
    01000
    00100
    00010
    >
    01000
    00100
    00010
    00001
    00010
    00100
    01000
    [
    01110
    01000
    01000
    01000
    01000
    01000
    01110
    ]
    01110
    00010
    00010
    00010
    00010
    00010
    01110
    @
    01110
    10001
    10111
    10101
    10111
    10000
    01110
    \\
    10000
    01000
    01000
    00100
    00010
    00010
    00001
    .acute
    00010
    00100
    01000
    00000
    00000
    00000
    00000
    .grave
    01000
    00100
    00010
    00000
    00000
    00000
    00000
    .circ
    00100
    01010
    10001
    00000
    00000
    00000
    00000
    .dieres
    01010
    00000
    01010
    00000
    00000
    00000
    00000
    .tilde
    00000
    01010
    10101
    00000
    00000
    00000
    00000
    .cedilla
    00000
    00000
    00000
    00000
    00100
    00010
    01100
    .doti
    00000
    00000
    01100
    00100
    00100
    00100
    01110
    .dotj
    00000
    00000
    00110
    00010
    00010
    10010
    01100
    .oe
    00000
    00000
    01110
    10101
    11111
    10000
    01110
    .OE
    01110
    10001
    10101
    11111
    10100
    10001
    01110
    .laquo
    01001
    10010
    00100
    10010
    01001
    00000
    00000
    .raquo
    10010
    01001
    00100
    01001
    10010
    00000
    00000
    .ellip
    00000
    00000
    00000
    00000
    00000
    10101
    00000
    .dot
    00000
    00000
    00100
    00000
    00000
    00000
    00000
    .copy
    01110
    10001
    10111
    10100
    10111
    10001
    01110
    """

    private static func parse() -> [String: [UInt8]] {
        var map: [String: [UInt8]] = [:]
        let lines = raw.split(separator: "\n", omittingEmptySubsequences: false).map { String($0) }
        var i = 0
        while i < lines.count {
            let name = lines[i].trimmingCharacters(in: .whitespaces)
            if name.isEmpty { i += 1; continue }
            var bits: [UInt8] = []
            var k = 1
            while k <= rows && i + k < lines.count {
                let row = lines[i + k].trimmingCharacters(in: .whitespaces)
                if row.count < cols { break }
                var v: UInt8 = 0
                for c in 0..<cols where row[row.index(row.startIndex, offsetBy: c)] == "1" {
                    v |= 1 << (4 - c)
                }
                bits.append(v)
                k += 1
            }
            if bits.count == rows { map[name] = bits }
            i += 1 + bits.count
        }
        return map
    }

    static let glyphs: [String: [UInt8]] = parse()

    static func makeAtlas() -> Atlas {
        let order = glyphs.keys.sorted()
        let grid = 16
        let cellW = 6
        let cellH = 8
        let gw = grid * cellW
        let gh = max(1, (order.count + grid - 1) / grid) * cellH
        var pix = [UInt8](repeating: 0, count: gw * gh * 4)
        var uv: [String: UV] = [:]
        for (index, key) in order.enumerated() {
            guard let rows = glyphs[key] else { continue }
            let ox = (index % grid) * cellW
            let oy = (index / grid) * cellH
            for y in 0..<PixelFont.rows {
                for x in 0..<cols where (rows[y] & (1 << (4 - x))) != 0 {
                    let p = ((oy + y) * gw + (ox + x)) * 4
                    pix[p] = 255
                    pix[p + 1] = 255
                    pix[p + 2] = 255
                    pix[p + 3] = 255
                }
            }
            uv[key] = UV(
                u0: Float(ox) / Float(gw),
                v0: Float(oy) / Float(gh),
                u1: Float(ox + cols) / Float(gw),
                v1: Float(oy + PixelFont.rows) / Float(gh)
            )
        }
        return Atlas(width: gw, height: gh, pixels: pix, uv: uv)
    }

    private enum Accent { case acute, grave, circ, dieres, tilde, cedilla }

    private struct Piece {
        var key: String
        var accent: Accent?
        var dotless: Bool
    }

    private static func piece(for scalar: Unicode.Scalar) -> Piece {
        let v = scalar.value
        switch v {
        case 32: return Piece(key: "", accent: nil, dotless: false)
        case 10, 13: return Piece(key: "\n", accent: nil, dotless: false)
        case 0x0153: return Piece(key: ".oe", accent: nil, dotless: false)
        case 0x0152: return Piece(key: ".OE", accent: nil, dotless: false)
        case 0x00AB: return Piece(key: ".laquo", accent: nil, dotless: false)
        case 0x00BB: return Piece(key: ".raquo", accent: nil, dotless: false)
        case 0x2026: return Piece(key: ".ellip", accent: nil, dotless: false)
        case 0x00B7, 0x2022: return Piece(key: ".dot", accent: nil, dotless: false)
        case 0x00A9: return Piece(key: ".copy", accent: nil, dotless: false)
        case 0x2019, 0x2018: return Piece(key: "'", accent: nil, dotless: false)
        case 0x201C, 0x201D: return Piece(key: "\"", accent: nil, dotless: false)
        case 0x2013, 0x2014: return Piece(key: "-", accent: nil, dotless: false)
        case 0x00A0: return Piece(key: "", accent: nil, dotless: false)
        default: break
        }
        let accent: Accent?
        let key: String
        switch v {
        case 0x00E9: accent = .acute; key = "e"
        case 0x00E8: accent = .grave; key = "e"
        case 0x00EA: accent = .circ; key = "e"
        case 0x00EB: accent = .dieres; key = "e"
        case 0x00E0: accent = .grave; key = "a"
        case 0x00E2: accent = .circ; key = "a"
        case 0x00E4: accent = .dieres; key = "a"
        case 0x00F9: accent = .grave; key = "u"
        case 0x00FB: accent = .circ; key = "u"
        case 0x00FC: accent = .dieres; key = "u"
        case 0x00F4: accent = .circ; key = "o"
        case 0x00F6: accent = .dieres; key = "o"
        case 0x00EE: accent = .circ; key = "i"
        case 0x00EF: accent = .dieres; key = "i"
        case 0x00EC: accent = .grave; key = "i"
        case 0x00ED: accent = .acute; key = "i"
        case 0x00E7: accent = .cedilla; key = "c"
        case 0x00C9: accent = .acute; key = "E"
        case 0x00C8: accent = .grave; key = "E"
        case 0x00CA: accent = .circ; key = "E"
        case 0x00CB: accent = .dieres; key = "E"
        case 0x00C0: accent = .grave; key = "A"
        case 0x00C2: accent = .circ; key = "A"
        case 0x00C4: accent = .dieres; key = "A"
        case 0x00C7: accent = .cedilla; key = "C"
        case 0x00D4: accent = .circ; key = "O"
        case 0x00D6: accent = .dieres; key = "O"
        case 0x00D9: accent = .grave; key = "U"
        case 0x00DB: accent = .circ; key = "U"
        case 0x00DC: accent = .dieres; key = "U"
        case 0x00CE: accent = .circ; key = "I"
        case 0x00CF: accent = .dieres; key = "I"
        case 0x00C1: accent = .acute; key = "A"
        case 0x00D1: accent = .tilde; key = "N"
        case 0x00F1: accent = .tilde; key = "n"
        case 0x00FF: accent = .dieres; key = "y"
        default:
            accent = nil
            key = String(scalar)
        }
        let dotless = accent != nil && (key == "i" || key == "j")
        if glyphs[key] != nil {
            return Piece(key: key, accent: accent, dotless: dotless)
        }
        return Piece(key: "?", accent: nil, dotless: false)
    }

    private static func accentKey(_ a: Accent) -> String {
        switch a {
        case .acute: return ".acute"
        case .grave: return ".grave"
        case .circ: return ".circ"
        case .dieres: return ".dieres"
        case .tilde: return ".tilde"
        case .cedilla: return ".cedilla"
        }
    }

    static func measure(_ text: String, scale: Float, maxWidth: Float) -> SIMD2<Float> {
        let lines = wrap(text, scale: scale, maxWidth: maxWidth)
        let width = lines.map(\.width).max() ?? 0
        let height = Float(lines.count) * Float(lineRows) * scale
        return SIMD2(width, height)
    }

    private struct Line {
        var pieces: [Piece]
        var width: Float
    }

    private static func wrap(_ text: String, scale: Float, maxWidth: Float) -> [Line] {
        var lines: [Line] = []
        var current: [Piece] = []
        var width: Float = 0
        var spaceAt: Int? = nil
        let step = Float(advance) * scale
        func flush() {
            lines.append(Line(pieces: current, width: width))
            current = []
            width = 0
            spaceAt = nil
        }
        for scalar in text.unicodeScalars {
            let p = piece(for: scalar)
            if p.key == "\n" {
                flush()
                continue
            }
            if maxWidth > 0, width + step > maxWidth, !current.isEmpty {
                if let s = spaceAt, s > 0, s < current.count {
                    let kept = Array(current.prefix(s))
                    let rest = Array(current.dropFirst(s + 1)) /* lâche l'espace */
                    lines.append(Line(pieces: kept, width: Float(kept.count) * step))
                    current = rest
                    width = Float(rest.count) * step
                    spaceAt = nil
                } else {
                    flush()
                }
            }
            if scalar.value == 32 || scalar.value == 0x00A0 { spaceAt = current.count }
            current.append(p)
            width += step
        }
        if !current.isEmpty || lines.isEmpty { flush() }
        return lines
    }

    static func draw(
        _ text: String,
        x: Float,
        y: Float,
        scale: Float,
        color: SIMD3<Float>,
        maxWidth: Float,
        center: Bool,
        atlas: Atlas,
        quad: (Float, Float, Float, Float, UV, SIMD4<Float>) -> Void
    ) {
        let lines = wrap(text, scale: scale, maxWidth: maxWidth)
        let col = SIMD4<Float>(color.x, color.y, color.z, 1)
        let step = Float(advance) * scale
        let lineH = Float(lineRows) * scale
        for (li, line) in lines.enumerated() {
            var cx = x
            if center {
                let box = maxWidth > 0 ? maxWidth : line.width
                cx = x + (box - line.width) * 0.5
            }
            let top = y + Float(li) * lineH
            for p in line.pieces {
                let key: String
                if p.dotless {
                    key = p.key == "i" ? ".doti" : ".dotj"
                } else {
                    key = p.key
                }
                if let uv = atlas.uv[key] {
                    quad(cx, top + 3 * scale, Float(cols) * scale, Float(rows) * scale, uv, col)
                }
                if let accent = p.accent, let uv = atlas.uv[accentKey(accent)] {
                    if accent == .cedilla {
                        quad(cx, top + 8 * scale, Float(cols) * scale, Float(rows) * scale, uv, col)
                    } else {
                        quad(cx, top, Float(cols) * scale, Float(rows) * scale, uv, col)
                    }
                }
                cx += step
            }
        }
    }
}
