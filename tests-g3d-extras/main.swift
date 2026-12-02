import AVFoundation
import Foundation

var ok = 0
var ko = 0

func check(_ c: Bool, _ m: String) {
    if c {
        ok += 1
        print("OK  \(m)")
    } else {
        ko += 1
        print("ÉCHEC  \(m)")
    }
}

let root = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "macos/camera-gags-3d-assets"
let dir = URL(fileURLWithPath: root, isDirectory: true)
func asset(_ n: String) -> URL { dir.appendingPathComponent(n) }

func duration(_ n: String) -> Double? {
    guard let file = try? AVAudioFile(forReading: asset(n)) else { return nil }
    return Double(file.length) / file.processingFormat.sampleRate
}

check(FileManager.default.fileExists(atPath: asset("g3d_salete.wav").path), "g3d_salete.wav présent")
check(FileManager.default.fileExists(atPath: asset("g3d_noir.wav").path), "g3d_noir.wav présent")
check(!FileManager.default.fileExists(atPath: asset("g3d_sable.wav").path), "g3d_sable.wav non ajouté (sandThud a déjà un son)")

if let d = duration("g3d_salete.wav") {
    check(abs(d - 0.300) < 0.02, String(format: "durée salete ≈ 0,30 s (obtenu %.3f)", d))
} else {
    check(false, "lecture g3d_salete.wav")
}
if let d = duration("g3d_noir.wav") {
    check(abs(d - 1.200) < 0.05, String(format: "durée noir ≈ 1,20 s (obtenu %.3f)", d))
} else {
    check(false, "lecture g3d_noir.wav")
}

check(G3DExtraSounds.url("g3d_salete", directory: dir) != nil, "url salete résolue")
check(G3DExtraSounds.url("g3d_noir", directory: dir) != nil, "url noir résolue")
check(G3DExtraSounds.url("g3d_sable", directory: dir) == nil, "url sable absente")

if CommandLine.arguments.count > 2 {
    let src = (try? String(contentsOfFile: CommandLine.arguments[2], encoding: .utf8)) ?? ""
    check(!src.isEmpty, "GilliganMode.swift lisible")
    check(src.contains("g3dExtras"), "lecteur g3dExtras branché")
    check(src.contains("g3d_salete"), "déclenchement g3d_salete")
    check(src.contains("g3d_noir"), "déclenchement g3d_noir")
    check(!src.contains("g3d_sable"), "aucun déclenchement g3d_sable")
    check(src.contains("delay: 0.03"), "salete 0,03 s après le flash (bonk / gag-lentille)")
    check(src.contains("cue.hook == \"fondu\""), "noir au fondu de l'histoire")
    check(src.contains("e == .fadeOut"), "noir au fadeOut de la séquence 2D")
    /* le coup de pied (camera-coup, t=54,2) ne doit pas lancer la saleté */
    check(src.contains("cue.hook == \"gag-lentille\""), "salete seulement sur le flash de lentille, pas sur camera-coup")
}

print("RÉSULTAT : \(ok) OK, \(ko) ÉCHEC(S)")
exit(ko == 0 ? 0 : 1)
