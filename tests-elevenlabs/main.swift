// Tests de l'intégration ElevenLabs (v1/v2/mix, décodage, durées, déclencheurs).
// Arguments : <audio-review> <Resources dummy> [Resources réel avec 120 MP3]
import AVFoundation
import Foundation

var ok = 0, ko = 0
@MainActor func check(_ c: Bool, _ m: String) { print(c ? "  OK     \(m)" : "  ÉCHEC  \(m)"); if c { ok += 1 } else { ko += 1 } }

let args = CommandLine.arguments
let review = URL(fileURLWithPath: args.count > 1 ? args[1] : "audio-review")
let mapping = try! TgElevenMapping.charger(review.appendingPathComponent("mapping-integration.json"))
defer { TgElevenAudio.resetSurcharges() }

check(mapping.items.count == 60, "correspondance chargée : 60 éléments")
check(Set(mapping.items.filter { $0.systeme == "TgSfxEvent" }.map(\.cle)) == Set(TgSfxEvent.allCases.map(\.rawValue)), "les 13 TgSfxEvent sont tous couverts")
check(mapping.items.filter { $0.systeme == "MusiqueScene" }.count == 12, "12 musiques de scène")
check(Set(TgMusiqueScene.items) == Set(mapping.items.filter { $0.systeme == "MusiqueScene" }.map(\.item)), "TgMusiqueScene couvre les 12 musiques (plus globe)")
check(mapping.items.filter { $0.systeme == "MusiqueScene" && $0.horloge == "StoryTimeline" }.allSatisfy { ($0.debut ?? -1) < ($0.fin ?? -1) && ($0.fin ?? 99) <= 57 }, "fenêtres des musiques dans l'histoire (0…57 s)")
check(TgElevenDeclencheurs.table.count == 60, "table des déclencheurs : 60 éléments")
check(Set(TgElevenDeclencheurs.table.keys) == Set(mapping.items.map(\.item)), "chaque élément du mapping a un déclencheur déclaré")
check(TgElevenDeclencheurs.doublons.count == 6, "6 doublons GilliganSounds sans appel propre")
for it in mapping.items {
    let info = TgElevenDeclencheurs.table[it.item]
    check(info != nil && info!.systeme == it.systeme, "\(it.item) : système \(it.systeme)")
}

let reel = TgElevenChoix.lire(try! Data(contentsOf: review.appendingPathComponent("choix.json")), mapping: mapping)
check(!reel.complet && reel.erreurs.isEmpty, "choix.json réel : valide et incomplet (\(reel.choix.count)/\(reel.total)) — l'intégration reste active")

func json(_ d: [String: Any]) -> Data { try! JSONSerialization.data(withJSONObject: ["choix": d]) }
var full: [String: Any] = [:]; for (n, it) in mapping.items.enumerated() { full[it.item] = n % 2 == 0 ? "v1" : "v2" }
let c = TgElevenChoix.lire(json(full), mapping: mapping)
check(c.complet && c.choix.count == 60, "60 choix : complet")
check(c.fichierSource(mapping.items[0]) == "\(mapping.items[0].scene)/\(mapping.items[0].item)_v1.mp3", "chemin source v1")
var one = full; one[mapping.items[5].item] = NSNull()
check(!TgElevenChoix.lire(json(one), mapping: mapping).complet, "un seul null : incomplet (mais utilisable)")
var bad = full; bad[mapping.items[2].item] = "v3"
let b = TgElevenChoix.lire(json(bad), mapping: mapping)
check(!b.complet && b.erreurs.count == 1, "valeur invalide détectée")
var unk = full; unk["inconnu"] = "v1"
check(!TgElevenChoix.lire(json(unk), mapping: mapping).complet, "élément inconnu détecté")
check(!TgElevenChoix.lire(Data("pas du json".utf8), mapping: mapping).complet, "fichier illisible : incomplet")

let vide = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("tg-eleven-vide-\(getpid())")
try? FileManager.default.createDirectory(at: vide, withIntermediateDirectories: true)
if case .inactif = TgElevenAudio.etat(vide) { check(true, "bundle sans manifeste : inactif") } else { check(false, "bundle sans manifeste : inactif") }
check(TgElevenAudio.url("bonk", resources: vide) == nil, "aucune URL quand inactif")
if case .inactif = TgElevenAudio.etat(Bundle.main.resourceURL) { check(true, "exécutable de test : inactif") } else { check(false, "exécutable de test : inactif") }

check(TgElevenAudio.versionGlobale() == .v1 || ProcessInfo.processInfo.environment["TG_SONS_VERSION"] != nil, "défaut v1 (sauf si TG_SONS_VERSION est déjà défini)")

if args.count > 2 {
    let res = URL(fileURLWithPath: args[2])
    check(TgElevenAudio.etat(res) == .pret(60), "bundle de test : prêt (60, deux versions)")
    TgElevenAudio.surchargeVersion = .v1
    TgElevenAudio.surchargeChoix = [:]
    check(TgElevenAudio.url("bonk", resources: res)?.lastPathComponent == "bonk.mp3", "URL v1 : bonk.mp3")
    check(TgElevenAudio.url("bonk", resources: res)?.path.contains("/v1/") == true, "URL v1 dans le dossier v1")
    TgElevenAudio.surchargeVersion = .v2
    check(TgElevenAudio.url("bonk", resources: res)?.path.contains("/v2/") == true, "URL v2 dans le dossier v2")
    // mix : alternance selon le générateur
    TgElevenAudio.surchargeVersion = .mix
    TgElevenAudio.mélangeV2 = { true }
    check(TgElevenAudio.versionEffective(pour: "bonk", resources: res) == .v2 && TgElevenAudio.url("bonk", resources: res)?.path.contains("/v2/") == true, "mix + générateur v2 → v2")
    TgElevenAudio.mélangeV2 = { false }
    check(TgElevenAudio.versionEffective(pour: "bonk", resources: res) == .v1 && TgElevenAudio.url("bonk", resources: res)?.path.contains("/v1/") == true, "mix + générateur v1 → v1")
    // choix élément par élément prime sur le global
    TgElevenAudio.surchargeVersion = .v2
    TgElevenAudio.surchargeChoix = ["bonk": .v1]
    check(TgElevenAudio.url("bonk", resources: res)?.path.contains("/v1/") == true, "choix.json bonk=v1 prime sur TG_SONS_VERSION=v2")
    check(TgElevenAudio.url("whoosh", resources: res)?.path.contains("/v2/") == true, "whoosh sans choix suit le global v2")
    TgElevenAudio.surchargeChoix = [:]
    TgElevenAudio.surchargeVersion = .v1
    check(TgElevenAudio.etat(res, attendu: 61) != .pret(60), "nombre attendu différent : inactif")
}

if args.count > 3 {
    let reelRes = URL(fileURLWithPath: args[3])
    TgElevenAudio.resetSurcharges()
    TgElevenAudio.surchargeVersion = .v1
    check(TgElevenAudio.etat(reelRes) == .pret(60), "bundle réel : prêt (60)")
    var decodeKO = 0
    var dureeKO = 0
    for it in mapping.items {
        for ver in [TgSonsVersion.v1, .v2] {
            guard let u = TgElevenAudio.url(it.item, resources: reelRes, version: ver) else {
                check(false, "\(it.item) \(ver.rawValue) : URL absente"); decodeKO += 1; continue
            }
            guard let d = TgElevenDecode.duree(url: u), d > 0.05 else {
                check(false, "\(it.item) \(ver.rawValue) : décodage impossible"); decodeKO += 1; continue
            }
            if let attendue = TgElevenAudio.dureeAttendue(it.item, version: ver, resources: reelRes) {
                if abs(d - attendue) > 0.25 {
                    check(false, String(format: "%@ %@ : durée %.3f s (attendue %.3f)", it.item, ver.rawValue, d, attendue))
                    dureeKO += 1
                }
            }
        }
    }
    check(decodeKO == 0, "les 120 fichiers du bundle réel se décodent (échecs : \(decodeKO))")
    check(dureeKO == 0, "les durées correspondent à analyse-audio.json ± 0,25 s (écarts : \(dureeKO))")
    // un tampon PCM mono 44,1 kHz pour un SFX et une boucle
    if let fmt = AVAudioFormat(standardFormatWithSampleRate: Double(tgSfxSampleRate), channels: 1),
       let u = TgElevenAudio.url("bonk", resources: reelRes, version: .v1),
       let buf = TgElevenDecode.pcmBuffer(url: u, format: fmt) {
        check(buf.frameLength > 1000 && buf.format.channelCount == 1, "tampon PCM bonk v1 : \(buf.frameLength) images, mono")
    } else {
        check(false, "tampon PCM bonk v1")
    }
    if let fmt = AVAudioFormat(standardFormatWithSampleRate: Double(tgSfxSampleRate), channels: 1),
       let u = TgElevenAudio.url("tropicalLoop", resources: reelRes, version: .v1),
       let buf = TgElevenDecode.pcmBuffer(url: u, format: fmt) {
        check(buf.frameLength > 10_000, "tampon PCM tropicalLoop v1 : \(buf.frameLength) images")
    } else {
        check(false, "tampon PCM tropicalLoop v1")
    }
}

print("RÉSULTAT : \(ok) OK, \(ko) ÉCHEC")
exit(ko == 0 ? 0 : 1)
