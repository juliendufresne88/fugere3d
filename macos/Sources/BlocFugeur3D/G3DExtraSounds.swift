import AVFoundation
import Foundation
import QuartzCore

/// Sons additionnels de Mousse (saleté après le flash, notes au fondu au noir).
/// S'ajoutent aux sons déjà en place (synthèse GagAudio + ElevenLabs) sans les remplacer.
final class G3DExtraSounds {
    private var live: [AVAudioPlayer] = []
    private var pending: [(deadline: TimeInterval, name: String, volume: Float)] = []

    /// `directory` sert aux tests hors bundle (pas d'état global mutable, Swift 6).
    static func url(_ name: String, directory: URL? = nil) -> URL? {
        let n = name.hasSuffix(".wav") ? String(name.dropLast(4)) : name
        if let dir = directory {
            let u = dir.appendingPathComponent(n + ".wav")
            if FileManager.default.fileExists(atPath: u.path) { return u }
        }
        if let u = Bundle.main.url(forResource: n, withExtension: "wav", subdirectory: "camera-gags-3d") {
            return u
        }
        if let u = Bundle.main.url(forResource: n, withExtension: "wav") {
            return u
        }
        return nil
    }

    @discardableResult
    func play(_ name: String, volume: Float = 0.6, delay: TimeInterval = 0) -> Bool {
        if delay > 0.0005 {
            pending.append((CACurrentMediaTime() + delay, name, volume))
            return Self.url(name) != nil
        }
        return playNow(name, volume: volume)
    }

    func update() {
        guard !pending.isEmpty else { return }
        let now = CACurrentMediaTime()
        let due = pending.filter { $0.deadline <= now }
        pending.removeAll { $0.deadline <= now }
        for p in due { _ = playNow(p.name, volume: p.volume) }
    }

    func stopAll() {
        pending.removeAll()
        for p in live { p.stop() }
        live.removeAll()
    }

    private func playNow(_ name: String, volume: Float) -> Bool {
        live.removeAll { !$0.isPlaying }
        guard let u = Self.url(name) else { return false }
        guard let p = try? AVAudioPlayer(contentsOf: u) else { return false }
        p.volume = max(0, min(1, volume))
        p.prepareToPlay()
        let ok = p.play()
        live.append(p)
        return ok
    }
}
