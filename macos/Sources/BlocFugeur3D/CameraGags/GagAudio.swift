// GagAudio.swift — événements audio nommés + horaire des déclenchements + petit synthé
// en code (aucun fichier audio requis) + lecteur AVAudioEngine optionnel.
// L'intégrateur peut ignorer GagSynth/GagAudioPlayer et brancher ses propres sons sur onAudioEvent.

import AVFoundation
import Foundation

enum GagAudioEvent: Hashable, Sendable {
    case pigeonFlap, bonk, glassCrack, featherPuff, dizzyTweet, pigeonSlide, pigeonFall
    case punkEnter, squeegeeSqueak, wandSparkle, lensRepaired, whoosh
    case rotorStart, rotorStop, windGust
    case drumHit(index: Int), drumCrash
    case gilliganYelp, cameraGrab, buttThump, cameraDrop, sandThud
    case fadeOut, finished, stopAll

    /// Événements de contrôle (pas d'échantillon : démarrer/arrêter une boucle, fondu, fin).
    var isControl: Bool {
        switch self {
        case .rotorStop, .fadeOut, .finished, .stopAll: return true
        default: return false
        }
    }

    /// Nom de l'élément ElevenLabs correspondant, ou nil pour un événement de contrôle.
    var elevenItem: String? {
        switch self {
        case .pigeonFlap: return "pigeonFlap"
        case .bonk: return "bonk"
        case .glassCrack: return "glassCrack"
        case .featherPuff: return "featherPuff"
        case .dizzyTweet: return "dizzyTweet"
        case .pigeonSlide: return "pigeonSlide"
        case .pigeonFall: return "pigeonFall"
        case .punkEnter: return "punkEnter"
        case .squeegeeSqueak: return "squeegeeSqueak"
        case .wandSparkle: return "wandSparkle"
        case .lensRepaired: return "lensRepaired"
        case .whoosh: return "whoosh"
        case .rotorStart: return "rotorStart"
        case .windGust: return "windGust"
        case .drumHit(let i): return "drumHit\(i % 4)"
        case .drumCrash: return "drumCrash"
        case .gilliganYelp: return "gilliganYelp"
        case .cameraGrab: return "cameraGrab"
        case .buttThump: return "buttThump"
        case .cameraDrop: return "cameraDrop"
        case .sandThud: return "sandThud"
        case .rotorStop, .fadeOut, .finished, .stopAll: return nil
        }
    }
}

struct GagCue: Sendable {
    var time: Float
    var event: GagAudioEvent
}

extension GagSchedule {
    /// Tous les déclenchements audio, triés par temps. Le dernier est .finished à totalDuration.
    static let audioCues: [GagCue] = {
        let S = GagSchedule.self
        var c: [GagCue] = [
            GagCue(time: 0.05, event: .pigeonFlap),
            GagCue(time: 0.5, event: .pigeonFlap),
            GagCue(time: S.pigeonImpact, event: .bonk),
            GagCue(time: S.pigeonImpact + 0.02, event: .glassCrack),
            GagCue(time: S.pigeonImpact + 0.05, event: .featherPuff),
            GagCue(time: S.pigeonImpact + 0.2, event: .dizzyTweet),
            GagCue(time: S.pigeonSlideStart, event: .pigeonSlide),
            GagCue(time: S.pigeonFallStart, event: .pigeonFall),
            GagCue(time: S.punkEnter, event: .punkEnter),
            GagCue(time: S.wandStart, event: .wandSparkle),
            GagCue(time: S.wandStart + 0.8, event: .wandSparkle),
            GagCue(time: S.repairDone, event: .lensRepaired),
            GagCue(time: S.ejectStart, event: .whoosh),
            GagCue(time: 10.0, event: .rotorStart),
            GagCue(time: 13.5, event: .windGust),
            GagCue(time: 20.0, event: .rotorStop),
            GagCue(time: S.drumCrash, event: .drumCrash),
            GagCue(time: S.drumCrash + 0.1, event: .gilliganYelp),
            GagCue(time: S.grabMoment, event: .cameraGrab),
            GagCue(time: S.buttImpact, event: .buttThump),
            GagCue(time: S.release, event: .cameraDrop),
            GagCue(time: S.sandImpact, event: .sandThud),
            GagCue(time: GagSchedule.span(.fadeToBlack)!.start, event: .fadeOut),
            GagCue(time: S.totalDuration, event: .finished),
        ]
        for k in 0..<S.washStrokes { c.append(GagCue(time: S.washStroke(k).start, event: .squeegeeSqueak)) }
        for (i, t) in S.drumHits.enumerated() { c.append(GagCue(time: t, event: .drumHit(index: i))) }
        // Tri stable : à temps égal, l'ordre de déclaration est conservé.
        return c.enumerated().sorted { $0.element.time != $1.element.time ? $0.element.time < $1.element.time : $0.offset < $1.offset }.map { $0.element }
    }()
}

/// Synthé cartoon minimaliste : renvoie un tampon mono Float [-1, 1] pour chaque événement.
enum GagSynth {
    static let sampleRate: Double = 44_100

    private struct Noise {
        var s: UInt32
        mutating func next() -> Float {
            s = s &* 1_664_525 &+ 1_013_904_223
            return Float(s >> 8) / Float(1 << 24) * 2 - 1
        }
    }

    static func samples(for event: GagAudioEvent) -> [Float] {
        if event.isControl { return [] }
        let sr = Float(sampleRate)
        var noise = Noise(s: 0xC0FFEE)
        var out: [Float] = []

        func render(_ seconds: Float, _ f: (Float, Float) -> Float) {
            let n = Int(seconds * sr)
            out = [Float](repeating: 0, count: n)
            for i in 0..<n {
                let t = Float(i) / sr
                out[i] = f(t, t / seconds)
            }
        }
        var phase: Float = 0
        func osc(_ freq: Float) -> Float {
            phase += 2 * .pi * freq / sr
            if phase > 2 * .pi { phase -= 2 * .pi }
            return sin(phase)
        }
        var lp: Float = 0
        func lowpass(_ x: Float, _ k: Float) -> Float { lp += (x - lp) * k; return lp }

        switch event {
        case .pigeonFlap:
            render(0.16) { t, _ in lowpass(noise.next(), 0.2) * exp(-20 * t) * (1 + sin(t * 120)) }
        case .bonk:
            render(0.3) { t, _ in osc(140 + 300 * exp(-18 * t)) * exp(-9 * t) + noise.next() * exp(-120 * t) * 0.5 }
        case .glassCrack:
            render(0.4) { t, _ in
                let burst = (Int(t * 60) % 3 == 0) ? Float(1) : 0.25
                return (noise.next() - lowpass(noise.next(), 0.3)) * burst * exp(-7 * t)
            }
        case .featherPuff:
            render(0.35) { t, k in lowpass(noise.next(), 0.06) * sin(.pi * k) * 2 }
        case .dizzyTweet:
            render(1.0) { t, _ in
                let chirp = gagFract(t * 4)
                return osc(2200 + 800 * chirp + 60 * sin(t * 60)) * exp(-6 * chirp) * 0.6
            }
        case .pigeonSlide, .squeegeeSqueak:
            let base: Float = event == .pigeonSlide ? 900 : 1800
            render(event == .pigeonSlide ? 0.8 : 0.45) { t, k in
                osc(base - (event == .pigeonSlide ? 300 * k : 0) + 40 * sin(t * 2 * .pi * 35)) * (0.5 + 0.5 * sin(t * 90)) * sin(.pi * k) * 0.7
            }
        case .pigeonFall, .cameraDrop:
            let (f0, f1): (Float, Float) = event == .pigeonFall ? (1500, 300) : (1200, 400)
            render(event == .pigeonFall ? 0.6 : 0.45) { _, k in osc(f0 + (f1 - f0) * k) * (1 - k) * 0.6 }
        case .punkEnter:
            render(0.55) { t, _ in
                let saw = gagFract(t * 82.4) * 2 - 1 + gagFract(t * 123.5) * 2 - 1
                return max(-0.6, min(0.6, saw * 1.6)) * exp(-3 * t)
            }
        case .wandSparkle:
            render(0.7) { t, _ in
                let n = Int(t * 16)
                let f = 3000 + 3000 * gagHash(77, n)
                return sin(2 * .pi * f * t) * exp(-30 * gagFract(t * 16)) * 0.5
            }
        case .lensRepaired:
            render(0.7) { t, _ in (sin(2 * .pi * 1760 * t) + 0.6 * sin(2 * .pi * 2637 * t)) * exp(-5 * t) * 0.5 }
        case .whoosh:
            render(0.6) { _, k in
                let cutoff = 0.02 + 0.25 * sin(.pi * k)
                return lowpass(noise.next(), cutoff) * sin(.pi * k) * 2.5
            }
        case .rotorStart:
            // Boucle d'une seconde (le lecteur la répète jusqu'à .rotorStop).
            render(1.0) { t, _ in lowpass(noise.next(), 0.05) * (0.4 + 0.6 * max(0, sin(2 * .pi * 12 * t))) * 3 }
        case .windGust:
            render(1.2) { _, k in lowpass(noise.next(), 0.03) * sin(.pi * k) * 3 }
        case let .drumHit(index):
            let gain = 0.55 + 0.45 * Float(min(index, 7)) / 7
            render(0.5) { t, _ in (osc(45 + 45 * exp(-25 * t)) * exp(-7 * t) + noise.next() * exp(-80 * t) * 0.4) * gain }
        case .drumCrash:
            render(1.5) { t, _ in osc(45 + 50 * exp(-25 * t)) * exp(-6 * t) + (noise.next() - lowpass(noise.next(), 0.2)) * exp(-2.5 * t) * 0.6 }
        case .gilliganYelp:
            render(0.55) { t, k in
                let f = 500 + 400 * sin(.pi * min(1, k * 1.6)) - 200 * k
                return (gagFract(t * (f + 20 * sin(t * 40))) * 2 - 1) * sin(.pi * k) * 0.45
            }
        case .cameraGrab:
            render(0.22) { t, _ in osc(90) * exp(-20 * t) + noise.next() * exp(-30 * t) * (0.5 + 0.5 * sin(t * 300)) * 0.5 }
        case .buttThump:
            render(0.7) { t, _ in osc(60) * exp(-14 * t) + sin(2 * .pi * (150 + 40 * sin(t * 60)) * t) * exp(-5 * t) * 0.4 }
        case .sandThud:
            render(0.4) { t, _ in osc(55) * exp(-10 * t) * 0.8 + lowpass(noise.next(), 0.04) * exp(-8 * t) * 2 }
        case .rotorStop, .fadeOut, .finished, .stopAll:
            return []
        }
        // Normalisation à 0.9 crête.
        var peak: Float = 0
        for v in out where v.isFinite { peak = max(peak, abs(v)) }
        if peak > 0 { let g = 0.9 / peak; for i in out.indices { out[i] = out[i].isFinite ? out[i] * g : 0 } }
        return out
    }
}

/// Lecteur optionnel : joue les sons synthétisés via AVAudioEngine. À brancher sur
/// GilliganIntroController.onAudioEvent. Ne pas instancier en test headless.
@MainActor
final class GagAudioPlayer {
    /// Tampon ElevenLabs (branché par GilliganView). nil = garder le synthé.
    static var tamponExterne: ((GagAudioEvent) -> AVAudioPCMBuffer?)?
    private let engine = AVAudioEngine()
    private var voices: [AVAudioPlayerNode] = []
    private let rotor = AVAudioPlayerNode()
    private var next = 0
    private let format: AVAudioFormat
    private var cache: [GagAudioEvent: AVAudioPCMBuffer] = [:]
    var volume: Float = 0.8 { didSet { engine.mainMixerNode.outputVolume = volume } }

    init?() {
        guard let f = AVAudioFormat(standardFormatWithSampleRate: GagSynth.sampleRate, channels: 1) else { return nil }
        format = f
        for _ in 0..<8 {
            let n = AVAudioPlayerNode()
            engine.attach(n)
            engine.connect(n, to: engine.mainMixerNode, format: f)
            voices.append(n)
        }
        engine.attach(rotor)
        engine.connect(rotor, to: engine.mainMixerNode, format: f)
        engine.mainMixerNode.outputVolume = volume
        do { try engine.start() } catch { return nil }
    }

    private func buffer(_ e: GagAudioEvent) -> AVAudioPCMBuffer? {
        if let ext = Self.tamponExterne, let b = ext(e) { return b }
        if let b = cache[e] { return b }
        let s = GagSynth.samples(for: e)
        guard !s.isEmpty, let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(s.count)),
              let ch = b.floatChannelData else { return nil }
        b.frameLength = AVAudioFrameCount(s.count)
        s.withUnsafeBufferPointer { src in ch[0].update(from: src.baseAddress!, count: s.count) }
        cache[e] = b
        return b
    }

    func handle(_ e: GagAudioEvent) {
        switch e {
        case .rotorStart:
            guard let b = buffer(e) else { return }
            rotor.stop()
            rotor.volume = 0.5
            rotor.scheduleBuffer(b, at: nil, options: .loops, completionHandler: nil)
            rotor.play()
        case .rotorStop:
            rotor.stop()
        case .fadeOut:
            rotor.stop()
        case .stopAll, .finished:
            rotor.stop()
            for v in voices { v.stop() }
        default:
            guard let b = buffer(e) else { return }
            let v = voices[next]
            next = (next + 1) % voices.count
            v.stop()
            v.scheduleBuffer(b, at: nil, options: [], completionHandler: nil)
            v.play()
        }
    }

    func shutdown() {
        handle(.stopAll)
        engine.stop()
    }
}
