// G3DCore.swift — CameraGags3DGilligan (contrib/camera-gags-3d)
// Gags de lentille de Tetris Gilligan refaits en VRAIS objets 3D Metal, placés en espace caméra
// juste devant l'objectif. Ce fichier : horaire (miroir exact de GagSchedule du module 2D), easing,
// hachage déterministe, liste des gags et passage « coordonnées lentille 2D » → espace caméra 3D.
// Tous les symboles sont préfixés G3D / Gags3D / LensOverlay3D pour ne pas entrer en conflit avec
// l'app, core, bf-combined, GlobeGilligan, ParticulesGilligan et le module 2D CameraGags.
// Écrit par Mousse de nombril pour Master-Bait · LaVerge, 26 nov. 2026. Code CC0 1.0.

import Foundation
import simd

// MARK: - Horaire (valeurs identiques à GagSchedule / CameraGagTimeline du module 2D)

/// Horaire des gags, en secondes de « temps lentille » (= `GilliganIntroController.elapsed`
/// ou `StoryFrame.lensTime` dans l'histoire). Valeurs recopiées de `GagSchedule` ; le banc
/// de test les compare une à une au module 2D compilé tel quel.
public enum G3DSchedule {
    public static let totalDuration: Float = 27.0
    // Pigeon
    public static let pigeonImpact: Float = 0.9
    public static let pigeonSlideStart: Float = 2.4
    public static let pigeonFallStart: Float = 3.4
    public static let pigeonGone: Float = 4.0
    // Punk
    public static let punkEnter: Float = 4.0
    public static let washStart: Float = 4.8
    public static let washEnd: Float = 6.8
    public static let washStrokes = 3
    public static let wandStart: Float = 6.8
    public static let repairDone: Float = 8.4
    public static let ejectStart: Float = 8.6
    // Percussions
    public static let drumHits: [Float] = [20.0, 20.6, 21.2, 21.6, 22.0, 22.3, 22.6, 22.8]
    public static let drumCrash: Float = 23.0
    /// Durée du tremblement de la cymbale (GagShake de CameraGagTimeline à drumCrash).
    public static let drumCrashShake: Float = 0.60
    // Gilligan / chute
    public static let grabMoment: Float = 23.15
    public static let buttImpact: Float = 23.9
    public static let release: Float = 25.2
    public static let sandImpact: Float = 25.75
    public static let fadeStart: Float = 26.0

    // Durées de vie reprises de LensOverlay / GagParticles (2D).
    public static let featherLife1: Float = 3.0
    public static let featherLife2: Float = 2.0
    public static let sandLife: Float = 1.2

    /// Intervalle [début, fin] du coup de raclette n° k.
    public static func washStroke(_ k: Int) -> (start: Float, end: Float) {
        let d = (washEnd - washStart) / Float(washStrokes)
        return (washStart + Float(k) * d, washStart + Float(k + 1) * d)
    }
}

// MARK: - Gags

/// Un gag visible. Les noms français entre parenthèses sont ceux de la commande de Julien.
public enum G3DGag: String, CaseIterable, Sendable, Comparable {
    case pigeon          // pigeon qui s'écrase
    case vitre           // vitre (lentille) qui craque, puis réparée
    case plumes          // plumes (2 gerbes)
    case etoiles         // étoiles de vertige autour du pigeon
    case salete          // taches + mousse de lavage
    case punk            // punk à crête
    case raclette        // « balai » : la raclette (squeegee) du punk
    case baguette        // baguette magique
    case etincelles      // étincelles de réparation
    case reflet          // reflet « ding » après réparation
    case vitesse         // traits de vitesse de l'éjection
    case tambours        // percussions de la poussée + cymbale
    case ailes           // bouts d'aile de Gilligan agrippés
    case sable           // talus de sable + grains
    case flash           // flash blanc du bonk
    case noir            // fondu au noir

    public static func < (a: G3DGag, b: G3DGag) -> Bool { a.order < b.order }
    var order: Int { G3DGag.allCases.firstIndex(of: self)! }

    /// Fenêtre de visibilité [start, end) en temps lentille — mêmes bornes que la couche 2D
    /// (voir le tableau du README). `end` = 27 pour ce qui reste jusqu'à la fin.
    public var span: (start: Float, end: Float) {
        let S = G3DSchedule.self
        switch self {
        case .pigeon: return (0, S.pigeonGone)
        case .vitre: return (S.pigeonImpact, S.repairDone)
        case .plumes: return (S.pigeonImpact, S.pigeonFallStart + S.featherLife2)
        case .etoiles: return (S.pigeonImpact + 0.1, S.pigeonFallStart)
        case .salete: return (S.pigeonImpact, S.washEnd + 0.7)
        case .punk: return (S.punkEnter, S.ejectStart + 0.75)
        case .raclette: return (S.washStart, S.washEnd)
        case .baguette: return (S.wandStart, S.ejectStart)
        case .etincelles: return (S.wandStart, S.ejectStart)
        case .reflet: return (S.repairDone, S.repairDone + 0.6)
        case .vitesse: return (S.ejectStart, S.ejectStart + 0.6)
        case .tambours: return (S.drumHits[0], S.drumCrash + S.drumCrashShake)
        case .ailes: return (S.drumCrash + 0.05, S.release + 0.25)
        case .sable: return (S.sandImpact, S.totalDuration)
        case .flash: return (S.pigeonImpact, S.pigeonImpact + 0.15)
        case .noir: return (S.fadeStart, S.totalDuration)
        }
    }

    public var duration: Float { span.end - span.start }
}

// MARK: - Easing (identique à GagEasing)

public enum G3DEasing: Sendable {
    case linear, easeIn, easeOut, easeInOut, easeOutBack, easeInBack, bounceOut

    public func apply(_ v: Float) -> Float {
        let x = g3dClamp01(v)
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

// MARK: - Utilitaires

@inline(__always) func g3dClamp01(_ x: Float) -> Float { min(1, max(0, x)) }
@inline(__always) func g3dRange(_ t: Float, _ a: Float, _ b: Float) -> Float { b <= a ? (t >= b ? 1 : 0) : g3dClamp01((t - a) / (b - a)) }
@inline(__always) func g3dMix(_ a: Float, _ b: Float, _ k: Float) -> Float { a + (b - a) * k }
@inline(__always) func g3dMix(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ k: Float) -> SIMD2<Float> { a + (b - a) * k }
@inline(__always) func g3dMix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ k: Float) -> SIMD3<Float> { a + (b - a) * k }
@inline(__always) func g3dFract(_ x: Float) -> Float { x - floor(x) }

/// Hachage entier → [0, 1] (même fonction que gagHash du module 2D : mêmes tirages, mêmes positions).
func g3dHash(_ n: UInt32) -> Float {
    var x = n &* 0x9E37_79B1
    x ^= x >> 16
    x = x &* 0x85EB_CA6B
    x ^= x >> 13
    x = x &* 0xC2B2_AE35
    x ^= x >> 16
    return Float(x & 0x00FF_FFFF) / Float(0x00FF_FFFF)
}

func g3dHash(_ a: Int, _ b: Int) -> Float {
    g3dHash(UInt32(truncatingIfNeeded: (a &* 73_856_093) ^ (b &* 19_349_663) ^ 0x5bd1_e995))
}

// MARK: - Matrices

func g3dTranslate(_ p: SIMD3<Float>) -> float4x4 {
    var m = matrix_identity_float4x4
    m.columns.3 = SIMD4(p.x, p.y, p.z, 1)
    return m
}
func g3dScale(_ s: SIMD3<Float>) -> float4x4 { float4x4(diagonal: SIMD4(s.x, s.y, s.z, 1)) }
func g3dRotate(_ axis: SIMD3<Float>, _ a: Float) -> float4x4 { float4x4(simd_quatf(angle: a, axis: simd_normalize(axis))) }
func g3dRotZ(_ a: Float) -> float4x4 { g3dRotate(SIMD3(0, 0, 1), a) }
func g3dRotX(_ a: Float) -> float4x4 { g3dRotate(SIMD3(1, 0, 0), a) }
func g3dRotY(_ a: Float) -> float4x4 { g3dRotate(SIMD3(0, 1, 0), a) }

/// Perspective main droite, profondeur Metal [0, 1] (même convention que gagPerspective).
public func g3dPerspective(fovDegrees: Float, aspect: Float, near: Float, far: Float) -> float4x4 {
    let y = 1 / tan(fovDegrees * .pi / 360)
    let x = y / max(aspect, 0.0001)
    let z = far / (near - far)
    return float4x4(columns: (SIMD4(x, 0, 0, 0), SIMD4(0, y, 0, 0), SIMD4(0, 0, z, -1), SIMD4(0, 0, z * near, 0)))
}

/// Vue main droite (comme gluLookAt / gagLookAt).
public func g3dLookAt(eye: SIMD3<Float>, target: SIMD3<Float>, up: SIMD3<Float>) -> float4x4 {
    let f = simd_normalize(target - eye)
    let s = simd_normalize(simd_cross(f, up))
    let u = simd_cross(s, f)
    return float4x4(columns: (
        SIMD4(s.x, u.x, -f.x, 0), SIMD4(s.y, u.y, -f.y, 0), SIMD4(s.z, u.z, -f.z, 0),
        SIMD4(-simd_dot(s, eye), -simd_dot(u, eye), simd_dot(f, eye), 1)))
}

// MARK: - Espace « lentille »

/// Repère de la lentille : la caméra 3D des gags est à l'origine et regarde vers -Z (espace caméra).
/// Les coordonnées « lentille » du module 2D (x ∈ [0, aspect], y ∈ [0, 1], origine en haut à gauche,
/// 1 unité = hauteur d'écran) sont projetées à une profondeur d : ainsi chaque objet 3D tombe
/// exactement là où était le sprite 2D, mais avec un vrai volume, un vrai éclairage et une vraie profondeur.
public struct G3DLensSpace: Sendable, Equatable {
    public var aspect: Float
    /// Champ vertical de la caméra des gags (indépendant de la caméra de la scène).
    public var fovDegrees: Float
    /// Plan proche / lointain de la passe des gags.
    public var near: Float
    public var far: Float
    /// Profondeur de la vitre de l'objectif (le pigeon s'écrase dessus).
    public var paneDepth: Float

    public init(aspect: Float, fovDegrees: Float = 50, near: Float = 0.05, far: Float = 20, paneDepth: Float = 0.30) {
        self.aspect = max(0.1, aspect)
        self.fovDegrees = fovDegrees
        self.near = near
        self.far = far
        self.paneDepth = paneDepth
    }

    var tanHalf: Float { tan(fovDegrees * .pi / 360) }
    /// Mètres (espace caméra) par unité lentille à la profondeur d.
    public func unit(at d: Float) -> Float { 2 * d * tanHalf }
    /// Point lentille 2D → point caméra 3D à la profondeur d (> 0 devant l'objectif).
    public func point(_ p: SIMD2<Float>, depth d: Float) -> SIMD3<Float> {
        let u = unit(at: d)
        return SIMD3((p.x - aspect * 0.5) * u, (0.5 - p.y) * u, -d)
    }
    /// Projection inverse : point caméra → coordonnées lentille 2D.
    public func lens(_ q: SIMD3<Float>) -> SIMD2<Float> {
        let d = -q.z
        let u = unit(at: d)
        return SIMD2(q.x / u + aspect * 0.5, 0.5 - q.y / u)
    }
    public var projection: float4x4 { g3dPerspective(fovDegrees: fovDegrees, aspect: aspect, near: near, far: far) }
}
