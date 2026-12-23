import Foundation

/// Pause = silence côté Mac. Le cœur continue de produire la musique de menu
/// pendant la pause ; le client coupe la sortie, puis la rend à la reprise.
@MainActor
enum MacPauseSilence {
    /// Tenu par `GameView` tant que la pause du jeu principal coupe le son.
    static var actif = false

    /// `true` seulement pour la pause du jeu principal, hors Gilligan, Pong et intros.
    /// Phase 3 = `BF_PHASE_PAUSE`.
    nonisolated static func doitCouper(
        phase: Int32,
        hostOccupe: Bool,
        introGlace: Bool,
        introVideo: Bool
    ) -> Bool {
        if hostOccupe || introGlace || introVideo { return false }
        return phase == MacBlocPhase.pause
    }
}
