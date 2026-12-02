// GagCore.swift — Tetris Gilligan · module « gags + caméra » (contrib/camera-gags)
// Types communs : phases, horaire, easing, hachage déterministe, matrices simd.
// Aucune dépendance au reste de l'app : tout est préfixé Gag*/Gilligan* pour éviter les collisions.

import Foundation
import simd

// MARK: - Phases de la cinématique

enum GagPhase: Int, CaseIterable, Sendable, Comparable, CustomStringConvertible {
    case pigeonCrash = 0      // 1. pigeon qui s'écrase sur la lentille
    case punkSqueegee         // 2. punk au squeegee : lavage, réparation magique, éjection
    case helicopterFlyover    // 3a. survol hélicoptère de l'île
    case beachDescent         // 3b. descente vers la plage
    case orbit360             // 3c. tour de 360° autour de Gilligan
    case dollyToForehead      // 4. poussée vers le front de Gilligan + percussions
    case gilliganGrab         // 5a. Gilligan tombe sur les fesses en s'agrippant à la caméra
    case cameraFall           // 5b. la caméra tombe dans le sable
    case fadeToBlack          // 5c. fondu au noir
    case finished             // fin → grille Tetris (onFinished)

    static func < (lhs: GagPhase, rhs: GagPhase) -> Bool { lhs.rawValue < rhs.rawValue }

    var description: String {
        switch self {
        case .pigeonCrash: return "pigeon-crash"
        case .punkSqueegee: return "punk-squeegee"
        case .helicopterFlyover: return "helicopter-flyover"
        case .beachDescent: return "beach-descent"
        case .orbit360: return "orbit-360"
        case .dollyToForehead: return "dolly-to-forehead"
        case .gilliganGrab: return "gilligan-grab"
        case .cameraFall: return "camera-fall"
        case .fadeToBlack: return "fade-to-black"
        case .finished: return "finished"
        }
    }
}

struct GagPhaseSpan: Sendable {
    let phase: GagPhase
    let start: Float
    let end: Float
    var duration: Float { end - start }
}

/// Horaire unique de la cinématique (secondes). Tout le module lit ces constantes,
/// donc retoucher une durée ici décale caméra, gags, particules et sons ensemble.
enum GagSchedule {
    static let spans: [GagPhaseSpan] = [
        GagPhaseSpan(phase: .pigeonCrash, start: 0.0, end: 4.0),
        GagPhaseSpan(phase: .punkSqueegee, start: 4.0, end: 10.0),
        GagPhaseSpan(phase: .helicopterFlyover, start: 10.0, end: 13.5),
        GagPhaseSpan(phase: .beachDescent, start: 13.5, end: 16.0),
        GagPhaseSpan(phase: .orbit360, start: 16.0, end: 20.0),
        GagPhaseSpan(phase: .dollyToForehead, start: 20.0, end: 23.0),
        GagPhaseSpan(phase: .gilliganGrab, start: 23.0, end: 25.2),
        GagPhaseSpan(phase: .cameraFall, start: 25.2, end: 26.0),
        GagPhaseSpan(phase: .fadeToBlack, start: 26.0, end: 27.0),
    ]
    static let totalDuration: Float = 27.0

    // Pigeon
    static let pigeonImpact: Float = 0.9
    static let pigeonSlideStart: Float = 2.4
    static let pigeonFallStart: Float = 3.4
    static let pigeonGone: Float = 4.0
    // Punk
    static let punkEnter: Float = 4.0
    static let washStart: Float = 4.8
    static let washEnd: Float = 6.8
    static let washStrokes = 3
    static let wandStart: Float = 6.8
    static let repairDone: Float = 8.4
    static let ejectStart: Float = 8.6
    // Percussions de la poussée (index croissant = plus fort)
    static let drumHits: [Float] = [20.0, 20.6, 21.2, 21.6, 22.0, 22.3, 22.6, 22.8]
    static let drumCrash: Float = 23.0
    // Gilligan / chute
    static let grabMoment: Float = 23.15
    static let buttImpact: Float = 23.9
    static let release: Float = 25.2
    static let sandImpact: Float = 25.75

    static func span(_ phase: GagPhase) -> GagPhaseSpan? { spans.first { $0.phase == phase } }

    static func phase(at t: Float) -> GagPhase {
        if t >= totalDuration { return .finished }
        for s in spans where t < s.end { return s.phase }
        return .finished
    }

    /// Avancement 0…1 d'une phase à l'instant t.
    static func progress(_ phase: GagPhase, at t: Float) -> Float {
        guard let s = span(phase) else { return t >= totalDuration ? 1 : 0 }
        return gagRange(t, s.start, s.end)
    }

    /// Intervalle [début, fin] du coup de raclette n° k (0…washStrokes-1).
    static func washStroke(_ k: Int) -> (start: Float, end: Float) {
        let d = (washEnd - washStart) / Float(washStrokes)
        return (washStart + Float(k) * d, washStart + Float(k + 1) * d)
    }
}

// MARK: - Easing

enum GagEasing: Sendable {
    case linear, easeIn, easeOut, easeInOut, easeOutBack, easeInBack, bounceOut

    func apply(_ v: Float) -> Float {
        let x = gagClamp01(v)
        switch self {
        case .linear: return x
        case .easeIn: return x * x * x
        case .easeOut: let u = 1 - x; return 1 - u * u * u
        case .easeInOut:
            if x < 0.5 { return 4 * x * x * x }
            let u = -2 * x + 2
            return 1 - u * u * u / 2
        case .easeOutBack:
            let c1: Float = 1.70158, c3 = c1 + 1
            let u = x - 1
            return 1 + c3 * u * u * u + c1 * u * u
        case .easeInBack:
            let c1: Float = 1.70158, c3 = c1 + 1
            return c3 * x * x * x - c1 * x * x
        case .bounceOut:
            let n1: Float = 7.5625, d1: Float = 2.75
            if x < 1 / d1 { return n1 * x * x }
            if x < 2 / d1 { let u = x - 1.5 / d1; return n1 * u * u + 0.75 }
            if x < 2.5 / d1 { let u = x - 2.25 / d1; return n1 * u * u + 0.9375 }
            let u = x - 2.625 / d1
            return n1 * u * u + 0.984375
        }
    }
}

// MARK: - Petits utilitaires

@inline(__always) func gagClamp01(_ x: Float) -> Float { min(1, max(0, x)) }
@inline(__always) func gagRange(_ t: Float, _ a: Float, _ b: Float) -> Float { b <= a ? (t >= b ? 1 : 0) : gagClamp01((t - a) / (b - a)) }
@inline(__always) func gagMix(_ a: Float, _ b: Float, _ k: Float) -> Float { a + (b - a) * k }
@inline(__always) func gagMix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ k: Float) -> SIMD3<Float> { a + (b - a) * k }
@inline(__always) func gagMix(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ k: Float) -> SIMD2<Float> { a + (b - a) * k }
@inline(__always) func gagFract(_ x: Float) -> Float { x - floor(x) }

/// Hachage entier → [0, 1] déterministe (mêmes gags à chaque lecture, seek possible).
func gagHash(_ n: UInt32) -> Float {
    var x = n &* 0x9E37_79B1
    x ^= x >> 16
    x = x &* 0x85EB_CA6B
    x ^= x >> 13
    x = x &* 0xC2B2_AE35
    x ^= x >> 16
    return Float(x & 0x00FF_FFFF) / Float(0x00FF_FFFF)
}

func gagHash(_ a: Int, _ b: Int) -> Float {
    gagHash(UInt32(truncatingIfNeeded: (a &* 73_856_093) ^ (b &* 19_349_663) ^ 0x5bd1_e995))
}

// MARK: - Matrices (pour usage autonome / tests ; l'app peut garder look()/perspective())

/// Vue main droite (comme gluLookAt).
func gagLookAt(eye: SIMD3<Float>, target: SIMD3<Float>, up: SIMD3<Float>) -> float4x4 {
    let f = simd_normalize(target - eye)
    let s = simd_normalize(simd_cross(f, up))
    let u = simd_cross(s, f)
    return float4x4(columns: (
        SIMD4(s.x, u.x, -f.x, 0),
        SIMD4(s.y, u.y, -f.y, 0),
        SIMD4(s.z, u.z, -f.z, 0),
        SIMD4(-simd_dot(s, eye), -simd_dot(u, eye), simd_dot(f, eye), 1)
    ))
}

/// Perspective main droite, profondeur Metal [0, 1]. fov vertical en degrés.
func gagPerspective(fovDegrees: Float, aspect: Float, near: Float, far: Float) -> float4x4 {
    let y = 1 / tan(fovDegrees * .pi / 360)
    let x = y / max(aspect, 0.0001)
    let z = far / (near - far)
    return float4x4(columns: (
        SIMD4(x, 0, 0, 0),
        SIMD4(0, y, 0, 0),
        SIMD4(0, 0, z, -1),
        SIMD4(0, 0, z * near, 0)
    ))
}
