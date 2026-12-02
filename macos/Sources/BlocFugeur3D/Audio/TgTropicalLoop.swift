// TgTropicalLoop.swift — petite boucle d'ambiance tropicale ORIGINALE (composée pour Tetris Gilligan).
// 120 BPM (1 temps = 22 050 échantillons exactement), 8 mesures de 4/4 = 16 s, fa majeur.
// Instruments synthétisés : steel drum (mélodie), marimba (accords à contretemps), basse pincée,
// bongos, shaker. Toutes les notes sont écrites dans un tampon CIRCULAIRE (index mod n) :
// les queues qui dépassent la fin retombent au début → jointure parfaitement continue, sans clic.

import Foundation

enum TgTropicalLoop {
    static let bpm: Float = 120
    static let bars = 8
    static let beatsPerBar = 4

    /// (temps dans la mesure, note MIDI, durée en temps)
    typealias Note = (beat: Float, midi: Float, len: Float)

    /// Mélodie originale (pentatonique de fa + notes de passage).
    static let melody: [[Note]] = [
        [(0, 72, 1), (1, 74, 0.5), (1.5, 77, 1), (2.5, 74, 0.5), (3, 72, 1)],
        [(0, 69, 1.5), (1.5, 74, 0.5), (2, 72, 1), (3, 69, 1)],
        [(0, 70, 1), (1, 74, 1), (2, 77, 1.5), (3.5, 74, 0.5)],
        [(0, 76, 1.5), (1.5, 74, 0.5), (2, 72, 2)],
        [(0, 77, 0.5), (0.5, 79, 0.5), (1, 81, 1), (2, 79, 0.5), (2.5, 77, 0.5), (3, 74, 1)],
        [(0, 76, 1), (1, 72, 1), (2, 69, 1.5), (3.5, 72, 0.5)],
        [(0, 74, 1), (1, 77, 1), (2, 76, 1), (3, 79, 1)],
        [(0, 77, 2.5), (3, 72, 1)],
    ]

    /// Accords par demi-mesure (fa, rém, sib, do, fa, lam, sib|do, fa).
    static let chords: [[Float]] = [
        [65, 69, 72], [65, 69, 72], [62, 65, 69], [62, 65, 69], [62, 65, 70], [62, 65, 70], [64, 67, 72], [64, 67, 72],
        [65, 69, 72], [65, 69, 72], [64, 69, 72], [64, 69, 72], [62, 65, 70], [64, 67, 72], [65, 69, 72], [65, 69, 72],
    ]
    static let roots: [Float] = [41, 38, 34, 36, 41, 33, 34, 41]

    static func render(_ n: Int) -> [Float] {
        let sr = tgSfxSampleRate
        let beat = Int((60 / bpm * sr).rounded())       // 22 050
        var buf = [Float](repeating: 0, count: n)
        func at(_ bar: Int, _ b: Float) -> Int { (bar * beatsPerBar) * beat + Int(b * Float(beat)) }

        for bar in 0..<bars {
            // Mélodie : steel drum.
            for note in melody[bar] {
                tgSfxAddCircular(&buf, at: at(bar, note.beat), steelDrum(tgSfxMidi(note.midi), seconds: note.len * 0.5 + 0.6), gain: 0.42)
            }
            // Accords de marimba à contretemps.
            for k in 0..<4 {
                let half = bar * 2 + (k >= 2 ? 1 : 0)
                for m in chords[half] {
                    tgSfxAddCircular(&buf, at: at(bar, Float(k) + 0.5), marimba(tgSfxMidi(m), seconds: 0.45), gain: 0.16)
                }
            }
            // Basse pincée : fondamentale / quinte.
            let r = roots[bar]
            let pattern: [(Float, Float)] = [(0, 0), (1.5, 7), (2, 0), (3, 12), (3.5, 7)]
            for (b, iv) in pattern {
                let root = (bar == 6 && b >= 2) ? Float(36) : r
                tgSfxAddCircular(&buf, at: at(bar, b), bass(tgSfxMidi(root + iv), seconds: 0.55), gain: 0.5)
            }
            // Bongos.
            let bongo: [(Float, Bool)] = [(0, false), (1.5, true), (2.5, false), (3, true), (3.75, true)]
            for (b, high) in bongo {
                tgSfxAddCircular(&buf, at: at(bar, b), drum(high ? 420 : 260, seconds: 0.25), gain: high ? 0.22 : 0.3)
            }
            // Shaker en doubles croches, accent sur les contretemps.
            for s in 0..<16 {
                let accent: Float = (s % 2 == 1) ? 1 : 0.55
                tgSfxAddCircular(&buf, at: at(bar, Float(s) * 0.25), shaker(seed: UInt64(bar * 16 + s)), gain: 0.07 * accent)
            }
        }
        return buf
    }

    // MARK: Instruments

    static func steelDrum(_ f: Float, seconds: Float) -> [Float] {
        tgSfxRender(seconds) { t in
            let e = tgSfxAD(t, 0.004, 0.32)
            let p1 = sin(2 * .pi * f * t)
            let p2 = 0.5 * sin(2 * .pi * 2 * f * t) * exp(-t * 6)
            let p3 = 0.25 * sin(2 * .pi * 3.01 * f * t) * exp(-t * 10)
            let ping = 0.3 * sin(2 * .pi * 4.2 * f * t) * exp(-t * 40)
            return (p1 + p2 + p3 + ping) * e * (1 - tgSfxClamp01((t - seconds + 0.05) / 0.05))
        }
    }

    static func marimba(_ f: Float, seconds: Float) -> [Float] {
        tgSfxRender(seconds) { t in
            let e = tgSfxAD(t, 0.002, 0.12)
            return (sin(2 * .pi * f * t) + 0.3 * sin(2 * .pi * 3.93 * f * t) * exp(-t * 30)) * e * (1 - tgSfxClamp01((t - seconds + 0.04) / 0.04))
        }
    }

    static func bass(_ f: Float, seconds: Float) -> [Float] {
        tgSfxRender(seconds) { t in
            let e = tgSfxAD(t, 0.006, 0.22)
            return (sin(2 * .pi * f * t) + 0.35 * sin(2 * .pi * 2 * f * t) * exp(-t * 8)) * e * (1 - tgSfxClamp01((t - seconds + 0.05) / 0.05))
        }
    }

    static func drum(_ f: Float, seconds: Float) -> [Float] {
        var o = TgSfxOsc()
        return tgSfxRender(seconds) { t in o.sine(f * (0.8 + 0.2 * exp(-t * 30))) * tgSfxAD(t, 0.001, 0.06) }
    }

    static func shaker(seed: UInt64) -> [Float] {
        var r = TgSfxRng(seed &+ 0x5A4E)
        var hp = TgSfxBiquad(.highpass, 5000, 0.7)
        return tgSfxRender(0.06) { t in hp.process(r.bipolar()) * tgSfxAD(t, 0.004, 0.015) }
    }
}
