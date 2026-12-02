import Foundation
import CoreGraphics

/// Version globale des sons ElevenLabs (même sémantique que `TgSonsVersion` dans macos/).
public enum TgOptionsSonsVersion: String, Equatable, Sendable, CaseIterable {
    case v1, v2, mix
}

/// Taille du texte de l'interface (normale = 1.0, grande = 1.28).
public enum TgTailleTexte: String, Equatable, Sendable, CaseIterable {
    case normale, grande
    public var facteur: CGFloat { self == .grande ? 1.28 : 1.0 }
}

/// Une ligne de l'écran Options (focus + ← →).
public enum TgOptionLigne: Int, Equatable, Sendable, CaseIterable {
    case volumeMusique
    case volumeEffets
    case sonsVersion
    case choixForces     /* lecture seule : résumé des entrées non nulles de choix.json */
    case vent
    case ombresFeuilles
    case feuilles
    case afficheFPS
    case paletteDaltonienne
    case tailleTexte
    case commentJouer      /* navigation : ouvre l'écran Comment jouer */
    case das              /* délai auto-déplacement manette (gauche/droite) */
    case vibration        /* retour haptique lignes / Tetris */
}

/// Réglages de l'écran Options. Tests : aucun écriture vers le fichier réel.
public struct TgOptions: Equatable, Sendable {
    public var volumeMusique: Float
    public var volumeEffets: Float
    public var sonsVersion: TgOptionsSonsVersion
    public var ventActif: Bool
    public var ombresFeuilles: Bool
    public var feuilles: Bool
    public var afficheFPS: Bool
    public var paletteDaltonienne: Bool
    public var tailleTexte: TgTailleTexte
    public var das: TgDasProfil
    public var vibrationManette: Bool

    public static let pasVolume: Float = 0.05

    public init(
        volumeMusique: Float = 0.8,
        volumeEffets: Float = 0.8,
        sonsVersion: TgOptionsSonsVersion = .v1,
        ventActif: Bool = true,
        ombresFeuilles: Bool = true,
        feuilles: Bool = true,
        afficheFPS: Bool = false,
        paletteDaltonienne: Bool = false,
        tailleTexte: TgTailleTexte = .normale,
        das: TgDasProfil = .normal,
        vibrationManette: Bool = true
    ) {
        self.volumeMusique = Self.borneVolume(volumeMusique)
        self.volumeEffets = Self.borneVolume(volumeEffets)
        self.sonsVersion = sonsVersion
        self.ventActif = ventActif
        self.ombresFeuilles = ombresFeuilles
        self.feuilles = feuilles
        self.afficheFPS = afficheFPS
        self.paletteDaltonienne = paletteDaltonienne
        self.tailleTexte = tailleTexte
        self.das = das
        self.vibrationManette = vibrationManette
    }

    public mutating func cycleTaille(_ sens: Int) {
        let all = TgTailleTexte.allCases
        let i = all.firstIndex(of: tailleTexte) ?? 0
        let n = all.count
        tailleTexte = all[(i + (sens >= 0 ? 1 : n - 1)) % n]
    }

    public static func borneVolume(_ v: Float) -> Float {
        max(0, min(1, v))
    }

    public mutating func ajusterVolumeMusique(_ delta: Float) {
        volumeMusique = Self.borneVolume(volumeMusique + delta)
    }

    public mutating func ajusterVolumeEffets(_ delta: Float) {
        volumeEffets = Self.borneVolume(volumeEffets + delta)
    }

    public mutating func cycleSons(_ sens: Int) {
        let all = TgOptionsSonsVersion.allCases
        let i = all.firstIndex(of: sonsVersion) ?? 0
        let n = all.count
        sonsVersion = all[(i + (sens >= 0 ? 1 : n - 1)) % n]
    }

    public mutating func cycleDas(_ sens: Int) {
        let all = TgDasProfil.allCases
        let i = all.firstIndex(of: das) ?? 0
        let n = all.count
        das = all[(i + (sens >= 0 ? 1 : n - 1)) % n]
    }

    /// Applique ← / → / Entrée sur une ligne. `choixForces` est en lecture seule.
    public mutating func regler(_ ligne: TgOptionLigne, delta: Int) {
        let pas = Float(delta) * Self.pasVolume
        switch ligne {
        case .volumeMusique: ajusterVolumeMusique(pas)
        case .volumeEffets: ajusterVolumeEffets(pas)
        case .sonsVersion: cycleSons(delta)
        case .choixForces: break
        case .vent: if delta != 0 { ventActif.toggle() }
        case .ombresFeuilles: if delta != 0 { ombresFeuilles.toggle() }
        case .feuilles: if delta != 0 { feuilles.toggle() }
        case .afficheFPS: if delta != 0 { afficheFPS.toggle() }
        case .paletteDaltonienne: if delta != 0 { paletteDaltonienne.toggle() }
        case .tailleTexte: cycleTaille(delta)
        case .commentJouer: break
        case .das: cycleDas(delta)
        case .vibration: if delta != 0 { vibrationManette.toggle() }
        }
    }

    public func volumePourcent(_ v: Float) -> String {
        "\(Int((v * 100).rounded())) %"
    }
}

/// Libellés de l'écran Options (≤ 32 caractères), fixture `options-libelles.json`.
public struct TgOptionsTextes: Equatable, Sendable {
    public var titre: String
    public var bouton: String
    public var volumeMusique: String
    public var volumeEffets: String
    public var sonsVersion: String
    public var versionV1: String
    public var versionV2: String
    public var versionMix: String
    public var saufForces: String
    public var choixForces: String
    public var choixAucun: String
    public var choixUn: String
    public var choixPlusieurs: String
    public var vent: String
    public var ombresFeuilles: String
    public var feuilles: String
    public var afficheFPS: String
    public var oui: String
    public var non: String
    public var aide: String
    public var aideCourte: String
    public var paletteDalton: String
    public var tailleTexte: String
    public var tailleNormale: String
    public var tailleGrande: String
    public var commentJouer: String
    public var sourceURL: URL?

    public static let nomFichier = "options-libelles.json"

    public static let secours = TgOptionsTextes(
        titre: "OPTIONS", bouton: "Options",
        volumeMusique: "Volume de la musique", volumeEffets: "Volume des bruitages",
        sonsVersion: "Voix et sons", versionV1: "v1", versionV2: "v2", versionMix: "mix",
        saufForces: "sauf les sons forcés", choixForces: "Sons forcés",
        choixAucun: "Aucun son forcé", choixUn: "1 son forcé", choixPlusieurs: "%d sons forcés",
        vent: "Végétation au vent", ombresFeuilles: "Ombres des feuilles",
        feuilles: "Feuilles tropicales", afficheFPS: "Afficher les FPS",
        oui: "oui", non: "non",
        aide: "← → : ajuster  ⌫ : retour", aideCourte: "← → ajuster  ⌫ retour",
        paletteDalton: "Couleurs pour daltoniens", tailleTexte: "Taille du texte",
        tailleNormale: "normale", tailleGrande: "grande", commentJouer: "Comment jouer"
    )

    public var chainesAffichees: [String] {
        [titre, bouton, volumeMusique, volumeEffets, sonsVersion, versionV1, versionV2, versionMix,
         saufForces, choixForces, choixAucun, choixUn, choixPlusieurs.replacingOccurrences(of: "%d", with: "99"),
         vent, ombresFeuilles, feuilles, afficheFPS, oui, non, aide, aideCourte,
         paletteDalton, tailleTexte, tailleNormale, tailleGrande, commentJouer]
    }

    public var depassentLaLimite: [String] {
        chainesAffichees.filter { $0.count > TgInterfaceTextes.maxCaracteresAttendu }
    }

    public func libelleVersion(_ v: TgOptionsSonsVersion) -> String {
        switch v {
        case .v1: return versionV1
        case .v2: return versionV2
        case .mix: return versionMix
        }
    }

    public func libelleTaille(_ v: TgTailleTexte) -> String {
        switch v {
        case .normale: return tailleNormale
        case .grande: return tailleGrande
        }
    }

    public func ouiNon(_ b: Bool) -> String { b ? oui : non }

    public func resumeChoix(nombre: Int) -> String {
        if nombre <= 0 { return choixAucun }
        if nombre == 1 { return choixUn }
        return choixPlusieurs.replacingOccurrences(of: "%d", with: "\(nombre)")
    }

    public static func load(from url: URL) throws -> TgOptionsTextes {
        let data = try Data(contentsOf: url)
        guard let d = try JSONSerialization.jsonObject(with: data) as? [String: String] else {
            throw NSError(domain: "TgOptionsTextes", code: 1, userInfo: [NSLocalizedDescriptionKey: "JSON libellés options invalide"])
        }
        func val(_ k: String, _ def: String) -> String { d[k] ?? def }
        var t = TgOptionsTextes(
            titre: val("titre", secours.titre),
            bouton: val("bouton", secours.bouton),
            volumeMusique: val("volume_musique", secours.volumeMusique),
            volumeEffets: val("volume_effets", secours.volumeEffets),
            sonsVersion: val("sons_version", secours.sonsVersion),
            versionV1: val("version_v1", secours.versionV1),
            versionV2: val("version_v2", secours.versionV2),
            versionMix: val("version_mix", secours.versionMix),
            saufForces: val("sauf_forces", secours.saufForces),
            choixForces: val("choix_forces", secours.choixForces),
            choixAucun: val("choix_aucun", secours.choixAucun),
            choixUn: val("choix_un", secours.choixUn),
            choixPlusieurs: val("choix_plusieurs", secours.choixPlusieurs),
            vent: val("vent", secours.vent),
            ombresFeuilles: val("ombres_feuilles", secours.ombresFeuilles),
            feuilles: val("feuilles", secours.feuilles),
            afficheFPS: val("affiche_fps", secours.afficheFPS),
            oui: val("oui", secours.oui),
            non: val("non", secours.non),
            aide: val("aide", secours.aide),
            aideCourte: val("aide_courte", secours.aideCourte),
            paletteDalton: val("palette_dalton", secours.paletteDalton),
            tailleTexte: val("taille_texte", secours.tailleTexte),
            tailleNormale: val("taille_normale", secours.tailleNormale),
            tailleGrande: val("taille_grande", secours.tailleGrande),
            commentJouer: val("comment_jouer", secours.commentJouer)
        )
        t.sourceURL = url
        return t
    }

    public static func locate(extra roots: [URL] = []) -> URL? {
        /* 1) Bundle du jeu (macos/gilligan-assets copié dans Resources/gilligan) en premier. */
        var candidats: [URL] = []
        let fm = FileManager.default
        if let u = Bundle.main.url(forResource: "options-libelles", withExtension: "json", subdirectory: "gilligan") {
            candidats.append(u)
        }
        if let u = Bundle.main.url(forResource: "options-libelles", withExtension: "json") {
            candidats.append(u)
        }
        if let exe = Bundle.main.executableURL?.deletingLastPathComponent() {
            candidats.append(exe.appendingPathComponent("../Resources/gilligan/\(nomFichier)"))
            candidats.append(exe.appendingPathComponent("gilligan/\(nomFichier)"))
        }
        /* 2) Fixtures et chemins de dev (tests, maquettes) : seulement si le bundle n'en a pas. */
        if let env = ProcessInfo.processInfo.environment["TG_INTERFACE_OPTIONS_LIBELLES"], !env.isEmpty {
            candidats.append(URL(fileURLWithPath: env))
        }
        candidats.append(contentsOf: roots)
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

    public static func load(extra roots: [URL] = []) -> TgOptionsTextes {
        if let url = locate(extra: roots), let t = try? load(from: url) { return t }
        return .secours
    }
}

/// Entrée forcée (non nulle) lue dans `audio-review/choix.json` (lecture seule).
public struct TgChoixForce: Equatable, Sendable {
    public var item: String
    public var version: String
    public init(item: String, version: String) {
        self.item = item
        self.version = version
    }

    /// Affichage ≤ 32 caractères : « item : v2 », nom tronqué au besoin.
    public var ligneAffichee: String {
        let suf = " : \(version)"
        let maxNom = max(1, TgInterfaceTextes.maxCaracteresAttendu - suf.count)
        var nom = item
        if nom.count > maxNom {
            nom = String(nom.prefix(maxNom - 1)) + "…"
        }
        let s = nom + suf
        return s.count <= TgInterfaceTextes.maxCaracteresAttendu ? s : String(s.prefix(TgInterfaceTextes.maxCaracteresAttendu))
    }
}

public struct TgChoixSons: Equatable, Sendable {
    public var forces: [TgChoixForce]
    public var sourceURL: URL?
    public var totalEntrees: Int

    public init(forces: [TgChoixForce] = [], sourceURL: URL? = nil, totalEntrees: Int = 0) {
        self.forces = forces
        self.sourceURL = sourceURL
        self.totalEntrees = totalEntrees
    }

    public static let nomFichier = "choix.json"

    public static func load(from url: URL) throws -> TgChoixSons {
        let data = try Data(contentsOf: url)
        guard let raw = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let table = raw["choix"] as? [String: Any] else {
            throw NSError(domain: "TgChoixSons", code: 1, userInfo: [NSLocalizedDescriptionKey: "choix.json illisible ou sans objet « choix »"])
        }
        var forces: [TgChoixForce] = []
        for k in table.keys.sorted() {
            if let s = table[k] as? String, s == "v1" || s == "v2" {
                forces.append(TgChoixForce(item: k, version: s))
            }
        }
        return TgChoixSons(forces: forces, sourceURL: url, totalEntrees: table.count)
    }

    /// Cherche le JSON (original `audio-review/choix.json` en lecture seule, ou une copie/fixture).
    public static func locate(extra roots: [URL] = []) -> URL? {
        var candidats: [URL] = []
        if let env = ProcessInfo.processInfo.environment["TG_SONS_CHOIX"], !env.isEmpty {
            candidats.append(URL(fileURLWithPath: env))
        }
        candidats.append(contentsOf: roots)
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        candidats.append(home.appendingPathComponent("TetrisGilligan/audio-review/choix.json"))
        var dir = URL(fileURLWithPath: fm.currentDirectoryPath, isDirectory: true)
        for _ in 0..<8 {
            candidats.append(dir.appendingPathComponent(nomFichier))
            candidats.append(dir.appendingPathComponent("fixtures/\(nomFichier)"))
            candidats.append(dir.appendingPathComponent("contrib/interface/fixtures/\(nomFichier)"))
            candidats.append(dir.appendingPathComponent("audio-review/\(nomFichier)"))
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

    public static func load(extra roots: [URL] = []) -> TgChoixSons {
        if let url = locate(extra: roots), let c = try? load(from: url) { return c }
        return TgChoixSons()
    }
}

/// Persistance des options. Les tests fournissent un URL temporaire : on n'écrit jamais le fichier réel.
public enum TgOptionsStore {
    public static let nomFichier = "gilligan-options.json"

    /// Chemin proposé après intégration (le prototype de test ne l'utilise pas).
    public static func urlReelPropose() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Bloc-Fugeur3D-Gilligan/\(nomFichier)")
    }

    public static func load(from url: URL) throws -> TgOptions {
        let data = try Data(contentsOf: url)
        guard let raw = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "TgOptionsStore", code: 1, userInfo: [NSLocalizedDescriptionKey: "JSON options invalide"])
        }
        func flt(_ k: String, _ def: Float) -> Float {
            if let n = raw[k] as? Double { return Float(n) }
            if let n = raw[k] as? NSNumber { return n.floatValue }
            return def
        }
        func bit(_ k: String, _ def: Bool) -> Bool {
            if let b = raw[k] as? Bool { return b }
            return def
        }
        let ver: TgOptionsSonsVersion
        if let s = raw["sons_version"] as? String, let v = TgOptionsSonsVersion(rawValue: s) { ver = v }
        else { ver = .v1 }
        return TgOptions(
            volumeMusique: flt("volume_musique", 0.8),
            volumeEffets: flt("volume_effets", 0.8),
            sonsVersion: ver,
            ventActif: bit("vent", true),
            ombresFeuilles: bit("ombres_feuilles", true),
            feuilles: bit("feuilles", true),
            afficheFPS: bit("affiche_fps", false),
            paletteDaltonienne: bit("palette_dalton", false),
            tailleTexte: (raw["taille_texte"] as? String).flatMap(TgTailleTexte.init(rawValue:)) ?? .normale,
            das: (raw["das"] as? String).flatMap(TgDasProfil.init(rawValue:)) ?? .normal,
            vibrationManette: bit("vibration", true)
        )
    }

    public static func serialize(_ o: TgOptions) -> [String: Any] {
        [
            "volume_musique": Double(o.volumeMusique),
            "volume_effets": Double(o.volumeEffets),
            "sons_version": o.sonsVersion.rawValue,
            "vent": o.ventActif,
            "ombres_feuilles": o.ombresFeuilles,
            "feuilles": o.feuilles,
            "affiche_fps": o.afficheFPS,
            "palette_dalton": o.paletteDaltonienne,
            "taille_texte": o.tailleTexte.rawValue,
            "das": o.das.rawValue,
            "vibration": o.vibrationManette,
        ]
    }

    public static func save(_ o: TgOptions, to url: URL) throws {
        let data = try JSONSerialization.data(withJSONObject: serialize(o), options: [.prettyPrinted, .sortedKeys])
        try data.write(to: url, options: .atomic)
    }
}
