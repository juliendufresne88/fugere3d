// Tests du correctif durée lentille : LensWindow.swift (même fichier que celui du patch) et calendrier v3 des gags.
import Foundation
import Testing
import CameraGags3DGilligan

@Suite("Correctif durée lentille")
struct LensWindowTests {
    static let v3 = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    /// Temps lentille atteints en jeu, échantillonnés à 240 Hz sur toute l'histoire (0 → 57 s).
    static let atteints: [Float] = stride(from: Float(0), through: 57, by: 1.0 / 240).compactMap { LensWindow.lensTime(story: $0) }

    /// Part de la fenêtre du gag réellement jouée (cases de 0,01 s).
    static func couverture(_ g: G3DGag) -> Float {
        let (a, b) = g.span
        let n = max(1, Int(((b - a) * 100).rounded()))
        var vu = [Bool](repeating: false, count: n)
        for l in atteints where l >= a && l < b { vu[min(n - 1, Int((l - a) * 100))] = true }
        return Float(vu.filter { $0 }.count) / Float(n)
    }

    @Test("tambours, ailes, sable et noir tombent dans la fenêtre jouable")
    func quatreGags() {
        // tambours : 20,0 → 23,05 pendant la fête, puis la fin de la secousse (23,05 → 23,6) au début du coup de fesses
        for g in [G3DGag.tambours, .ailes, .sable, .noir] { #expect(Self.couverture(g) > 0.99, "\(g.rawValue) : \(Self.couverture(g))") }
    }

    @Test("les 12 autres gags restent jouables en entier")
    func douzeGags() {
        for g in G3DGag.allCases where ![G3DGag.tambours, .ailes, .sable, .noir].contains(g) {
            #expect(Self.couverture(g) > 0.99, "\(g.rawValue) : \(Self.couverture(g))")
        }
    }

    @Test("vol stationnaire inchangé, rien hors des fenêtres")
    func volStationnaire() {
        for k in 0..<1000 {
            let s = 10 + Float(k) * 0.01
            #expect(abs((LensWindow.lensTime(story: s) ?? -1) - (s - 10)) < 1e-4)
        }
        for s: Float in [0, 9.99, 20, 25, 37.39, 42.55, 48, 53.34] { #expect(LensWindow.lensTime(story: s) == nil, "s = \(s)") }
        #expect(LensWindow.lensTime(story: 57.01) == nil)
    }

    @Test("synchro sons : coups de fête, coup de fesses, sable, fondu")
    func synchro() throws {
        #expect(LensWindow.drumHits == G3DSchedule.drumHits)
        for i in 0..<8 {
            let l = try #require(LensWindow.lensTime(story: 37.4 + Float(i) * 0.7))
            #expect(abs(l - G3DSchedule.drumHits[i]) < 1e-4, "coup \(i) : \(l)")
        }
        let paires: [(Float, Float)] = [(54.2, G3DSchedule.buttImpact), (55.1, G3DSchedule.sandImpact), (56.0, G3DSchedule.fadeStart),
                                        (57.0, G3DSchedule.totalDuration)]
        for (s, l) in paires { #expect(abs((LensWindow.lensTime(story: s) ?? -1) - l) < 1e-4, "s = \(s)") }
    }

    @Test("temps lentille croissant sur toute l'histoire")
    func croissant() {
        #expect(zip(Self.atteints, Self.atteints.dropFirst()).allSatisfy { $0 <= $1 + 1e-5 })
        #expect(abs((Self.atteints.last ?? 0) - G3DSchedule.totalDuration) < 0.01)
    }

    @Test("LensWindow.swift des tests = fichier ajouté par correctif-duree-lentille.patch")
    func memeFichierQueLePatch() throws {
        let patch = try String(contentsOf: Self.v3.appendingPathComponent("correctif-duree-lentille.patch"), encoding: .utf8)
        let copie = try String(contentsOf: Self.v3.appendingPathComponent("Tests/CameraGags3DTests/LensWindow.swift"), encoding: .utf8)
        let lignes = patch.components(separatedBy: "\n")
        let debut = try #require(lignes.firstIndex { $0.hasPrefix("+++ b/macos/Sources/BlocFugeur3D/Globe/LensWindow.swift") })
        var ajout: [String] = []
        for l in lignes[(debut + 2)...] {
            guard l.hasPrefix("+") else { break }
            ajout.append(String(l.dropFirst()))
        }
        #expect(ajout.joined(separator: "\n") + "\n" == copie)
    }

    @Test("fenetres_gags-correctif.json = LensWindow")
    func fenetresJson() throws {
        let data = try Data(contentsOf: Self.v3.appendingPathComponent("mesure-en-jeu/fenetres_gags-correctif.json"))
        let j = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let fen = try #require(j["fenetres_jeu"] as? [[String: Any]])
        #expect(fen.count == 4)
        for w in fen {
            let hd = Float(try #require(w["histoire_debut"] as? Double)), hf = Float(try #require(w["histoire_fin"] as? Double))
            let ld = Float(try #require(w["lentille_debut"] as? Double)), lf = Float(try #require(w["lentille_fin"] as? Double))
            #expect(abs((LensWindow.lensTime(story: hd) ?? -1) - ld) < 1e-3, "début \(hd)")
            #expect(abs((LensWindow.lensTime(story: hf - 0.001) ?? -1) - lf) < 0.01, "fin \(hf)")
        }
        let gags = try #require(j["gags"] as? [[String: Any]])
        #expect(gags.count == 16)
        for e in gags {
            let nom = try #require(e["gag"] as? String)
            let g = try #require(G3DGag(rawValue: nom))
            #expect(abs(Float(try #require(e["debut"] as? Double)) - g.span.start) < 1e-4)
            #expect(abs(Float(try #require(e["fin"] as? Double)) - g.span.end) < 1e-4)
            let hd = Float(try #require(e["histoire_debut"] as? Double))
            #expect(abs((LensWindow.lensTime(story: hd) ?? -1) - g.span.start) < 0.01, "\(g.rawValue) : début d'histoire \(hd)")
        }
    }
}
