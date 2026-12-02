// Tests swift-testing de la mesure en jeu (mesure-en-jeu/) : fenêtres des gags et tests Python du parseur.
import Foundation
import Testing
import CameraGags3DGilligan

@Suite("Mesure en jeu")
struct MesureTests {
    static let dossier = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("mesure-en-jeu")

    @Test("fenêtres de mesure (fenetres_gags.json) = G3DGag.span, fenêtre lentille en jeu = 10 s")
    func fenetres() throws {
        let data = try Data(contentsOf: Self.dossier.appendingPathComponent("fenetres_gags.json"))
        let j = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let gags = try #require(j["gags"] as? [[String: Any]])
        var parNom: [String: (Double, Double)] = [:]
        for e in gags {
            let n = try #require(e["gag"] as? String)
            parNom[n] = (try #require(e["debut"] as? Double), try #require(e["fin"] as? Double))
        }
        #expect(gags.count == 16)
        #expect(Set(parNom.keys) == Set(G3DGag.allCases.map(\.rawValue)))
        for g in G3DGag.allCases {
            let (d, f) = try #require(parNom[g.rawValue])
            #expect(abs(d - Double(g.span.start)) < 1e-4, "\(g.rawValue) : début \(d) ≠ \(g.span.start)")
            #expect(abs(f - Double(g.span.end)) < 1e-4, "\(g.rawValue) : fin \(f) ≠ \(g.span.end)")
        }
        let jeu = try #require(j["fenetre_lentille_jeu"] as? [String: Any])
        #expect(jeu["fin"] as? Double == 10.0)
    }

    @Test("tests Python du parseur (test_mesure.py, journaux d'EXEMPLE) passent")
    func parseurPython() throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        p.arguments = [Self.dossier.appendingPathComponent("test_mesure.py").path]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = out
        try p.run()
        let texte = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        #expect(p.terminationStatus == 0, "\(texte)")
        #expect(texte.contains("OK"))
    }
}
