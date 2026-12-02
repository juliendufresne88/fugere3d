// Intégration ElevenLabs : les deux versions sont dans Resources/elevenlabs/{v1,v2}/.
// Défaut : v1. Réglage global sans recompiler : TG_SONS_VERSION=v2 ou mix.
// Choix élément par élément : audio-review/choix.json (lu s'il est rempli ; les null suivent le global).
import Foundation

enum TgSonsVersion: String, Sendable, Equatable {
    case v1, v2, mix
}

struct TgElevenItem: Decodable, Sendable, Equatable {
    var item: String
    var scene: String
    var type: String
    var boucle: Bool
    var systeme: String          // TgSfxEvent | GagAudioEvent | GilliganSounds | MusiqueScene
    var cle: String
    var horloge: String?
    var debut: Double?
    var fin: Double?
}

struct TgElevenMapping: Decodable, Sendable {
    var version: Int
    var items: [TgElevenItem]
    static func charger(_ url: URL) throws -> TgElevenMapping {
        try JSONDecoder().decode(TgElevenMapping.self, from: Data(contentsOf: url))
    }
}

/// Lecture et validation du fichier de choix de Julien (partiel accepté).
struct TgElevenChoix: Sendable {
    enum Valeur: String, Sendable { case v1, v2 }
    var choix: [String: Valeur] = [:]      // éléments explicitement choisis
    var manquants: [String] = []           // éléments encore à null (ou absents)
    var erreurs: [String] = []             // valeurs invalides, éléments inconnus
    var total = 0
    var complet: Bool { erreurs.isEmpty && manquants.isEmpty && choix.count == total && total > 0 }

    static func lire(_ data: Data, mapping: TgElevenMapping) -> TgElevenChoix {
        var r = TgElevenChoix()
        r.total = mapping.items.count
        guard let racine = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let table = racine["choix"] as? [String: Any] else {
            r.erreurs.append("choix.json illisible ou sans objet « choix »")
            r.manquants = mapping.items.map(\.item)
            return r
        }
        let connus = Set(mapping.items.map(\.item))
        for k in table.keys.sorted() where !connus.contains(k) { r.erreurs.append("élément inconnu : \(k)") }
        for it in mapping.items {
            switch table[it.item] {
            case nil, is NSNull: r.manquants.append(it.item)
            case let s as String:
                if let v = Valeur(rawValue: s) { r.choix[it.item] = v } else { r.erreurs.append("\(it.item) : valeur « \(s) » (attendu null, v1 ou v2)") }
            default: r.erreurs.append("\(it.item) : valeur non textuelle")
            }
        }
        return r
    }

    func fichierSource(_ it: TgElevenItem, version: Valeur? = nil) -> String? {
        let v = version ?? choix[it.item]
        guard let v else { return nil }
        return "\(it.scene)/\(it.item)_\(v.rawValue).mp3"
    }
}

struct TgElevenManifeste: Decodable, Sendable {
    var complet: Bool
    var deuxVersions: Bool?
    var items: [String: Entree]
    enum CodingKeys: String, CodingKey { case complet, deuxVersions = "deux_versions", items }
    struct Entree: Decodable, Sendable {
        var fichierV1: String
        var fichierV2: String
        var systeme: String
        var cle: String
        var dureeV1: Double?
        var dureeV2: Double?
        var choix: String?
        enum CodingKeys: String, CodingKey {
            case fichierV1 = "fichier_v1"
            case fichierV2 = "fichier_v2"
            case systeme, cle
            case dureeV1 = "duree_v1"
            case dureeV2 = "duree_v2"
            case choix
        }
    }
}

/// Côté jeu : fournit l'URL v1/v2/mix dès que les 120 fichiers sont dans le bundle.
enum TgElevenAudio {
    enum Etat: Equatable, Sendable { case inactif(String), pret(Int) }

    /// Surcharges pour les tests (remettre à nil / resetSurcharges après usage).
    nonisolated(unsafe) static var surchargeVersion: TgSonsVersion?
    nonisolated(unsafe) static var surchargeChoix: [String: TgSonsVersion]?
    nonisolated(unsafe) static var mélangeV2: () -> Bool = { Bool.random() }
    nonisolated(unsafe) static var surchargeResources: URL?

    static func resetSurcharges() {
        surchargeVersion = nil
        surchargeChoix = nil
        mélangeV2 = { Bool.random() }
        surchargeResources = nil
    }

    static func versionGlobale() -> TgSonsVersion {
        if let s = surchargeVersion { return s }
        switch ProcessInfo.processInfo.environment["TG_SONS_VERSION"]?.lowercased() {
        case "v2": return .v2
        case "mix", "mélange", "melange": return .mix
        default: return .v1
        }
    }

    static func dossier(_ resources: URL?) -> URL? {
        let r = resources ?? surchargeResources ?? Bundle.main.resourceURL
        return r?.appendingPathComponent("elevenlabs", isDirectory: true)
    }

    static func manifeste(_ resources: URL? = nil) -> TgElevenManifeste? {
        guard let d = dossier(resources),
              let data = try? Data(contentsOf: d.appendingPathComponent("manifest.json")) else { return nil }
        return try? JSONDecoder().decode(TgElevenManifeste.self, from: data)
    }

    static func etat(_ resources: URL? = nil, attendu: Int = 60) -> Etat {
        guard let m = manifeste(resources) else { return .inactif("aucun manifeste ElevenLabs dans le bundle") }
        guard m.complet, m.items.count == attendu else { return .inactif("manifeste incomplet (\(m.items.count)/\(attendu))") }
        let d = dossier(resources)!
        var absents = 0
        for e in m.items.values {
            if !FileManager.default.fileExists(atPath: d.appendingPathComponent(e.fichierV1).path) { absents += 1 }
            if !FileManager.default.fileExists(atPath: d.appendingPathComponent(e.fichierV2).path) { absents += 1 }
        }
        if absents > 0 { return .inactif("\(absents) fichier(s) absent(s) du bundle") }
        return .pret(m.items.count)
    }

    /// Choix élément par élément déjà remplis (v1/v2 seulement). Les null suivent le réglage global.
    static func choixRemplis(_ resources: URL? = nil) -> [String: TgSonsVersion] {
        if let s = surchargeChoix { return s }
        var urls: [URL] = []
        if let p = ProcessInfo.processInfo.environment["TG_SONS_CHOIX"], !p.isEmpty {
            urls.append(URL(fileURLWithPath: p))
        }
        let appDir = Bundle.main.bundleURL.deletingLastPathComponent()
        urls.append(appDir.appendingPathComponent("audio-review/choix.json"))
        if let d = dossier(resources) { urls.append(d.appendingPathComponent("choix.json")) }
        for u in urls {
            guard let data = try? Data(contentsOf: u),
                  let racine = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let table = racine["choix"] as? [String: Any] else { continue }
            var r: [String: TgSonsVersion] = [:]
            for (k, v) in table {
                if let s = v as? String, (s == "v1" || s == "v2"), let ver = TgSonsVersion(rawValue: s) {
                    r[k] = ver
                }
            }
            return r
        }
        return [:]
    }

    static func version(pour item: String, resources: URL? = nil) -> TgSonsVersion {
        if let c = choixRemplis(resources)[item], c == .v1 || c == .v2 { return c }
        return versionGlobale()
    }

    /// v1 ou v2 effectif (le mix est tiré au sort ici).
    static func versionEffective(pour item: String, resources: URL? = nil) -> TgSonsVersion {
        let v = version(pour: item, resources: resources)
        if v == .mix { return mélangeV2() ? .v2 : .v1 }
        return v
    }

    static func url(_ item: String, resources: URL? = nil, attendu: Int = 60, version: TgSonsVersion? = nil) -> URL? {
        guard case .pret = etat(resources, attendu: attendu), let m = manifeste(resources), let e = m.items[item] else { return nil }
        let choisie: TgSonsVersion
        if let version, version == .v1 || version == .v2 { choisie = version }
        else { choisie = versionEffective(pour: item, resources: resources) }
        let fn = choisie == .v2 ? e.fichierV2 : e.fichierV1
        let u = dossier(resources)!.appendingPathComponent(fn)
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }

    static func dureeAttendue(_ item: String, version: TgSonsVersion, resources: URL? = nil) -> Double? {
        guard let e = manifeste(resources)?.items[item] else { return nil }
        return version == .v2 ? e.dureeV2 : e.dureeV1
    }
}

/// Correspondance élément → déclencheur. Les 6 doublons GilliganSounds n'ont pas d'appel propre.
enum TgElevenDeclencheurs {
    struct Info: Sendable, Equatable {
        var systeme: String
        var declencheur: String
        var doublonDe: String?
    }

    static let table: [String: Info] = {
        var t: [String: Info] = [
            "gilligan_blackhole": Info(systeme: "GilliganSounds", declencheur: "GilliganView.begin (6e appui, t=0, avec gilligan_transition)", doublonDe: nil),
            "gilligan_transition": Info(systeme: "GilliganSounds", declencheur: "GilliganView.begin (6e appui, t=0)", doublonDe: nil),
            "gilligan_jello": Info(systeme: "GilliganSounds", declencheur: "GilliganView.handle TG_EV_JELLO", doublonDe: nil),
            "gilligan_fart_big": Info(systeme: "GilliganSounds", declencheur: "GilliganView.step tFartBig (4,2 s)", doublonDe: nil),
            "gilligan_fart_small": Info(systeme: "GilliganSounds", declencheur: "GilliganView.step tFartSmall (6,0 s)", doublonDe: nil),
            "atmosphereWind": Info(systeme: "TgSfxEvent", declencheur: "StoryTimeline.sfx t=0 start", doublonDe: nil),
            "oceanWaves": Info(systeme: "TgSfxEvent", declencheur: "StoryTimeline.sfx t=1,5 start", doublonDe: nil),
            "waterfall": Info(systeme: "TgSfxEvent", declencheur: "StoryTimeline.sfx t=4 start", doublonDe: nil),
            "earthquakeRumble": Info(systeme: "TgSfxEvent", declencheur: "StoryTimeline.sfx t=23 start", doublonDe: nil),
            "tectonicCrack": Info(systeme: "TgSfxEvent", declencheur: "StoryTimeline.sfx t=23 / 29 / 34 trigger", doublonDe: nil),
            "volcanoEruption": Info(systeme: "TgSfxEvent", declencheur: "StoryTimeline.sfx t=23,3 trigger", doublonDe: nil),
            "volcanoRumble": Info(systeme: "TgSfxEvent", declencheur: "StoryTimeline.sfx t=23,3 start", doublonDe: nil),
            "islandSinking": Info(systeme: "TgSfxEvent", declencheur: "StoryTimeline.sfx t=26,4 / 31 trigger", doublonDe: nil),
            "samRaftStretch": Info(systeme: "TgSfxEvent", declencheur: "StoryTimeline.sfx t=24 trigger", doublonDe: nil),
            "landing": Info(systeme: "TgSfxEvent", declencheur: "StoryTimeline.sfx t=45,6 trigger", doublonDe: nil),
            "samToToucan": Info(systeme: "TgSfxEvent", declencheur: "StoryTimeline.sfx t=48,2 trigger", doublonDe: nil),
            "cameraButtKick": Info(systeme: "TgSfxEvent", declencheur: "StoryTimeline.sfx t=bonk (54,2) trigger", doublonDe: nil),
            "tropicalLoop": Info(systeme: "TgSfxEvent", declencheur: "GilliganView.startPlay (grille, après l'histoire)", doublonDe: nil),
            "rotorStart": Info(systeme: "GagAudioEvent", declencheur: "GagSchedule.audioCues / StoryTimeline.cues", doublonDe: nil),
            "windGust": Info(systeme: "GagAudioEvent", declencheur: "GagSchedule.audioCues / StoryTimeline.cues", doublonDe: nil),
            "pigeonFlap": Info(systeme: "GagAudioEvent", declencheur: "GagSchedule.audioCues / StoryTimeline.cues", doublonDe: nil),
            "bonk": Info(systeme: "GagAudioEvent", declencheur: "GagSchedule.audioCues / StoryTimeline.cues", doublonDe: nil),
            "glassCrack": Info(systeme: "GagAudioEvent", declencheur: "GagSchedule.audioCues / StoryTimeline.cues", doublonDe: nil),
            "featherPuff": Info(systeme: "GagAudioEvent", declencheur: "GagSchedule.audioCues / StoryTimeline.cues", doublonDe: nil),
            "dizzyTweet": Info(systeme: "GagAudioEvent", declencheur: "GagSchedule.audioCues / StoryTimeline.cues", doublonDe: nil),
            "pigeonSlide": Info(systeme: "GagAudioEvent", declencheur: "GagSchedule.audioCues / StoryTimeline.cues", doublonDe: nil),
            "pigeonFall": Info(systeme: "GagAudioEvent", declencheur: "GagSchedule.audioCues / StoryTimeline.cues", doublonDe: nil),
            "punkEnter": Info(systeme: "GagAudioEvent", declencheur: "GagSchedule.audioCues / StoryTimeline.cues", doublonDe: nil),
            "squeegeeSqueak": Info(systeme: "GagAudioEvent", declencheur: "GagSchedule.audioCues / StoryTimeline.cues", doublonDe: nil),
            "wandSparkle": Info(systeme: "GagAudioEvent", declencheur: "GagSchedule.audioCues / StoryTimeline.cues", doublonDe: nil),
            "lensRepaired": Info(systeme: "GagAudioEvent", declencheur: "GagSchedule.audioCues / StoryTimeline.cues", doublonDe: nil),
            "whoosh": Info(systeme: "GagAudioEvent", declencheur: "GagSchedule.audioCues / StoryTimeline.cues", doublonDe: nil),
            "drumHit0": Info(systeme: "GagAudioEvent", declencheur: "GagAudioEvent.drumHit(index % 4 == 0)", doublonDe: nil),
            "drumHit1": Info(systeme: "GagAudioEvent", declencheur: "GagAudioEvent.drumHit(index % 4 == 1)", doublonDe: nil),
            "drumHit2": Info(systeme: "GagAudioEvent", declencheur: "GagAudioEvent.drumHit(index % 4 == 2)", doublonDe: nil),
            "drumHit3": Info(systeme: "GagAudioEvent", declencheur: "GagAudioEvent.drumHit(index % 4 == 3)", doublonDe: nil),
            "drumCrash": Info(systeme: "GagAudioEvent", declencheur: "GagSchedule.audioCues / StoryTimeline.cues", doublonDe: nil),
            "gilliganYelp": Info(systeme: "GagAudioEvent", declencheur: "GagSchedule.audioCues / StoryTimeline.cues", doublonDe: nil),
            "cameraGrab": Info(systeme: "GagAudioEvent", declencheur: "GagSchedule.audioCues / StoryTimeline.cues", doublonDe: nil),
            "buttThump": Info(systeme: "GagAudioEvent", declencheur: "GagSchedule.audioCues / StoryTimeline.cues", doublonDe: nil),
            "cameraDrop": Info(systeme: "GagAudioEvent", declencheur: "GagSchedule.audioCues / StoryTimeline.cues", doublonDe: nil),
            "sandThud": Info(systeme: "GagAudioEvent", declencheur: "GagSchedule.audioCues / StoryTimeline.cues", doublonDe: nil),
            "music_blackhole_jello": Info(systeme: "MusiqueScene", declencheur: "TgMusiquePlayer / GilliganMode 0–6,7 s", doublonDe: nil),
            "music_block_wipe": Info(systeme: "MusiqueScene", declencheur: "TgMusiquePlayer / GilliganMode 6,7–8,7 s", doublonDe: nil),
            "music_globe_space": Info(systeme: "MusiqueScene", declencheur: "TgMusiquePlayer.setGlobe (stars→descent)", doublonDe: nil),
            "music_island_arrival": Info(systeme: "MusiqueScene", declencheur: "TgMusiquePlayer / StoryTimeline 0–10 s", doublonDe: nil),
            "music_camera_gags": Info(systeme: "MusiqueScene", declencheur: "TgMusiquePlayer / StoryTimeline 10–20 s", doublonDe: nil),
            "music_beach": Info(systeme: "MusiqueScene", declencheur: "TgMusiquePlayer / StoryTimeline 20–23 s", doublonDe: nil),
            "music_seisme": Info(systeme: "MusiqueScene", declencheur: "TgMusiquePlayer / StoryTimeline 23–30 s", doublonDe: nil),
            "music_radeau_sam": Info(systeme: "MusiqueScene", declencheur: "TgMusiquePlayer / StoryTimeline 30–37 s", doublonDe: nil),
            "music_raft_360": Info(systeme: "MusiqueScene", declencheur: "TgMusiquePlayer / StoryTimeline 37–43 s", doublonDe: nil),
            "music_debarquement": Info(systeme: "MusiqueScene", declencheur: "TgMusiquePlayer / StoryTimeline 43–48 s", doublonDe: nil),
            "music_retour_toucan": Info(systeme: "MusiqueScene", declencheur: "TgMusiquePlayer / StoryTimeline 48–53 s", doublonDe: nil),
            "music_coup_de_fesses": Info(systeme: "MusiqueScene", declencheur: "TgMusiquePlayer / StoryTimeline 53–57 s", doublonDe: nil),
            "gilligan_bonk": Info(systeme: "GilliganSounds", declencheur: "aucun appel (doublon de GagAudio.bonk)", doublonDe: "bonk"),
            "gilligan_squeegee": Info(systeme: "GilliganSounds", declencheur: "aucun appel (doublon de GagAudio.squeegeeSqueak)", doublonDe: "squeegeeSqueak"),
            "gilligan_sparkle": Info(systeme: "GilliganSounds", declencheur: "aucun appel (doublon de GagAudio.wandSparkle)", doublonDe: "wandSparkle"),
            "gilligan_whoosh": Info(systeme: "GilliganSounds", declencheur: "aucun appel (doublon de GagAudio.whoosh)", doublonDe: "whoosh"),
            "gilligan_percussion": Info(systeme: "GilliganSounds", declencheur: "aucun appel (doublon de GagAudio.drumHit)", doublonDe: "drumHit0"),
            "gilligan_sand": Info(systeme: "GilliganSounds", declencheur: "aucun appel (doublon de GagAudio.sandThud)", doublonDe: "sandThud"),
        ]
        return t
    }()

    static var doublons: [String] { table.filter { $0.value.doublonDe != nil }.map(\.key).sorted() }
    static var branches: [String] { table.filter { $0.value.doublonDe == nil }.map(\.key).sorted() }
}
