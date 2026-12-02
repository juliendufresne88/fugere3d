// Musiques de scène ElevenLabs (12 plages), calées sur GilliganMode / GlobePhase / StoryTimeline.
// Les fichiers durent souvent plus longtemps que la fenêtre : on les arrête (fondu) à la fin de celle-ci.
import AVFoundation
import Foundation

struct TgMusiqueFenetre: Sendable, Equatable {
    var item: String
    var horloge: String
    var debut: Double
    var fin: Double
}

enum TgMusiqueScene {
    static let fenetres: [TgMusiqueFenetre] = [
        TgMusiqueFenetre(item: "music_blackhole_jello", horloge: "GilliganMode", debut: 0.0, fin: 6.7),
        TgMusiqueFenetre(item: "music_block_wipe", horloge: "GilliganMode", debut: 6.7, fin: 8.7),
        TgMusiqueFenetre(item: "music_island_arrival", horloge: "StoryTimeline", debut: 0, fin: 10),
        TgMusiqueFenetre(item: "music_camera_gags", horloge: "StoryTimeline", debut: 10, fin: 20),
        TgMusiqueFenetre(item: "music_beach", horloge: "StoryTimeline", debut: 20, fin: 23),
        TgMusiqueFenetre(item: "music_seisme", horloge: "StoryTimeline", debut: 23, fin: 30),
        TgMusiqueFenetre(item: "music_radeau_sam", horloge: "StoryTimeline", debut: 30, fin: 37),
        TgMusiqueFenetre(item: "music_raft_360", horloge: "StoryTimeline", debut: 37, fin: 43),
        TgMusiqueFenetre(item: "music_debarquement", horloge: "StoryTimeline", debut: 43, fin: 48),
        TgMusiqueFenetre(item: "music_retour_toucan", horloge: "StoryTimeline", debut: 48, fin: 53),
        TgMusiqueFenetre(item: "music_coup_de_fesses", horloge: "StoryTimeline", debut: 53, fin: 57),
    ]
    static let globeItem = "music_globe_space"
    static let items: [String] = fenetres.map(\.item) + [globeItem]
}

@MainActor
final class TgMusiquePlayer {
    private var player: AVAudioPlayer?
    private var courant: String?
    private var horlogeCourante: String?
    private var fadeNiveau: Float = 1
    private var fadeCible: Float = 1
    private var fadeVitesse: Float = 0
    private var enFonduSortie = false
    var volume: Float = 0.7

    func update(dt: Float) {
        guard fadeVitesse != 0, let p = player else { return }
        let d = max(0, min(0.25, dt))
        if fadeNiveau < fadeCible {
            fadeNiveau = min(fadeCible, fadeNiveau + fadeVitesse * d)
        } else if fadeNiveau > fadeCible {
            fadeNiveau = max(fadeCible, fadeNiveau - fadeVitesse * d)
        }
        p.volume = max(0, min(1, volume * fadeNiveau))
        if fadeNiveau == fadeCible {
            fadeVitesse = 0
            if enFonduSortie && fadeCible == 0 {
                p.stop()
                player = nil
                courant = nil
                horlogeCourante = nil
                enFonduSortie = false
            }
        }
    }

    /// Met à jour la plage active d'une horloge (GilliganMode ou StoryTimeline).
    func updateHorloge(_ horloge: String, t: Double) {
        let active = TgMusiqueScene.fenetres.first { $0.horloge == horloge && t >= $0.debut && t < $0.fin }
        if let f = active {
            if courant != f.item {
                start(f.item, horloge: horloge, fadeIn: 0.25)
            }
        } else if horlogeCourante == horloge, courant != nil, !enFonduSortie {
            fadeOut(0.35)
        }
    }

    func setGlobe(_ on: Bool) {
        if on {
            if courant != TgMusiqueScene.globeItem {
                start(TgMusiqueScene.globeItem, horloge: "GlobePhase", fadeIn: 0.4)
            }
        } else if horlogeCourante == "GlobePhase" {
            fadeOut(0.4)
        }
    }

    func start(_ item: String, horloge: String, fadeIn: Float) {
        player?.stop()
        guard let url = TgElevenAudio.url(item), let p = try? AVAudioPlayer(contentsOf: url) else {
            player = nil
            courant = nil
            horlogeCourante = nil
            return
        }
        p.volume = 0
        p.numberOfLoops = 0
        p.prepareToPlay()
        _ = p.play()
        player = p
        courant = item
        horlogeCourante = horloge
        enFonduSortie = false
        fadeNiveau = fadeIn > 0 ? 0 : 1
        fadeCible = 1
        fadeVitesse = fadeIn > 0 ? (1 / fadeIn) : 0
        if fadeIn <= 0 { p.volume = volume }
    }

    func fadeOut(_ seconds: Float) {
        guard player != nil else {
            courant = nil
            horlogeCourante = nil
            return
        }
        enFonduSortie = true
        fadeCible = 0
        fadeVitesse = seconds > 0 ? (max(fadeNiveau, 0.01) / seconds) : 1e9
        if seconds <= 0 {
            player?.stop()
            player = nil
            courant = nil
            horlogeCourante = nil
            enFonduSortie = false
            fadeNiveau = 0
            fadeVitesse = 0
        }
    }

    func stopAll(fade: Float = 0) { fadeOut(fade) }

    var itemCourant: String? { courant }
}

