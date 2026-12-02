import Foundation

/// Textes d'interface écrits par Monsieur Bonheur
/// (`contrib/textes/textes-interface.json`, copie dans `contrib/interface/`).
/// Maximum 32 caractères Unicode par chaîne affichée. On charge le JSON, on ne le durcit pas.
public struct TgInterfaceTextes: Equatable, Sendable {
    public var version: Int
    public var langue: String
    public var maxCaracteres: Int
    public var slogan: String
    public var sousTitre: String
    public var slogans: [String]
    public var sousTitres: [String]
    public var hudScore: String
    public var hudLignes: String
    public var hudNiveau: String
    public var hudProchaine: String
    public var hudProchaineCourt: String
    public var hudProchaineJello: String
    public var hudRecord: String
    public var hudJello: String
    public var menuJouer: String
    public var menuReprendre: String
    public var menuQuitter: String
    public var menuCredits: String
    public var menuMeilleursScores: String
    public var menuRetour: String
    public var pause: [String]
    public var gameOver: [String]
    public var record: [String]
    public var astuces: [String]
    public var sourceURL: URL?
    /// Libellés du tableau (fixtures/meilleurs-scores-libelles.json).
    public var top10: TgTop10Textes?
    /// Crédits unifiés (credits-unifies.json), sinon liste de secours.
    public var credits: TgCredits?
    /// Catalogue des succès (succes.json + état lu en lecture seule).
    public var succes: TgSuccesCatalogue?
    public var optionsTextes: TgOptionsTextes?
    public var guide: TgGuideJoueur?
    public var manetteTextes: TgManetteTextes?
    public var choixSons: TgChoixSons?

    public static let maxCaracteresAttendu = 32
    public static let nomFichier = "textes-interface.json"

    public func ligne(_ liste: [String], index: Int) -> String {
        guard !liste.isEmpty else { return "" }
        var i = index % liste.count
        if i < 0 { i += liste.count }
        return liste[i]
    }

    public func lignePause(_ index: Int) -> String { ligne(pause, index: index) }
    public func ligneNaufrage(_ index: Int) -> String { ligne(gameOver, index: index) }
    public func ligneRecord(_ index: Int) -> String { ligne(record, index: index) }
    public func ligneAstuce(_ index: Int) -> String { ligne(astuces, index: index) }

    /// Toutes les chaînes affichées (pas la métadonnée `recommandation`).
    public var chainesAffichees: [String] {
        slogans + sousTitres + [
            slogan, sousTitre,
            hudScore, hudLignes, hudNiveau, hudProchaine, hudProchaineCourt, hudProchaineJello, hudRecord, hudJello,
            menuJouer, menuReprendre, menuQuitter, menuCredits, menuMeilleursScores, menuRetour,
        ] + pause + gameOver + record + astuces
    }

    public var depassentLaLimite: [String] {
        chainesAffichees.filter { $0.count > maxCaracteres }
    }

    public func libelle(_ id: TgUiButton, musicOn: Bool) -> String {
        switch id {
        case .jouer, .rejouer: return menuJouer
        case .succes: return succes?.libelles.bouton ?? "Succès"
        case .options: return optionsTextes?.bouton ?? "Options"
        case .commentJouer: return guide?.libelles.bouton ?? optionsTextes?.commentJouer ?? "Comment jouer"
        case .credits: return menuCredits
        case .retour: return menuRetour
        case .reprendre: return menuReprendre
        case .titre: return "Titre"
        case .musique: return musicOn ? "Musique : oui" : "Musique : non"
        }
    }

    /* ---------- Chargement ---------- */

    public static func load(from url: URL) throws -> TgInterfaceTextes {
        let data = try Data(contentsOf: url)
        let raw = try JSONDecoder().decode(Raw.self, from: data)
        var t = TgInterfaceTextes(raw: raw)
        t.sourceURL = url
        let dir = url.deletingLastPathComponent()
        t.top10 = try? TgTop10Textes.load(extra: [
            dir.appendingPathComponent("fixtures/\(TgTop10Textes.nomFichier)"),
            dir.appendingPathComponent(TgTop10Textes.nomFichier),
        ])
        let creditRoots = [
            dir.appendingPathComponent(TgCredits.nomFichier),
            dir.deletingLastPathComponent().appendingPathComponent("textes/\(TgCredits.nomFichier)"),
        ]
        t.credits = try? TgCredits.load(extra: creditRoots, fallback: true)
        let succesRoots = [
            dir.appendingPathComponent(TgSuccesCatalogue.nomFichier),
            dir.appendingPathComponent("fixtures/\(TgSuccesCatalogue.nomFichier)"),
            dir.deletingLastPathComponent().appendingPathComponent("textes/\(TgSuccesCatalogue.nomFichier)"),
        ]
        let libRoots = [
            dir.appendingPathComponent("fixtures/\(TgSuccesTextes.nomFichier)"),
            dir.appendingPathComponent(TgSuccesTextes.nomFichier),
        ]
        t.succes = try? TgSuccesCatalogue.load(extra: succesRoots, libellesExtra: libRoots, fallback: nil)
        let optRoots = [
            dir.appendingPathComponent("fixtures/\(TgOptionsTextes.nomFichier)"),
            dir.appendingPathComponent(TgOptionsTextes.nomFichier),
        ]
        t.optionsTextes = TgOptionsTextes.load(extra: optRoots)
        let choixRoots = [
            dir.appendingPathComponent("fixtures/\(TgChoixSons.nomFichier)"),
            dir.appendingPathComponent(TgChoixSons.nomFichier),
        ]
        t.choixSons = TgChoixSons.load(extra: choixRoots)
        let guideRoots = [
            dir.appendingPathComponent(TgGuideJoueur.nomFichier),
            dir.appendingPathComponent("fixtures/\(TgGuideJoueur.nomFichier)"),
            dir.deletingLastPathComponent().appendingPathComponent("textes/\(TgGuideJoueur.nomFichier)"),
        ]
        let guideLibRoots = [
            dir.appendingPathComponent("fixtures/\(TgGuideTextes.nomFichier)"),
            dir.appendingPathComponent(TgGuideTextes.nomFichier),
        ]
        t.guide = TgGuideJoueur.load(extra: guideRoots, libellesExtra: guideLibRoots, fallback: true)
        t.manetteTextes = TgManetteTextes.load(extra: [
            dir.appendingPathComponent("fixtures/\(TgManetteTextes.nomFichier)"),
            dir.appendingPathComponent(TgManetteTextes.nomFichier),
        ])
        return t
    }

    /// Cherche le JSON : variable d'environnement, chemins fournis, puis emplacements habituels.
    public static func locate(extra roots: [URL] = []) -> URL? {
        var candidats: [URL] = []
        if let env = ProcessInfo.processInfo.environment["TG_INTERFACE_TEXTES"], !env.isEmpty {
            candidats.append(URL(fileURLWithPath: env))
        }
        candidats.append(contentsOf: roots)
        let fm = FileManager.default
        let cwd = URL(fileURLWithPath: fm.currentDirectoryPath, isDirectory: true)
        candidats.append(cwd.appendingPathComponent(nomFichier))
        /* contrib/interface/ (ce module) et contrib/textes/ (original, en lecture seule) */
        var dir = cwd
        for _ in 0..<8 {
            candidats.append(dir.appendingPathComponent(nomFichier))
            candidats.append(dir.appendingPathComponent("textes-interface.json"))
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
        if let u = Bundle.main.url(forResource: "textes-interface", withExtension: "json", subdirectory: "gilligan") {
            candidats.append(u)
        }
        if let u = Bundle.main.url(forResource: "textes-interface", withExtension: "json") {
            candidats.append(u)
        }
        for u in candidats {
            let resolved = u.standardizedFileURL
            if fm.isReadableFile(atPath: resolved.path) { return resolved }
        }
        return nil
    }

    public static func load(extra roots: [URL] = []) throws -> TgInterfaceTextes {
        guard let url = locate(extra: roots) else {
            throw NSError(domain: "TgInterfaceTextes", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Fichier \(nomFichier) introuvable (déposer une copie dans contrib/interface/ ou régler TG_INTERFACE_TEXTES).",
            ])
        }
        return try load(from: url)
    }

    /* ---------- Décodage ---------- */

    private struct Raw: Decodable {
        var version: Int
        var langue: String
        var max_caracteres: Int
        var titre: Titre
        var hud: Hud
        var menu: Menu
        var pause: [String]
        var game_over: [String]
        var record: [String]
        var astuces: [String]

        struct Titre: Decodable {
            var slogan: String
            var sous_titre: String
            var options: Options?
            struct Options: Decodable {
                var slogan: [String]?
                var sous_titre: [String]?
            }
        }
        struct Hud: Decodable {
            var score: String
            var lignes: String
            var niveau: String
            var prochaine_piece: String
            var prochaine_piece_court: String
            var prochaine_jello: String
            var record: String
            var jello: String
        }
        struct Menu: Decodable {
            var jouer: String
            var reprendre: String
            var quitter: String
            var credits: String
            var meilleurs_scores: String
            var retour: String?
        }
    }

    private init(raw: Raw) {
        version = raw.version
        langue = raw.langue
        maxCaracteres = raw.max_caracteres
        slogan = raw.titre.slogan
        sousTitre = raw.titre.sous_titre
        slogans = raw.titre.options?.slogan ?? [raw.titre.slogan]
        sousTitres = raw.titre.options?.sous_titre ?? [raw.titre.sous_titre]
        hudScore = raw.hud.score
        hudLignes = raw.hud.lignes
        hudNiveau = raw.hud.niveau
        hudProchaine = raw.hud.prochaine_piece
        hudProchaineCourt = raw.hud.prochaine_piece_court
        hudProchaineJello = raw.hud.prochaine_jello
        hudRecord = raw.hud.record
        hudJello = raw.hud.jello
        menuJouer = raw.menu.jouer
        menuReprendre = raw.menu.reprendre
        menuQuitter = raw.menu.quitter
        menuCredits = raw.menu.credits
        menuMeilleursScores = raw.menu.meilleurs_scores
        menuRetour = raw.menu.retour ?? "Retour"
        pause = raw.pause
        gameOver = raw.game_over
        record = raw.record
        astuces = raw.astuces
        sourceURL = nil
        top10 = nil
        credits = nil
        succes = nil
        optionsTextes = nil
        choixSons = nil
        guide = nil
        manetteTextes = nil
    }
}
