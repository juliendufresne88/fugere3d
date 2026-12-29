import Foundation

/// Libellés de l'écran Succès (≤ 32 caractères). Pas dans textes-interface.json :
/// ils vivent dans `fixtures/succes-libelles.json`.
public struct TgSuccesTextes: Equatable, Sendable {
    public var titre: String
    public var bouton: String
    public var secretNom: String
    public var secretDesc: String
    public var verrouille: String
    public var debloque: String
    public var progression: String
    public var aide: String
    public var vide: String
    public var sourceURL: URL?

    public static let nomFichier = "succes-libelles.json"

    public static let secours = TgSuccesTextes(
        titre: "SUCCÈS",
        bouton: "Succès",
        secretNom: "Succès secret",
        secretDesc: "Encore un secret de l'île.",
        verrouille: "Verrouillé",
        debloque: "Débloqué",
        progression: "débloqués",
        aide: "Échap : retour à Bloc Fugère 3D.",
        vide: "Aucun succès listé."
    )

    public var chainesAffichees: [String] {
        [titre, bouton, secretNom, secretDesc, verrouille, debloque, progression, aide, vide]
    }

    public var depassentLaLimite: [String] {
        chainesAffichees.filter { $0.count > TgInterfaceTextes.maxCaracteresAttendu }
    }

    public func ligneProgression(debloques: Int, total: Int) -> String {
        let s = "\(debloques) / \(total) \(progression)"
        return s
    }

    public static func load(from url: URL) throws -> TgSuccesTextes {
        let data = try Data(contentsOf: url)
        guard let d = try JSONSerialization.jsonObject(with: data) as? [String: String] else {
            throw NSError(domain: "TgSuccesTextes", code: 1, userInfo: [NSLocalizedDescriptionKey: "JSON libellés succès invalide"])
        }
        func val(_ k: String, _ def: String) -> String { d[k] ?? def }
        var t = TgSuccesTextes(
            titre: val("titre", secours.titre),
            bouton: val("bouton", secours.bouton),
            secretNom: val("secret_nom", secours.secretNom),
            secretDesc: val("secret_desc", secours.secretDesc),
            verrouille: val("verrouille", secours.verrouille),
            debloque: val("debloque", secours.debloque),
            progression: val("progression", secours.progression),
            aide: val("aide", secours.aide),
            vide: val("vide", secours.vide)
        )
        t.sourceURL = url
        return t
    }

    public static func locate(extra roots: [URL] = [], searchDefaults: Bool = true) -> URL? {
        var candidats = roots
        if let env = ProcessInfo.processInfo.environment["TG_INTERFACE_SUCCES_LIBELLES"], !env.isEmpty {
            candidats.insert(URL(fileURLWithPath: env), at: 0)
        }
        let fm = FileManager.default
        var dir = URL(fileURLWithPath: fm.currentDirectoryPath, isDirectory: true)
        for _ in 0..<8 {
            candidats.append(dir.appendingPathComponent(nomFichier))
            candidats.append(dir.appendingPathComponent("fixtures/\(nomFichier)"))
            candidats.append(dir.appendingPathComponent("contrib/interface/fixtures/\(nomFichier)"))
            let parent = dir.deletingLastPathComponent()
            if parent.path == dir.path { break }
            dir = parent
        }
        for u in candidats {
            let r = u.standardizedFileURL
            if fm.isReadableFile(atPath: r.path) { return r }
        }
        return nil
    }

    public static func load(extra roots: [URL] = []) -> TgSuccesTextes {
        if let url = locate(extra: roots), let t = try? load(from: url) { return t }
        return .secours
    }
}

public struct TgSuccesDef: Equatable, Sendable {
    public var id: String
    public var nom: String
    public var description: String
    public var condition: String
    public var statut: String
    public var secret: Bool

    public init(id: String, nom: String, description: String, condition: String = "", statut: String = "", secret: Bool = false) {
        self.id = id
        self.nom = nom
        self.description = description
        self.condition = condition
        self.statut = statut
        self.secret = secret
    }
}

/// Ligne prête à afficher (noms secrets masqués tant que le succès est verrouillé).
public struct TgSuccesLigne: Equatable, Sendable {
    public var id: String
    public var nom: String
    public var description: String
    public var secret: Bool
    public var debloque: Bool
    public var debloqueLe: String?
    public var masque: Bool
}

/// Catalogue des succès (`succes.json`) + état débloqué lu en lecture seule dans la sauvegarde.
/// On n'écrit jamais `gilligan-sauvegarde.json`.
public struct TgSuccesCatalogue: Equatable, Sendable {
    public var definitions: [TgSuccesDef]
    public var debloques: [String: String]
    public var libelles: TgSuccesTextes
    public var sourceURL: URL?
    public var etatSourceURL: URL?
    public var depuisSecours: Bool

    public static let nomFichier = "succes.json"

    public init(definitions: [TgSuccesDef] = [], debloques: [String: String] = [:], libelles: TgSuccesTextes = .secours, sourceURL: URL? = nil, etatSourceURL: URL? = nil, depuisSecours: Bool = false) {
        self.definitions = definitions
        self.debloques = debloques
        self.libelles = libelles
        self.sourceURL = sourceURL
        self.etatSourceURL = etatSourceURL
        self.depuisSecours = depuisSecours
    }

    public var total: Int { definitions.count }
    public var nombreDebloques: Int {
        definitions.filter { debloques[$0.id] != nil }.count
    }

    public var chainesAffichees: [String] {
        var s = libelles.chainesAffichees
        for d in definitions {
            s.append(d.nom)
            s.append(d.description)
        }
        s.append(libelles.ligneProgression(debloques: nombreDebloques, total: max(total, 1)))
        return s
    }

    /// Noms et descriptions tels qu'affichés (après masquage des secrets verrouillés).
    public var chainesVisibles: [String] {
        var s = libelles.chainesAffichees
        s.append(libelles.ligneProgression(debloques: nombreDebloques, total: max(total, 1)))
        for l in lignesAffichees() {
            s.append(l.nom)
            s.append(l.description)
        }
        return s
    }

    public func lignesAffichees() -> [TgSuccesLigne] {
        definitions.map { d in
            let date = debloques[d.id]
            let ok = date != nil
            let masque = d.secret && !ok
            return TgSuccesLigne(
                id: d.id,
                nom: masque ? libelles.secretNom : d.nom,
                description: masque ? libelles.secretDesc : d.description,
                secret: d.secret,
                debloque: ok,
                debloqueLe: date,
                masque: masque
            )
        }
    }

    public mutating func appliquerEtat(_ etat: [String: String], source: URL? = nil) {
        /* On ne retient que les id connus du catalogue. */
        var keep: [String: String] = [:]
        let connus = Set(definitions.map(\.id))
        for (id, date) in etat where connus.contains(id) {
            keep[id] = date
        }
        debloques = keep
        if let source { etatSourceURL = source }
    }

    /* ---------- Lecture seule de l'état dans gilligan-sauvegarde.json ---------- */

    public static func lireEtat(data: Data) throws -> [String: String] {
        guard let raw = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "TgSuccesCatalogue", code: 1, userInfo: [NSLocalizedDescriptionKey: "JSON sauvegarde invalide"])
        }
        var out: [String: String] = [:]
        guard let arr = raw["succes"] as? [[String: Any]] else { return out }
        for item in arr {
            guard let id = item["id"] as? String, !id.isEmpty else { continue }
            let date: String
            if let s = item["debloque_le"] as? String, !s.isEmpty {
                date = s
            } else {
                date = ""
            }
            out[id] = date
        }
        return out
    }

    public static func lireEtat(url: URL) throws -> [String: String] {
        try lireEtat(data: Data(contentsOf: url))
    }

    /* ---------- Chargement du catalogue ---------- */

    public static func load(from url: URL, libelles: TgSuccesTextes = .secours) throws -> TgSuccesCatalogue {
        let data = try Data(contentsOf: url)
        guard let raw = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "TgSuccesCatalogue", code: 2, userInfo: [NSLocalizedDescriptionKey: "JSON succès invalide"])
        }
        var defs: [TgSuccesDef] = []
        if let arr = raw["succes"] as? [[String: Any]] {
            for s in arr {
                guard let id = s["id"] as? String, !id.isEmpty else { continue }
                let nom = s["nom"] as? String ?? id
                let desc = s["description"] as? String ?? ""
                let cond = s["condition"] as? String ?? ""
                let statut = s["statut"] as? String ?? ""
                let secret = s["secret"] as? Bool ?? false
                defs.append(TgSuccesDef(id: id, nom: nom, description: desc, condition: cond, statut: statut, secret: secret))
            }
        }
        return TgSuccesCatalogue(definitions: defs, libelles: libelles, sourceURL: url, depuisSecours: false)
    }

    public static func locate(extra roots: [URL] = [], searchDefaults: Bool = true) -> URL? {
        var candidats: [URL] = []
        if let env = ProcessInfo.processInfo.environment["TG_INTERFACE_SUCCES"], !env.isEmpty {
            candidats.append(URL(fileURLWithPath: env))
        }
        candidats.append(contentsOf: roots)
        let fm = FileManager.default
        if searchDefaults {
        var dir = URL(fileURLWithPath: fm.currentDirectoryPath, isDirectory: true)
        for _ in 0..<8 {
            candidats.append(dir.appendingPathComponent(nomFichier))
            candidats.append(dir.appendingPathComponent("fixtures/\(nomFichier)"))
            candidats.append(dir.appendingPathComponent("contrib/interface/\(nomFichier)"))
            candidats.append(dir.appendingPathComponent("contrib/interface/fixtures/\(nomFichier)"))
            candidats.append(dir.appendingPathComponent("contrib/textes/\(nomFichier)"))
            let parent = dir.deletingLastPathComponent()
            if parent.path == dir.path { break }
            dir = parent
        }
        if let exe = Bundle.main.executableURL?.deletingLastPathComponent() {
            candidats.append(exe.appendingPathComponent(nomFichier))
            candidats.append(exe.appendingPathComponent("../Resources/gilligan/\(nomFichier)"))
        }
        if let u = Bundle.main.url(forResource: "succes", withExtension: "json", subdirectory: "gilligan") {
            candidats.append(u)
        }
        if let u = Bundle.main.url(forResource: "succes", withExtension: "json") {
            candidats.append(u)
        }
        }
        for u in candidats {
            let r = u.standardizedFileURL
            if fm.isReadableFile(atPath: r.path) { return r }
        }
        return nil
    }

    /// Charge `succes.json` (copie ou original). Si absent, `fallback` (fixture de secours).
    public static func load(extra roots: [URL] = [], libellesExtra: [URL] = [], fallback: TgSuccesCatalogue? = nil, searchDefaults: Bool = true) throws -> TgSuccesCatalogue {
        let lib = TgSuccesTextes.load(extra: libellesExtra)
        if let url = locate(extra: roots, searchDefaults: searchDefaults) {
            let cat = try load(from: url, libelles: lib)
            return cat
        }
        if var fb = fallback {
            fb.libelles = lib
            fb.depuisSecours = true
            return fb
        }
        throw NSError(domain: "TgSuccesCatalogue", code: 3, userInfo: [NSLocalizedDescriptionKey: "Fichier \(nomFichier) introuvable (prévoir une fixture)."])
    }
}
