import CoreGraphics
import Foundation

public enum TgUiScreen: String, Equatable, Sendable, CaseIterable {
    case title
    case play
    case pause
    case over
    case credits
    case succes
    case options
    case commentJouer
}

public enum TgUiButton: String, Equatable, Sendable, CaseIterable {
    case jouer
    case succes
    case options
    case commentJouer    /* écran « Comment jouer » */
    case credits
    case retour          /* quitte le mode caché, ou ferme un overlay */
    case reprendre
    case titre           /* retour à l'écran titre Gilligan */
    case rejouer
    case musique
}

public enum TgUiCommand: Equatable, Sendable {
    case up
    case down
    case left            /* Options : diminuer / cycle arrière */
    case right           /* Options : augmenter / cycle avant */
    case confirm
    case cancel          /* Échap : overlay → écran précédent ; sinon signal de sortie */
    case pauseToggle     /* P */
    case click(CGPoint)
}

public enum TgUiAction: Equatable, Sendable {
    case none
    case startGame       /* JOUER / REJOUER : initialiser une partie */
    case exitMode        /* RETOUR vers Bloc-Fugeur 3D */
    case resume
}

public struct TgHudSnapshot: Equatable, Sendable {
    public var score: Int
    public var best: Int
    public var level: Int
    public var lines: Int
    public var jelloLocked: Int
    public var jelloFilled: Int
    public var nextPiece: Int          /* 1…7 */
    public var nextIsJello: Bool
    public var musicOn: Bool

    public init(
        score: Int = 0,
        best: Int = 0,
        level: Int = 0,
        lines: Int = 0,
        jelloLocked: Int = 0,
        jelloFilled: Int = 0,
        nextPiece: Int = 1,
        nextIsJello: Bool = false,
        musicOn: Bool = true
    ) {
        self.score = max(0, min(TgScoreRules.cap, score))
        self.best = max(0, min(TgScoreRules.cap, best))
        self.level = max(0, level)
        self.lines = max(0, lines)
        self.jelloLocked = max(0, jelloLocked)
        self.jelloFilled = max(0, jelloFilled)
        self.nextPiece = min(7, max(1, nextPiece))
        self.nextIsJello = nextIsJello
        self.musicOn = musicOn
    }

    public var record: Int { max(best, score) }
    public var scoreText: String { TgScoreRules.format(score) }
    public var recordText: String { TgScoreRules.format(record) }
}

/// Table des 10 meilleurs scores, même sémantique que `BfScores` (best + liste décroissante, sans doublon).
public struct TgScoreEntry: Equatable, Sendable {
    public var nom: String
    public var score: Int
    public var lignes: Int?
    public var niveau: Int?
    public var date: String?
    public var mode: String

    public static let nomDefaut = "???"
    public static let modeGilligan = "gilligan"
    public static let modeImporte = "importe"
    public static let videChamp = "—"

    public init(nom: String? = nil, score: Int, lignes: Int? = nil, niveau: Int? = nil, date: String? = nil, mode: String? = nil) {
        self.nom = Self.normaliserNom(nom)
        self.score = max(0, min(TgScoreRules.cap, score))
        self.lignes = lignes.map { max(0, $0) }
        self.niveau = niveau.map { max(0, $0) }
        let d = date?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.date = (d == nil || d!.isEmpty) ? nil : d
        if let mode, mode == Self.modeImporte || mode == Self.modeGilligan {
            self.mode = mode
        } else if self.lignes == nil && self.niveau == nil && self.date == nil {
            self.mode = Self.modeImporte
        } else {
            self.mode = Self.modeGilligan
        }
    }

    public static func normaliserNom(_ raw: String?) -> String {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nomDefaut }
        let up = trimmed.uppercased()
        if up.count <= 3 { return up }
        return String(up.prefix(3))
    }

    public var lignesAffichees: String { lignes.map { String($0) } ?? Self.videChamp }
    public var niveauAffiche: String { niveau.map { String($0) } ?? Self.videChamp }
    public var dateAffichee: String {
        guard let date, date.count >= 10 else { return Self.videChamp }
        return String(date.prefix(10))
    }

    /// Score desc.; à score égal, la plus ancienne devant (date nulle = plus ancienne).
    public static func avant(_ a: TgScoreEntry, _ b: TgScoreEntry) -> Bool {
        if a.score != b.score { return a.score > b.score }
        let da = a.date ?? ""
        let db = b.date ?? ""
        if da != db { return da < db }
        return false
    }
}

/// Top 10 détaillé (`meilleurs_scores` de `gilligan-sauvegarde.json`).
/// On ne lit/écrit jamais le fichier réel ici : seulement des fixtures et des chaînes.
public struct TgHighScores: Equatable, Sendable {
    public static let maxCount = TgScoreRules.tableMax
    public var entries: [TgScoreEntry]
    public var best: Int
    /// Rang 1-based de la dernière insertion, ou 0 si le score n'est pas entré.
    public var lastRank: Int

    public init(entries: [TgScoreEntry] = [], best: Int = 0, lastRank: Int = 0) {
        let cleaned = entries.filter { $0.score > 0 }
        let tries = cleaned.sorted { TgScoreEntry.avant($0, $1) }
        self.entries = Array(tries.prefix(Self.maxCount))
        self.best = max(best, self.entries.first?.score ?? 0)
        self.lastRank = lastRank
    }

    /// Import simplifié (scores seuls → mode `importe`, autres champs nuls).
    public init(scores: [Int], best: Int = 0, lastRank: Int = 0) {
        self.init(
            entries: scores.filter { $0 > 0 }.map { TgScoreEntry(score: $0, mode: TgScoreEntry.modeImporte) },
            best: best,
            lastRank: lastRank
        )
    }

    public var scores: [Int] { entries.map(\.score) }

    /// Ajoute une entrée détaillée. À score égal, l'existante (plus ancienne) reste devant.
    @discardableResult
    public mutating func add(_ entry: TgScoreEntry) -> Int {
        lastRank = 0
        guard entry.score > 0 else { return 0 }
        if entry.score > best { best = entry.score }
        var next = entries
        next.append(entry)
        next.sort { TgScoreEntry.avant($0, $1) }
        if next.count > Self.maxCount { next = Array(next.prefix(Self.maxCount)) }
        entries = next
        if let i = entries.firstIndex(of: entry) {
            lastRank = i + 1
            return lastRank
        }
        lastRank = 0
        return 0
    }

    @discardableResult
    public mutating func add(score: Int, nom: String? = nil, lignes: Int? = nil, niveau: Int? = nil, date: String? = nil, mode: String = TgScoreEntry.modeGilligan) -> Int {
        add(TgScoreEntry(nom: nom, score: score, lignes: lignes, niveau: niveau, date: date, mode: mode))
    }

    /// Compat. tests / import : score seul, mode `importe`.
    @discardableResult
    public mutating func add(_ score: Int) -> Int {
        add(score: score, mode: TgScoreEntry.modeImporte)
    }

    /// Format historique `gilligan-scores.txt`.
    public func serializeLegacy() -> String {
        var lines = ["best \(best)"]
        for e in entries { lines.append("score \(e.score)") }
        return lines.joined(separator: "\n") + "\n"
    }

    public static func parseLegacy(_ text: String) -> TgHighScores {
        var best = 0
        var scores: [Int] = []
        for raw in text.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            let parts = raw.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard parts.count >= 2, let val = Int(parts[1]) else { continue }
            if parts[0] == "best" {
                if val > best { best = val }
            } else if parts[0] == "score", val > 0 {
                scores.append(val)
            }
        }
        return TgHighScores(scores: scores, best: best)
    }

    /// Décode `meilleurs_scores` d'une sauvegarde JSON (fixture ou, plus tard, lecture seule du fichier réel).
    public static func parseSauvegarde(_ data: Data) throws -> TgHighScores {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "TgHighScores", code: 1, userInfo: [NSLocalizedDescriptionKey: "JSON racine invalide"])
        }
        return parseMeilleurs(root["meilleurs_scores"])
    }

    public static func parseSauvegarde(texte: String) throws -> TgHighScores {
        guard let data = texte.data(using: .utf8) else {
            throw NSError(domain: "TgHighScores", code: 2, userInfo: [NSLocalizedDescriptionKey: "encodage"])
        }
        return try parseSauvegarde(data)
    }

    public static func parseSauvegarde(url: URL) throws -> TgHighScores {
        try parseSauvegarde(try Data(contentsOf: url))
    }

    public static func parseMeilleurs(_ raw: Any?) -> TgHighScores {
        guard let list = raw as? [[String: Any]] else { return TgHighScores() }
        var entries: [TgScoreEntry] = []
        for item in list {
            let score = (item["score"] as? Int) ?? (item["score"] as? NSNumber)?.intValue ?? 0
            let lignes = intOuNul(item["lignes"])
            let niveau = intOuNul(item["niveau"])
            let date = item["date"] as? String
            let nom = item["nom"] as? String
            let mode = item["mode"] as? String
            entries.append(TgScoreEntry(nom: nom, score: score, lignes: lignes, niveau: niveau, date: date, mode: mode))
        }
        return TgHighScores(entries: entries)
    }

    /// Sérialise uniquement la clé `meilleurs_scores` (pour tests / fixtures, pas le fichier réel).
    public func serializeMeilleurs() -> [[String: Any]] {
        entries.map { e in
            var d: [String: Any] = ["nom": e.nom, "score": e.score, "mode": e.mode]
            d["lignes"] = e.lignes as Any? ?? NSNull()
            d["niveau"] = e.niveau as Any? ?? NSNull()
            d["date"] = e.date as Any? ?? NSNull()
            return d
        }
    }

    private static func intOuNul(_ v: Any?) -> Int? {
        if v == nil || v is NSNull { return nil }
        if let i = v as? Int { return i }
        if let n = v as? NSNumber { return n.intValue }
        return nil
    }
}

public struct TgTop10Textes: Equatable, Sendable {
    public var titre: String
    public var rang: String
    public var nom: String
    public var score: String
    public var lignes: String
    public var niveau: String
    public var date: String
    public var vide: String
    public var nouveau: String
    public var taPlace: String
    public var aide: String
    public var naufrage: String
    public var videChamp: String
    public var sourceURL: URL?

    public static let nomFichier = "meilleurs-scores-libelles.json"

    public var chainesAffichees: [String] {
        [titre, rang, nom, score, lignes, niveau, date, vide, nouveau, taPlace, aide, naufrage, videChamp]
    }

    public var depassentLaLimite: [String] {
        chainesAffichees.filter { $0.count > TgInterfaceTextes.maxCaracteresAttendu }
    }

    public static func load(from url: URL) throws -> TgTop10Textes {
        let data = try Data(contentsOf: url)
        guard let d = try JSONSerialization.jsonObject(with: data) as? [String: String] else {
            throw NSError(domain: "TgTop10Textes", code: 1, userInfo: [NSLocalizedDescriptionKey: "JSON libellés invalide"])
        }
        func req(_ k: String) throws -> String {
            guard let v = d[k] else {
                throw NSError(domain: "TgTop10Textes", code: 2, userInfo: [NSLocalizedDescriptionKey: "clé manquante: \(k)"])
            }
            return v
        }
        var t = TgTop10Textes(
            titre: try req("titre"), rang: try req("rang"), nom: try req("nom"),
            score: try req("score"), lignes: try req("lignes"), niveau: try req("niveau"),
            date: try req("date"), vide: try req("vide"), nouveau: try req("nouveau"),
            taPlace: try req("ta_place"), aide: try req("aide"), naufrage: d["naufrage"] ?? "NAUFRAGE !",
            videChamp: d["vide_champ"] ?? "—"
        )
        t.sourceURL = url
        return t
    }

    public static func locate(extra roots: [URL] = []) -> URL? {
        var candidats = roots
        if let env = ProcessInfo.processInfo.environment["TG_INTERFACE_TOP10"], !env.isEmpty {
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

    public static func load(extra roots: [URL] = []) throws -> TgTop10Textes {
        guard let url = locate(extra: roots) else {
            throw NSError(domain: "TgTop10Textes", code: 3, userInfo: [NSLocalizedDescriptionKey: "Fichier \(nomFichier) introuvable (fixtures/)."])
        }
        return try load(from: url)
    }
}

public struct TgUiButtonFrame: Equatable, Sendable {
    public var id: TgUiButton
    public var title: String
    public var rect: CGRect
}

public struct TgUiLayout: Equatable {
    public var bounds: CGRect
    public var cell: CGFloat
    public var well: CGRect
    public var wellFrame: CGRect
    public var leftPanel: CGRect
    public var nextPanel: CGRect
    public var helpOrigin: CGPoint
    public var overlayCard: CGRect
    public var buttons: [TgUiButtonFrame]

    /// Géométrie alignée sur `GilliganView.drawPlay` (vue retournée, y vers le bas).
    public static func make(bounds: CGRect, screen: TgUiScreen, musicOn: Bool = true, textes: TgInterfaceTextes) -> TgUiLayout {
        let b = bounds
        let cs = min(b.height * 0.84 / 20, b.width * 0.5 / 10)
        let wellW = cs * 10
        let wellH = cs * 20
        let wx = b.midX - wellW / 2
        let wy = b.height * 0.07
        let well = CGRect(x: wx, y: wy, width: wellW, height: wellH)
        let wellFrame = CGRect(x: wx - cs * 0.35, y: wy - cs * 0.35, width: wellW + cs * 0.7, height: wellH + cs * 0.7)
        let px = wx - cs * 7.6
        let left = CGRect(x: px, y: wy, width: cs * 6.6, height: cs * 10.45)
        let rx = wx + wellW + cs
        let next = CGRect(x: rx, y: wy, width: cs * 6, height: cs * 5)
        let help = CGPoint(x: rx, y: next.maxY + cs * 0.6)

        let ids = buttons(for: screen)
        if screen == .pause {
            /* Menu pause : titre PAUSE en blocs 3D, puis boutons centrés ; marges haut = bas, gauche = droite (50-50). */
            let btnH: CGFloat = max(34, cs * 1.05)
            let gapP: CGFloat = max(8, cs * 0.22)
            let pad: CGFloat = pausePad(cs)
            let cardW = min(b.width * 0.52, max(420, cs * 14))
            let pile = CGFloat(ids.count) * btnH + CGFloat(max(0, ids.count - 1)) * gapP
            let cardH = pad + pauseEntete(cs) + pile + pad
            let card = CGRect(x: b.midX - cardW / 2, y: b.midY - cardH / 2, width: cardW, height: cardH)
            let bw = cardW - cs * 1.6
            var y = card.minY + pad + pauseEntete(cs)
            var framesP: [TgUiButtonFrame] = []
            for id in ids {
                framesP.append(TgUiButtonFrame(id: id, title: textes.libelle(id, musicOn: musicOn), rect: CGRect(x: card.midX - bw / 2, y: y, width: bw, height: btnH)))
                y += btnH + gapP
            }
            return TgUiLayout(bounds: b, cell: cs, well: well, wellFrame: wellFrame, leftPanel: left, nextPanel: next, helpOrigin: help, overlayCard: card, buttons: framesP)
        }
        let large = (screen == .over || screen == .succes || screen == .credits || screen == .options || screen == .commentJouer)
        let cardW = min(b.width * (screen == .succes ? 0.70 : (screen == .over ? 0.72 : (screen == .credits || screen == .options || screen == .commentJouer ? 0.62 : 0.52))), max(420, cs * (large ? 20 : 14)))
        let btnH: CGFloat = max(36, cs * 1.15)
        let gap: CGFloat = max(10, cs * 0.28)
        let titleH: CGFloat = (screen == .credits || screen == .succes || screen == .options || screen == .commentJouer) ? cs * 1.8 : (screen == .over ? cs * 3.6 : cs * 2.2)
        let listH: CGFloat = screen == .over ? cs * 9.4 : ((screen == .credits || screen == .succes || screen == .options || screen == .commentJouer) ? min(b.height * 0.62, cs * 14) : 0)
        let cardH = titleH + listH + CGFloat(ids.count) * (btnH + gap) + cs * 1.2
        let card = CGRect(x: b.midX - cardW / 2, y: b.midY - cardH / 2, width: cardW, height: cardH)

        var frames: [TgUiButtonFrame] = []
        let bw = cardW - cs * 1.6
        var by = card.maxY - cs * 0.6 - btnH
        if screen == .title {
            /* Sur le titre, les boutons sont sous le logo, pas dans une carte trop haute. */
            let tw = min(b.width * 0.42, 520 as CGFloat)
            let th = btnH
            var ty = b.height * 0.530
            for id in ids {
                let r = CGRect(x: b.midX - tw / 2, y: ty, width: tw, height: th)
                frames.append(TgUiButtonFrame(id: id, title: textes.libelle(id, musicOn: musicOn), rect: r))
                ty += th + gap * 0.92
            }
            return TgUiLayout(
                bounds: b, cell: cs, well: well, wellFrame: wellFrame,
                leftPanel: left, nextPanel: next, helpOrigin: help,
                overlayCard: CGRect(x: b.midX - tw / 2, y: b.height * 0.18, width: tw, height: b.height * 0.4),
                buttons: frames
            )
        }
        for id in ids.reversed() {
            let r = CGRect(x: card.midX - bw / 2, y: by, width: bw, height: btnH)
            frames.append(TgUiButtonFrame(id: id, title: textes.libelle(id, musicOn: musicOn), rect: r))
            by -= btnH + gap
        }
        frames.reverse()
        return TgUiLayout(
            bounds: b, cell: cs, well: well, wellFrame: wellFrame,
            leftPanel: left, nextPanel: next, helpOrigin: help,
            overlayCard: card, buttons: frames
        )
    }

    /// Marge intérieure du menu pause (identique en haut et en bas).
    public static func pausePad(_ cs: CGFloat) -> CGFloat { cs * 0.7 }
    /// Taille d'un bloc du mot PAUSE.
    public static func pauseBloc(_ cs: CGFloat) -> CGFloat { cs * 0.30 }
    /// En-tête du menu pause : mot en blocs (5 rangs + relief), phrase, ligne d'aide.
    public static func pauseEntete(_ cs: CGFloat) -> CGFloat { pauseBloc(cs) * 5 + cs * 0.3 + cs * 0.8 + cs * 0.55 }

    public static func buttons(for screen: TgUiScreen) -> [TgUiButton] {
        switch screen {
        case .title: return [.jouer, .commentJouer, .succes, .options, .credits, .retour]
        case .play: return []
        case .pause: return [.reprendre, .musique, .options, .commentJouer, .succes, .credits, .titre, .retour]
        case .over: return [.rejouer, .titre, .retour]
        case .credits, .succes, .options, .commentJouer: return [.retour]
        }
    }

    public func button(at p: CGPoint) -> TgUiButton? {
        buttons.first(where: { $0.rect.contains(p) })?.id
    }

    public func button(_ id: TgUiButton) -> TgUiButtonFrame? {
        buttons.first(where: { $0.id == id })
    }
}
