// PNGLecture.swift — décodeur PNG minimal (8 bits, RGB/RGBA/gris, non entrelacé) pour les tests, sans dépendance.
// Sert uniquement au selftest (vérifier le contenu des atlas, p. ex. le quadrillage du haut de Mary Ann).
import Foundation

struct ImagePNG { let largeur: Int, hauteur: Int, canaux: Int; let pixels: [UInt8]
    /// Composante c (0…canaux-1) du pixel (x, y), en 0…1.
    func valeur(_ x: Int, _ y: Int, _ c: Int) -> Double { Double(pixels[(y * largeur + x) * canaux + c]) / 255 }
}

private struct LecteurBits {
    let d: [UInt8]; var i = 0, bit = 0
    init(_ d: [UInt8], depuis: Int) { self.d = d; i = depuis }
    mutating func bits(_ n: Int) throws -> Int {
        var v = 0
        for k in 0..<n {
            guard i < d.count else { throw ErreurPNG.tronque }
            v |= Int((d[i] >> UInt8(bit)) & 1) << k
            bit += 1; if bit == 8 { bit = 0; i += 1 }
        }
        return v
    }
    mutating func aligner() { if bit != 0 { bit = 0; i += 1 } }
}

enum ErreurPNG: Error { case format(String), tronque }

private struct Huffman {
    var compte = [Int](repeating: 0, count: 16), symboles: [Int] = []
    init(_ longueurs: [Int]) {
        for l in longueurs { compte[l] += 1 }; compte[0] = 0
        var offs = [Int](repeating: 0, count: 16)
        for l in 1..<16 { offs[l] = offs[l - 1] + compte[l - 1] }
        symboles = [Int](repeating: 0, count: longueurs.count)
        for (s, l) in longueurs.enumerated() where l != 0 { symboles[offs[l]] = s; offs[l] += 1 }
    }
    func decoder(_ r: inout LecteurBits) throws -> Int {
        var code = 0, premier = 0, index = 0
        for l in 1..<16 {
            code |= try r.bits(1)
            let n = compte[l]
            if code - n < premier { return symboles[index + (code - premier)] }
            index += n; premier += n; premier <<= 1; code <<= 1
        }
        throw ErreurPNG.format("code de Huffman invalide")
    }
}

private let baseLong = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258]
private let extraLong = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]
private let baseDist = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073,
                        4097, 6145, 8193, 12289, 16385, 24577]
private let extraDist = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13]

/// Décompresse un flux zlib (RFC 1950/1951).
func inflateZlib(_ d: [UInt8]) throws -> [UInt8] {
    var r = LecteurBits(d, depuis: 2); var out: [UInt8] = []; out.reserveCapacity(d.count * 4)
    var dernier = 0
    repeat {
        dernier = try r.bits(1)
        let type = try r.bits(2)
        if type == 0 {
            r.aligner()
            guard r.i + 4 <= d.count else { throw ErreurPNG.tronque }
            let n = Int(d[r.i]) | Int(d[r.i + 1]) << 8; r.i += 4
            guard r.i + n <= d.count else { throw ErreurPNG.tronque }
            out.append(contentsOf: d[r.i..<(r.i + n)]); r.i += n
            continue
        }
        var lit: Huffman, dist: Huffman
        if type == 1 {
            var l = [Int](repeating: 8, count: 288)
            for k in 144..<256 { l[k] = 9 }; for k in 256..<280 { l[k] = 7 }
            lit = Huffman(l); dist = Huffman([Int](repeating: 5, count: 30))
        } else if type == 2 {
            let hlit = try r.bits(5) + 257, hdist = try r.bits(5) + 1, hclen = try r.bits(4) + 4
            let ordre = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]
            var lc = [Int](repeating: 0, count: 19)
            for k in 0..<hclen { lc[ordre[k]] = try r.bits(3) }
            let hc = Huffman(lc); var longueurs: [Int] = []
            while longueurs.count < hlit + hdist {
                let s = try hc.decoder(&r)
                switch s {
                case 0..<16: longueurs.append(s)
                case 16: guard let p = longueurs.last else { throw ErreurPNG.format("répétition sans précédent") }
                    longueurs += [Int](repeating: p, count: 3 + (try r.bits(2)))
                case 17: longueurs += [Int](repeating: 0, count: 3 + (try r.bits(3)))
                default: longueurs += [Int](repeating: 0, count: 11 + (try r.bits(7)))
                }
            }
            lit = Huffman(Array(longueurs[0..<hlit])); dist = Huffman(Array(longueurs[hlit..<(hlit + hdist)]))
        } else { throw ErreurPNG.format("bloc deflate invalide") }
        while true {
            let s = try lit.decoder(&r)
            if s < 256 { out.append(UInt8(s)); continue }
            if s == 256 { break }
            let k = s - 257; guard k < 29 else { throw ErreurPNG.format("longueur invalide") }
            let n = baseLong[k] + (try r.bits(extraLong[k]))
            let dk = try dist.decoder(&r); guard dk < 30 else { throw ErreurPNG.format("distance invalide") }
            let dd = baseDist[dk] + (try r.bits(extraDist[dk]))
            guard dd <= out.count else { throw ErreurPNG.format("distance hors tampon") }
            let debut = out.count - dd
            for j in 0..<n { out.append(out[debut + j]) }
        }
    } while dernier == 0
    return out
}

/// Lit un PNG 8 bits non entrelacé (gris, gris+alpha, RGB, RGBA).
func lirePNG(_ url: URL) throws -> ImagePNG {
    let d = [UInt8](try Data(contentsOf: url))
    guard d.count > 8, d[0] == 0x89, d[1] == 0x50 else { throw ErreurPNG.format("pas un PNG") }
    func u32(_ i: Int) -> Int { Int(d[i]) << 24 | Int(d[i + 1]) << 16 | Int(d[i + 2]) << 8 | Int(d[i + 3]) }
    var i = 8, w = 0, h = 0, canaux = 0, idat: [UInt8] = []
    while i + 8 <= d.count {
        let n = u32(i), type = String(bytes: d[(i + 4)..<(i + 8)], encoding: .ascii) ?? ""
        let c = i + 8
        guard c + n <= d.count else { throw ErreurPNG.tronque }
        if type == "IHDR" {
            w = u32(c); h = u32(c + 4)
            guard d[c + 8] == 8, d[c + 12] == 0 else { throw ErreurPNG.format("profondeur ≠ 8 ou entrelacé") }
            switch d[c + 9] { case 0: canaux = 1; case 2: canaux = 3; case 4: canaux = 2; case 6: canaux = 4
            default: throw ErreurPNG.format("type de couleur non pris en charge") }
        } else if type == "IDAT" { idat.append(contentsOf: d[c..<(c + n)]) }
        else if type == "IEND" { break }
        i = c + n + 4
    }
    let brut = try inflateZlib(idat), ligne = w * canaux
    guard brut.count >= h * (ligne + 1) else { throw ErreurPNG.tronque }
    var px = [UInt8](repeating: 0, count: w * h * canaux)
    for y in 0..<h {
        let f = brut[y * (ligne + 1)], src = y * (ligne + 1) + 1, dst = y * ligne
        for x in 0..<ligne {
            let v = Int(brut[src + x])
            let a = x >= canaux ? Int(px[dst + x - canaux]) : 0
            let b = y > 0 ? Int(px[dst - ligne + x]) : 0
            let cc = (x >= canaux && y > 0) ? Int(px[dst - ligne + x - canaux]) : 0
            let p: Int
            switch f {
            case 0: p = 0
            case 1: p = a
            case 2: p = b
            case 3: p = (a + b) / 2
            case 4: let pp = a + b - cc, pa = abs(pp - a), pb = abs(pp - b), pc = abs(pp - cc)
                    p = (pa <= pb && pa <= pc) ? a : (pb <= pc ? b : cc)
            default: throw ErreurPNG.format("filtre \(f)")
            }
            px[dst + x] = UInt8((v + p) & 0xFF)
        }
    }
    return ImagePNG(largeur: w, hauteur: h, canaux: canaux, pixels: px)
}
