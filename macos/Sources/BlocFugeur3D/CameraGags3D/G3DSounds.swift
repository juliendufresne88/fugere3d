// G3DSounds.swift — v2 : un son par gag 3D, SYNTHÉTISÉ en code (aucun fichier externe, aucun service en ligne,
// pas d'ElevenLabs). Code et sons produits : CC0 1.0 (Mousse de nombril, 26 nov. 2026).
// Les instants de déclenchement reprennent ceux de GagSchedule.audioCues (module 2D) quand un événement 2D existe ;
// les deux sons sans équivalent 2D (salete, noir) sont signalés dans `G3DSoundCue.event2D == nil`.
// Lecture optionnelle : G3DSoundPlayer (AVAudioEngine), piloté par le temps lentille.

import Foundation
import AVFoundation

/// Un déclenchement sonore.
public struct G3DSoundCue: Sendable, Equatable {
    public var time: Float
    public var gag: G3DGag
    /// 0 = son principal du gag ; tambours : 1 = cymbale.
    public var variant: Int
    public var gain: Float
    /// Nom de l'événement 2D (GagAudioEvent) au même instant, nil si le son est nouveau en v2.
    public var event2D: String?
}

public enum G3DSounds {
    public static let sampleRate: Double = 44_100

    /// Tous les déclenchements, triés par temps (tri stable).
    public static func cues(options: G3DOptions = G3DOptions()) -> [G3DSoundCue] {
        let S = G3DSchedule.self
        var c: [G3DSoundCue] = [
            G3DSoundCue(time: 0.05, gag: .pigeon, variant: 0, gain: 0.8, event2D: "pigeonFlap"),
            G3DSoundCue(time: 0.5, gag: .pigeon, variant: 0, gain: 0.8, event2D: "pigeonFlap"),
            G3DSoundCue(time: S.pigeonImpact, gag: .flash, variant: 0, gain: 1.0, event2D: "bonk"),
            G3DSoundCue(time: S.pigeonImpact + 0.02, gag: .vitre, variant: 0, gain: 0.9, event2D: "glassCrack"),
            G3DSoundCue(time: S.pigeonImpact + 0.03, gag: .salete, variant: 0, gain: 0.6, event2D: nil),
            G3DSoundCue(time: S.pigeonImpact + 0.05, gag: .plumes, variant: 0, gain: 0.7, event2D: "featherPuff"),
            G3DSoundCue(time: S.pigeonImpact + 0.2, gag: .etoiles, variant: 0, gain: 0.55, event2D: "dizzyTweet"),
            G3DSoundCue(time: S.punkEnter, gag: .punk, variant: 0, gain: 0.8, event2D: "punkEnter"),
            G3DSoundCue(time: S.wandStart, gag: .baguette, variant: 0, gain: 0.7, event2D: "wandSparkle"),
            G3DSoundCue(time: S.wandStart + 0.8, gag: .etincelles, variant: 0, gain: 0.6, event2D: "wandSparkle"),
            G3DSoundCue(time: S.repairDone, gag: .reflet, variant: 0, gain: 0.7, event2D: "lensRepaired"),
            G3DSoundCue(time: S.ejectStart, gag: .vitesse, variant: 0, gain: 0.85, event2D: "whoosh"),
            G3DSoundCue(time: S.grabMoment, gag: .ailes, variant: 0, gain: 0.8, event2D: "cameraGrab"),
            G3DSoundCue(time: S.sandImpact, gag: .sable, variant: 0, gain: 0.9, event2D: "sandThud"),
            G3DSoundCue(time: S.fadeStart, gag: .noir, variant: 0, gain: 0.5, event2D: nil),
        ]
        for k in 0..<S.washStrokes { c.append(G3DSoundCue(time: S.washStroke(k).start, gag: .raclette, variant: 0, gain: 0.6, event2D: "squeegeeSqueak")) }
        // Percussions : jouées même avec showDrums = false (le 2D avait déjà ces sons, sans visuel).
        for (i, t) in options.drumHits.enumerated() {
            c.append(G3DSoundCue(time: t, gag: .tambours, variant: 0, gain: 0.55 + 0.45 * Float(i + 1) / Float(options.drumHits.count), event2D: "drumHit"))
        }
        c.append(G3DSoundCue(time: options.drumCrash, gag: .tambours, variant: 1, gain: 1.0, event2D: "drumCrash"))
        return c.enumerated().sorted { $0.element.time != $1.element.time ? $0.element.time < $1.element.time : $0.offset < $1.offset }.map { $0.element }
    }

    /// Déclenchements dans l'intervalle ]from, to] (to < from = retour en arrière → rien).
    public static func cues(after from: Float, through to: Float, options: G3DOptions = G3DOptions()) -> [G3DSoundCue] {
        guard to > from else { return [] }
        return cues(options: options).filter { $0.time > from && $0.time <= to }
    }

    /// Variantes existantes d'un gag.
    public static func variants(of gag: G3DGag) -> [Int] { gag == .tambours ? [0, 1] : [0] }

    /// Nom de fichier WAV d'un son.
    public static func fileName(_ gag: G3DGag, variant: Int) -> String {
        gag == .tambours && variant == 1 ? "g3d_tambours_cymbale.wav" : "g3d_\(gag.rawValue).wav"
    }

    // MARK: - Synthèse

    private struct Noise {
        var s: UInt32
        mutating func next() -> Float {
            s = s &* 1_664_525 &+ 1_013_904_223
            return Float(s >> 8) / Float(1 << 24) * 2 - 1
        }
    }

    /// Échantillons mono Float [-1, 1] (crête normalisée à 0,89), déterministes.
    public static func samples(for gag: G3DGag, variant: Int = 0) -> [Float] {
        let sr = Float(sampleRate)
        var noise = Noise(s: 0x5EED_0000 &+ UInt32(gag.order * 31 + variant))
        var out: [Float] = []
        func render(_ seconds: Float, _ f: (Float, Float) -> Float) {
            let n = Int(seconds * sr)
            out = [Float](repeating: 0, count: n)
            for i in 0..<n { let t = Float(i) / sr; out[i] = f(t, t / seconds) }
        }
        var ph: [Float] = [0, 0, 0, 0]
        func osc(_ k: Int, _ freq: Float) -> Float {
            ph[k] += 2 * .pi * freq / sr
            if ph[k] > 2 * .pi { ph[k] -= 2 * .pi }
            return sin(ph[k])
        }
        var lp: [Float] = [0, 0, 0]
        func lowpass(_ k: Int, _ x: Float, _ a: Float) -> Float { lp[k] += (x - lp[k]) * a; return lp[k] }
        func att(_ t: Float, _ a: Float) -> Float { min(1, t / max(1e-4, a)) }

        switch (gag, variant) {
        case (.pigeon, _):          // deux battements d'ailes : bruit filtré en rafales
            render(0.22) { t, _ in
                let beat = exp(-28 * t) + 0.7 * exp(-28 * max(0, t - 0.09)) * (t > 0.09 ? 1 : 0)
                return lowpass(0, noise.next(), 0.18) * beat * 2.2 * (1 + 0.4 * sin(t * 140))
            }
        case (.flash, _):           // « bonk » : sinus qui chute + clic
            render(0.32) { t, _ in osc(0, 150 + 320 * exp(-20 * t)) * exp(-9 * t) * att(t, 0.002) + noise.next() * exp(-140 * t) * 0.5 }
        case (.vitre, _):           // craquement : micro-impulsions de plus en plus espacées + tintement aigu
            var next: Float = 0, gap: Float = 0.004, amp: Float = 1
            var tick: Float = 0
            render(0.55) { t, _ in
                if t >= next { tick = amp; amp *= 0.93; gap *= 1.17; next = t + gap * (0.6 + 0.8 * abs(noise.next())) }
                tick *= 0.86
                let hp = noise.next() - lowpass(0, noise.next(), 0.25)
                let ring = (osc(0, 4180) * 0.5 + osc(1, 5930) * 0.35) * exp(-9 * t) * 0.25
                return hp * tick * 1.4 + ring * att(t, 0.003)
            }
        case (.salete, _):          // « splat » mouillé : bruit grave filtré + petite descente
            render(0.3) { t, _ in
                lowpass(0, noise.next(), 0.05) * 4 * exp(-14 * t) * att(t, 0.003) + osc(0, 220 - 160 * t) * exp(-18 * t) * 0.4
            }
        case (.plumes, _):          // bouffée de plumes : souffle doux en cloche
            render(0.45) { _, k in lowpass(0, noise.next(), 0.07) * sin(.pi * k) * 2.6 }
        case (.etoiles, _):         // gazouillis de vertige : petits chirps en boucle
            render(1.0) { t, _ in
                let c = t * 5 - floor(t * 5)
                return osc(0, 2300 + 900 * c + 70 * sin(t * 55)) * exp(-7 * c) * 0.6 * (1 - 0.5 * t)
            }
        case (.punk, _):            // accord de puissance saturé (mi + si) qui décroît
            render(0.7) { t, _ in
                let saw = (t * 82.4 - floor(t * 82.4)) * 2 - 1 + (t * 123.5 - floor(t * 123.5)) * 2 - 1 + 0.5 * ((t * 164.8 - floor(t * 164.8)) * 2 - 1)
                return tanh(saw * 2.2) * 0.6 * exp(-2.6 * t) * att(t, 0.004)
            }
        case (.raclette, _):        // grincement de raclette sur le verre
            render(0.45) { t, k in osc(0, 1750 + 60 * sin(t * 2 * .pi * 33)) * (0.55 + 0.45 * sin(t * 95)) * sin(.pi * k) * 0.7 }
        case (.baguette, _):        // « shimmer » magique qui monte
            render(0.8) { t, k in
                (osc(0, 880 + 1300 * k) * 0.4 + osc(1, 1320 + 1950 * k) * 0.3 + osc(2, 2640 + 2600 * k) * 0.15) * sin(.pi * k) * (0.7 + 0.3 * sin(t * 60))
            }
        case (.etincelles, _):      // crépitement d'étincelles : petits « ting » aléatoires
            render(0.7) { t, k in
                let n = Int(t * 18)
                let f = 2800 + 3400 * Float((n &* 2_654_435_761) & 0xFFFF) / 65_535
                let c = t * 18 - floor(t * 18)
                return sin(2 * .pi * f * t) * exp(-28 * c) * 0.55 * (1 - k * 0.6)
            }
        case (.reflet, _):          // « ding » cristallin
            render(0.9) { t, _ in (osc(0, 1760) + 0.6 * osc(1, 2637) + 0.25 * osc(2, 3520)) * exp(-5 * t) * 0.45 * att(t, 0.002) }
        case (.vitesse, _):         // « whoosh » : bruit filtré à fréquence de coupure qui balaie
            render(0.6) { t, k in
                let a = 0.02 + 0.35 * sin(.pi * k)
                return lowpass(0, noise.next(), a) * sin(.pi * pow(k, 0.7)) * 2.0
            }
        case (.tambours, 1):        // cymbale : bruit aigu + partiels métalliques, longue queue
            render(1.4) { t, _ in
                let hp = noise.next() - lowpass(0, noise.next(), 0.35)
                let metal = osc(0, 3150) * 0.3 + osc(1, 4790) * 0.25 + osc(2, 6020) * 0.2
                return (hp * 0.9 + metal * 0.6) * exp(-3.2 * t) * att(t, 0.002)
            }
        case (.tambours, _):        // coup de tambour : sinus grave qui chute + peau (bruit)
            render(0.35) { t, _ in osc(0, 95 + 120 * exp(-30 * t)) * exp(-11 * t) + lowpass(0, noise.next(), 0.4) * exp(-45 * t) * 0.6 }
        case (.ailes, _):           // agrippe : froissement de plumes + petit choc
            render(0.4) { t, k in
                lowpass(0, noise.next(), 0.22) * (exp(-12 * t) * 1.6 + 0.5 * sin(.pi * k) * (0.5 + 0.5 * sin(t * 170))) + osc(0, 180) * exp(-35 * t) * 0.5
            }
        case (.sable, _):           // chute dans le sable : choc sourd + chuintement des grains
            render(0.9) { t, _ in
                osc(0, 70 + 50 * exp(-25 * t)) * exp(-10 * t) * 0.9 + lowpass(0, noise.next(), 0.3) * exp(-4 * t) * 0.35 * att(t, 0.02)
            }
        case (.noir, _):            // fondu : deux notes graves descendantes, très douces
            render(1.2) { t, k in
                (osc(0, 330 - 80 * k) * 0.5 + osc(1, 247 - 60 * k) * 0.4) * sin(.pi * min(1, k * 1.2)) * (1 - k) * 0.6
            }
        }
        let peak = out.reduce(Float(0)) { max($0, abs($1)) }
        if peak > 1e-6 { let g = 0.89 / peak; for i in out.indices { out[i] *= g } }
        // petits fondus d'entrée / sortie (pas de clic)
        let fin = min(out.count / 2, 44), fout = min(out.count / 2, 441)
        for i in 0..<fin { out[i] *= Float(i) / Float(fin) }
        for i in 0..<fout { out[out.count - 1 - i] *= Float(i) / Float(fout) }
        return out
    }

    /// WAV PCM 16 bits mono.
    public static func wavData(_ x: [Float]) -> Data {
        var d = Data()
        func u32(_ v: UInt32) { var l = v.littleEndian; d.append(Data(bytes: &l, count: 4)) }
        func u16(_ v: UInt16) { var l = v.littleEndian; d.append(Data(bytes: &l, count: 2)) }
        let sr = UInt32(sampleRate)
        d.append("RIFF".data(using: .ascii)!); u32(UInt32(36 + x.count * 2)); d.append("WAVE".data(using: .ascii)!)
        d.append("fmt ".data(using: .ascii)!); u32(16); u16(1); u16(1); u32(sr); u32(sr * 2); u16(2); u16(16)
        d.append("data".data(using: .ascii)!); u32(UInt32(x.count * 2))
        for v in x { u16(UInt16(bitPattern: Int16(max(-1, min(1, v)) * 32_767))) }
        return d
    }
}

/// Lecteur optionnel (AVAudioEngine) : appeler `update(lensTime:)` à chaque image ; un retour en arrière
/// (seek) réarme les déclenchements sans rien jouer. Aucun son n'est joué tant que `start()` n'a pas réussi.
public final class G3DSoundPlayer {
    private let engine = AVAudioEngine()
    private var nodes: [AVAudioPlayerNode] = []
    private var next = 0
    private var buffers: [String: AVAudioPCMBuffer] = [:]
    private var last: Float?
    public var volume: Float = 0.8
    public var options = G3DOptions()
    public private(set) var running = false

    public init?(voices: Int = 8) {
        guard let fmt = AVAudioFormat(standardFormatWithSampleRate: G3DSounds.sampleRate, channels: 1) else { return nil }
        for g in G3DGag.allCases {
            for v in G3DSounds.variants(of: g) {
                let x = G3DSounds.samples(for: g, variant: v)
                guard let b = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(x.count)) else { return nil }
                b.frameLength = AVAudioFrameCount(x.count)
                x.withUnsafeBufferPointer { src in b.floatChannelData![0].update(from: src.baseAddress!, count: x.count) }
                buffers[G3DSounds.fileName(g, variant: v)] = b
            }
        }
        for _ in 0..<max(1, voices) {
            let n = AVAudioPlayerNode()
            engine.attach(n)
            engine.connect(n, to: engine.mainMixerNode, format: fmt)
            nodes.append(n)
        }
    }

    @discardableResult
    public func start() -> Bool {
        do { try engine.start(); nodes.forEach { $0.play() }; running = true } catch { running = false }
        return running
    }

    public func stop() { nodes.forEach { $0.stop() }; engine.stop(); running = false }

    /// À appeler à chaque image avec le temps lentille courant.
    public func update(lensTime t: Float) {
        defer { last = t }
        guard let l = last, running else { return }
        for c in G3DSounds.cues(after: l, through: t, options: options) {
            guard let b = buffers[G3DSounds.fileName(c.gag, variant: c.variant)] else { continue }
            let n = nodes[next % nodes.count]
            next += 1
            n.volume = volume * c.gain
            n.scheduleBuffer(b, at: nil, options: [], completionHandler: nil)
        }
    }
}
