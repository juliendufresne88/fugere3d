import CBlocFugeur
import Foundation

extension GameView {
    /// Coupe musique, effets et voix en pause ; rétablit à la reprise.
    /// N'interfère pas avec le silence déjà tenu par Gilligan, Pong ou l'intro.
    func appliquerSilencePause(phase: Int32) {
        let hostOccupe = hostAudioHold != .none
        let introGlace = iceIntro?.active == true
        let couper = MacPauseSilence.doitCouper(
            phase: phase,
            hostOccupe: hostOccupe,
            introGlace: introGlace,
            introVideo: introHold
        )
        if couper {
            if !MacPauseSilence.actif {
                speech?.stop()
                if let game { bf_game_set_voice_busy(game, 0) }
                sfx?.stopAll()
                sfx?.playPause(volume: min(1, max(0, settings.volume)))
                fileMusic?.holdSilence(true)
                audio?.setOutputSuspended(true)
                MacPauseSilence.actif = true
            } else {
                fileMusic?.holdSilence(true)
                audio?.setOutputSuspended(true)
            }
            return
        }
        guard MacPauseSilence.actif else { return }
        MacPauseSilence.actif = false
        /* Gilligan, Pong ou l'intro tiennent déjà le silence : ne pas rouvrir. */
        guard hostAudioHold == .none, iceIntro?.active != true, !introHold else { return }
        fileMusic?.holdSilence(false)
        audio?.setOutputSuspended(false)
        pushOptions()
    }
}
