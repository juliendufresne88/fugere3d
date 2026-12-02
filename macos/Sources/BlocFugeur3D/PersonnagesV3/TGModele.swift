// TGModele.swift — chargeur du format binaire simple « TGM1 » (petit-boutiste), pensé pour Swift / Metal.
//
//   "TGM1" · u32 version(=1), nbSommets, nbIndices, nbPieces, nbAncres, aMorph, lod
//   char[64] textures (nom de fichier ; plusieurs noms séparés par « , » pour la scène de plage)
//   sommets  : nbSommets × (pos 3f, normale 3f, uv 2f) = 32 octets  → directement un MTLBuffer (stride 32)
//   indices  : nbIndices × u32 (triangles, sens trigonométrique vu de l'extérieur)
//   pièces   : nbPieces × { char[32] nom, i32 parent, 3f pivot, u32 iDebut, iNombre, vDebut, vNombre, drapeaux }
//              drapeaux : bit 0 = translucide ; bits 8…15 = index de texture (scène de plage)
//   morph    : si aMorph, nbSommets × (pos 3f, normale 3f) — cible « radeau » de Sam, même topologie
//   ancres   : nbAncres × { char[32] nom, u32 triangle, 3f barycentriques }
//
// UV : v = 0 en HAUT de l'image (convention Metal / MTKTextureLoader avec origin .topLeft).

import Foundation

public enum TGErreur: Error, CustomStringConvertible {
    case tropCourt(Int), signature, version(UInt32), incoherent(String)
    public var description: String {
        switch self {
        case .tropCourt(let n): return "fichier TGM tronqué (\(n) octets)"
        case .signature: return "signature TGM1 absente"
        case .version(let v): return "version TGM \(v) non gérée"
        case .incoherent(let s): return "TGM incohérent : \(s)"
        }
    }
}

public struct TGPiece: Sendable, Equatable {
    public var nom: String
    public var parent: Int            // -1 = racine ; toujours < index de la pièce
    public var pivot: PVec3           // articulation, repère du modèle
    public var indexDebut: Int, indexNombre: Int
    public var sommetDebut: Int, sommetNombre: Int
    public var drapeaux: UInt32
    public var translucide: Bool { drapeaux & 1 != 0 }
    public var texture: Int { Int((drapeaux >> 8) & 0xFF) }
}

public struct TGAncre: Sendable, Equatable {
    public var nom: String
    public var triangle: Int
    public var bary: PVec3
}

public struct TGModele: Sendable {
    public static let flottantsParSommet = 8         // pos 3 + normale 3 + uv 2 → 32 octets
    public static let flottantsParCible = 6

    public var lod: Int
    public var textures: [String]
    /// Sommets entrelacés (8 flottants par sommet), prêts pour un MTLBuffer.
    public var sommets: [Float]
    public var indices: [UInt32]
    public var pieces: [TGPiece]
    /// Cible de morph (6 flottants par sommet) ou nil.
    public var cible: [Float]?
    public var ancres: [TGAncre]

    public var nombreSommets: Int { sommets.count / TGModele.flottantsParSommet }
    public var nombreTriangles: Int { indices.count / 3 }

    @inlinable public func position(_ i: Int) -> PVec3 { let b = i * 8; return PVec3(sommets[b], sommets[b + 1], sommets[b + 2]) }
    @inlinable public func normale(_ i: Int) -> PVec3 { let b = i * 8; return PVec3(sommets[b + 3], sommets[b + 4], sommets[b + 5]) }
    @inlinable public func uv(_ i: Int) -> SIMD2<Float> { let b = i * 8; return SIMD2(sommets[b + 6], sommets[b + 7]) }

    public func indexPiece(_ nom: String) -> Int? { pieces.firstIndex { $0.nom == nom } }

    public init(contentsOf url: URL) throws { try self.init(data: Data(contentsOf: url, options: .mappedIfSafe)) }

    public init(data: Data) throws {
        var r = Lecteur(data: data)
        guard data.count >= 96 else { throw TGErreur.tropCourt(data.count) }
        guard r.octets(4) == Array("TGM1".utf8) else { throw TGErreur.signature }
        let version = r.u32(); guard version == 1 else { throw TGErreur.version(version) }
        let nv = Int(r.u32()), ni = Int(r.u32()), np = Int(r.u32()), na = Int(r.u32())
        let aMorph = r.u32() != 0; lod = Int(r.u32())
        textures = r.chaine(64).split(separator: ",").map(String.init)
        var attendu = 96 + nv * 32 + ni * 4 + np * 68 + na * 48
        if aMorph { attendu += nv * 24 }
        guard data.count == attendu else { throw TGErreur.incoherent("taille \(data.count) ≠ \(attendu)") }
        sommets = r.flottants(nv * 8)
        indices = r.u32s(ni)
        var ps: [TGPiece] = []
        for _ in 0..<np {
            let nom = r.chaine(32); let parent = Int(r.i32())
            let pv = PVec3(r.f32(), r.f32(), r.f32())
            let a = Int(r.u32()), b = Int(r.u32()), c = Int(r.u32()), d = Int(r.u32()), f = r.u32()
            ps.append(TGPiece(nom: nom, parent: parent, pivot: pv, indexDebut: a, indexNombre: b, sommetDebut: c, sommetNombre: d, drapeaux: f))
        }
        pieces = ps
        cible = aMorph ? r.flottants(nv * 6) : nil
        var an: [TGAncre] = []
        for _ in 0..<na {
            let nom = r.chaine(32); let t = Int(r.u32())
            an.append(TGAncre(nom: nom, triangle: t, bary: PVec3(r.f32(), r.f32(), r.f32())))
        }
        ancres = an
        guard ni % 3 == 0 else { throw TGErreur.incoherent("indices non multiples de 3") }
    }

    /// Boîte englobante (min, max) des sommets de repos.
    public var boite: (min: PVec3, max: PVec3) {
        var mn = PVec3(repeating: .greatestFiniteMagnitude), mx = -mn
        for i in 0..<nombreSommets { let p = position(i); mn = pointwiseMin(mn, p); mx = pointwiseMax(mx, p) }
        return (mn, mx)
    }
}

/// Lecture séquentielle non alignée (petit-boutiste).
struct Lecteur {
    let data: Data; var o: Int
    init(data: Data) { self.data = data; o = data.startIndex }
    mutating func octets(_ n: Int) -> [UInt8] { defer { o += n }; return Array(data[o..<(o + n)]) }
    mutating func u32() -> UInt32 {
        defer { o += 4 }
        return data.withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: o - data.startIndex, as: UInt32.self)) }
    }
    mutating func i32() -> Int32 { Int32(bitPattern: u32()) }
    mutating func f32() -> Float { Float(bitPattern: u32()) }
    mutating func chaine(_ n: Int) -> String {
        let b = octets(n); return String(decoding: b.prefix { $0 != 0 }, as: UTF8.self)
    }
    mutating func flottants(_ n: Int) -> [Float] {
        let base = o - data.startIndex; defer { o += n * 4 }
        return [Float](unsafeUninitializedCapacity: n) { buf, count in
            data.withUnsafeBytes { raw in
                for i in 0..<n { buf[i] = Float(bitPattern: UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: base + i * 4, as: UInt32.self))) }
            }
            count = n
        }
    }
    mutating func u32s(_ n: Int) -> [UInt32] {
        let base = o - data.startIndex; defer { o += n * 4 }
        return [UInt32](unsafeUninitializedCapacity: n) { buf, count in
            data.withUnsafeBytes { raw in
                for i in 0..<n { buf[i] = UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: base + i * 4, as: UInt32.self)) }
            }
            count = n
        }
    }
}

/// Lit largeur × hauteur dans l'en-tête IHDR d'un PNG (sans décoder l'image).
public func pngDimensions(_ url: URL) -> (Int, Int)? {
    guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
    defer { try? h.close() }
    guard let d = try? h.read(upToCount: 24), d.count == 24,
          Array(d[0..<8]) == [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A], String(decoding: d[12..<16], as: UTF8.self) == "IHDR"
    else { return nil }
    func be(_ i: Int) -> Int { Int(d[i]) << 24 | Int(d[i + 1]) << 16 | Int(d[i + 2]) << 8 | Int(d[i + 3]) }
    return (be(16), be(20))
}
