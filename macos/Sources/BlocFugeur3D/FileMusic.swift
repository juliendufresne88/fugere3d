import AVFoundation
import CBlocFugeur
import Foundation

/// Musique en fichiers locaux (lot v3 : Contents/Resources/music/<tune>/NN-style-vN.flac,
/// sinon l'ancien plat NN-*.flac). Lot v4 optionnel dans Resources/music-v4
/// (mêmes noms) : playlist des menus uniquement. FLAC, puis M4A, puis MP3.
/// Style fichier manquant : la puce procédurale du cœur.
/// Vitesse : bf_music_file_rate (hauteur conservée par AVAudioUnitTimePitch).
/// Volume : bf_music_file_gain. Crossfade à puissance constante entre deux
/// boucles (3 s par défaut, 1 s via bf_music_request_style).
private final class BufferBox: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer?
    init(_ b: AVAudioPCMBuffer?) { buffer = b }
}

@MainActor
final class FileMusicPlayer {
    private let engine = AVAudioEngine()
    private let playerA = AVAudioPlayerNode()
    private let playerB = AVAudioPlayerNode()
    private let fadeMixer = AVAudioMixerNode()
    private let timePitch = AVAudioUnitTimePitch()
    private var urls: [Int: URL] = [:]
    private var urlsV4: [Int: URL] = [:]
    private var buffers: [Int: AVAudioPCMBuffer] = [:]
    private var buffersV4: [Int: AVAudioPCMBuffer] = [:]
    private var loading: Int?
    private var loadingBank = 0
    private var started = false
    private var lastLogged = -999
    private var lastLoggedBank = 0
    private var currentBank = Int(BF_MUSIC_BANK_V3)
    private var lastSerial = -1
    private var lastUpdate = Date()
    private var xfadeLogOn = false
    private var logAccum = 0.0
    private let coldFade: Float = 0.40
    private let stagingLog = ProcessInfo.processInfo.environment["BF_STAGING_CAPTURE"] != nil
    private var gainLogT = 0.0
    /// Tant que c'est vrai, `update` ne relance aucune boucle (Tetris Gilligan, Pong 3D).
    private var silenceHeld = false
    /// Journaux hors du bundle : écrire dans Contents/Resources casserait le sceau codesign.
    private static func logsDirectory() -> URL {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.homeDirectoryForCurrentUser
        let dir = base.appendingPathComponent("Bloc-Fugere3D", isDirectory: true)
            .appendingPathComponent("logs", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    private let logURL = FileMusicPlayer.logsDirectory().appendingPathComponent("music-fade.log")
    private let v4LogURL = FileMusicPlayer.logsDirectory().appendingPathComponent("music-v4.log")

    private struct Slot {
        let node: AVAudioPlayerNode
        var index = -1
        var frames: AVAudioFrameCount = 0
        var sampleRate: Double = 48000
        var active = false
        var incoming = true
        var xfadeT: Float = 0
        var xfadeDur: Float = 0
        var env: Float = 0
        var playStarted = Date()
        var waiting = -1
    }

    private var slotA: Slot
    private var slotB: Slot

    init() {
        slotA = Slot(node: playerA)
        slotB = Slot(node: playerB)
        scan()
        engine.attach(playerA)
        engine.attach(playerB)
        engine.attach(fadeMixer)
        engine.attach(timePitch)
        timePitch.pitch = 0
        timePitch.overlap = 8
    }

    private func musicDir() -> URL? {
        Bundle.main.resourceURL?.appendingPathComponent("music")
    }

    private func musicV4Dir() -> URL? {
        Bundle.main.resourceURL?.appendingPathComponent("music-v4")
    }

    private func urlFor(_ index: Int, bank: Int) -> URL? {
        if bank == Int(BF_MUSIC_BANK_V4) { return urlsV4[index] }
        return urls[index]
    }

    private func bufFor(_ index: Int, bank: Int) -> AVAudioPCMBuffer? {
        if bank == Int(BF_MUSIC_BANK_V4) { return buffersV4[index] }
        return buffers[index]
    }

    private func setBuf(_ index: Int, bank: Int, _ buf: AVAudioPCMBuffer) {
        if bank == Int(BF_MUSIC_BANK_V4) { buffersV4[index] = buf }
        else { buffers[index] = buf }
    }

    private func scan() {
        urls.removeAll()
        bf_music_catalog_clear()
        guard let dir = musicDir() else { return }
        let fm = FileManager.default
        let exts = ["flac", "m4a", "mp3"]
        var foundV3 = 0
        for id in 0..<Int(BF_MUSIC_MAX_LOOPS) {
            var rel = [CChar](repeating: 0, count: 160)
            if bf_music_v3_relpath(Int32(id), &rel, 160) == 0 { continue }
            let relStr = String(cString: rel)
            for ext in exts {
                let url = dir.appendingPathComponent(relStr).appendingPathExtension(ext)
                if fm.fileExists(atPath: url.path) {
                    urls[id] = url
                    bf_music_catalog_add(Int32(id))
                    foundV3 += 1
                    break
                }
            }
        }
        if foundV3 == 0 {
            bf_music_catalog_clear()
            if let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
                for ext in exts {
                    for url in items where url.pathExtension.lowercased() == ext {
                        let name = url.lastPathComponent
                        guard name.count > 3, let n = Int(name.prefix(2)), (1...13).contains(n) else { continue }
                        let id = n * 4
                        if urls[id] == nil {
                            urls[id] = url
                            bf_music_catalog_add_legacy(Int32(n))
                        }
                    }
                }
            }
        }
        urlsV4.removeAll()
        bf_music_catalog_clear_v4()
        if let v4dir = musicV4Dir() {
            var foundV4 = 0
            for id in 0..<Int(BF_MUSIC_MAX_LOOPS) {
                var rel = [CChar](repeating: 0, count: 160)
                if bf_music_v4_relpath(Int32(id), &rel, 160) == 0 { continue }
                let relStr = String(cString: rel)
                for ext in exts {
                    let url = v4dir.appendingPathComponent(relStr).appendingPathExtension(ext)
                    if fm.fileExists(atPath: url.path) {
                        urlsV4[id] = url
                        bf_music_catalog_add_v4(Int32(id))
                        foundV4 += 1
                        break
                    }
                }
            }
            logLine("catalog v3=\(foundV3) v4=\(foundV4)")
        }
    }

    var available: Bool { !urls.isEmpty || !urlsV4.isEmpty }

    func hasFile(_ index: Int, bank: Int? = nil) -> Bool {
        let b = bank ?? currentBank
        return index >= 0 && urlFor(index, bank: b) != nil
    }

    private func startEngine(format: AVAudioFormat) {
        if started { return }
        engine.connect(playerA, to: fadeMixer, format: format)
        engine.connect(playerB, to: fadeMixer, format: format)
        engine.connect(fadeMixer, to: timePitch, format: format)
        engine.connect(timePitch, to: engine.mainMixerNode, format: format)
        engine.prepare()
        do {
            try engine.start()
            started = true
        } catch {
            started = false
        }
    }

    private func load(_ index: Int, bank: Int? = nil) {
        let bnk = bank ?? currentBank
        guard let url = urlFor(index, bank: bnk), !(loading == index && loadingBank == bnk) else { return }
        loading = index
        loadingBank = bnk
        DispatchQueue.global(qos: .userInitiated).async {
            var result: AVAudioPCMBuffer?
            if let file = try? AVAudioFile(forReading: url),
               let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) {
                if (try? file.read(into: buf)) != nil { result = buf }
            }
            let box = BufferBox(result)
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if self.loading == index && self.loadingBank == bnk { self.loading = nil }
                    if let b = box.buffer {
                        self.setBuf(index, bank: bnk, b)
                        if self.currentBank == bnk { self.attachIfWaiting(index, b) }
                    }
                }
            }
        }
    }

    private func appendLog(url: URL, data: Data) {
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: url.path) {
            if let h = try? FileHandle(forWritingTo: url) {
                defer { try? h.close() }
                try? h.seekToEnd()
                try? h.write(contentsOf: data)
            }
        } else {
            try? data.write(to: url)
        }
    }

    private func logLine(_ text: String) {
        let ts = ISO8601DateFormatter().string(from: Date())
        let line = "\(ts) \(text)\n"
        if let data = line.data(using: .utf8) {
            appendLog(url: logURL, data: data)
            appendLog(url: v4LogURL, data: data)
        }
    }

    private func logNow(_ index: Int) {
        let bank = currentBank
        if index == lastLogged && bank == lastLoggedBank { return }
        lastLogged = index
        lastLoggedBank = bank
        var rel = [CChar](repeating: 0, count: 160)
        if index >= 0 {
            if bank == Int(BF_MUSIC_BANK_V4) { _ = bf_music_v4_relpath(Int32(index), &rel, 160) }
            else { _ = bf_music_loop_relpath(Int32(index), &rel, 160) }
        }
        let text = "bank=\(bank) loop=\(index) rel=\(String(cString: rel))\n"
        /* Ne pas écrire dans Contents/Resources : ça casse le sceau codesign. */
        let now = FileMusicPlayer.logsDirectory().appendingPathComponent("music-now.txt")
        try? text.write(to: now, atomically: true, encoding: .utf8)
        logLine("playing bank=\(bank) loop=\(index) \(String(cString: rel))")
    }

    private func remainSec(_ s: Slot) -> Double? {
        guard s.active, s.frames > 0 else { return nil }
        if let nt = s.node.lastRenderTime, let pt = s.node.playerTime(forNodeTime: nt) {
            let pos = Double(pt.sampleTime) / s.sampleRate
            let dur = Double(s.frames) / s.sampleRate
            return max(0, dur - pos)
        }
        let elapsed = Date().timeIntervalSince(s.playStarted)
        let dur = Double(s.frames) / s.sampleRate
        return max(0, dur - elapsed)
    }

    private func primary() -> Slot? {
        if slotA.active && slotA.incoming { return slotA }
        if slotB.active && slotB.incoming { return slotB }
        if slotA.active { return slotA }
        if slotB.active { return slotB }
        return nil
    }

    private func startFadeOut(_ s: inout Slot, dur: Float) {
        guard s.active else { return }
        let d = max(dur, 0.001)
        let e = min(max(s.env, 0), 1)
        s.incoming = false
        s.xfadeDur = d
        s.xfadeT = d * (2.0 / Float.pi) * acos(e)
    }

    private func playOn(_ s: inout Slot, index: Int, buf: AVAudioPCMBuffer, dur: Float, incoming: Bool) {
        startEngine(format: buf.format)
        guard started else { return }
        s.node.stop()
        s.index = index
        s.frames = buf.frameLength
        s.sampleRate = buf.format.sampleRate
        s.active = true
        s.incoming = incoming
        s.xfadeDur = dur
        s.xfadeT = 0
        s.env = incoming ? 0 : 1
        s.waiting = -1
        s.playStarted = Date()
        s.node.volume = s.env
        s.node.scheduleBuffer(buf, at: nil, options: [], completionHandler: nil)
        s.node.play()
        if incoming { logNow(index) }
    }

    private func attachIfWaiting(_ index: Int, _ buf: AVAudioPCMBuffer) {
        if slotA.waiting == index && !slotA.active {
            playOn(&slotA, index: index, buf: buf, dur: slotA.xfadeDur, incoming: true)
        } else if slotB.waiting == index && !slotB.active {
            playOn(&slotB, index: index, buf: buf, dur: slotB.xfadeDur, incoming: true)
        }
    }

    private func beginXfade(to index: Int, dur: Float) {
        let outIsA: Bool
        if slotA.active && slotA.incoming { outIsA = true }
        else if slotB.active && slotB.incoming { outIsA = false }
        else if slotA.active { outIsA = true }
        else if slotB.active { outIsA = false }
        else { outIsA = false }

        if slotA.active || slotB.active {
            if outIsA { startFadeOut(&slotA, dur: dur) }
            else { startFadeOut(&slotB, dur: dur) }
        }

        var incomingIsA = !outIsA
        if !slotA.active && !slotB.active { incomingIsA = true }
        if incomingIsA && slotA.active && !slotA.incoming {
            /* A is outgoing, use B */
            incomingIsA = false
        }
        if !incomingIsA && slotB.active && !slotB.incoming {
            incomingIsA = true
        }

        func arm(_ s: inout Slot) {
            if s.active && s.incoming == false {
                /* should not arm an outgoing slot */
            }
            if s.active { s.node.stop() }
            s.active = false
            s.waiting = index
            s.incoming = true
            s.xfadeDur = dur
            s.xfadeT = 0
            s.env = 0
            s.index = -1
        }

        if incomingIsA { arm(&slotA) } else { arm(&slotB) }

        let outId = outIsA ? slotA.index : (slotB.active || slotB.xfadeDur > 0 ? slotB.index : -1)
        logLine(String(format: "xfade start bank=%d out=%d in=%d dur=%.3f", currentBank, outId, index, dur))
        xfadeLogOn = true
        logAccum = 0

        if let buf = bufFor(index, bank: currentBank) {
            if incomingIsA { playOn(&slotA, index: index, buf: buf, dur: dur, incoming: true) }
            else { playOn(&slotB, index: index, buf: buf, dur: dur, incoming: true) }
        } else {
            load(index, bank: currentBank)
        }
    }

    private func tickFades(dt: Float) {
        func tick(_ s: inout Slot) {
            guard s.active else { return }
            if s.xfadeDur > 0 {
                s.xfadeT += dt
                let t = min(s.xfadeT, s.xfadeDur)
                s.env = bf_music_crossfade_gain(t, s.xfadeDur, s.incoming ? 1 : 0)
                s.node.volume = s.env
                if !s.incoming && s.xfadeT >= s.xfadeDur {
                    s.node.stop()
                    s.active = false
                    s.xfadeDur = 0
                    s.env = 0
                } else if s.incoming && s.xfadeT >= s.xfadeDur {
                    s.xfadeDur = 0
                    s.xfadeT = 0
                    s.env = 1
                    s.node.volume = 1
                }
            } else {
                s.node.volume = s.env
            }
        }
        tick(&slotA)
        tick(&slotB)
        if xfadeLogOn {
            logAccum += Double(dt)
            if logAccum >= 0.05 {
                let outEnv = slotA.incoming ? slotB.env : slotA.env
                let inEnv = slotA.incoming ? slotA.env : slotB.env
                logLine(String(format: "xfade env_out=%.3f env_in=%.3f a=%.3f b=%.3f", outEnv, inEnv, slotA.env, slotB.env))
                logAccum = 0
            }
            if slotA.xfadeDur == 0 && slotB.xfadeDur == 0 { xfadeLogOn = false }
        }
    }

    /// Coupe les lecteurs tout de suite. Le moteur reste prêt pour la reprise.
    func silenceNow() {
        if slotA.active { slotA.node.stop(); slotA.active = false }
        if slotB.active { slotB.node.stop(); slotB.active = false }
        slotA.waiting = -1
        slotB.waiting = -1
        fadeMixer.outputVolume = 0
        if started { engine.mainMixerNode.outputVolume = 0 }
    }

    /// `true` : plus aucune relance tant que Gilligan ou Pong 3D occupe le son.
    /// `false` : la prochaine `update` redémarre la boucle courante.
    func holdSilence(_ held: Bool) {
        let was = silenceHeld
        silenceHeld = held
        if held {
            silenceNow()
        } else if was {
            lastSerial = -1
            lastUpdate = Date()
        }
    }

    func update(game: UnsafeMutablePointer<BfGame>, gainTrim: Float = 1) {
        if silenceHeld {
            silenceNow()
            lastUpdate = Date()
            return
        }
        bf_music_ensure_loop(game)
        currentBank = Int(bf_music_file_bank(game))
        let now = Date()
        let dt = min(0.1, max(0, now.timeIntervalSince(lastUpdate)))
        lastUpdate = now

        if let p = primary(), p.active, p.incoming, p.xfadeDur <= 0,
           let rem = remainSec(p), rem <= Double(BF_MUSIC_CROSSFADE_DEFAULT_SEC) + 0.02 {
            bf_music_notify_track_ended(game)
            bf_music_ensure_loop(game)
            currentBank = Int(bf_music_file_bank(game))
        }

        let want = Int(bf_music_file_index(game))
        let serial = Int(bf_music_play_serial(game))
        let haveFile = hasFile(want, bank: currentBank)
        let anyActive = slotA.active || slotB.active
        bf_game_set_external_music(game, (haveFile || anyActive) ? 1 : 0)

        if !haveFile && !anyActive {
            if slotA.active { slotA.node.stop(); slotA.active = false }
            if slotB.active { slotB.node.stop(); slotB.active = false }
            fadeMixer.outputVolume = 0
            return
        }

        if haveFile && want >= 0 && serial != lastSerial {
            let dur: Float = (lastSerial < 0 || primary() == nil) ? coldFade : bf_music_take_crossfade_seconds(game)
            beginXfade(to: want, dur: dur)
            lastSerial = serial
        }
        if haveFile && want >= 0, bufFor(want, bank: currentBank) == nil { load(want, bank: currentBank) }

        let rate = Float(bf_music_file_rate(game))
        if abs(timePitch.rate - rate) > 0.0005 { timePitch.rate = rate }
        let trim = gainTrim.isFinite ? max(0, gainTrim) : 1
        if started { engine.mainMixerNode.outputVolume = 1 }
        fadeMixer.outputVolume = Float(bf_music_file_gain(game)) * trim * 0.9
        if stagingLog {
            gainLogT += dt
            if gainLogT >= 1.0 {
                gainLogT = 0
                let rel = primary().map { s in urlFor(s.index, bank: currentBank)?.lastPathComponent ?? "?" } ?? "-"
                logLine("staging gain=\(String(format: "%.2f", fadeMixer.outputVolume)) engine=\(engine.isRunning) file=\(rel)")
            }
        }
        tickFades(dt: Float(dt))
    }

    func shutdown() {
        playerA.stop()
        playerB.stop()
        engine.stop()
        slotA.active = false
        slotB.active = false
    }
}
