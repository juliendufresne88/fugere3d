import Foundation

/// Libellés de l'écran « Comment jouer » (≤ 32 caractères).
public struct TgGuideTextes: Equatable, Sendable {
    public var titre: String
    public var bouton: String
    public var aide: String
    public var aideCourte: String
    public var sourceURL: URL?

    public static let nomFichier = "comment-jouer-libelles.json"
    public static let maxCaracteres = TgInterfaceTextes.maxCaracteresAttendu

    public static let secours = TgGuideTextes(
        titre: "COMMENT JOUER",
        bouton: "Comment jouer",
        aide: "↑ ↓ : défiler  ⌫ : retour",
        aideCourte: "↑ ↓ défiler  ⌫ retour"
    )

    public init(titre: String = secours.titre, bouton: String = secours.bouton, aide: String = secours.aide, aideCourte: String = secours.aideCourte, sourceURL: URL? = nil) {
        self.titre = titre
        self.bouton = bouton
        self.aide = aide
        self.aideCourte = aideCourte
        self.sourceURL = sourceURL
    }

    public var chainesAffichees: [String] { [titre, bouton, aide, aideCourte].filter { !$0.isEmpty } }
    public var depassentLaLimite: [String] { chainesAffichees.filter { $0.count > Self.maxCaracteres } }

    public static func load(from url: URL) throws -> TgGuideTextes {
        let data = try Data(contentsOf: url)
        guard let d = try JSONSerialization.jsonObject(with: data) as? [String: String] else {
            throw NSError(domain: "TgGuideTextes", code: 1, userInfo: [NSLocalizedDescriptionKey: "JSON libellés guide invalide"])
        }
        func val(_ k: String, _ def: String) -> String { d[k] ?? def }
        var t = TgGuideTextes(
            titre: val("titre", secours.titre),
            bouton: val("bouton", secours.bouton),
            aide: val("aide", secours.aide),
            aideCourte: val("aide_courte", secours.aideCourte)
        )
        t.sourceURL = url
        return t
    }

    public static func locate(extra roots: [URL] = []) -> URL? {
        var candidats = roots
        if let env = ProcessInfo.processInfo.environment["TG_INTERFACE_GUIDE_LIBELLES"], !env.isEmpty {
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
        if let exe = Bundle.main.executableURL?.deletingLastPathComponent() {
            candidats.append(exe.appendingPathComponent("../Resources/gilligan/\(nomFichier)"))
        }
        if let u = Bundle.main.url(forResource: "comment-jouer-libelles", withExtension: "json", subdirectory: "gilligan") { candidats.append(u) }
        for u in candidats {
            if fm.isReadableFile(atPath: u.standardizedFileURL.path) { return u.standardizedFileURL }
        }
        return nil
    }

    public static func load(extra roots: [URL] = []) -> TgGuideTextes {
        if let u = locate(extra: roots), let t = try? load(from: u) { return t }
        return secours
    }
}

/// Guide du naufragé, chargé depuis une copie de `contrib/textes/guide-joueur.md`
/// (le fichier source n'est jamais modifié). Chaque ligne rendue fait au plus 32 caractères.
public struct TgGuideJoueur: Equatable, Sendable {
    public var lignes: [String]
    /// `true` si la ligne correspond à un titre de section (après découpage, la première ligne seulement).
    public var estTitre: [Bool]
    public var libelles: TgGuideTextes
    public var sourceURL: URL?
    public var depuisSecours: Bool

    public static let nomFichier = "guide-joueur.md"
    public static let maxCaracteres = TgInterfaceTextes.maxCaracteresAttendu

    public init(lignes: [String], estTitre: [Bool] = [], libelles: TgGuideTextes = .secours, sourceURL: URL? = nil, depuisSecours: Bool = false) {
        self.lignes = lignes
        let titres: [Bool]
        if estTitre.count == lignes.count { titres = estTitre }
        else { titres = Array(repeating: false, count: lignes.count) }
        self.estTitre = titres
        self.libelles = libelles
        self.sourceURL = sourceURL
        self.depuisSecours = depuisSecours
    }

    public var chainesAffichees: [String] { (lignes + libelles.chainesAffichees).filter { !$0.isEmpty } }
    public var depassentLaLimite: [String] { chainesAffichees.filter { $0.count > Self.maxCaracteres } }

    public func ligne(_ i: Int) -> String {
        guard lignes.indices.contains(i) else { return "" }
        return lignes[i]
    }

    public func ligneEstTitre(_ i: Int) -> Bool {
        guard estTitre.indices.contains(i) else { return false }
        return estTitre[i]
    }

    /* ---------- Découpage ≤ 32 (points de code Unicode) ---------- */

    /// Coupe un texte en lignes de au plus `max` caractères, en cassant de préférence sur un espace.
    public static func couper(_ texte: String, max: Int = maxCaracteres) -> [String] {
        let t = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return [""] }
        if t.count <= max { return [t] }
        var lignes: [String] = []
        var reste = t
        while !reste.isEmpty {
            if reste.count <= max {
                lignes.append(reste)
                break
            }
            let fin = reste.index(reste.startIndex, offsetBy: max)
            let morceau = String(reste[..<fin])
            if let espace = morceau.lastIndex(of: " "), espace != morceau.startIndex {
                lignes.append(String(morceau[..<espace]))
                let suite = reste[reste.index(after: espace)...]
                reste = String(suite).trimmingCharacters(in: .whitespaces)
            } else {
                lignes.append(morceau)
                reste = String(reste[fin...])
            }
        }
        return lignes
    }

    /// Enlève les marqueurs Markdown courants sans réécrire le propos de Monsieur Bonheur.
    public static func retirerMarqueurs(_ s: String) -> String {
        var t = s
        /* **gras** puis *italique* */
        func retirer(_ ouvrant: String, _ fermant: String, from s: String) -> String {
            var r = s
            while let a = r.range(of: ouvrant) {
                let after = r[a.upperBound...]
                if let b = after.range(of: fermant) {
                    let inner = String(after[..<b.lowerBound])
                    r.replaceSubrange(a.lowerBound..<b.upperBound, with: inner)
                } else { break }
            }
            return r
        }
        t = retirer("**", "**", from: t)
        t = retirer("*", "*", from: t)
        t = t.replacingOccurrences(of: "`", with: "")
        return t
    }

    /// Interprète le Markdown du guide en lignes prêtes à afficher (≤ 32 car.).
    public static func parser(_ markdown: String) -> (lignes: [String], estTitre: [Bool]) {
        var lignes: [String] = []
        var estTitre: [Bool] = []
        func ajouter(_ texte: String, titre: Bool) {
            let parts = couper(texte)
            for (i, p) in parts.enumerated() {
                lignes.append(p)
                estTitre.append(titre && i == 0 && !p.isEmpty)
            }
        }
        let rawLines = markdown.split(omittingEmptySubsequences: false, whereSeparator: { $0.isNewline }).map(String.init)
        var sauteH1 = false
        for raw in rawLines {
            let ligne = raw.trimmingCharacters(in: .whitespaces)
            if ligne.isEmpty {
                if let last = lignes.last, !last.isEmpty {
                    lignes.append("")
                    estTitre.append(false)
                }
                continue
            }
            /* Séparateur de tableau */
            let compact = ligne.replacingOccurrences(of: "|", with: "").replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "-", with: "").replacingOccurrences(of: ":", with: "")
            if ligne.contains("|"), compact.isEmpty { continue }

            if ligne.hasPrefix("#") && !ligne.hasPrefix("##") {
                /* Le H1 est remplacé par le titre d'écran ; on ne le répète pas. */
                if !sauteH1 { sauteH1 = true; continue }
            }
            if ligne.hasPrefix("##") {
                let titre = retirerMarqueurs(String(ligne.drop(while: { $0 == "#" || $0 == " " })))
                if let last = lignes.last, !last.isEmpty {
                    lignes.append("")
                    estTitre.append(false)
                }
                ajouter(titre, titre: true)
                continue
            }
            if ligne.hasPrefix("#") {
                let titre = retirerMarqueurs(String(ligne.drop(while: { $0 == "#" || $0 == " " })))
                ajouter(titre, titre: true)
                continue
            }
            if ligne.contains("|") {
                let cellules = ligne.split(separator: "|", omittingEmptySubsequences: false)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                    .map { retirerMarqueurs($0) }
                if cellules.count >= 2 {
                    /* En-tête « Touche / Action » : on saute, les lignes suivantes suffisent. */
                    let bas = cellules.map { $0.lowercased() }
                    if bas.contains("touche") && bas.contains("action") { continue }
                    ajouter("\(cellules[0]) : \(cellules[1])", titre: false)
                } else if let seul = cellules.first {
                    ajouter(seul, titre: false)
                }
                continue
            }
            var item = ligne
            if item.hasPrefix("- ") || item.hasPrefix("* ") {
                item = String(item.dropFirst(2))
                item = retirerMarqueurs(item)
                /* Puce courte, sans dépasser 32 car. sur la première ligne. */
                if "• \(item)".count <= maxCaracteres {
                    ajouter("• \(item)", titre: false)
                } else {
                    /* Réserver 2 car. pour « • » afin de ne pas perdre la puce
                       quand la première ligne coupe à 31-32 caractères. */
                    let wrapped = couper(item, max: maxCaracteres - 2)
                    for (i, w) in wrapped.enumerated() {
                        if i == 0 {
                            lignes.append("• \(w)")
                        } else {
                            lignes.append(w)
                        }
                        estTitre.append(false)
                    }
                }
                continue
            }
            ajouter(retirerMarqueurs(item), titre: false)
        }
        /* Enlever les lignes vides en trop en tête / queue. */
        while lignes.first == "" { lignes.removeFirst(); estTitre.removeFirst() }
        while lignes.last == "" { lignes.removeLast(); estTitre.removeLast() }
        return (lignes, estTitre)
    }

    /* ---------- Secours (si le Markdown manque) : contrôles et but, sans réécrire le guide. ---------- */
    public static let secoursLignes: [String] = [
        "Les contrôles",
        "← → ou A / D : déplacer",
        "↓ ou S : descendre plus vite",
        "X, ↑ ou W : tourner horaire",
        "Z : tourner l'autre sens",
        "Espace : chute rapide",
        "P : pause et reprise",
        "M : musique",
        "Échap : retour à Bloc Fugère",
        "",
        "Le but",
        "Remplis des lignes complètes.",
        "4 d'un coup : un TETRIS.",
        "La pile en haut : NAUFRAGE.",
    ]
    public static let secoursTitres: [Bool] = [
        true, false, false, false, false, false, false, false, false,
        false,
        true, false, false, false,
    ]

    public static var secours: TgGuideJoueur {
        TgGuideJoueur(lignes: secoursLignes, estTitre: secoursTitres, libelles: .secours, depuisSecours: true)
    }

    /* ---------- Chargement ---------- */

    public static func load(from url: URL, libelles: TgGuideTextes = .secours) throws -> TgGuideJoueur {
        let md = try String(contentsOf: url, encoding: .utf8)
        let parse = parser(md)
        return TgGuideJoueur(lignes: parse.lignes, estTitre: parse.estTitre, libelles: libelles, sourceURL: url, depuisSecours: false)
    }

    public static func locate(extra roots: [URL] = [], searchDefaults: Bool = true) -> URL? {
        var candidats = roots
        if let env = ProcessInfo.processInfo.environment["TG_INTERFACE_GUIDE"], !env.isEmpty {
            candidats.insert(URL(fileURLWithPath: env), at: 0)
        }
        let fm = FileManager.default
        guard searchDefaults else {
            for u in candidats {
                if fm.isReadableFile(atPath: u.standardizedFileURL.path) { return u.standardizedFileURL }
            }
            return nil
        }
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
        let home = FileManager.default.homeDirectoryForCurrentUser
        candidats.append(home.appendingPathComponent("TetrisGilligan/contrib/interface/\(nomFichier)"))
        candidats.append(home.appendingPathComponent("TetrisGilligan/contrib/interface/fixtures/\(nomFichier)"))
        /* Source de Monsieur Bonheur : lecture seule, en dernier recours. */
        candidats.append(home.appendingPathComponent("TetrisGilligan/contrib/textes/\(nomFichier)"))
        if let exe = Bundle.main.executableURL?.deletingLastPathComponent() {
            candidats.append(exe.appendingPathComponent("../Resources/gilligan/\(nomFichier)"))
        }
        if let u = Bundle.main.url(forResource: "guide-joueur", withExtension: "md", subdirectory: "gilligan") { candidats.append(u) }
        for u in candidats {
            if fm.isReadableFile(atPath: u.standardizedFileURL.path) { return u.standardizedFileURL }
        }
        return nil
    }

    public static func load(extra roots: [URL] = [], libellesExtra: [URL] = [], fallback: Bool = true, searchDefaults: Bool = true) -> TgGuideJoueur? {
        let lib = TgGuideTextes.load(extra: libellesExtra)
        if let u = locate(extra: roots, searchDefaults: searchDefaults), let g = try? load(from: u, libelles: lib) {
            return g
        }
        if fallback {
            var s = secours
            s.libelles = lib
            return s
        }
        return nil
    }
}
