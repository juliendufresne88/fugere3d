import AVFoundation
import AudioToolbox
import CBlocFugeur
import Cocoa
import MetalKit
import QuartzCore
import GameController

private func aqCallback(_ user: UnsafeMutableRawPointer?, _ queue: AudioQueueRef, _ buf: AudioQueueBufferRef) {
    let audio = Unmanaged<SpeakerAudio>.fromOpaque(user!).takeUnretainedValue()
    audio.fill(queue, buf)
}

@MainActor
final class FrenchSpeech {
    private let synth = AVSpeechSynthesizer()
    private let voice = AVSpeechSynthesisVoice(language: "fr-CA") ?? AVSpeechSynthesisVoice(language: "fr-FR")
    private var player: AVAudioPlayer?
    private(set) var lastDurationMs: Int = 0

    private static let whoNames = ["", "hugo", "maxime", "sam", "milou", "owen", "helene"]
    private static let kindNames = ["", "intro", "quip", "over"]

    private func clipURL(who: Int32, kind: Int32, index: Int32) -> URL? {
        let wi = Int(who)
        let ki = Int(kind)
        guard wi >= 1, wi < Self.whoNames.count, ki >= 1, ki < Self.kindNames.count else { return nil }
        let stem = "\(Self.whoNames[wi])_\(Self.kindNames[ki])_\(index)"
        if let u = Bundle.main.url(forResource: stem, withExtension: "mp3", subdirectory: "voices") { return u }
        if let u = Bundle.main.url(forResource: stem, withExtension: "mp3") { return u }
        return nil
    }

    func speak(_ text: String, rate: Float, volume: Float, who: Int32 = 0, kind: Int32 = 0, index: Int32 = 0) {
        stop()
        lastDurationMs = 0
        let gain = max(0, min(1, volume))
        if !text.isEmpty, let url = clipURL(who: who, kind: kind, index: index) {
            do {
                let p = try AVAudioPlayer(contentsOf: url)
                p.volume = gain
                p.prepareToPlay()
                if p.play() {
                    player = p
                    lastDurationMs = max(1, Int((p.duration * 1000).rounded()))
                    return
                }
            } catch {
                // fichier illisible : repli sur AVSpeech
            }
        }
        guard let voice, !text.isEmpty else { return }
        let utter = AVSpeechUtterance(string: text)
        utter.voice = voice
        utter.rate = rate
        utter.volume = gain
        /* Estimation si l'hôte n'a pas de durée de fichier. */
        lastDurationMs = max(800, Int(Float(text.count) * 70))
        synth.speak(utter)
    }

    func stop() {
        player?.stop()
        player = nil
        synth.stopSpeaking(at: .immediate)
    }

    var isSpeaking: Bool {
        if let p = player, p.isPlaying { return true }
        return synth.isSpeaking
    }
}

final class SpeakerAudio: @unchecked Sendable {
    let game: UnsafeMutablePointer<BfGame>
    let music: MusicBus
    var queue: AudioQueueRef?
    let rate = 48000
    let frames = 2048

    private let stateLock = NSLock()
    private var outputSuspended = false
    /// Tampons encore remplis de musique hôte : on les réécrit à zéro avant de rouvrir le volume.
    private var silentPads = 0

    init(game: UnsafeMutablePointer<BfGame>, music: MusicBus) {
        self.game = game
        self.music = music
        var fmt = AudioStreamBasicDescription(
            mSampleRate: 48000,
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 8,
            mFramesPerPacket: 1,
            mBytesPerFrame: 8,
            mChannelsPerFrame: 2,
            mBitsPerChannel: 32,
            mReserved: 0
        )
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        AudioQueueNewOutput(&fmt, aqCallback, selfPtr, nil, nil, 0, &queue)
        guard let queue else { return }
        bf_audio_render(game, 48000, Int32(frames * 3))
        for _ in 0..<3 {
            var buf: AudioQueueBufferRef?
            AudioQueueAllocateBuffer(queue, UInt32(frames * 8), &buf)
            if let buf { fill(queue, buf) }
        }
        AudioQueueStart(queue, nil)
    }

    /// Coupe la sortie tout de suite, y compris les tampons déjà envoyés à la carte son.
    /// La reprise attend quelques tampons silencieux pour ne pas rejouer l'ancienne musique.
    func setOutputSuspended(_ suspended: Bool) {
        stateLock.lock()
        let was = outputSuspended
        outputSuspended = suspended
        if suspended {
            silentPads = 0
        } else if was {
            silentPads = 4
        }
        stateLock.unlock()
        guard let queue else { return }
        if suspended {
            AudioQueueSetParameter(queue, kAudioQueueParam_Volume, 0)
            if !was { drainRing() }
        } else if was {
            drainRing()
        }
    }

    private func drainRing() {
        var tmp = [Float](repeating: 0, count: frames * 2)
        tmp.withUnsafeMutableBufferPointer { buf in
            guard let p = buf.baseAddress else { return }
            var guardCount = 0
            while bf_audio_queued(game) > 0 && guardCount < 64 {
                _ = bf_audio_read(game, p, Int32(frames))
                guardCount += 1
            }
        }
    }

    func fill(_ queue: AudioQueueRef, _ buf: AudioQueueBufferRef) {
        let n = frames
        let ptr = buf.pointee.mAudioData.assumingMemoryBound(to: Float.self)
        stateLock.lock()
        let hardMute = outputSuspended
        var pad = false
        if !hardMute && silentPads > 0 {
            silentPads -= 1
            pad = true
        }
        let padsLeft = silentPads
        stateLock.unlock()
        if hardMute || pad {
            let samples = n * 2
            for i in 0..<samples { ptr[i] = 0 }
            buf.pointee.mAudioDataByteSize = UInt32(n * 8)
            AudioQueueEnqueueBuffer(queue, buf, 0, nil)
            if pad && padsLeft == 0 {
                AudioQueueSetParameter(queue, kAudioQueueParam_Volume, 1)
            }
            return
        }
        _ = bf_audio_read(game, ptr, Int32(n))
        let trim = music.audibleTrim
        if trim != 1 {
            let g = trim.isFinite ? max(0, trim) : 1
            if g != 1 {
                let samples = n * 2
                for i in 0..<samples { ptr[i] *= g }
            }
        }
        music.process(stereo: ptr, frames: n)
        buf.pointee.mAudioDataByteSize = UInt32(n * 8)
        AudioQueueEnqueueBuffer(queue, buf, 0, nil)
    }

    func pump() {
        let target = rate / 6
        let have = Int(bf_audio_queued(game))
        if have < target {
            bf_audio_render(game, Int32(rate), Int32(target - have))
        }
    }

    func shutdown() {
        if let queue {
            AudioQueueStop(queue, true)
            AudioQueueDispose(queue, true)
            self.queue = nil
        }
    }
}

@MainActor
final class GameView: MTKView {
    var held = Set<UInt16>()
    var game: UnsafeMutablePointer<BfGame>!
    var renderer: MetalRenderer!
    var audio: SpeakerAudio!
    var speech: FrenchSpeech!
    var sfx: BfSfxPlayer!
    var music = MusicBus()
    var introHold = false
    var iceIntro: IceIntroController?
    /// Entrée/Espace vient de sauter l'intro : ne pas la laisser activer « Jouer ».
    var blockMenuOkUntil: CFTimeInterval = 0

    func armMenuOkBlock() {
        blockMenuOkUntil = CACurrentMediaTime() + 0.55
    }

    func menuOkBlocked() -> Bool {
        CACurrentMediaTime() < blockMenuOkUntil
    }
    private var fpsFrames = 0
    private var fpsStamp = CACurrentMediaTime()
    var afficheFPS = false
    private var dernierFPS: Double = 0
    private var fpsOverlay: NSTextField?
    var fileMusic: FileMusicPlayer?
    let levels = UnboundStartLevel()
    let settings = PlaySettings.shared
    let faces = FaceDirector()
    var flies = [BfFly](repeating: BfFly(), count: 160)
    var flyCount = 0
    var parts = [BfParticle](repeating: BfParticle(), count: 4096)
    var stats = [Int](repeating: 0, count: 8)
    var lastTime = CACurrentMediaTime()
    var lastSpeech: UInt32 = 0
    var focusId: String?
    var lastPhase: Int32 = -1
    private var keyMonitor: Any?
    var ambient: Float = 0
    var sheet: Sheet = .none
    var pulses: [UInt32] = []
    var pulse: UInt32 = 0
    var hover: String?
    var pressed: String?
    var lastUI = InterfaceModel()
    let chantier = ChantierHost()
    private var voiceWasOn = true
    /* Tetris Gilligan : code secret (6 × musique) et vue du mode caché */
    var secret = TgSecret()
    /* Secret caché : 5 clics souris consécutifs sur VOIX (fenêtre 0,8 s) lancent Pong 3D embarqué. */
    var pongVoice = PongVoiceSecret()
    var hostAudioHold: HostAudioHold = .none
    var externalHoldSawResign = false
    var hostIsFrontmost = true
    var gilligan: GilliganView?
    let creatif = CreatifPont()
    var fireSource: Int32 = Int32(TG_SRC_MOUSE)
    var manetteCrochets = TgManetteCrochetsSaisie()
    /// Bits directionnels tenus par la manette (D-pad / stick), pour le DAS en partie.
    var padHeld: UInt32 = 0
    var padStickX = 0
    var padStickY = 0
    var padWasA = false
    var padWasB = false
    var padWasStart = false

    func boot() {
        var seed = UInt32(Date().timeIntervalSince1970) & 0x7FFFFFFF
        if seed == 0 { seed = 1 }
        game = bf_game_create(seed)
        fileMusic = FileMusicPlayer()
        if introHold {
            /* Intro vidéo avec son : musique du jeu en sourdine pendant les 20 s. */
            music.apply(style: settings.style, musicOn: false, voiceOn: settings.voiceOn, volume: settings.volume, game: game)
        }
        fileMusic?.update(game: game, gainTrim: music.audibleTrim)
        audio = SpeakerAudio(game: game, music: music)
        speech = FrenchSpeech()
        sfx = BfSfxPlayer()
        lastTime = CACurrentMediaTime()
        loadBfOptions()
        chantier.bind(optionsPath: bfOptionsPath())
        voiceWasOn = settings.voiceOn
        pushOptions()
        brancherCreatif()
        brancherConfortMac()
        levels.apply(startLevel: settings.startLevel, game: game)
        installKeyBridge()
    }

    func pushOptions() {
        music.apply(style: settings.style, musicOn: settings.musicOn, voiceOn: settings.voiceOn, volume: settings.volume, game: game)
        saveBfOptions()
        loadBfScores()
    }

    func bfOptionsPath() -> String {
        BlocFugereSaveMigrate.run()
        let dir = BlocFugereSaveMigrate.newSupportDir()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("options.txt").path
    }

    func bfScoresPath() -> String {
        let opt = URL(fileURLWithPath: bfOptionsPath())
        return opt.deletingLastPathComponent().appendingPathComponent("scores.txt").path
    }

    func saveBfScores() {
        guard let game else { return }
        var s = BfScores()
        bf_scores_clear(&s)
        _ = bf_scores_load(bfScoresPath(), &s)
        bf_game_read_best(game, &s)
        _ = bf_scores_save(bfScoresPath(), &s)
    }

    func loadBfScores() {
        guard let game else { return }
        var s = BfScores()
        bf_scores_clear(&s)
        _ = bf_scores_load(bfScoresPath(), &s)
        bf_game_apply_scores(game, &s)
    }

    func saveBfOptions() {
        guard let game else { return }
        var o = BfOptions()
        restaurerPleinEcranDansJeu()
        bf_game_read_options(game, &o)
        _ = bf_options_save(bfOptionsPath(), &o)
        chantier.save()
    }

    func loadBfOptions() {
        guard let game else { return }
        var o = BfOptions()
        bf_options_default(&o)
        if bf_options_load(bfOptionsPath(), &o) != 0 {
            settings.musicOn = o.music_on != 0
            settings.voiceOn = o.voice_on != 0
            // Le fichier ne garde que le dixième. On conserve le curseur précis
            // s'il est celui qui a produit ce cran.
            let precise = settings.volume
            if settings.hasStoredVolume, VolumeCursor.coreSteps(precise) == o.volume {
                settings.volume = precise
            } else {
                settings.volume = Float(o.volume) / 10.0
            }
            if let st = MusicStyle(rawValue: Int(o.style)) {
                settings.style = st
            }
        }
        music.apply(style: settings.style, musicOn: settings.musicOn, voiceOn: settings.voiceOn, volume: settings.volume, game: game)
        saveBfOptions()
    }

    func shutdown() {
        fileMusic?.shutdown()
        fileMusic = nil
        audio?.shutdown()
        audio = nil
        if game != nil {
            bf_game_destroy(game)
            game = nil
        }
    }

    /// Points AppKit (origine en bas à gauche) → pixels du drawable (origine en haut à gauche).
    /// Le ratio drawable/bounds suit l'échelle Retina réelle, pas un 2× supposé.
    func pixel(_ event: NSEvent) -> SIMD2<Float>? {
        pixelFromView(convert(event.locationInWindow, from: nil))
    }

    func pointScale() -> Float {
        let bw = bounds.width
        guard bw > 1, drawableSize.width > 1 else { return 2 }
        return Float(drawableSize.width / bw)
    }

    /// Points de la vue → pixels du tampon (origine en haut à gauche), en tenant compte du scale Retina réel.
    func pixelFromView(_ viewPt: NSPoint) -> SIMD2<Float>? {
        let bw = bounds.width
        let bh = bounds.height
        guard bw > 1, bh > 1, drawableSize.width > 1, drawableSize.height > 1 else { return nil }
        let sx = drawableSize.width / bw
        let sy = drawableSize.height / bh
        return SIMD2(Float(viewPt.x * sx), Float(drawableSize.height - viewPt.y * sy))
    }

    func hitName(coreId raw: Int32) -> String? {
        let id = Int(raw)
        if id >= Int(BF_HIT_CHAR0) && id < Int(BF_HIT_CHAR0) + 6 { return "char-\(id - Int(BF_HIT_CHAR0))" }
        if id >= Int(BF_HIT_LEVEL0) && id < Int(BF_HIT_LEVEL0) + 10 { return "lvl-\(id - Int(BF_HIT_LEVEL0))" }
        if id >= Int(BF_HIT_STYLE_ITEM0) && id < Int(BF_HIT_STYLE_ITEM0) + Int(BF_DD_COUNT) { return "style-\(id - Int(BF_HIT_STYLE_ITEM0))" }
        switch id {
        case Int(BF_HIT_START): return "play"
        case Int(BF_HIT_MUSIC): return "music"
        case Int(BF_HIT_VOICE): return "voice"
        case Int(BF_HIT_OPTIONS): return "options"
        case Int(BF_HIT_CLOSE): return "close"
        case Int(BF_HIT_STYLE_MENU): return "style-menu"
        case Int(BF_HIT_DROP_UP): return "drop-up"
        case Int(BF_HIT_DROP_DOWN): return "drop-down"
        case Int(BF_HIT_PAUSE): return "pause"
        case Int(BF_HIT_RESUME): return "resume"
        case Int(BF_HIT_MENU): return "menu"
        case Int(BF_HIT_REPLAY): return "replay"
        case Int(BF_HIT_SKIP): return "skip"
        case Int(BF_HIT_QUIT): return "quit"
        case Int(BF_HIT_VOL_DN): return "volume"
        default: return nil
        }
    }

    func styleListOpen() -> Bool {
        guard let game else { return false }
        return readSnap(game).styleDdOpen
    }

    func dropdownHitName(_ id: String) -> Bool {
        id == "style-menu" || id == "drop-up" || id == "drop-down" || id.hasPrefix("style-")
    }

    /// Entrée / Espace / Tab : un bouton masqué par la liste STYLE n'est pas une cible.
    func focusTargetVisible(_ id: String) -> Bool {
        if styleListOpen(), !dropdownHitName(id) { return false }
        return lastUI.buttons.contains { $0.id == id }
    }

    /// Tab : l'ordre vient de `bf_ui_focus_step`, limité aux boutons encore dessinés.
    func stepFocus(dir: Int32) {
        guard let game else { return }
        let w = Float(drawableSize.width)
        let h = Float(drawableSize.height)
        var raw = [BfHit](repeating: BfHit(id: 0, x: 0, y: 0, w: 0, h: 0), count: 96)
        let n = raw.withUnsafeMutableBufferPointer { buf -> Int32 in
            bf_ui_hits(game, w, h, buf.baseAddress, Int32(buf.count))
        }
        let open = styleListOpen()
        let shown = Set(lastUI.buttons.map(\.id))
        var vis: [BfHit] = []
        vis.reserveCapacity(Int(n))
        for i in 0..<Int(n) {
            let hit = raw[i]
            guard let name = hitName(coreId: hit.id) else { continue }
            if open, !dropdownHitName(name) { continue }
            if !shown.isEmpty, !shown.contains(name) { continue }
            vis.append(hit)
        }
        guard !vis.isEmpty else { return }
        let cur = focusId.flatMap { coreHit(from: $0) } ?? bf_game_focus_id(game)
        let next: Int32 = vis.withUnsafeBufferPointer { buf in
            bf_ui_focus_step(buf.baseAddress, Int32(buf.count), cur, dir)
        }
        guard next != 0, let name = hitName(coreId: next) else { return }
        focusId = name
        bf_game_set_focus(game, next)
        bf_game_hover(game, next)
    }

    /// Survol : d'abord les boutons du dernier cadre, puis les rectangles du cœur (personnages compris).
    func hitAt(_ p: SIMD2<Float>) -> String? {
        if let id = lastUI.button(at: p), !styleListOpen() || dropdownHitName(id) { return id }
        guard let game else { return nil }
        var hits = Array(repeating: BfHit(id: 0, x: 0, y: 0, w: 0, h: 0), count: 64)
        let n = hits.withUnsafeMutableBufferPointer { buf in
            bf_ui_hits(game, Float(drawableSize.width), Float(drawableSize.height), buf.baseAddress, 64)
        }
        if n > 0 {
            for i in stride(from: Int(n) - 1, through: 0, by: -1) {
                let r = hits[i]
                if p.x >= r.x && p.y >= r.y && p.x < r.x + r.w && p.y < r.y + r.h {
                    if let name = hitName(coreId: r.id) {
                        if styleListOpen() && !dropdownHitName(name) { continue }
                        return name
                    }
                }
            }
        }
        if styleListOpen() { return nil }
        var tc = BfTitleChrome()
        bf_title_chrome(Float(drawableSize.width), Float(drawableSize.height), &tc)
        let pad: Float = 6
        var found: String?
        withUnsafePointer(to: &tc.char_cell) { cptr in
            cptr.withMemoryRebound(to: BfRect.self, capacity: 6) { cells in
                withUnsafePointer(to: &tc.char_name) { nptr in
                    nptr.withMemoryRebound(to: BfRect.self, capacity: 6) { names in
                        for i in 0..<6 {
                            let r = cells[i]
                            if r.w > 4, r.h > 4,
                               p.x >= r.x - pad, p.y >= r.y - pad, p.x < r.x + r.w + pad, p.y < r.y + r.h + pad {
                                found = "char-\(i)"
                                return
                            }
                            let nm = names[i]
                            if nm.w > 4, nm.h > 4,
                               p.x >= nm.x, p.y >= nm.y, p.x < nm.x + nm.w, p.y < nm.y + nm.h {
                                found = "char-\(i)"
                                return
                            }
                        }
                    }
                }
            }
        }
        if let found { return found }
        return nil
    }

    func applyPointer(_ p: SIMD2<Float>, moving: Bool) {
        let id = hitAt(p)
        hover = id
        if moving, let id, id.hasPrefix("char-"), let n = Int(id.dropFirst(5)), (0..<6).contains(n) {
            /* Dernière entrée gagne : le survol souris déplace le focus (spin identique au clavier). */
            focusId = id
            if let game {
                bf_game_set_focus(game, Int32(BF_HIT_CHAR0 + n))
                bf_game_hover(game, Int32(BF_HIT_CHAR0 + n))
            }
        } else if moving, let game {
            if let id, let hid = coreHit(from: id) {
                bf_game_hover(game, hid)
            } else {
                bf_game_hover(game, Int32(BF_HIT_NONE))
            }
        }
        if ProcessInfo.processInfo.environment["BF_DEBUG_LOGS"] == "1" { logCharMouse(p, id) }
        cursor()
    }

    func coreHit(from id: String) -> Int32? {
        if id.hasPrefix("char-"), let n = Int(id.dropFirst(5)), (0..<6).contains(n) {
            return Int32(BF_HIT_CHAR0 + n)
        }
        if id.hasPrefix("lvl-"), let n = Int(id.dropFirst(4)), (0..<10).contains(n) {
            return Int32(BF_HIT_LEVEL0 + n)
        }
        if id.hasPrefix("style-"), id != "style-menu", let n = Int(id.dropFirst(6)) {
            return Int32(BF_HIT_STYLE_ITEM0 + n)
        }
        switch id {
        case "play": return Int32(BF_HIT_START)
        case "music": return Int32(BF_HIT_MUSIC)
        case "voice": return Int32(BF_HIT_VOICE)
        case "options": return Int32(BF_HIT_OPTIONS)
        case "close": return Int32(BF_HIT_CLOSE)
        case "style-menu": return Int32(BF_HIT_STYLE_MENU)
        case "drop-up": return Int32(BF_HIT_DROP_UP)
        case "drop-down": return Int32(BF_HIT_DROP_DOWN)
        case "pause": return Int32(BF_HIT_PAUSE)
        case "resume": return Int32(BF_HIT_RESUME)
        case "menu": return Int32(BF_HIT_MENU)
        case "replay": return Int32(BF_HIT_REPLAY)
        case "skip": return Int32(BF_HIT_SKIP)
        case "quit": return Int32(BF_HIT_QUIT)
        case "volume": return Int32(BF_HIT_VOL_DN)
        default: return nil
        }
    }

    func logCharMouse(_ p: SIMD2<Float>, _ id: String?) {
        let line = String(format: "%.0fx%.0f hover=%@ focus=%@ scale=%.2f drawable=%.0fx%.0f bounds=%.0fx%.0f\n",
                          p.x, p.y, id ?? "-", focusId ?? "-", pointScale(),
                          drawableSize.width, drawableSize.height, bounds.width, bounds.height)
        let url = URL(fileURLWithPath: "/tmp/bf-char-mouse.log")
        if let data = line.data(using: .utf8) {
            if FileManager.default.fileExists(atPath: url.path) {
                if let h = try? FileHandle(forWritingTo: url) {
                    h.seekToEndOfFile()
                    h.write(data)
                    try? h.close()
                }
            } else {
                try? data.write(to: url)
            }
        }
    }

    func physical() -> UInt32 {
        var m: UInt32 = 0
        if held.contains(123) || held.contains(0) { m |= UInt32(BF_KEY_LEFT) }   /* ← ou A */
        if held.contains(124) || held.contains(2) { m |= UInt32(BF_KEY_RIGHT) }  /* → ou D */
        if held.contains(125) || held.contains(1) { m |= UInt32(BF_KEY_SOFT) }   /* ↓ ou S */
        /* Haut (126) ou W (13) : rotation horaire en partie ; BF_KEY_UP pour le menu. X (7) et Z (6) aussi. */
        if held.contains(7) || held.contains(126) || held.contains(13) { m |= UInt32(BF_KEY_ROT_CW) }
        if held.contains(6) { m |= UInt32(BF_KEY_ROT_CCW) }
        if held.contains(35) { m |= UInt32(BF_KEY_PAUSE) }
        if held.contains(53) { m |= UInt32(BF_KEY_BACK) }
        if held.contains(36) || held.contains(76) { m |= UInt32(BF_KEY_OK) }
        /* Espace : descente rapide style NES en partie, validation dans les menus. */
        if held.contains(49) {
            if lastPhase == BF_PHASE_PLAY { m |= UInt32(BF_KEY_HARD) }
            else { m |= UInt32(BF_KEY_OK) }
        }
        if held.contains(126) || held.contains(13) { m |= UInt32(BF_KEY_UP) }
        if held.contains(12) { m |= UInt32(BF_KEY_QUITMENU) }
        return m
    }

    func mask() -> UInt32 {
        if sheet != .none || gilligan != nil { return 0 }
        return physical() | pulse | padHeld
    }

    func pushFly(_ col: Int32, _ row: Int32, _ piece: Int32, _ salt: Int32) {
        if flyCount >= flies.count { flyCount = flies.count - 1 }
        bf_fly_init(&flies[flyCount], col, row, piece, salt)
        flyCount += 1
        if flyCount > flies.count { flyCount = flies.count }
    }

    override var acceptsFirstResponder: Bool { true }
    override var canBecomeKeyView: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func becomeFirstResponder() -> Bool {
        super.becomeFirstResponder()
        return true
    }

    func claimKey() {
        window?.makeKeyAndOrderFront(nil)
        if let g = gilligan { _ = window?.makeFirstResponder(g); return }
        _ = window?.makeFirstResponder(self)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            window?.acceptsMouseMovedEvents = true
            updateTrackingAreas()
            installKeyBridge()
            installMouseBridge()
            claimKey()
        }
    }

    /// Si la vue n'est plus first responder (après l'intro, un clic ailleurs, etc.),
    /// on rattrape quand même les touches tant que la fenêtre est la fenêtre clé.
    func installKeyBridge() {
        if keyMonitor != nil { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] ev in
            guard let self else { return ev }
            if self.gilligan != nil { return ev }
            if let ew = ev.window, let sw = self.window, ew !== sw { return ev }
            guard self.window?.isKeyWindow == true || NSApp.keyWindow === self.window else { return ev }
            if self.window?.firstResponder === self { return ev }
            if ev.type == .keyDown {
                self.keyDown(with: ev)
                return nil
            }
            self.keyUp(with: ev)
            return nil
        }
    }

    var mouseMonitor: Any?

    func installMouseBridge() {
        if mouseMonitor != nil { return }
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .leftMouseDown, .leftMouseUp]) { [weak self] ev in
            guard let self else { return ev }
            if self.gilligan != nil { return ev }
            if self.window?.firstResponder === self { return ev }  /* le tracking area livre déjà mouseMoved/dragged */
            if let ew = ev.window, let sw = self.window, ew !== sw { return ev }
            /* Si la vue recevra déjà l'événement (first responder / tracking),
               on le laisse passer : les override font le travail, pas de double clic. */
            if ev.type == .leftMouseDown || ev.type == .leftMouseUp {
                return ev
            }
            self.handlePointer(ev, moving: true)
            return ev
        }
    }

    func handlePointer(_ event: NSEvent, moving: Bool) {
        if gilligan != nil { return } /* Gilligan gère sa propre souris (survol, curseur) */
        guard let p = pixel(event) else { return }
        applyPointer(p, moving: moving)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        // activeAlways: le survol et le clic doivent marcher même si la fenêtre
        // n'a pas encore le focus (binaire SwiftPM / premier clic).
        let area = NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect, .enabledDuringMouseDrag], owner: self, userInfo: nil)
        addTrackingArea(area)
        window?.acceptsMouseMovedEvents = true
    }

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers == "q" {
            NSApp.terminate(nil)
            return
        }
        if hostAudioHold == .externalApp { resumeHostAudioIfExternal() }
        if gilligan != nil { return }
        creatifTouche(event)
        if confortMacTouche(event) { return }
        if menuOkBlocked(), (event.keyCode == 36 || event.keyCode == 76 || event.keyCode == 49) {
            return
        }
        if !event.isARepeat, event.keyCode == 46, sheet == .none || sheet == .options {
            musicPressed(source: Int32(TG_SRC_KEY))
            return
        }
        if !event.isARepeat {
            let enterOnMusic = (event.keyCode == 36 || event.keyCode == 76) && focusId == "music"
            if !enterOnMusic { secretOther("touche \(event.keyCode)") }
        }
        if let ice = iceIntro, ice.active {
            let k = event.keyCode
            if k == 36 || k == 76 || k == 49 || k == 53 {
                if k == 36 || k == 76 || k == 49 { armMenuOkBlock() }
                ice.skip()
                return
            }
        }
        if sheet == .options, event.keyCode == 53 {
            if let game { bf_game_click(game, Int32(BF_HIT_CLOSE)) }
            sheet = .none
            pulses.removeAll()
            return
        }
        if event.keyCode == 53, sheet == .none, lastPhase == BF_PHASE_PLAY {
            if !event.isARepeat { pulses.append(UInt32(BF_KEY_PAUSE)) }
            return
        }
        if event.keyCode == 53, sheet == .none,
           lastPhase != BF_PHASE_INTRO, lastPhase != BF_PHASE_PLAY,
           let app = NSApp.delegate as? AppDelegate, app.isTrueFullscreen {
            app.leaveTrueFullscreen()
            return
        }
        if !event.isARepeat, sheet == .none, lastPhase == BF_PHASE_TITLE {
            let digits: [UInt16: Int] = [29: 0, 18: 1, 19: 2, 20: 3, 21: 4, 23: 5, 22: 6, 26: 7, 28: 8, 25: 9]
            if digits[event.keyCode] != nil, styleListOpen() { return }
            if let n = digits[event.keyCode] {
                settings.startLevel = n
                levels.apply(startLevel: n, game: game)
                return
            }
        }
        if lastPhase == BF_PHASE_TITLE, sheet == .none, !styleListOpen(),
           let f = focusId, f.hasPrefix("char-"), let slot = Int(f.dropFirst(5)), (0..<6).contains(slot) {
            var col = slot % 3
            var row = slot / 3
            var moved = false
            if event.keyCode == 123 || event.keyCode == 0 { col = (col + 2) % 3; moved = true } /* ← ou A */
            if event.keyCode == 124 || event.keyCode == 2 { col = (col + 1) % 3; moved = true } /* → ou D */
            if event.keyCode == 125 || event.keyCode == 126 || event.keyCode == 1 || event.keyCode == 13 {
                row = 1 - row; moved = true /* ↓↑ ou S W */
            }
            if moved {
                let next = "char-\(row * 3 + col)"
                focusId = next
                if let game, let slot = Int(next.dropFirst(5)) {
                    bf_game_set_focus(game, Int32(BF_HIT_CHAR0 + slot))
                }
                return
            }
        }
        if event.keyCode == 48 { /* Tab */
            let dir: Int32 = event.modifierFlags.contains(.shift) ? -1 : 1
            stepFocus(dir: dir)
            return
        }
        /* Entrée et Espace activent le bouton focalisé s'il est encore affiché.
           Espace en partie reste la chute rapide. La liste STYLE ouverte bloque
           les cibles masquées dessous. */
        let menuActivate = event.keyCode == 36 || event.keyCode == 76
            || (event.keyCode == 49 && lastPhase != BF_PHASE_PLAY)
        if !event.isARepeat, menuActivate, let f = focusId, focusTargetVisible(f) {
            fireSource = Int32(TG_SRC_KEY)
            fire(f)
            fireSource = Int32(TG_SRC_MOUSE)
            return
        }
        held.insert(event.keyCode)
        /* Une frappe plus courte qu'une image (osascript / tap) serait perdue
           si on ne la mémorise que dans `held` : on impulsionne le bit un tick. */
        if !event.isARepeat, let bit = bitsForKey(event.keyCode), bit != 0 {
            pulses.append(bit)
        }
    }

    func bitsForKey(_ code: UInt16) -> UInt32? {
        switch code {
        case 123, 0: return UInt32(BF_KEY_LEFT)          /* ← ou A */
        case 124, 2: return UInt32(BF_KEY_RIGHT)         /* → ou D */
        case 125, 1: return UInt32(BF_KEY_SOFT)          /* ↓ ou S */
        case 126, 13: return UInt32(BF_KEY_ROT_CW) | UInt32(BF_KEY_UP) /* ↑ ou W */
        case 7: return UInt32(BF_KEY_ROT_CW)
        case 6: return UInt32(BF_KEY_ROT_CCW)
        case 35: return UInt32(BF_KEY_PAUSE)
        case 53: return UInt32(BF_KEY_BACK)
        case 36, 76: return UInt32(BF_KEY_OK)
        case 49:
            return lastPhase == BF_PHASE_PLAY ? UInt32(BF_KEY_HARD) : UInt32(BF_KEY_OK)
        case 12: return UInt32(BF_KEY_QUITMENU)
        default: return nil
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command) || gilligan != nil { return super.performKeyEquivalent(with: event) }
        if event.keyCode == 36 || event.keyCode == 76 || event.keyCode == 53 || event.keyCode == 49 {
            /* Si la vue a déjà le focus, keyDown recevra l'événement : ne pas
               l'envoyer deux fois (Pause basculerait puis reviendrait). */
            if window?.firstResponder === self { return false }
            keyDown(with: event)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func keyUp(with event: NSEvent) {
        held.remove(event.keyCode)
        if event.keyCode == 36 || event.keyCode == 76 || event.keyCode == 49 {
            blockMenuOkUntil = 0
        }
    }

    override func mouseMoved(with event: NSEvent) {
        handlePointer(event, moving: true)
    }

    override func mouseEntered(with event: NSEvent) {
        handlePointer(event, moving: true)
    }

    override func mouseExited(with event: NSEvent) {
        /* On ne vide pas le focus : la dernière entrée (clavier ou souris) reste. */
        hover = nil
        pressed = nil
        if let game { bf_game_hover(game, Int32(BF_HIT_NONE)) }
        cursor()
    }

    override func mouseDown(with event: NSEvent) {
        if hostAudioHold == .externalApp { resumeHostAudioIfExternal() }
        if let ice = iceIntro, ice.active {
            ice.skip()
            return
        }
        claimKey()
        guard let p = pixel(event) else { return }
        applyPointer(p, moving: true)
        pressed = hitAt(p)
        hover = pressed
        if pressed != "music" { secretOther("clic \(pressed ?? "vide")") }
        if pressed != "voice" { pongVoice.casser() }
        if styleListOpen(), !dropdownHitName(pressed ?? "") {
            if let game {
                _ = bf_game_dropdown_outside_click(game)
                bf_game_hover(game, Int32(BF_HIT_NONE))
            }
            pressed = nil
            hover = nil
            cursor()
            return
        }
        if pressed == "volume" { setVolume(p) }
        cursor()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let p = pixel(event) else { return }
        applyPointer(p, moving: true)
        if pressed == "volume" { setVolume(p) }
    }

    override func mouseUp(with event: NSEvent) {
        let id = pressed
        pressed = nil
        guard let p = pixel(event) else { return }
        applyPointer(p, moving: true)
        let hit = hitAt(p)
        guard let hit, hit == id, hit != "volume" else { return }
        if styleListOpen(), !dropdownHitName(hit) {
            if let game { _ = bf_game_dropdown_outside_click(game) }
            return
        }
        fire(hit)
    }

    override func scrollWheel(with event: NSEvent) {
        if gilligan != nil { return }
        guard styleListOpen(), let game else { return }
        let dy = event.scrollingDeltaY
        if dy > 0.5 {
            bf_game_click(game, Int32(BF_HIT_DROP_UP))
        } else if dy < -0.5 {
            bf_game_click(game, Int32(BF_HIT_DROP_DOWN))
        }
    }

    func setVolume(_ p: SIMD2<Float>) {
        guard let r = lastUI.buttons.first(where: { $0.id == "volume" })?.rect, r.w > 1 else { return }
        settings.volume = min(1, max(0, (p.x - r.x) / r.w))
        pushOptions()
    }

    func cursor() {
        if gilligan != nil { return } /* curseur géré par GilliganView */
        if hover != nil { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
    }

    func fire(_ id: String) {
        if chantier.handleFire(id, game: game) { return }
        if id != "voice" { pongVoice.casser() }
        let confirm = id == "play" || id == "options" || id == "music" || id.hasPrefix("style-")
        sfx?.noteMenu(volume: min(1, max(0, settings.volume)), confirm: confirm)
        if id.hasPrefix("lvl-"), let n = Int(id.dropFirst(4)) {
            settings.startLevel = n
            levels.apply(startLevel: n, game: game)
            return
        }
        if id.hasPrefix("char-"), let n = Int(id.dropFirst(5)), (0..<6).contains(n) {
            bf_game_click(game, Int32(BF_HIT_CHAR0 + n))
            saveBfOptions()
            return
        }
        if id.hasPrefix("style-"), let n = Int(id.dropFirst(6)) {
            bf_game_click(game, Int32(BF_HIT_STYLE_ITEM0 + n))
            settings.style = MusicStyle(rawValue: n) ?? settings.style
            saveBfOptions()
            return
        }
        if id == "style-menu" || id == "drop-up" || id == "drop-down" {
            let hid = id == "style-menu" ? BF_HIT_STYLE_MENU : (id == "drop-up" ? BF_HIT_DROP_UP : BF_HIT_DROP_DOWN)
            bf_game_click(game, Int32(hid))
            return
        }
        switch id {
        case "play":
            /* « Jouer » ouvre la présentation des personnages, pas le générique du lancement.
               Entrée/Espace qui vient de sauter l'intro est avalée dans keyDown. */
            bf_game_click(game, Int32(BF_HIT_START))
        case "skip":
            pulses.append(UInt32(BF_KEY_OK))
        case "pause":
            bf_game_click(game, Int32(lastPhase == BF_PHASE_PAUSE ? BF_HIT_RESUME : BF_HIT_PAUSE))
        case "resume":
            bf_game_click(game, Int32(BF_HIT_RESUME))
        case "menu":
            bf_game_click(game, Int32(BF_HIT_MENU))
        case "replay":
            bf_game_click(game, Int32(BF_HIT_REPLAY))
        case "options":
            bf_game_click(game, Int32(BF_HIT_OPTIONS))
            sheet = .options
            pulses.removeAll()
        case "quit":
            bf_game_click(game, Int32(BF_HIT_QUIT))
            (NSApp.delegate as? AppDelegate)?.requestQuitFromMenu()
            return
        case "close":
            bf_game_click(game, Int32(BF_HIT_CLOSE))
            sheet = .none
        case "voice":
            /* Clavier : comportement normal, la série secrète est cassée. Souris : on compte les clics. */
            if fireSource != Int32(TG_SRC_MOUSE) { pongVoice.casser() }
            if fireSource == Int32(TG_SRC_MOUSE),
               case .lancer(let restaurer) = pongVoice.clic(maintenant: CACurrentMediaTime(), voixActuelle: settings.voiceOn) {
                /* 5e clic : la voix retrouve l'état d'avant la série, puis Pong 3D s'ouvre. */
                if settings.voiceOn != restaurer {
                    settings.voiceOn = restaurer
                    pushOptions()
                    if !settings.voiceOn { speech?.stop() }
                    saveBfOptions()
                }
                launchEmbeddedPong3D()
                return
            }
            settings.voiceOn.toggle()
            pushOptions()
            if !settings.voiceOn { speech?.stop() }
            saveBfOptions()
        case "music":
            musicPressed(source: fireSource)
        default:
            break
        }
    }


    private func mettreAJourFpsOverlay() {
        if !afficheFPS {
            fpsOverlay?.removeFromSuperview()
            fpsOverlay = nil
            return
        }
        if fpsOverlay == nil {
            let lab = NSTextField(labelWithString: "")
            lab.font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
            lab.textColor = .white
            lab.backgroundColor = NSColor(white: 0, alpha: 0.45)
            lab.drawsBackground = true
            lab.isBordered = false
            lab.alignment = .right
            lab.wantsLayer = true
            lab.layer?.cornerRadius = 4
            addSubview(lab)
            fpsOverlay = lab
        }
        fpsOverlay?.stringValue = String(format: "%.0f FPS", dernierFPS)
        let pad: CGFloat = 8
        fpsOverlay?.sizeToFit()
        if let lab = fpsOverlay {
            var r = lab.frame
            r.origin = CGPoint(x: bounds.width - r.width - pad - 6, y: pad)
            r.size.width += 8
            r.size.height += 2
            lab.frame = r
        }
    }

    func frame() {
        guard game != nil, renderer != nil, audio != nil, speech != nil else { return }
        gilligan?.step()
        if gilligan == nil { pollerManetteMusique() }
        else { padHeld = 0 }
        if gilligan != nil {
            /* Tetris Gilligan couvre tout l'écran : on ne fait plus tourner le jeu hôte derrière. */
            if hostAudioHold != .gilligan { suspendHostAudio(for: .gilligan) }
            else { keepHostAudioSilent() }
            captureHostSnapshotIfNeeded()
            lastTime = CACurrentMediaTime()
            return
        }
        pulse = 0
        /* Toutes les frappes arrivées depuis l'image précédente, en un seul
           masque : deux impulsions identiques (keyDown + performKeyEquivalent)
           ne doivent pas faire basculer Pause deux fois. */
        if sheet == .none {
            for bit in pulses { pulse |= bit }
            pulses.removeAll()
        }
        let now = CACurrentMediaTime()
        var dt = Float(now - lastTime)
        lastTime = now
        if dt < 0 { dt = 0 }
        if dt > 0.05 { dt = 0.05 }
        if let ice = iceIntro, ice.active {
            ice.tick(dt)
            renderer.iceIntro = ice
        } else {
            renderer.iceIntro = nil
        }
        fpsFrames += 1
        if now - fpsStamp >= 1.0 {
            let fps = Double(fpsFrames) / (now - fpsStamp)
            dernierFPS = fps
            mettreAJourFpsOverlay()
            let iceOn = (iceIntro?.active == true) ? "1" : "0"
            let line = String(format: "%.3f %.1f fps ice=%@ phase=%d\n", now, fps, iceOn, lastPhase)
            if ProcessInfo.processInfo.environment["BF_DEBUG_LOGS"] == "1", let data = line.data(using: .utf8) {
                let url = URL(fileURLWithPath: "/tmp/bf-fps.log")
                if FileManager.default.fileExists(atPath: url.path), let h = try? FileHandle(forWritingTo: url) {
                    _ = try? h.seekToEnd()
                    try? h.write(contentsOf: data)
                    try? h.close()
                } else {
                    try? data.write(to: url)
                }
            }
            fpsFrames = 0
            fpsStamp = now
        }
        let phaseBefore = lastPhase
        var tickKeys: UInt32 = 0
        if !chantier.frozen {
            tickKeys = chantier.selectOpen ? 0 : mask()
            bf_game_tick(game, tickKeys, Int32(dt * 1000))
        }
        pulse = 0
        if bf_game_wants_quit(game) != 0 {
            (NSApp.delegate as? AppDelegate)?.requestQuitFromMenu()
            return
        }
        var snap = readSnap(game)
        if snap.phase == BF_PHASE_PLAY, phaseBefore != BF_PHASE_PLAY {
            faces.reset()
        }
        if snap.phase == BF_PHASE_TITLE, Int(snap.startLevel) != settings.startLevel {
            settings.startLevel = Int(snap.startLevel)
        }
        let sfxGain = min(1, max(0, settings.volume))
        let sfxMuted = iceIntro?.active == true || hostAudioHold != .none || snap.phase == BF_PHASE_PAUSE
        if !sfxMuted {
            sfx.noteKeys(phase: snap.phase, keys: tickKeys, volume: sfxGain)
        }
        sfx.notePhase(snap.phase, volume: sfxGain)
        while bf_poll_event(game) != 0 {
            let type = bf_event_type(game)
            faces.note(type: type, a: bf_event_a(game), now: snap.time)
            creatifEvenement(game: game, type: type)
            if !sfxMuted {
                sfx.handleEvent(game: game, volume: sfxGain)
            }
            if type == BF_EVT_CLEAR {
                let n = Int(bf_event_cell_count(game))
                for i in 0..<n {
                    var c: Int32 = 0, r: Int32 = 0, p: Int32 = 0
                    bf_event_cell(game, Int32(i), &c, &r, &p)
                    pushFly(c, r, p, Int32(i) + bf_event_b(game) * 17)
                }
                parts.withUnsafeMutableBufferPointer {
                    _ = bf_particle_burst($0.baseAddress, 4096, 0, 8, 6, 1, 0.85, 0.3, bf_event_a(game) * 40 + 1, 18)
                }
            } else if type == BF_EVT_MORPH {
                parts.withUnsafeMutableBufferPointer {
                    _ = bf_particle_burst($0.baseAddress, 4096, 0, 12, 2, 0.8, 0.3, 1, 9, 24)
                }
            } else if type == BF_EVT_POWER {
                parts.withUnsafeMutableBufferPointer {
                    _ = bf_particle_burst($0.baseAddress, 4096, 0, 10, 1, 1, 0.7, 0.2, bf_event_a(game) + 4, 30)
                }
            } else if type == BF_EVT_GAMEOVER {
                parts.withUnsafeMutableBufferPointer {
                    _ = bf_particle_burst($0.baseAddress, 4096, 0, 18, 4, 1, 0.4, 0.35, 99, 80)
                }
            }
        }
        var kept = 0
        for i in 0..<flyCount {
            let burst = bf_fly_step(&flies[i], dt)
            if burst != 0 {
                var rgb = [Float](repeating: 1, count: 3)
                rgb.withUnsafeMutableBufferPointer { bf_piece_rgb(flies[i].piece, 0, $0.baseAddress) }
                let f = flies[i]
                parts.withUnsafeMutableBufferPointer {
                    _ = bf_particle_burst($0.baseAddress, 4096, f.x, f.y, f.z, rgb[0], rgb[1], rgb[2], Int32(i * 13 + 3), 36)
                }
            } else {
                flies[kept] = flies[i]
                kept += 1
            }
        }
        flyCount = kept
        parts.withUnsafeMutableBufferPointer { bf_particle_integrate($0.baseAddress, 4096, dt) }
        snap = readSnap(game)
        if snap.mode == BF_MODE_TEMPETE, snap.phase == BF_PHASE_PLAY {
            ambient += dt
            if ambient > 0.35 {
                ambient = 0
                parts.withUnsafeMutableBufferPointer {
                    _ = bf_particle_burst($0.baseAddress, 4096, 0, 6, -4, 0.4, 0.7, 1, Int32(snap.time * 10), 8)
                }
            }
        }
        if snap.phase != lastPhase, lastPhase == BF_PHASE_INTRO {
            speech.stop()
            bf_game_set_voice_busy(game, 0)
        }
        if !settings.voiceOn, voiceWasOn {
            speech.stop()
            bf_game_set_voice_busy(game, 0)
        }
        voiceWasOn = settings.voiceOn
        if iceIntro?.active == true || hostAudioHold != .none {
            speech.stop()
            bf_game_set_voice_busy(game, 0)
        } else if snap.speechWho != 0, settings.voiceOn, let raw = speechTextSerial(game), raw.serial != lastSpeech {
            lastSpeech = raw.serial
            let voice = min(1, bf_voice_gain(game) * music.audibleTrim)
            speech.speak(raw.text, rate: raw.rate, volume: voice, who: raw.who, kind: raw.kind, index: raw.index)
            bf_game_set_speech_audio_ms(game, Int32(speech.lastDurationMs))
            bf_game_set_voice_busy(game, 1)
        }
        if !settings.voiceOn {
            bf_game_set_voice_busy(game, 0)
        } else if bf_game_voice_busy(game) != 0, !speech.isSpeaking {
            bf_game_set_voice_busy(game, 0)
        }
        if snap.optionsOpen { sheet = .options } else if sheet == .options && !snap.optionsOpen { sheet = .none }
        for i in 1...7 { stats[i] = Int(bf_piece_stat(game, Int32(i))) }
        let mood = faces.mood(
            speechWho: Int(snap.speechWho),
            introWho: 0,
            now: snap.time,
            speechRate: snap.speechRate,
            speechLife: snap.voiceBusy ? 1 : 0
        )
        if gilligan == nil, iceIntro?.active != true, !introHold {
            creatif.tic(game: game, dt: dt, phase: snap.phase)
            if snap.phase == BF_PHASE_OVER {
                let bat = creatif.recordBattu(snap.score)
                var titre = String(cString: bf_over_titre(snap.score, snap.level, snap.lines, snap.best, bat))
                if titre.isEmpty { titre = String(cString: bf_ui(Int32(BF_UI_OVER))) }
                snap.overTitle = titre
                snap.overSous = String(cString: bf_over_sous_titre(snap.score, snap.level, snap.lines, bat))
            }
        }
        var ui = buildInterface(
            snap: snap, stats: stats, mood: mood, settings: settings, sheet: sheet,
            width: Float(drawableSize.width), height: Float(drawableSize.height),
            pointScale: pointScale(), hover: hover, pressed: pressed, focus: focusId
        )
        let debrisCleared = chantier.sync(game: game)
        chantier.noteWinFlash(dt)
        if debrisCleared > 0 || (MacVisualTheme.porteCrayons && snap.flash > 0.15) {
            let spark = PorteCrayonsTheme.spark
            parts.withUnsafeMutableBufferPointer {
                _ = bf_particle_burst($0.baseAddress, 4096, 0, 9, 5, spark.x, spark.y, spark.z, Int32(debrisCleared * 17 + 5), Int32(22 + debrisCleared * 8))
            }
        }
        if chantier.resultOpen, chantier.state.status == BF_CHANTIER_WON, chantier.flash < 0.08 {
            parts.withUnsafeMutableBufferPointer {
                _ = bf_particle_burst($0.baseAddress, 4096, 0, 12, 4, 1.0, 0.84, 0.2, 77, 48)
            }
        }
        ChantierOverlay.decorate(
            &ui, host: chantier, snap: snap,
            width: Float(drawableSize.width), height: Float(drawableSize.height),
            hover: hover, pressed: pressed
        )
        pauseLisibleDecor(&ui, snap: snap)
        creatifDecor(ui: &ui, game: game, snap: snap, dt: dt)
        lastUI = ui
        if snap.phase != lastPhase {
            if snap.phase == BF_PHASE_OVER {
                saveBfScores()
                creatifSauverFin()
            }
            focusId = nil
            bf_game_set_focus(game, Int32(BF_HIT_NONE))
            claimKey()
        }
        lastPhase = snap.phase
        appliquerSilencePause(phase: snap.phase)
        appliquerConfortMac()
        if hostAudioHold != .none {
            keepHostAudioSilent()
        } else if iceIntro?.active == true {
            /* Nouvel intro glace : silence total, sauf la note de guitare jouée par IceIntroController. */
            music.apply(style: settings.style, musicOn: false, voiceOn: false, volume: settings.volume, game: game)
            fileMusic?.silenceNow()
        } else if introHold {
            /* Intro vidéo avec son : musique du jeu en sourdine pendant les 20 s. */
            music.apply(style: settings.style, musicOn: false, voiceOn: settings.voiceOn, volume: settings.volume, game: game)
            fileMusic?.update(game: game, gainTrim: music.audibleTrim)
        } else {
            fileMusic?.update(game: game, gainTrim: music.audibleTrim)
        }
        if let st = MusicStyle(rawValue: Int(snap.musicStyle)), st != settings.style {
            settings.style = st
            saveBfOptions()
        }
        if iceIntro?.active != true && hostAudioHold == .none {
            audio.pump()
        }
        parts.withUnsafeBufferPointer { buf in
            renderer.draw(view: self, game: game, snap: snap, mood: mood, ui: ui, flies: flies, flyCount: flyCount, parts: buf.baseAddress!, partCap: 4096)
        }
        cursor()
    }

    /* ---------- Tetris Gilligan : code secret et entrée dans le mode caché ---------- */

    func toggleMusicOnly() {
        settings.musicOn.toggle()
        pushOptions()
        saveBfOptions()
    }

    /// △/Y sur le jeu principal : même chemin que la touche M (bascule + secret 6×MUSIQUE).
    /// Le reste de la manette ne fait que la navigation de Bloc Fugère ; Gilligan
    /// garde son propre poller tant que sa vue est à l'écran.
    func pollerManetteMusique() {
        MacManetteBlocHote.preparerDecouverte()
        guard gilligan == nil else { return }
        guard let pad = GCController.controllers().first?.extendedGamepad else {
            relacherManetteBloc()
            return
        }
        var maintenus = Set<TgManetteBouton>()
        if pad.buttonY.isPressed { maintenus.insert(.triangleOuY) }
        let cadre = manetteCrochets.cadrer(maintenus: maintenus, ecran: .play, enIntro: false, maintenant: CACurrentMediaTime())
        var yVientDeBasculer = false
        if cadre.effets.contains(.musique) {
            yVientDeBasculer = true
            /* Jeu principal : bascule + secret 6×MUSIQUE (voir TgManetteMusiquePolitique). */
            if TgManetteMusiquePolitique.compteLeSecret(enModeGilligan: false) {
                musicPressed(source: Int32(TG_SRC_KEY))
            } else {
                toggleMusicOnly()
            }
        }
        /* Le 6e △/Y vient peut-être d'ouvrir Gilligan : ne pas lui voler la manette. */
        if gilligan != nil {
            padHeld = 0
            return
        }
        pollerManetteBloc(pad, yVientDeBasculer: yVientDeBasculer)
    }

    func relacherManetteBloc() {
        padHeld = 0
        padStickX = 0
        padStickY = 0
        padWasA = false
        padWasB = false
        padWasStart = false
        MacManetteBlocRuntime.etat.relacher()
    }

    /// Zone morte 0,5 et hystérésis : un axe engagé ne retombe qu'en dessous de 0,35,
    /// pour ne pas rebondir autour du seuil.
    func latchStick(_ v: Float, _ slot: inout Int) -> Int {
        let on: Float = 0.5
        let off: Float = 0.35
        if slot == 0 {
            if v >= on { slot = 1 }
            else if v <= -on { slot = -1 }
        } else if slot > 0 {
            if v <= -on { slot = -1 }
            else if v < off { slot = 0 }
        } else {
            if v >= on { slot = 1 }
            else if v > -off { slot = 0 }
        }
        return slot
    }

    /// Jeu principal : en partie A/B tournent, haut / R1 / RT chutent, Start pause.
    /// Dans les menus : A valide le focus (sinon OK), B ferme, stick et D-pad naviguent.
    func pollerManetteBloc(_ pad: GCExtendedGamepad, yVientDeBasculer: Bool) {
        MacManetteBlocHote.preparerDecouverte()
        if iceIntro?.active == true || introHold {
            padHeld = 0
            MacManetteBlocRuntime.etat.relacher()
            return
        }

        if pollerManetteChantier(pad) { return }

        let snapPad = MacManetteBlocHote.lire(pad)
        let phase = lastPhase
        let avant = MacManetteBlocRuntime.etat
        let cadre = MacManetteBlocRuntime.etat.cadrer(pad: snapPad, phase: phase)
        let edgeA = snapPad.a && !avant.wasA
        let edgeB = snapPad.b && !avant.wasB
        let edgeStart = snapPad.menu && !avant.wasMenu
        let dirEdge = cadre.tenu != 0 && cadre.tenu != padHeld
        padHeld = cadre.tenu
        padWasA = snapPad.a
        padWasB = snapPad.b
        padWasStart = snapPad.menu

        if !yVientDeBasculer, edgeA || edgeB || edgeStart || dirEdge {
            secretOther("manette")
        }

        if cadre.boutonB {
            if styleListOpen() {
                pulses.append(UInt32(BF_KEY_BACK))
            } else if sheet == .options || (game != nil && readSnap(game).optionsOpen) {
                if let game { bf_game_click(game, Int32(BF_HIT_CLOSE)) }
                sheet = .none
                pulses.removeAll()
            } else {
                pulses.append(UInt32(BF_KEY_BACK))
            }
        }
        var bits = cadre.impulsions
        if menuOkBlocked() { bits &= ~MacBlocTouche.ok }
        if cadre.activerFocusA, !menuOkBlocked(), let f = focusId, focusTargetVisible(f) {
            fireSource = Int32(TG_SRC_KEY)
            fire(f)
            fireSource = Int32(TG_SRC_MOUSE)
            bits &= ~MacBlocTouche.ok
        }
        if bits != 0 {
            pulses.append(bits)
        }
    }

    /// Un appui sur MUSIQUE (bouton à la souris, Entrée sur le bouton, ou touche M).
    func musicPressed(source: Int32) {
        toggleMusicOnly()
        let now = CACurrentMediaTime() * 1000
        let fired = tg_secret_music(&secret, source, now) != 0
        tgLog("musique appui source=\(source == Int32(TG_SRC_KEY) ? "clavier" : "souris") serie=\(fired ? 6 : Int(secret.count)) musique=\(settings.musicOn ? "oui" : "non")")
        if fired { enterGilligan(source: source) }
    }

    /// Coupe musique, voix et file d'attente hôte avant d'ouvrir Pong 3D.
    func launchEmbeddedPong3D() {
        guard PongEmbarque.existe(resources: Bundle.main.resourceURL),
              let url = PongEmbarque.url(resources: Bundle.main.resourceURL) else {
            tgLog("Pong 3D embarqué introuvable dans le bundle")
            NSSound.beep()
            return
        }
        tgLog("DÉCLENCHEMENT Pong 3D (5 clics VOIX) : \(url.path)")
        suspendHostAudio(for: .externalApp)
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = true
        cfg.createsNewApplicationInstance = false
        NSWorkspace.shared.openApplication(at: url, configuration: cfg) { [weak self] _, err in
            if err != nil {
                Task { @MainActor in
                    self?.resumeHostAudioIfExternal()
                }
            }
        }
    }

    /// Volume Gilligan → réglage hôte, sans rallumer la musique tant que la sortie est coupée.
    func recevoirVolumeGilligan(_ volume: Float) {
        let v = VolumeCursor.clamp(volume)
        settings.volume = v
        guard hostAudioHold == .none, gilligan == nil, let game else { return }
        music.apply(style: settings.style, musicOn: settings.musicOn, voiceOn: settings.voiceOn, volume: v, game: game)
    }

    func suspendHostAudio(for reason: HostAudioHold) {
        guard reason != .none else { return }
        if hostAudioHold == .gilligan, reason == .externalApp {
            speech?.stop()
            if let game { bf_game_set_voice_busy(game, 0) }
            keepHostAudioSilent()
            return
        }
        hostAudioHold = reason
        /* La notif du lanceur peut arriver après le resign : on s'en souvient. */
        externalHoldSawResign = !hostIsFrontmost
        speech?.stop()
        if let game { bf_game_set_voice_busy(game, 0) }
        keepHostAudioSilent()
    }

    func keepHostAudioSilent() {
        fileMusic?.holdSilence(true)
        audio?.setOutputSuspended(true)
    }

    func resumeHostAudio() {
        guard hostAudioHold != .none else { return }
        hostAudioHold = .none
        externalHoldSawResign = false
        fileMusic?.holdSilence(false)
        audio?.setOutputSuspended(false)
        pushOptions()
    }

    func resumeHostAudioIfExternal() {
        guard hostAudioHold == .externalApp else { return }
        resumeHostAudio()
    }

    func noteHostResignedActive() {
        hostIsFrontmost = false
        if hostAudioHold == .externalApp { externalHoldSawResign = true }
    }

    func noteHostBecameActive() {
        hostIsFrontmost = true
        guard hostAudioHold == .externalApp, externalHoldSawResign else { return }
        externalHoldSawResign = false
        resumeHostAudio()
    }

    /// Une image hôte, seulement pour la photo avalée par le trou noir.
    private func captureHostSnapshotIfNeeded() {
        guard renderer.snapshotRequest != nil, let game else { return }
        let snap = readSnap(game)
        let mood = faces.mood(
            speechWho: Int(snap.speechWho),
            introWho: 0,
            now: snap.time,
            speechRate: snap.speechRate,
            speechLife: snap.voiceBusy ? 1 : 0
        )
        parts.withUnsafeBufferPointer { buf in
            renderer.draw(view: self, game: game, snap: snap, mood: mood, ui: lastUI, flies: flies, flyCount: flyCount, parts: buf.baseAddress!, partCap: 4096)
        }
    }

    func secretOther(_ why: String) {
        if secret.count > 0 { tgLog("série cassée par \(why) (après \(secret.count) appui(s))") }
        tg_secret_other(&secret)
    }

    /// Déclenché sur le 6e appui consécutif, dans le même événement d'entrée.
    func enterGilligan(source: Int32) {
        guard gilligan == nil else { return }
        tgLog("DÉCLENCHEMENT Tetris Gilligan (6e appui \(source == Int32(TG_SRC_KEY) ? "clavier" : "souris"))")
        if lastPhase == BF_PHASE_PLAY { bf_game_click(game, Int32(BF_HIT_PAUSE)) }
        held.removeAll()
        pulses.removeAll()
        speech.stop()
        /* Avant les sons de Gilligan : la musique hôte s'arrête dans cet appel, pas à l'image suivante. */
        suspendHostAudio(for: .gilligan)
        let gv = GilliganView(frame: bounds)
        gv.autoresizingMask = [.width, .height]
        gv.host = self
        gv.autoDemo = ProcessInfo.processInfo.environment["TG_DEMO"] == "1"
        addSubview(gv)
        gilligan = gv
        renderer.snapshotRequest = { [weak gv] box in gv?.snapshot = box.image }
        _ = window?.makeFirstResponder(gv)
        gv.begin(volume: GilliganEntry.volume(from: settings.volume))
        gv.display()
    }

    func exitGilligan() {
        gilligan?.shutdown()
        gilligan?.removeFromSuperview()
        gilligan = nil
        tg_secret_other(&secret)
        if hostAudioHold == .gilligan { resumeHostAudio() }
        claimKey()
    }

    func speechTextSerial(_ game: UnsafeMutablePointer<BfGame>) -> (serial: UInt32, text: String, rate: Float, who: Int32, kind: Int32, index: Int32)? {
        var v = BfView()
        bf_view(game, &v)
        guard v.speech_who != 0 else { return nil }
        let rate = v.speech_rate > 0.05 ? v.speech_rate : 0.48
        let full = cString(bf_speech_line(v.speech_who, v.speech_kind, v.speech_index))
        return (v.speech_serial, full, rate, v.speech_who, v.speech_kind, v.speech_index)
    }
}

final class GameWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, MTKViewDelegate, NSWindowDelegate {
    var isTrueFullscreen = false

    static func logPath() -> String { "/tmp/bf-app.log" }

    func logApp(_ msg: String) {
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(msg)\n"
        if let data = line.data(using: .utf8) {
            let url = URL(fileURLWithPath: AppDelegate.logPath())
            if FileManager.default.fileExists(atPath: url.path) {
                if let h = try? FileHandle(forWritingTo: url) {
                    _ = try? h.seekToEnd()
                    try? h.write(contentsOf: data)
                    try? h.close()
                }
            } else {
                try? data.write(to: url)
            }
        }
        fputs(line, stderr)
    }

    var window: NSWindow!
    var view: GameView!
    var introReel: IntroReelController?
    var lanceurObserver: NSObjectProtocol?
    var lanceurObserverHistorique: NSObjectProtocol?
    var lanceurDeduper = HostLaunchDeduper()

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let device = MTLCreateSystemDefaultDevice(), let renderer = MetalRenderer(device: device) else {
            presentMetalError()
            return
        }
        let screen = NSScreen.main ?? NSScreen.screens.first
        let full = screen?.frame ?? NSRect(x: 0, y: 0, width: 1920, height: 1080)
        /* Fenêtre déjà à la taille de l'écran, sans passage par 1280×800. */
        let view = GameView(frame: NSRect(origin: .zero, size: full.size), device: device)
        view.colorPixelFormat = .bgra8Unorm
        view.depthStencilPixelFormat = .invalid
        view.sampleCount = 1
        view.clearColor = MTLClearColor(red: 0.05, green: 0.06, blue: 0.1, alpha: 1)
        view.preferredFramesPerSecond = 60
        view.framebufferOnly = false
        view.renderer = renderer
        view.delegate = self
        view.boot()
        self.view = view
        let captureDir = ProcessInfo.processInfo.environment["BF_STAGING_CAPTURE"]
        let stagingCapture = captureDir != nil && !(captureDir!.isEmpty)
        if stagingCapture {
            view.framebufferOnly = false
        }
        let launchRect = stagingCapture ? NSRect(x: -4800, y: -4800, width: 1728, height: 1117) : full
        window = GameWindow(
            contentRect: launchRect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.title = stagingCapture ? "Bloc Fugère 3D Staging" : "Bloc Fugère 3D - Tetris Gilligan"
        window.contentView = view
        window.minSize = NSSize(width: 960, height: 640)
        window.collectionBehavior = stagingCapture ? [.ignoresCycle, .stationary, .transient] : [.canJoinAllSpaces, .fullScreenNone]
        window.acceptsMouseMovedEvents = true
        window.isReleasedWhenClosed = false
        window.initialFirstResponder = view
        window.delegate = self
        window.isOpaque = true
        window.hasShadow = !stagingCapture
        window.backgroundColor = .black
        window.setFrame(launchRect, display: false)
        window.ignoresMouseEvents = stagingCapture
        if stagingCapture {
            isTrueFullscreen = false
            NSApp.setActivationPolicy(.accessory)
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) - 1)
            window.orderBack(nil)
            logApp("staging capture dir=\(captureDir!) frame=\(launchRect)")
            DispatchQueue.main.async { [weak self] in
                self?.runStagingCapture(captureDir!)
            }
        } else {
            enterTrueFullscreen(show: true)
            activateAndFocus()
            // makeKeyAndOrderFront dans didFinishLaunching est souvent trop tôt
            // pour un .app assemblé à la main : le report au prochain tour fixe le focus.
            DispatchQueue.main.async { [weak self] in
                self?.activateAndFocus()
            }
            installLanceurObserver()
            let startMode = ProcessInfo.processInfo.environment["TG_START"]?.lowercased()
            if startMode == "gilligan" {
                /* Entrée directe dans Tetris Gilligan, sans simuler 6 appuis M :
                   la simulation peut être cassée par un clic (ex. VOIX) et ouvrir Pong 3D à la place, ce qui saute l'intro. */
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                    guard let view = self?.view, view.gilligan == nil else { return }
                    tgLog("lancement direct Tetris Gilligan (TG_START=\(startMode ?? ""))")
                    view.enterGilligan(source: Int32(TG_SRC_KEY))
                }
            } else if let mode = ProcessInfo.processInfo.environment["TG_AUTOTEST"], !mode.isEmpty {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
                    self?.runSecretAutotest(mode)
                }
            }
            let env = ProcessInfo.processInfo.environment
            if env["BF_AGENT_VERIFY"] == "1" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
                    self?.playCinematicThenStart()
                }
            } else if startMode != "gilligan",
                      (env["TG_AUTOTEST"] ?? "").isEmpty,
                      env["BF_SKIP_INTRO"] != "1" {
                DispatchQueue.main.async { [weak self] in
                    self?.playStartupIntro()
                }
            }
        }
    }

    /// Générique de glace puis vidéo, puis le menu titre. Jamais BF_HIT_START.
    func playStartupIntro() {
        beginCinematic(thenStart: false)
    }

    /// TG_AUTOTEST=key|mouse : 6 appuis à 250 ms d'intervalle, via keyDown / mouseDown+mouseUp réels.
    func runSecretAutotest(_ mode: String) {
        guard let view, let window else { return }
        tgLog("autotest \(mode) : début")
        for i in 0..<6 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.25) {
                if mode == "mouse" {
                    guard let r = view.lastUI.buttons.first(where: { $0.id == "music" })?.rect else {
                        tgLog("autotest souris : bouton MUSIQUE introuvable"); return
                    }
                    let sx = view.drawableSize.width / max(1, view.bounds.width)
                    let sy = view.drawableSize.height / max(1, view.bounds.height)
                    let px = CGFloat(r.x + r.w / 2) / sx
                    let py = view.bounds.height - CGFloat(r.y + r.h / 2) / sy
                    let wpt = view.convert(NSPoint(x: px, y: py), to: nil)
                    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                        if let ev = NSEvent.mouseEvent(with: type, location: wpt, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: i, clickCount: 1, pressure: 1) {
                            if type == .leftMouseDown { view.mouseDown(with: ev) } else { view.mouseUp(with: ev) }
                        }
                    }
                    tgLog("autotest souris : clic \(i + 1) à (\(Int(px)), \(Int(py))) pt")
                } else {
                    for type in [NSEvent.EventType.keyDown, .keyUp] {
                        if let ev = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, characters: "m", charactersIgnoringModifiers: "m", isARepeat: false, keyCode: 46) {
                            if type == .keyDown { view.keyDown(with: ev) } else { view.keyUp(with: ev) }
                        }
                    }
                    tgLog("autotest clavier : touche M \(i + 1)")
                }
            }
        }
    }

    /// Captures hors écran / hors fenêtre live, pour le staging uniquement.
    func runStagingCapture(_ dir: String) {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
        func snap(_ name: String, then: @escaping () -> Void) {
            guard let renderer = view?.renderer else { then(); return }
            let path = (dir as NSString).appendingPathComponent(name)
            renderer.capturePath = path
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
                then()
            }
        }
        // 1) Écran titre (lettre / boucane)
        let env = ProcessInfo.processInfo.environment
        let titleDelay = Double(env["BF_STAGING_TITLE_DELAY"] ?? "") ?? 0
        let introDelay = Double(env["BF_STAGING_INTRO_DELAY"] ?? "") ?? 0
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8 + titleDelay) { [weak self] in
            guard let self, let game = self.view.game else { NSApp.terminate(nil); return }
            snap("01-title-smoke.png") {
                // 2+3+4 décor intro : lancer l'intro 3D sans la vidéo, pour ne pas recouvrir.
                bf_game_click(game, Int32(BF_HIT_START))
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2 + introDelay) {
                    snap("02-intro-decor-foundations-desk.png") {
                        // Passer l'intro personnages → partie (fantôme, TOUCHES, stats).
                        self.view.pulses.append(UInt32(BF_KEY_OK))
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                            snap("03-play-ghost-touches-desk.png") {
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                                    NSApp.terminate(nil)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// Vérification agent : générique puis la partie. Le lancement normal passe par playStartupIntro.
    func playCinematicThenStart() {
        beginCinematic(thenStart: true)
    }

    private func beginCinematic(thenStart: Bool) {
        if introReel != nil { return }
        if view.iceIntro?.active == true { return }
        guard view.game != nil else { return }
        var v = BfView()
        bf_view(view.game, &v)
        guard v.phase == BF_PHASE_TITLE else {
            if thenStart, let game = view.game {
                bf_game_click(game, Int32(BF_HIT_START))
            }
            return
        }
        view.introHold = true
        view.music.apply(style: view.settings.style, musicOn: false, voiceOn: false, volume: view.settings.volume, game: view.game)
        view.fileMusic?.silenceNow()
        let ice = IceIntroController()
        view.iceIntro = ice
        view.renderer.iceIntro = ice
        view.sfx?.play("commun/intro_cinematique_impact", volume: min(1, max(0, view.settings.volume)))
        ice.start { [weak self] in
            guard let self else { return }
            self.view.iceIntro = nil
            self.view.renderer.iceIntro = nil
            self.presentLegacyIntroVideo(thenStart: thenStart)
        }
    }

    /// Vidéo d'intro existante (voix), lancée seulement après le générique de glace,
    /// pour que la note de guitare et la bande-son de la vidéo ne se chevauchent pas.
    func presentLegacyIntroVideo(thenStart: Bool) {
        guard let window, view.game != nil else { return }
        guard IntroReelController.movieURL() != nil else {
            finishCinematic(thenStart: thenStart)
            return
        }
        view.introHold = true
        view.music.apply(style: view.settings.style, musicOn: false, voiceOn: view.settings.voiceOn, volume: view.settings.volume, game: view.game)
        let reel = IntroReelController()
        introReel = reel
        reel.onSkipKey = { [weak self] in
            self?.view?.armMenuOkBlock()
        }
        reel.present(over: window) { [weak self] in
            guard let self else { return }
            self.introReel = nil
            self.finishCinematic(thenStart: thenStart)
        }
    }

    /// Fin du générique. thenStart est réservé à BF_AGENT_VERIFY : le lancement reste sur le titre.
    private func finishCinematic(thenStart: Bool) {
        view.introHold = false
        view.music.apply(style: view.settings.style, musicOn: view.settings.musicOn, voiceOn: view.settings.voiceOn, volume: view.settings.volume, game: view.game)
        if thenStart, let g = view.game {
            bf_game_click(g, Int32(BF_HIT_START))
        }
        activateAndFocus()
        DispatchQueue.main.async { [weak self] in self?.activateAndFocus() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.activateAndFocus() }
    }

    func activateAndFocus() {
        if #available(macOS 14.0, *) {
            NSApplication.shared.activate()
        } else {
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
        if #available(macOS 14.0, *) { NSApplication.shared.activate() }
        else { NSApplication.shared.activate(ignoringOtherApps: true) }
        window?.orderFrontRegardless()
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
        if isTrueFullscreen, let window, let screen = window.screen ?? NSScreen.main {
            if window.frame != screen.frame {
                window.setFrame(screen.frame, display: false)
                window.orderFrontRegardless()
            }
            NSApp.presentationOptions = [.hideDock, .hideMenuBar]
        }
        window?.makeFirstResponder(view)
        view?.claimKey()
        logApp("activateAndFocus fullscreen=\(isTrueFullscreen) key=\(window?.isKeyWindow == true) frame=\(String(describing: window?.frame))")
    }

    func enterTrueFullscreen(show: Bool) {
        let screen = window?.screen ?? NSScreen.main ?? NSScreen.screens.first
        guard let window, let screen else { return }
        let full = screen.frame
        if !window.styleMask.contains(.borderless) || window.styleMask.contains(.titled) {
            window.styleMask = [.borderless]
        }
        window.isOpaque = true
        window.hasShadow = false
        window.backgroundColor = .black
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenNone]
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)))
        window.setFrame(full, display: false)
        isTrueFullscreen = true
        if show {
            if #available(macOS 14.0, *) { NSApp.activate() }
            else { NSApp.activate(ignoringOtherApps: true) }
            window.orderFrontRegardless()
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
            NSApp.presentationOptions = [.hideDock, .hideMenuBar]
            view?.claimKey()
        }
        logApp("enterTrueFullscreen show=\(show) frame=\(window.frame)")
    }

    func leaveTrueFullscreen() {
        guard let window else { return }
        let screen = window.screen ?? NSScreen.main
        NSApp.presentationOptions = []
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.hasShadow = true
        if let screen {
            window.setFrame(screen.visibleFrame, display: true)
        }
        isTrueFullscreen = false
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)
        view?.claimKey()
    }

    func clampWindowOnScreen(_ w: NSWindow) {
        if isTrueFullscreen { return }
        guard let screen = w.screen ?? NSScreen.main else { return }
        var f = w.frame
        let vis = screen.visibleFrame
        if f.width > vis.width { f.size.width = vis.width }
        if f.height > vis.height { f.size.height = vis.height }
        if f.minX < vis.minX { f.origin.x = vis.minX }
        if f.maxX > vis.maxX { f.origin.x = vis.maxX - f.width }
        if f.minY < vis.minY { f.origin.y = vis.minY }
        if f.maxY > vis.maxY { f.origin.y = vis.maxY - f.height }
        w.setFrame(f, display: true)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        activateAndFocus()
        view?.noteHostBecameActive()
    }

    /// Le lanceur (Gilligan / Pong / jeu) prévient l'instance déjà ouverte au lieu de seulement la mettre devant.
    /// L'ancien nom `ca.blocfugeur.jeu.mode` reste écouté pendant la transition.
    func installLanceurObserver() {
        if lanceurObserver != nil { return }
        let centre = DistributedNotificationCenter.default()
        lanceurObserver = centre.addObserver(
            forName: Notification.Name(HostLaunchRequest.notificationName),
            object: nil,
            queue: .main
        ) { [weak self] note in
            let raw = (note.userInfo?["mode"] as? String) ?? ""
            Task { @MainActor in
                self?.recevoirModeLanceur(raw, origin: .current)
            }
        }
        lanceurObserverHistorique = centre.addObserver(
            forName: Notification.Name(HostLaunchRequest.legacyNotificationName),
            object: nil,
            queue: .main
        ) { [weak self] note in
            let raw = (note.userInfo?["mode"] as? String) ?? ""
            Task { @MainActor in
                self?.recevoirModeLanceur(raw, origin: .legacy)
            }
        }
    }

    func recevoirModeLanceur(_ raw: String, origin: HostLaunchOrigin) {
        guard view != nil else { return }
        guard HostLaunchRequest(mode: raw) != nil else { return }
        let now = Date().timeIntervalSince1970
        guard lanceurDeduper.shouldAccept(mode: raw, origin: origin, at: now) else { return }
        appliquerModeLanceur(raw)
        lanceurDeduper.noteApplied(mode: raw, origin: origin, at: now)
    }

    func appliquerModeLanceur(_ raw: String) {
        guard let view, let req = HostLaunchRequest(mode: raw) else { return }
        logApp("lanceur mode=\(raw)")
        switch req {
        case .gilligan:
            if view.gilligan == nil {
                view.enterGilligan(source: Int32(TG_SRC_KEY))
            }
            activateAndFocus()
        case .pong:
            view.suspendHostAudio(for: .externalApp)
        case .jeu:
            if view.gilligan != nil {
                view.exitGilligan()
            } else {
                view.resumeHostAudioIfExternal()
            }
            activateAndFocus()
        }
    }

    func presentMetalError() {
        let alert = NSAlert()
        alert.messageText = "Metal indisponible"
        alert.informativeText = "Bloc Fugère 3D dessine avec Metal. Cette machine n'a pas de périphérique Metal."
        alert.runModal()
        NSApp.terminate(nil)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func requestQuitFromMenu() {
        logApp("requestQuitFromMenu")
        view?.gilligan?.recordGilliganScore("quitter (menu)")
        view?.saveBfOptions()
        view?.saveBfScores()
        view?.speech?.stop()
        view?.fileMusic?.shutdown()
        introReel?.finish()
        view?.audio?.shutdown()
        view?.shutdown()
        NSApp.presentationOptions = []
        NSApp.terminate(nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        logApp("applicationWillTerminate")
        view?.gilligan?.recordGilliganScore("quitter")
        view?.saveBfOptions()
        view?.saveBfScores()
        view?.speech?.stop()
        view?.fileMusic?.shutdown()
        introReel?.finish()
        NSApp.presentationOptions = []
        view?.shutdown()
    }

    func applicationDidHide(_ notification: Notification) {
        logApp("applicationDidHide")
    }

    func applicationDidResignActive(_ notification: Notification) {
        logApp("applicationDidResignActive")
        view?.noteHostResignedActive()
    }

    func draw(in view: MTKView) { (view as? GameView)?.frame() }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
}

@main
enum BlocFugereMain {
    static func main() {
        MainActor.assumeIsolated {
            BlocFugereMain.start()
        }
    }

    @MainActor
    static func start() {
        BlocFugereSaveMigrate.run()
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        let menu = NSMenu()
        let appItem = NSMenuItem()
        menu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quitter Bloc Fugère 3D", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        app.mainMenu = menu
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}
