import AVFoundation
import CBlocFugeur
import Foundation

/// Lecteur SFX WAV (ElevenLabs, PCM 16 bits) pour Bloc Fugère 3D.
/// Déclenché sur `bf_poll_event`. Fichier manquant : aucun WAV, le cœur continue
/// (musique, tocs de menu, stingers de `core/src/synth.c`).
@MainActor
final class BfSfxPlayer {
    private var live: [AVAudioPlayer] = []
    private var lastPhase: Int32 = -1
    private var lastKeys: UInt32 = 0

    static func url(folder: String, name: String) -> URL? {
        let stem = name.hasSuffix(".wav") ? String(name.dropLast(4)) : name
        let sub = "sfx/\(folder)"
        if let u = Bundle.main.url(forResource: stem, withExtension: "wav", subdirectory: sub) {
            return u
        }
        if let u = Bundle.main.url(forResource: stem, withExtension: "wav", subdirectory: "audio/sfx/\(folder)") {
            return u
        }
        let extras = [
            Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/sfx/\(folder)/\(stem).wav"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("assets/audio/sfx/\(folder)/\(stem).wav"),
        ]
        for u in extras where FileManager.default.fileExists(atPath: u.path) {
            return u
        }
        return nil
    }

    @discardableResult
    func play(_ id: String, volume: Float) -> Bool {
        live.removeAll { !$0.isPlaying }
        let parts = id.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2, let u = Self.url(folder: parts[0], name: parts[1]) else {
            return false
        }
        guard let p = try? AVAudioPlayer(contentsOf: u) else { return false }
        p.volume = max(0, min(1, volume))
        p.prepareToPlay()
        let ok = p.play()
        if ok { live.append(p) }
        return ok
    }

    func stopAll() {
        for p in live { p.stop() }
        live.removeAll()
    }

    func handleEvent(game: UnsafeMutablePointer<BfGame>, volume: Float) {
        let type = bf_event_type(game)
        let a = bf_event_a(game)
        switch type {
        case Int32(BF_EVT_LOCK):
            play("blocs/verrouillage_bloc", volume: volume)
        case Int32(BF_EVT_CLEAR):
            play(a >= 4 ? "blocs/tetris_quatre_lignes" : "blocs/effacement_ligne", volume: volume)
        case Int32(BF_EVT_CASCADE):
            play("blocs/combo_cascade", volume: volume)
        case Int32(BF_EVT_HARDDROP):
            play("blocs/chute_hard_drop", volume: volume)
        case Int32(BF_EVT_LEVEL):
            play("blocs/montee_niveau", volume: volume)
        case Int32(BF_EVT_GAMEOVER):
            play("commun/game_over", volume: volume)
        case Int32(BF_EVT_HOLD):
            play("blocs/hold_reserve", volume: volume)
        case Int32(BF_EVT_MORPH):
            play("blocs/morph_piece", volume: volume)
        case Int32(BF_EVT_POWER):
            switch a {
            case Int32(BF_POWER_ARC): play("blocs/pouvoir_arc_en_ciel", volume: volume)
            case Int32(BF_POWER_PERCEUSE): play("blocs/pouvoir_perceuse", volume: volume)
            case Int32(BF_POWER_SECOUSSE): play("blocs/pouvoir_secousse", volume: volume)
            default: play("blocs/pouvoir_bombe", volume: volume)
            }
        default:
            break
        }
    }

    func noteMenu(volume: Float, confirm: Bool) {
        play(confirm ? "commun/menu_selection" : "commun/menu_clic", volume: volume)
    }

    func notePhase(_ phase: Int32, volume: Float) {
        /* Le son de pause est joué après le silence Mac, sinon stopAll l'avalerait. */
        _ = volume
        lastPhase = phase
    }

    func playPause(volume: Float) {
        play("commun/pause", volume: volume)
    }

    func noteKeys(phase: Int32, keys: UInt32, volume: Float) {
        let edge = keys & ~lastKeys
        lastKeys = keys
        guard phase == Int32(BF_PHASE_PLAY) else { return }
        if edge & UInt32(BF_KEY_ROT_CW | BF_KEY_ROT_CCW | BF_KEY_UP) != 0 {
            play("blocs/rotation_bloc", volume: volume)
        }
        if edge & UInt32(BF_KEY_LEFT | BF_KEY_RIGHT) != 0 {
            play("blocs/deplacement_bloc", volume: volume)
        }
        if edge & UInt32(BF_KEY_HARD) != 0 {
            play("blocs/chute_hard_drop", volume: volume)
        }
        if edge & UInt32(BF_KEY_HOLD) != 0 {
            play("blocs/hold_reserve", volume: volume)
        }
    }
}
