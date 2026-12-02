// PersoV3.swift — niveaux de détail, catalogue de fichiers, ordre de dessin (opaques puis translucides
// d'arrière en avant), export OBJ de contrôle.

import Foundation

public enum PersonnagesVersion { public static let chaine = "3.2.0 (doigts, visages détaillés, plis/coutures/bords, idle en boucle, réactions Tetris/Jell-O/séisme)" }

/// Niveau de détail : haut = fichiers _lod0 (≥ 8× les triangles prévus), moyen = _lod1, bas = _lod2.
public enum PersoLOD: Int, CaseIterable, Sendable {
    case haut = 0, moyen = 1, bas = 2
    /// Choix par distance caméra (unités du jeu).
    public static func pour(distance d: Float, moyenA: Float = 8, basA: Float = 18) -> PersoLOD {
        d >= basA ? .bas : (d >= moyenA ? .moyen : .haut)
    }
}

/// Accès aux fichiers livrés (Resources/personnages et Resources/plage), avec cache.
public final class PersoCatalogue: @unchecked Sendable {
    public let dossier: URL                       // …/contrib/personnages/v3/Resources
    private var cache: [String: TGModele] = [:]
    private let verrou = NSLock()

    public init(dossier: URL) { self.dossier = dossier }

    public func url(_ id: PersoID, lod: PersoLOD) -> URL { dossier.appendingPathComponent("personnages/\(id.fichier)_lod\(lod.rawValue).tgm") }
    public func urlTexture(_ nom: String, plage: Bool = false) -> URL { dossier.appendingPathComponent((plage ? "plage/" : "personnages/") + nom) }

    public func modele(_ id: PersoID, lod: PersoLOD = .haut) throws -> TGModele {
        try charge("\(id.fichier)#\(lod.rawValue)") { try TGModele(contentsOf: url(id, lod: lod)) }
    }

    /// Scène de plage optionnelle : `haute` (≥ 8× le décor de base) ou décor de base.
    public func plage(haute: Bool = true) throws -> TGModele {
        let nom = haute ? "plage_haute" : "plage_base"
        return try charge(nom) { try TGModele(contentsOf: dossier.appendingPathComponent("plage/\(nom).tgm")) }
    }

    /// true si les fichiers de la scène optionnelle sont présents (le jeu peut s'en passer).
    public var plageDisponible: Bool {
        FileManager.default.fileExists(atPath: dossier.appendingPathComponent("plage/plage_haute.tgm").path)
    }

    private func charge(_ cle: String, _ f: () throws -> TGModele) throws -> TGModele {
        verrou.lock(); defer { verrou.unlock() }
        if let m = cache[cle] { return m }
        let m = try f(); cache[cle] = m; return m
    }
}

/// Une instance à dessiner : un modèle, sa matrice monde et ses matrices de pièces.
public struct PersoDessin: Sendable {
    public var cle: String                 // identifiant du modèle GPU (ex. "ginger#0")
    public var monde: PMat4
    public var pieces: [PMat4]
    public var centre: PVec3               // pour le tri des translucides
    public init(cle: String, monde: PMat4, pieces: [PMat4], centre: PVec3) {
        self.cle = cle; self.monde = monde; self.pieces = pieces; self.centre = centre
    }

    /// Ordre de dessin : indices des dessins triés d'arrière en avant (pour la passe translucide).
    public static func arriereVersAvant(_ d: [PersoDessin], camera: PVec3) -> [Int] {
        d.indices.sorted { pLength(d[$0].centre - camera) > pLength(d[$1].centre - camera) }
    }
}

public extension TGModele {
    /// Indices des pièces opaques et translucides.
    var piecesOpaques: [Int] { pieces.indices.filter { !pieces[$0].translucide } }
    var piecesTranslucides: [Int] { pieces.indices.filter { pieces[$0].translucide } }

    /// OBJ texte (sommets entrelacés fournis ou repos), matrice appliquée ; vt = 1 − v (convention OBJ).
    func obj(sommets v: [Float]? = nil, matrice M: PMat4 = .identity, mtl: String, decalageIndices: Int = 0, prefixe: String = "") -> String {
        let src = v ?? sommets
        var s = ""; s.reserveCapacity(nombreSommets * 90)
        if decalageIndices == 0 { s += "mtllib \(mtl)\n" }
        let (n0, n1, n2) = M.normalMatrix3
        func f(_ x: Float) -> String { String(format: "%.4f", x) }
        for i in 0..<nombreSommets {
            let p = M.transformPoint(PVec3(src[i * 8], src[i * 8 + 1], src[i * 8 + 2])); s += "v \(f(p.x)) \(f(p.y)) \(f(p.z))\n"
        }
        for i in 0..<nombreSommets { s += "vt \(f(src[i * 8 + 6])) \(f(1 - src[i * 8 + 7]))\n" }
        for i in 0..<nombreSommets {
            let n = pNormalize(n0 * src[i * 8 + 3] + n1 * src[i * 8 + 4] + n2 * src[i * 8 + 5]); s += "vn \(f(n.x)) \(f(n.y)) \(f(n.z))\n"
        }
        for p in pieces {
            s += "o \(prefixe)\(p.nom)\nusemtl \(p.translucide ? "translucide" : "atlas")\n"
            var k = p.indexDebut
            while k < p.indexDebut + p.indexNombre {
                let a = Int(indices[k]) + 1 + decalageIndices, b = Int(indices[k + 1]) + 1 + decalageIndices, c = Int(indices[k + 2]) + 1 + decalageIndices
                s += "f \(a)/\(a)/\(a) \(b)/\(b)/\(b) \(c)/\(c)/\(c)\n"; k += 3
            }
        }
        return s
    }
}
