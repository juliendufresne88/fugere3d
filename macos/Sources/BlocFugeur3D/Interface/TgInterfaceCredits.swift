import Foundation

/// Crédits unifiés de Monsieur Bonheur (`credits-unifies.json`).
/// Champ `lignes` : défilement, chaque chaîne ≤ 32 caractères.
/// Champ `sections` : rôle + lignes + source dans le projet.
/// Si le JSON est absent, on retombe sur la liste figée du module (secours).
public struct TgCredits: Equatable, Sendable {
    public struct Section: Equatable, Sendable {
        public var titre: String
        public var lignes: [String]
        public var source: String
        public init(titre: String, lignes: [String], source: String = "") {
            self.titre = titre
            self.lignes = lignes
            self.source = source
        }
    }

    public var version: Int
    public var langue: String
    public var lignes: [String]
    public var sections: [Section]
    public var sourceURL: URL?
    public var depuisSecours: Bool

    public static let nomFichier = "credits-unifies.json"
    public static let maxCaracteres = TgInterfaceTextes.maxCaracteresAttendu

    public init(version: Int = 1, langue: String = "fr-CA", lignes: [String], sections: [Section] = [], sourceURL: URL? = nil, depuisSecours: Bool = false) {
        self.version = version
        self.langue = langue
        self.lignes = lignes
        self.sections = sections
        self.sourceURL = sourceURL
        self.depuisSecours = depuisSecours
    }

    /// Chaînes visibles (lignes non vides, titres et lignes des sections).
    public var chainesAffichees: [String] {
        var s = lignes.filter { !$0.isEmpty }
        for sec in sections {
            if !sec.titre.isEmpty { s.append(sec.titre) }
            s.append(contentsOf: sec.lignes.filter { !$0.isEmpty })
        }
        return s
    }

    public var depassentLaLimite: [String] {
        chainesAffichees.filter { $0.count > Self.maxCaracteres }
    }

    /* ---------- Secours (ancienne liste du module, si le JSON manque) ---------- */

    public static let secours: TgCredits = {
        let sections: [Section] = [
            Section(titre: "Jeu", lignes: ["TETRIS GUILIAM 3D", "Un mode caché de Bloc-Fugeur 3D"]),
            Section(titre: "Studio", lignes: ["Crackheads Productions"]),
            Section(titre: "Cœur de l'île", lignes: ["Moteur C11, règles NES type A", "et bloc Jell-O"]),
            Section(titre: "Audio", lignes: ["Madame Proprette Kosinski"]),
            Section(titre: "Personnages", lignes: ["Mardàmanger"]),
            Section(titre: "Globe et île", lignes: ["Mousse de nombril"]),
            Section(titre: "Gags caméra", lignes: ["Madame Proprette Kosinski"]),
            Section(titre: "Éclairage", lignes: ["La Tannante"]),
            Section(titre: "Feuilles", lignes: ["contrib/feuilles"]),
            Section(titre: "Végétation au vent", lignes: ["contrib/vegetation-vent"]),
            Section(titre: "Particules", lignes: ["contrib/particules"]),
            Section(titre: "Interface", lignes: ["Priorités du jour"]),
            Section(titre: "Note", lignes: ["Créations originales.", "Aucun élément de série protégée."]),
        ]
        var lignes: [String] = []
        for (i, sec) in sections.enumerated() {
            if i > 0 { lignes.append("") }
            if sec.titre != "Jeu" && sec.titre != "Studio" { lignes.append(sec.titre) }
            lignes.append(contentsOf: sec.lignes)
        }
        return TgCredits(lignes: lignes, sections: sections, depuisSecours: true)
    }()

    /* ---------- Chargement ---------- */

    public static func load(from url: URL) throws -> TgCredits {
        let data = try Data(contentsOf: url)
        guard let raw = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "TgCredits", code: 1, userInfo: [NSLocalizedDescriptionKey: "JSON crédits invalide"])
        }
        let version = (raw["version"] as? Int) ?? (raw["version"] as? NSNumber)?.intValue ?? 1
        let langue = raw["langue"] as? String ?? "fr-CA"
        let lignes = (raw["lignes"] as? [String]) ?? []
        var sections: [Section] = []
        if let arr = raw["sections"] as? [[String: Any]] {
            for s in arr {
                let titre = s["titre"] as? String ?? ""
                let ll = s["lignes"] as? [String] ?? []
                let source = s["source"] as? String ?? ""
                sections.append(Section(titre: titre, lignes: ll, source: source))
            }
        }
        return TgCredits(version: version, langue: langue, lignes: lignes, sections: sections, sourceURL: url, depuisSecours: false)
    }

    public static func locate(extra roots: [URL] = [], searchDefaults: Bool = true) -> URL? {
        var candidats: [URL] = []
        if let env = ProcessInfo.processInfo.environment["TG_INTERFACE_CREDITS"], !env.isEmpty {
            candidats.append(URL(fileURLWithPath: env))
        }
        candidats.append(contentsOf: roots)
        let fm = FileManager.default
        if searchDefaults {
        var dir = URL(fileURLWithPath: fm.currentDirectoryPath, isDirectory: true)
        for _ in 0..<8 {
            candidats.append(dir.appendingPathComponent(nomFichier))
            candidats.append(dir.appendingPathComponent("contrib/interface/\(nomFichier)"))
            candidats.append(dir.appendingPathComponent("contrib/textes/\(nomFichier)"))
            let parent = dir.deletingLastPathComponent()
            if parent.path == dir.path { break }
            dir = parent
        }
        if let exe = Bundle.main.executableURL?.deletingLastPathComponent() {
            candidats.append(exe.appendingPathComponent(nomFichier))
            candidats.append(exe.appendingPathComponent("../Resources/gilligan/\(nomFichier)"))
        }
        if let u = Bundle.main.url(forResource: "credits-unifies", withExtension: "json", subdirectory: "gilligan") {
            candidats.append(u)
        }
        if let u = Bundle.main.url(forResource: "credits-unifies", withExtension: "json") {
            candidats.append(u)
        }
        }
        for u in candidats {
            let r = u.standardizedFileURL
            if fm.isReadableFile(atPath: r.path) { return r }
        }
        return nil
    }

    /// Charge le JSON s'il est trouvé, sinon la liste de secours.
    public static func load(extra roots: [URL] = [], fallback: Bool = true, searchDefaults: Bool = true) throws -> TgCredits {
        if let url = locate(extra: roots, searchDefaults: searchDefaults) {
            return try load(from: url)
        }
        if fallback { return .secours }
        throw NSError(domain: "TgCredits", code: 2, userInfo: [NSLocalizedDescriptionKey: "Fichier \(nomFichier) introuvable."])
    }
}
