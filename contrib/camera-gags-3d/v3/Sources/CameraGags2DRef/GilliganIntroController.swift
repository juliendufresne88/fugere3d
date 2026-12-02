// GilliganIntroController.swift — chef d'orchestre de la cinématique d'intro de Tetris Gilligan.
// Calqué sur IceIntroController (IceIntro.swift) : start(done:) / tick(dt) / skip() / active / elapsed,
// pour se brancher aux mêmes endroits de GameView et MetalRenderer.

import Foundation
import simd

@MainActor
final class GilliganIntroController {
    static let totalDuration: Float = GagSchedule.totalDuration

    let timeline: CameraGagTimeline
    private(set) var elapsed: Float = 0
    private(set) var active = false
    private(set) var phase: GagPhase = .pigeonCrash
    private(set) var finishedCount = 0

    /// Appelé pour chaque événement audio, dans l'ordre chronologique (même si dt saute plusieurs cues).
    var onAudioEvent: ((GagAudioEvent) -> Void)?
    /// Appelé à chaque changement de phase (y compris .finished).
    var onPhaseChange: ((GagPhase) -> Void)?

    private var onFinished: (() -> Void)?
    private var nextCue = 0
    private let cues = GagSchedule.audioCues

    init(timeline: CameraGagTimeline = CameraGagTimeline.gilliganIntro()) {
        self.timeline = timeline
    }

    /// Démarre (ou redémarre) la cinématique. `onFinished` est appelé UNE fois, à la fin ou au skip :
    /// c'est là que l'intégrateur lance la grille Tetris.
    func start(onFinished: @escaping () -> Void) {
        self.onFinished = onFinished
        elapsed = 0
        nextCue = 0
        finishedCount = 0
        active = true
        phase = .pigeonCrash
        onPhaseChange?(phase)
        emitCues(upTo: 0)
    }

    /// Avance le temps (dt en secondes, borné ≥ 0). Émet les cues franchies puis termine si besoin.
    func tick(_ dt: Float) {
        guard active else { return }
        elapsed = min(Self.totalDuration, elapsed + max(0, dt.isFinite ? dt : 0))
        emitCues(upTo: elapsed)
        updatePhase()
        if elapsed >= Self.totalDuration { finish() }
    }

    /// Passer l'intro (Entrée/Espace/Échap/clic, comme pour la glace) : coupe les sons et termine.
    func skip() {
        guard active else { return }
        onAudioEvent?(.stopAll)
        elapsed = Self.totalDuration
        nextCue = cues.count
        onAudioEvent?(.finished)
        finish()
    }

    /// Débogage / capture : se placer à t sans rejouer les sons antérieurs.
    func seek(to t: Float) {
        elapsed = min(max(0, t), Self.totalDuration)
        nextCue = cues.firstIndex { $0.time > elapsed } ?? cues.count
        updatePhase()
    }

    // MARK: Données pour le renderer

    /// Pose de caméra (eye/target/up/fov) — remplace bf_camera_look pendant l'intro.
    func cameraPose() -> GagCameraPose { timeline.pose(at: elapsed) }

    /// Boîtes du décor 3D (île + Gilligan) — à pousser comme les IceShard.
    func worldPrimitives() -> [GagPrimitive] { GagWorld.primitives(at: elapsed) }

    /// Couche lentille en triangles (pixels, haut-gauche) — à ajouter aux sommets UI.
    func lensVertices(width: Float, height: Float) -> [GagUIVertex] {
        LensOverlay.build(t: elapsed, width: width, height: height)
    }

    /// Opacité du noir final (utile pour masquer la grille tant que l'intro n'a pas rendu la main).
    var blackAlpha: Float { LensOverlay.blackAlpha(at: elapsed) }

    // MARK: Interne

    private func emitCues(upTo t: Float) {
        while nextCue < cues.count, cues[nextCue].time <= t {
            onAudioEvent?(cues[nextCue].event)
            nextCue += 1
        }
    }

    private func updatePhase() {
        let p = GagSchedule.phase(at: elapsed)
        if p != phase {
            phase = p
            onPhaseChange?(p)
        }
    }

    private func finish() {
        guard active else { return }
        active = false
        if phase != .finished {
            phase = .finished
            onPhaseChange?(.finished)
        }
        finishedCount += 1
        let cb = onFinished
        onFinished = nil
        cb?()
    }
}
