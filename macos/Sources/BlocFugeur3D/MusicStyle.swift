import CBlocFugeur
import Darwin
import Foundation

/// Indices alignés sur `bf_music_style_name` : 0..23 fichiers v3, 24 = aléatoire.
enum MusicStyle: Int, CaseIterable, Sendable {
    case puce = 0
    case guitare
    case hiphop
    case country
    case bluegrass
    case disco
    case funk
    case punk
    case classique
    case hillbilly
    case rockabilly
    case discoFunk
    case grunge
    case folklore
    case trance
    case lofi
    case rap
    case metal
    case blackMetal
    case speedMetal
    case rnb
    case blues
    case jazz
    case tripHop
    case aleatoire

    var title: String {
        let c = bf_music_style_name(Int32(rawValue))
        if let c, let s = String(validatingUTF8: c), !s.isEmpty { return s }
        return "Puce"
    }

    static var concrete: [MusicStyle] {
        allCases.filter { $0 != .aleatoire }
    }

    func resolved(seed: UInt32) -> MusicStyle {
        if self != .aleatoire { return self }
        let list = MusicStyle.concrete
        return list[Int(seed % UInt32(list.count))]
    }
}

struct ToneTint: Sendable {
    var low: Float
    var high: Float
    var drive: Float
    var tremHz: Float
    var tremDepth: Float
    var delaySec: Float
    var delayMix: Float
    var wah: Float

    static func preset(_ style: MusicStyle) -> ToneTint {
        switch style {
        case .puce, .guitare:
            return ToneTint(low: 0.15, high: 0.35, drive: 2.4, tremHz: 0, tremDepth: 0, delaySec: 0.018, delayMix: 0.28, wah: 0)
        case .hiphop, .rap, .tripHop:
            return ToneTint(low: 0.85, high: -0.25, drive: 1.6, tremHz: 0, tremDepth: 0, delaySec: 0, delayMix: 0, wah: 0)
        case .country:
            return ToneTint(low: -0.1, high: 0.55, drive: 1.3, tremHz: 0, tremDepth: 0, delaySec: 0.04, delayMix: 0.12, wah: 0)
        case .bluegrass:
            return ToneTint(low: -0.05, high: 0.7, drive: 1.5, tremHz: 6.5, tremDepth: 0.18, delaySec: 0.012, delayMix: 0.1, wah: 0)
        case .disco, .trance:
            return ToneTint(low: 0.35, high: 0.2, drive: 1.4, tremHz: 4.2, tremDepth: 0.55, delaySec: 0.09, delayMix: 0.16, wah: 0)
        case .funk, .rnb:
            return ToneTint(low: 0.4, high: 0.15, drive: 1.8, tremHz: 0, tremDepth: 0, delaySec: 0, delayMix: 0, wah: 1)
        case .punk, .metal, .blackMetal, .speedMetal:
            return ToneTint(low: 0.1, high: 0.45, drive: 6.0, tremHz: 0, tremDepth: 0, delaySec: 0, delayMix: 0, wah: 0)
        case .classique, .jazz:
            return ToneTint(low: 0.05, high: -0.45, drive: 1.0, tremHz: 0, tremDepth: 0, delaySec: 0.12, delayMix: 0.18, wah: 0)
        case .hillbilly:
            return ToneTint(low: 0.0, high: 0.25, drive: 2.2, tremHz: 5.5, tremDepth: 0.22, delaySec: 0.03, delayMix: 0.14, wah: 0.4)
        case .rockabilly, .blues:
            return ToneTint(low: 0.2, high: 0.3, drive: 2.0, tremHz: 0, tremDepth: 0, delaySec: 0.075, delayMix: 0.34, wah: 0)
        case .discoFunk:
            return ToneTint(low: 0.45, high: 0.2, drive: 1.7, tremHz: 4.8, tremDepth: 0.4, delaySec: 0.06, delayMix: 0.12, wah: 0.85)
        case .grunge:
            return ToneTint(low: 0.35, high: -0.15, drive: 4.5, tremHz: 0, tremDepth: 0, delaySec: 0.02, delayMix: 0.08, wah: 0)
        case .folklore, .lofi:
            return ToneTint(low: 0.2, high: -0.35, drive: 1.05, tremHz: 0.35, tremDepth: 0.12, delaySec: 0.14, delayMix: 0.2, wah: 0)
        case .aleatoire:
            return ToneTint.preset(.puce)
        }
    }
}

/// Le cœur arrange déjà la musique (`bf_music_tones` selon `opt_style`).
/// `apply` pousse le choix via `bf_game_apply_options`. `process` ne recolore pas.
protocol MusicStylePort: AnyObject {
    func apply(style: MusicStyle, musicOn: Bool, voiceOn: Bool, volume: Float, game: UnsafeMutablePointer<BfGame>)
    func process(stereo: UnsafeMutablePointer<Float>, frames: Int)
}

final class MusicBus: MusicStylePort, @unchecked Sendable {
    /// Compensation du cran 0...10, lue par le fil audio. Écrite dans `apply` (fil principal).
    nonisolated(unsafe) var audibleTrim: Float = 1

    func apply(style: MusicStyle, musicOn: Bool, voiceOn: Bool, volume: Float, game: UnsafeMutablePointer<BfGame>) {
        let exact = VolumeCursor.clamp(volume)
        let steps = VolumeCursor.coreSteps(exact)
        audibleTrim = VolumeCursor.trim(exact: exact, coreSteps: steps)
        var options = BfOptions()
        options.music_on = musicOn ? 1 : 0
        options.style = Int32(style.rawValue)
        options.voice_on = voiceOn ? 1 : 0
        options.volume = steps
        options.fullscreen = 0
        bf_game_apply_options(game, &options)
    }

    func process(stereo: UnsafeMutablePointer<Float>, frames: Int) {
        _ = (stereo, frames)
    }
}

/// Réglages mémorisés. Le jeu lui-même ne les lit pas : seulement l'interface.
final class PlaySettings {
    nonisolated(unsafe) static let shared = PlaySettings()
    private let d = UserDefaults.standard

    private enum Key {
        static let volume = "blocfugere.volume"
        static let voice = "blocfugere.voice"
        static let music = "blocfugere.music"
        static let style = "blocfugere.musicStyle"
        static let level = "blocfugere.startLevel"
    }

    var hasStoredVolume: Bool { d.object(forKey: Key.volume) != nil }

    var volume: Float {
        get {
            if d.object(forKey: Key.volume) == nil { return 0.85 }
            return min(max(d.float(forKey: Key.volume), 0), 1)
        }
        set { d.set(min(max(newValue, 0), 1), forKey: Key.volume) }
    }

    var voiceOn: Bool {
        get { d.object(forKey: Key.voice) == nil ? true : d.bool(forKey: Key.voice) }
        set { d.set(newValue, forKey: Key.voice) }
    }

    var musicOn: Bool {
        get { d.object(forKey: Key.music) == nil ? true : d.bool(forKey: Key.music) }
        set { d.set(newValue, forKey: Key.music) }
    }

    var style: MusicStyle {
        get { MusicStyle(rawValue: d.integer(forKey: Key.style)) ?? .puce }
        set { d.set(newValue.rawValue, forKey: Key.style) }
    }

    /// Niveau de départ choisi à la souris, 0...9.
    var startLevel: Int {
        get {
            if d.object(forKey: Key.level) == nil { return 0 }
            return min(max(d.integer(forKey: Key.level), 0), 9)
        }
        set { d.set(min(max(newValue, 0), 9), forKey: Key.level) }
    }
}

protocol StartLevelPort {
    /// Applique le niveau 0...9 via `bf_game_click` (BF_HIT_LEVEL0), valable au titre.
    func apply(startLevel: Int, game: UnsafeMutablePointer<BfGame>)
}

struct UnboundStartLevel: StartLevelPort {
    func apply(startLevel: Int, game: UnsafeMutablePointer<BfGame>) {
        let level = min(max(startLevel, 0), 9)
        bf_game_click(game, Int32(BF_HIT_LEVEL0) + Int32(level))
    }
}
