// EnglFXTypes.swift — types publics du module ParticulesGilligan (scène d'engloutissement).
// Préfixes réservés : Engl* (types), engl* (fonctions/constantes internes) — aucun conflit avec
// l'app (BlocFugeur3D), bf-combined ni GlobeGilligan (vérifié par grep, voir README).
import Foundation
import simd

/// Émetteurs nommés de la scène d'engloutissement.
public enum EnglEmitter: String, CaseIterable, Sendable, CustomStringConvertible {
    /// Poussière soulevée par le tremblement de terre (nuages bruns, alpha).
    case poussiereSeisme
    /// Éclats de roche projetés (gravité, rebonds sur l'île, coulent dans l'eau).
    case debrisSeisme
    /// Fissures du sol (décalque animé qui grandit, lueur de lave dans les fentes).
    case fissures
    /// Fumée du volcan (panache qui gonfle, poussé par le vent, éclairé par la lave).
    case fumeeVolcan
    /// Cendres qui retombent du nuage volcanique (flocons, vent, se posent au sol).
    case cendresVolcan
    /// Lueur de lave : halos émissifs au cratère + braises balistiques + miroitement de chaleur.
    case lueurLave
    /// Éclairs dans le nuage de cendres (éclairs ramifiés procéduraux + flash).
    case eclairs
    /// Éclaboussures quand l'île s'enfonce (gouttes + embruns sur la ligne d'eau).
    case eclaboussures
    /// Écume à plat sur l'eau (anneau autour de l'île qui s'enfonce, traînée).
    case ecume
    /// Brume au pied de la chute d'eau.
    case brumeChute
    /// Grains de sable au débarquement (impact / pas : grains + petite bouffée).
    case sableImpact
    public var description: String { rawValue }
}

/// Réglages par émetteur (modifiables à chaud avec `EngloutissementFX.setParams`).
public struct EnglEmitterParams: Sendable, Equatable {
    /// Débit continu (particules/s de la couche principale ; éclairs/s pour `.eclairs` ; fissures/s pour `.fissures`).
    public var rate: Float
    /// Nombre émis par `trigger` (particules de la couche principale ; éclairs ; fissures).
    public var burst: Int
    /// Point d'émission. nil = position par défaut tirée de la configuration (cratère, chute, plage, île…).
    public var origin: SIMD3<Float>?
    /// Rayon d'émission en mètres. 0 = automatique (ligne d'eau pour éclaboussures/écume).
    public var radius: Float
    public var sizeScale: Float
    public var lifeScale: Float
    public var speedScale: Float
    /// Multiplie l'opacité (ou l'intensité pour les couches additives).
    public var opacity: Float
    /// Teinte multipliée à la couleur de base.
    public var tint: SIMD3<Float>
    /// Sensibilité au vent (0 = ignore le vent).
    public var windFactor: Float

    public init(rate: Float, burst: Int, origin: SIMD3<Float>? = nil, radius: Float,
                sizeScale: Float = 1, lifeScale: Float = 1, speedScale: Float = 1, opacity: Float = 1,
                tint: SIMD3<Float> = SIMD3(1, 1, 1), windFactor: Float = 1) {
        self.rate = rate; self.burst = burst; self.origin = origin; self.radius = radius
        self.sizeScale = sizeScale; self.lifeScale = lifeScale; self.speedScale = speedScale
        self.opacity = opacity; self.tint = tint; self.windFactor = windFactor
    }

    /// Valeurs par défaut (calibrées pour une île de ~45 m de rayon, caméra à ~100 m).
    public static func defaults(for e: EnglEmitter) -> EnglEmitterParams {
        switch e {
        case .poussiereSeisme: return EnglEmitterParams(rate: 120, burst: 250, radius: 18)
        case .debrisSeisme:    return EnglEmitterParams(rate: 60, burst: 220, radius: 14)
        case .fissures:        return EnglEmitterParams(rate: 0.5, burst: 3, radius: 16)
        case .fumeeVolcan:     return EnglEmitterParams(rate: 90, burst: 120, radius: 3.5)
        case .cendresVolcan:   return EnglEmitterParams(rate: 400, burst: 600, radius: 30)
        case .lueurLave:       return EnglEmitterParams(rate: 18, burst: 30, radius: 2.5)
        case .eclairs:         return EnglEmitterParams(rate: 0.7, burst: 1, radius: 22)
        case .eclaboussures:   return EnglEmitterParams(rate: 250, burst: 500, radius: 0)
        case .ecume:           return EnglEmitterParams(rate: 120, burst: 150, radius: 0)
        case .brumeChute:      return EnglEmitterParams(rate: 40, burst: 60, radius: 3)
        case .sableImpact:     return EnglEmitterParams(rate: 80, burst: 120, radius: 0.4)
        }
    }
}

/// Modèle du monde (doit approcher l'île de la scène hôte : sert aux collisions, au décalque des
/// fissures, à la ligne d'eau des éclaboussures et au décor de prévisualisation).
/// Surface : dôme h = H·(1 − (r/R)²) + cône du volcan (avec cratère) − enfoncement.
public struct EnglFXConfig: Sendable {
    /// Dossier contenant particules_atlas.json/png. nil → Bundle.main/particules → $PARTICULES_ASSETS_DIR.
    public var assetsDirectory: URL? = nil
    /// Graine globale : même graine + mêmes appels = mêmes particules (déterminisme).
    public var seed: UInt32 = 0x456E_676C
    public var islandCenter = SIMD3<Float>(0, 0, 0)
    public var islandRadius: Float = 45
    public var islandHeight: Float = 6
    /// Position du volcan (x, z) relative au centre de l'île.
    public var volcanoOffset = SIMD2<Float>(6, -8)
    public var volcanoRadius: Float = 20
    public var volcanoHeight: Float = 24
    public var craterRadius: Float = 3.5
    public var waterLevel: Float = 0
    /// Pied de la chute d'eau (nil = automatique, côté ouest de l'île).
    public var waterfallBase: SIMD3<Float>? = nil
    /// Point de débarquement sur la plage (nil = automatique, côté sud-est).
    public var landingPoint: SIMD3<Float>? = nil
    /// Vent en m/s (fumée, cendres, brume).
    public var wind = SIMD3<Float>(4, 0, 1.5)
    /// Distance (m) de fondu des particules douces contre la géométrie de la scène.
    public var softDistance: Float = 2.0
    /// Multiplie la capacité de chaque réservoir de particules (0.25 … 4).
    public var capacityScale: Float = 1.0
    /// Miroitement de chaleur au-dessus du cratère (nécessite une cible non framebufferOnly).
    public var heatShimmer = true
    public init() {}
}

/// Caméra fournie par l'hôte (mêmes matrices que sa scène). Convention Metal : profondeur NDC 0…1.
public struct EnglFXCamera: Sendable {
    public var view: simd_float4x4
    public var projection: simd_float4x4
    public init(view: simd_float4x4, projection: simd_float4x4) {
        self.view = view; self.projection = projection
    }
    /// Caméra perspective « regarde vers » (main droite, -Z devant, profondeur 0…1).
    public static func lookAt(eye: SIMD3<Float>, center: SIMD3<Float>, up: SIMD3<Float> = SIMD3(0, 1, 0),
                              fovYDegrees: Float = 50, aspect: Float, near: Float = 0.5, far: Float = 2000) -> EnglFXCamera {
        EnglFXCamera(view: englLookAt(eye: eye, center: center, up: up),
                     projection: englPerspective(fovY: fovYDegrees * .pi / 180, aspect: aspect, near: near, far: far))
    }
}

public enum EnglFXError: Error, CustomStringConvertible {
    case metal(String)
    case shader(String)
    case asset(String)
    public var description: String {
        switch self {
        case .metal(let s): return "Metal : \(s)"
        case .shader(let s): return "shader : \(s)"
        case .asset(let s): return "asset : \(s)"
        }
    }
}

/// Instantané d'une particule (lecture CPU, pour tests et débogage).
public struct EnglParticleSample: Sendable, Equatable {
    public var position: SIMD3<Float>
    public var velocity: SIMD3<Float>
    public var age: Float
    public var life: Float
}

// MARK: - maths internes (préfixe engl pour éviter les conflits avec gLookAt/gPerspective du globe)

@inline(__always) func englPerspective(fovY: Float, aspect: Float, near: Float, far: Float) -> simd_float4x4 {
    let y = 1 / tan(fovY * 0.5), x = y / aspect, z = far / (near - far)
    return simd_float4x4(columns: (SIMD4(x, 0, 0, 0), SIMD4(0, y, 0, 0), SIMD4(0, 0, z, -1), SIMD4(0, 0, z * near, 0)))
}

@inline(__always) func englLookAt(eye: SIMD3<Float>, center: SIMD3<Float>, up: SIMD3<Float>) -> simd_float4x4 {
    let f = simd_normalize(center - eye)
    var s = simd_cross(f, up)
    if simd_length(s) < 1e-5 { s = simd_cross(f, SIMD3(1, 0, 0)) }
    s = simd_normalize(s)
    let u = simd_cross(s, f)
    return simd_float4x4(columns: (SIMD4(s.x, u.x, -f.x, 0), SIMD4(s.y, u.y, -f.y, 0),
                                   SIMD4(s.z, u.z, -f.z, 0), SIMD4(-simd_dot(s, eye), -simd_dot(u, eye), simd_dot(f, eye), 1)))
}

@inline(__always) func englSmooth(_ e0: Float, _ e1: Float, _ x: Float) -> Float {
    let t = min(max((x - e0) / (e1 - e0), 0), 1)
    return t * t * (3 - 2 * t)
}

/// Générateur pseudo-aléatoire déterministe (même hachage que le shader).
struct EnglRNG {
    var state: UInt32
    init(_ seed: UInt32) { state = seed }
    static func hash(_ v: UInt32) -> UInt32 {
        var x = v
        x ^= x >> 16; x = x &* 0x7feb_352d; x ^= x >> 15; x = x &* 0x846c_a68b; x ^= x >> 16
        return x
    }
    mutating func next() -> Float {
        state = EnglRNG.hash(state &+ 0x9E37_79B9)
        return Float(state >> 8) * (1.0 / 16_777_216.0)
    }
    mutating func range(_ a: Float, _ b: Float) -> Float { a + (b - a) * next() }
}
