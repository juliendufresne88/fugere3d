// TgSfxPlayer.swift — lecteur AVAudioEngine des effets et ambiances (moteur séparé de GagAudioPlayer).
// API par événement nommé : trigger (ponctuel), start / stop (boucles), volume par événement et volume général.
// Les fondus progressent dans update(dt:), à appeler à chaque image (GilliganView.step()).

import AVFoundation
import Foundation

/// Action rejouable (pour les timelines de cues).
enum TgSfxAction: Sendable {
    case trigger(TgSfxEvent, volume: Float)
    case start(TgSfxEvent, volume: Float, fadeIn: Float)
    case stop(TgSfxEvent, fadeOut: Float)
    case setVolume(TgSfxEvent, volume: Float, ramp: Float)
    case stopAll(fadeOut: Float)
}

struct TgSfxCue: Sendable {
    var time: Double
    var action: TgSfxAction
}

/// Liste de cues triées, avancée par le temps de la séquence (pur, testable sans audio).
struct TgSfxTimeline: Sendable {
    let cues: [TgSfxCue]
    private(set) var next = 0

    init(_ cues: [TgSfxCue]) {
        self.cues = cues.enumerated().sorted { $0.element.time != $1.element.time ? $0.element.time < $1.element.time : $0.offset < $1.offset }.map { $0.element }
    }

    /// Renvoie les actions dont le temps est ≤ t (dans l'ordre), une seule fois chacune.
    mutating func advance(to t: Double) -> [TgSfxAction] {
        var out: [TgSfxAction] = []
        while next < cues.count, cues[next].time <= t {
            out.append(cues[next].action)
            next += 1
        }
        return out
    }

    /// Repositionne sans rejouer les cues antérieures (seek).
    mutating func reset(to t: Double = -1) {
        next = cues.firstIndex { $0.time > t } ?? cues.count
    }
}

@MainActor
final class TgSfxPlayer {
    private let engine = AVAudioEngine()
    private let format: AVAudioFormat
    private var voices: [AVAudioPlayerNode] = []
    private var nextVoice = 0
    private var loopNodes: [TgSfxEvent: AVAudioPlayerNode] = [:]
    private var buffers: [TgSfxEvent: AVAudioPCMBuffer] = [:]
    private var buffersEleven: [String: AVAudioPCMBuffer] = [:]
    private var eventVolume: [TgSfxEvent: Float] = [:]
    /// Niveau de fondu courant / visé / vitesse (par seconde) des boucles.
    private var fadeLevel: [TgSfxEvent: Float] = [:]
    private var fadeTarget: [TgSfxEvent: Float] = [:]
    private var fadeRate: [TgSfxEvent: Float] = [:]
    private var volTarget: [TgSfxEvent: Float] = [:]
    private var volRate: [TgSfxEvent: Float] = [:]

    var masterVolume: Float {
        didSet { engine.mainMixerNode.outputVolume = max(0, min(1, masterVolume)) }
    }

    /// Échoue (nil) si le moteur audio ne démarre pas : la séquence peut alors jouer en silence.
    init?(masterVolume: Float = 0.8, voices count: Int = 10) {
        guard let f = AVAudioFormat(standardFormatWithSampleRate: Double(tgSfxSampleRate), channels: 1) else { return nil }
        format = f
        self.masterVolume = masterVolume
        for _ in 0..<max(1, count) {
            let n = AVAudioPlayerNode()
            engine.attach(n)
            engine.connect(n, to: engine.mainMixerNode, format: f)
            voices.append(n)
        }
        engine.mainMixerNode.outputVolume = max(0, min(1, masterVolume))
        do { try engine.start() } catch { return nil }
    }

    /// Pré-calcule les tampons (≈ quelques dixièmes de seconde en -O). À appeler avant la séquence.
    func preload(_ events: [TgSfxEvent] = TgSfxEvent.allCases) {
        for e in events {
            if case .pret = TgElevenAudio.etat() {
                _ = bufferEleven(e, .v1)
                _ = bufferEleven(e, .v2)
            }
            _ = buffer(e)
        }
    }

    /// Installe des échantillons déjà rendus (par ex. calculés hors du fil principal avec TgSfxSynth.render).
    func install(_ e: TgSfxEvent, samples: [Float]) {
        guard !samples.isEmpty, let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let ch = b.floatChannelData else { return }
        b.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { src in ch[0].update(from: src.baseAddress!, count: samples.count) }
        buffers[e] = b
    }

    private func bufferEleven(_ e: TgSfxEvent, _ v: TgSonsVersion) -> AVAudioPCMBuffer? {
        let key = e.rawValue + "|" + v.rawValue
        if let b = buffersEleven[key] { return b }
        guard let url = TgElevenAudio.url(e.rawValue, version: v),
              let b = TgElevenDecode.pcmBuffer(url: url, format: format) else { return nil }
        buffersEleven[key] = b
        return b
    }

    private func buffer(_ e: TgSfxEvent) -> AVAudioPCMBuffer? {
        if case .pret = TgElevenAudio.etat() {
            let v = TgElevenAudio.versionEffective(pour: e.rawValue)
            if let b = bufferEleven(e, v) { return b }
        }
        if let b = buffers[e] { return b }
        install(e, samples: TgSfxSynth.render(e))
        return buffers[e]
    }

    // MARK: API par événement

    /// Son ponctuel. Pour un événement en boucle, équivaut à start(e, volume:).
    func trigger(_ e: TgSfxEvent, volume: Float = 1) {
        if e.isLoop { start(e, volume: volume); return }
        guard let b = buffer(e) else { return }
        let v = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        v.stop()
        v.volume = clamp(volume) * clamp(eventVolume[e] ?? 1) * e.spec.defaultGain
        v.scheduleBuffer(b, at: nil, options: [], completionHandler: nil)
        v.play()
    }

    /// Démarre une ambiance en boucle (sans effet si elle joue déjà, sauf remontée du fondu).
    func start(_ e: TgSfxEvent, volume: Float = 1, fadeIn: Float = 0.5) {
        guard e.isLoop else { trigger(e, volume: volume); return }
        eventVolume[e] = clamp(volume)
        volTarget[e] = nil
        let node: AVAudioPlayerNode
        if let n = loopNodes[e], n.isPlaying {
            node = n
        } else {
            guard let b = buffer(e) else { return }
            let n = loopNodes[e] ?? {
                let nn = AVAudioPlayerNode()
                engine.attach(nn)
                engine.connect(nn, to: engine.mainMixerNode, format: format)
                return nn
            }()
            loopNodes[e] = n
            n.stop()
            n.scheduleBuffer(b, at: nil, options: .loops, completionHandler: nil)
            fadeLevel[e] = fadeIn > 0 ? 0 : 1
            n.play()
            node = n
        }
        fadeTarget[e] = 1
        fadeRate[e] = fadeIn > 0 ? 1 / fadeIn : 1_000
        if fadeIn <= 0 { fadeLevel[e] = 1 }
        applyVolume(e, node)
    }

    /// Arrête une ambiance (fondu de sortie si fadeOut > 0 : nécessite update(dt:)).
    func stop(_ e: TgSfxEvent, fadeOut: Float = 0.5) {
        guard let n = loopNodes[e] else { return }
        if fadeOut <= 0 {
            n.stop()
            fadeLevel[e] = 0
            fadeTarget[e] = nil
            return
        }
        fadeTarget[e] = 0
        fadeRate[e] = 1 / fadeOut
    }

    /// Coupe tout (ponctuels immédiatement, boucles avec fondu éventuel).
    func stopAll(fadeOut: Float = 0) {
        for v in voices { v.stop() }
        for e in Array(loopNodes.keys) { stop(e, fadeOut: fadeOut) }
    }

    /// Volume d'un événement (0…1), éventuellement en rampe (secondes, nécessite update(dt:)).
    func setVolume(_ e: TgSfxEvent, _ volume: Float, ramp: Float = 0) {
        if ramp <= 0 {
            eventVolume[e] = clamp(volume)
            volTarget[e] = nil
            if let n = loopNodes[e] { applyVolume(e, n) }
        } else {
            volTarget[e] = clamp(volume)
            volRate[e] = abs(clamp(volume) - (eventVolume[e] ?? 1)) / ramp
        }
    }

    func volume(of e: TgSfxEvent) -> Float { eventVolume[e] ?? 1 }

    func isPlaying(_ e: TgSfxEvent) -> Bool { loopNodes[e]?.isPlaying ?? false }

    func perform(_ a: TgSfxAction) {
        switch a {
        case let .trigger(e, v): trigger(e, volume: v)
        case let .start(e, v, f): start(e, volume: v, fadeIn: f)
        case let .stop(e, f): stop(e, fadeOut: f)
        case let .setVolume(e, v, r): setVolume(e, v, ramp: r)
        case let .stopAll(f): stopAll(fadeOut: f)
        }
    }

    /// Fait progresser fondus et rampes. Appeler à chaque image avec dt en secondes.
    func update(dt: Float) {
        let d = max(0, min(0.25, dt))
        for (e, n) in loopNodes {
            var changed = false
            if let target = fadeTarget[e] {
                var lv = fadeLevel[e] ?? 1
                let step = (fadeRate[e] ?? 1) * d
                lv = lv < target ? min(target, lv + step) : max(target, lv - step)
                fadeLevel[e] = lv
                changed = true
                if lv == target {
                    fadeTarget[e] = nil
                    if target == 0 { n.stop() }
                }
            }
            if let vt = volTarget[e] {
                var v = eventVolume[e] ?? 1
                let step = (volRate[e] ?? 1) * d
                v = v < vt ? min(vt, v + step) : max(vt, v - step)
                eventVolume[e] = v
                if v == vt { volTarget[e] = nil }
                changed = true
            }
            if changed { applyVolume(e, n) }
        }
    }

    func shutdown() {
        stopAll(fadeOut: 0)
        engine.stop()
    }

    private func applyVolume(_ e: TgSfxEvent, _ n: AVAudioPlayerNode) {
        n.volume = clamp(eventVolume[e] ?? 1) * (fadeLevel[e] ?? 1) * e.spec.defaultGain
    }

    private func clamp(_ v: Float) -> Float { max(0, min(1, v.isFinite ? v : 0)) }
}

extension TgSfxTimeline {
    /// EXEMPLE de minutage pour la nouvelle séquence (temps arbitraires, la séquence n'est pas encore codée) :
    /// à recaler sur les vraies phases quand elles existeront.
    static let exampleSequence = TgSfxTimeline([
        TgSfxCue(time: 0.0, action: .start(.earthquakeRumble, volume: 1, fadeIn: 1.0)),
        TgSfxCue(time: 1.5, action: .trigger(.tectonicCrack, volume: 1)),
        TgSfxCue(time: 3.0, action: .trigger(.tectonicCrack, volume: 0.8)),
        TgSfxCue(time: 4.0, action: .trigger(.islandSinking, volume: 1)),
        TgSfxCue(time: 6.0, action: .start(.volcanoRumble, volume: 0.9, fadeIn: 1.5)),
        TgSfxCue(time: 8.0, action: .stop(.earthquakeRumble, fadeOut: 2.0)),
        TgSfxCue(time: 9.0, action: .trigger(.volcanoEruption, volume: 1)),
        TgSfxCue(time: 12.0, action: .stop(.volcanoRumble, fadeOut: 2.5)),
        TgSfxCue(time: 12.0, action: .start(.atmosphereWind, volume: 0.8, fadeIn: 1.5)),
        TgSfxCue(time: 15.0, action: .start(.oceanWaves, volume: 1, fadeIn: 2.0)),
        TgSfxCue(time: 16.0, action: .start(.waterfall, volume: 0.6, fadeIn: 2.0)),
        TgSfxCue(time: 17.0, action: .stop(.atmosphereWind, fadeOut: 2.0)),
        TgSfxCue(time: 18.0, action: .trigger(.samRaftStretch, volume: 1)),
        TgSfxCue(time: 18.5, action: .start(.tropicalLoop, volume: 0.8, fadeIn: 2.0)),
        TgSfxCue(time: 21.0, action: .trigger(.landing, volume: 1)),
        TgSfxCue(time: 23.0, action: .trigger(.samToToucan, volume: 1)),
        TgSfxCue(time: 25.0, action: .trigger(.cameraButtKick, volume: 1)),
        TgSfxCue(time: 27.0, action: .stopAll(fadeOut: 1.5)),
    ])
}
