import Foundation

/// Le cœur ne stocke le volume qu'en dixièmes (0...10). Le curseur, lui, est continu :
/// `trim` remet le gain entendu sur la valeur exacte, y compris sous 5 % et à 0.
enum VolumeCursor {
    static func clamp(_ volume: Float) -> Float {
        let v = volume.isFinite ? volume : 0
        return min(1, max(0, v))
    }

    /// Cran écrit dans `BfOptions.volume`. Un volume > 0 n'est jamais rabattu à 0,
    /// sinon le bas du curseur resterait muet jusqu'au dixième suivant.
    static func coreSteps(_ volume: Float) -> Int32 {
        let v = clamp(volume)
        if v <= 0 { return 0 }
        let rounded = Int32((v * 10).rounded())
        return min(10, max(1, rounded))
    }

    /// À appliquer sur un signal déjà multiplié par `coreSteps / 10`.
    static func trim(exact: Float, coreSteps steps: Int32) -> Float {
        let v = clamp(exact)
        if v <= 0 || steps <= 0 { return 0 }
        let q = Float(min(steps, 10)) / 10
        if q <= 0 { return 0 }
        return v / q
    }

    /// Niveau entendu une fois le cran du cœur et la compensation combinés.
    static func heard(_ volume: Float) -> Float {
        let v = clamp(volume)
        let steps = coreSteps(v)
        if steps <= 0 { return 0 }
        return (Float(steps) / 10) * trim(exact: v, coreSteps: steps)
    }
}

/// Volume passé à Tetris Gilligan à l'entrée. Pas de plancher : 0 reste 0.
enum GilliganEntry {
    static func volume(from host: Float) -> Float { VolumeCursor.clamp(host) }
}

/// Pourquoi la sortie hôte est coupée. `.gilligan` gèle aussi le tick et le rendu.
enum HostAudioHold: Equatable {
    case none
    case gilligan
    case externalApp
}

/// Message du lanceur vers une instance déjà ouverte (`DistributedNotificationCenter`).
enum HostLaunchRequest: Equatable {
    case gilligan
    case pong
    case jeu

    static let notificationName = "ca.krackhead.blocfugere3d.mode"
    /// Ancien nom dérivé de `ca.blocfugeur.jeu`. Écouté pendant la transition.
    static let legacyNotificationName = "ca.blocfugeur.jeu.mode"

    init?(mode: String) {
        switch mode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "gilligan": self = .gilligan
        case "pong": self = .pong
        case "jeu": self = .jeu
        default: return nil
        }
    }
}

/// Origine d'une notification `.mode` : nouveau nom ou ancien nom de transition.
enum HostLaunchOrigin: Equatable {
    case current
    case legacy
}

/// Le lanceur publie le même `.mode` sous l'ancien et le nouveau nom.
/// Seul le doublon venu de l'autre nom, pour le même mode, dans la fenêtre,
/// et seulement si le premier a bien été appliqué, est ignoré.
struct HostLaunchDeduper {
    static let window: TimeInterval = 1.0

    private var lastMode: String?
    private var lastOrigin: HostLaunchOrigin?
    private var lastAt: TimeInterval?
    private var duplicatePending = false

    mutating func shouldAccept(mode: String, origin: HostLaunchOrigin, at now: TimeInterval) -> Bool {
        let normalized = mode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard HostLaunchRequest(mode: normalized) != nil else { return false }
        if duplicatePending,
           let lastMode, let lastOrigin, let lastAt,
           lastMode == normalized,
           lastOrigin != origin,
           now - lastAt < Self.window {
            duplicatePending = false
            return false
        }
        return true
    }

    mutating func noteApplied(mode: String, origin: HostLaunchOrigin, at now: TimeInterval) {
        let normalized = mode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard HostLaunchRequest(mode: normalized) != nil else { return }
        lastMode = normalized
        lastOrigin = origin
        lastAt = now
        duplicatePending = true
    }
}
