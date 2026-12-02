// TgSfxEvent.swift — événements sonores nommés de la nouvelle séquence de Tetris Gilligan.

import Foundation

enum TgSfxEvent: String, CaseIterable, Hashable, Sendable {
    case earthquakeRumble      // grondement du tremblement de terre (boucle)
    case tectonicCrack         // craquement des plaques tectoniques
    case islandSinking         // l'île qui s'enlise et s'enfonce
    case volcanoRumble         // volcan : grondement (boucle)
    case volcanoEruption       // volcan : éruption
    case waterfall             // chute d'eau (boucle)
    case oceanWaves            // vagues et océan (boucle)
    case atmosphereWind        // vent dans l'atmosphère (boucle)
    case samRaftStretch        // Sam s'étire en radeau : caoutchouc + boing
    case landing               // débarquement
    case samToToucan           // Sam redevient toucan
    case cameraButtKick        // coup de caméra dans le derrière
    case tropicalLoop          // petite boucle musicale tropicale (boucle)

    /// Caractéristiques attendues (utilisées par le rendu ET par les tests).
    struct Spec: Sendable {
        let isLoop: Bool
        /// Durée exacte du tampon (s). Pour une boucle : période.
        let duration: Float
        /// Niveau RMS visé (dBFS) après mastering.
        let targetRMSdB: Float
        /// Gain par défaut au mixage (0…1), pour un équilibre de base entre sons.
        let defaultGain: Float
        let label: String
    }

    var spec: Spec {
        switch self {
        case .earthquakeRumble: return Spec(isLoop: true, duration: 8, targetRMSdB: -17, defaultGain: 0.9, label: "grondement du tremblement de terre")
        case .tectonicCrack: return Spec(isLoop: false, duration: 2.8, targetRMSdB: -19, defaultGain: 1.0, label: "craquement des plaques tectoniques")
        case .islandSinking: return Spec(isLoop: false, duration: 6, targetRMSdB: -20, defaultGain: 0.9, label: "l'île s'enlise et s'enfonce")
        case .volcanoRumble: return Spec(isLoop: true, duration: 10, targetRMSdB: -18, defaultGain: 0.8, label: "volcan : grondement")
        case .volcanoEruption: return Spec(isLoop: false, duration: 5.5, targetRMSdB: -16, defaultGain: 1.0, label: "volcan : éruption")
        case .waterfall: return Spec(isLoop: true, duration: 8, targetRMSdB: -20, defaultGain: 0.6, label: "chute d'eau")
        case .oceanWaves: return Spec(isLoop: true, duration: 12, targetRMSdB: -21, defaultGain: 0.7, label: "vagues et océan")
        case .atmosphereWind: return Spec(isLoop: true, duration: 10, targetRMSdB: -22, defaultGain: 0.6, label: "vent dans l'atmosphère")
        case .samRaftStretch: return Spec(isLoop: false, duration: 1.7, targetRMSdB: -18, defaultGain: 0.9, label: "Sam s'étire en radeau (boing)")
        case .landing: return Spec(isLoop: false, duration: 1.8, targetRMSdB: -20, defaultGain: 0.9, label: "débarquement")
        case .samToToucan: return Spec(isLoop: false, duration: 2.6, targetRMSdB: -20, defaultGain: 0.9, label: "Sam redevient toucan")
        case .cameraButtKick: return Spec(isLoop: false, duration: 1.2, targetRMSdB: -18, defaultGain: 1.0, label: "coup de caméra dans le derrière")
        case .tropicalLoop: return Spec(isLoop: true, duration: 16, targetRMSdB: -18, defaultGain: 0.5, label: "boucle tropicale (120 BPM, 8 mesures)")
        }
    }

    var isLoop: Bool { spec.isLoop }
    var sampleCount: Int { Int((spec.duration * tgSfxSampleRate).rounded()) }
}
