// GlobeTypes.swift — Tetris Gilligan, étapes 10-11 (globe terrestre 3D)
// Types publics, configuration et petites fonctions de maths. Aucun symbole
// sans préfixe « Globe »/« g » pour éviter les collisions avec l'app principale.
import Foundation
import simd

/// Phases de la séquence globe -> île.
public enum GlobePhase: Int, Sendable, CustomStringConvertible {
    case idle, stars, zoom, orbit, descent, island
    /* Jalon D (Tetris Gilligan) : la suite se joue dans la même scène, sans coupe */
    case hover, beach, quake, raftOrbit, disembark, samOrbit, buttBonk, fadeOut
    case finished
    public var description: String {
        switch self {
        case .idle: return "idle"
        case .stars: return "stars"
        case .zoom: return "zoom"
        case .orbit: return "orbit"
        case .descent: return "descent"
        case .island: return "arrivee-ile"
        case .hover: return "vol-stationnaire-gags"
        case .beach: return "plage-naufrages"
        case .quake: return "seisme-sauvetage"
        case .raftOrbit: return "orbite-radeau"
        case .disembark: return "debarquement-banc"
        case .samOrbit: return "orbite-sam"
        case .buttBonk: return "coup-de-fesses"
        case .fadeOut: return "fondu-noir"
        case .finished: return "finished"
        }
    }
}

/// Réglages de la séquence. Tous les champs ont une valeur par défaut.
public struct GlobeConfig: Sendable {
    /// Dossier contenant earth_albedo_4096.jpg, earth_height_2048.png,
    /// earth_water_4096.png, earth_clouds_2048.png et globe_assets.json.
    /// nil = Bundle.main.resourceURL/globe, puis variable d'env. GLOBE_ASSETS_DIR.
    public var assetsDirectory: URL?
    /// Position de l'île sur le globe (degrés). Par défaut : Pacifique Sud.
    public var islandLatitude: Double = -15.0
    public var islandLongitude: Double = -150.0
    /// Exagération verticale du relief ETOPO (1 = vraie échelle).
    public var reliefExaggeration: Float = 20
    /// Durées (secondes) des phases enchaînées automatiquement.
    public var starsDuration: Double = 3
    public var zoomDuration: Double = 7
    public var orbitDuration: Double = 2
    public var descentDuration: Double = 9
    public var islandDuration: Double = 16
    /// Distance caméra au début (rayons terrestres) et à la fin du zoom.
    public var startDistance: Float = 40
    public var orbitDistance: Float = 3.2
    /// true = étoiles -> zoom -> orbite -> descente -> île -> fin, tout seul.
    /// false = rester sur les étoiles et attendre zoom()/beginDescent().
    public var autoPlay: Bool = true
    /// Force de la diffusion atmosphérique, exposition, bloom et rayons.
    public var atmosphereStrength: Float = 1
    public var exposure: Float = 1
    public var bloomStrength: Float = 0.6
    public var sunRaysStrength: Float = 0.9
    /// Rotation propre de la Terre et des nuages (rad/s).
    public var earthSpinSpeed: Float = 0.035
    public var cloudDriftSpeed: Float = 0.006
    public init() {}
}

public enum GlobeError: Error, CustomStringConvertible {
    case noAssetsDirectory
    case missingAsset(String)
    case badAsset(String)
    case metal(String)
    public var description: String {
        switch self {
        case .noAssetsDirectory: return "GlobeGilligan : dossier d'assets introuvable"
        case .missingAsset(let s): return "GlobeGilligan : asset manquant \(s)"
        case .badAsset(let s): return "GlobeGilligan : asset illisible \(s)"
        case .metal(let s): return "GlobeGilligan : Metal \(s)"
        }
    }
}

// MARK: - Interne

/// Doit correspondre octet pour octet à `struct GU` dans GlobeShaders.swift.
struct GlobeGPUUniforms {
    var viewProj = matrix_identity_float4x4
    var invViewProj = matrix_identity_float4x4
    var camPos = SIMD4<Float>(repeating: 0)     // xyz, temps
    var sunDir = SIMD4<Float>(repeating: 0)     // xyz, intensité
    var earth = SIMD4<Float>(repeating: 0)      // échelle relief (rayon/m), rot. Terre, rot. nuages, rayon nuages
    var height = SIMD4<Float>(repeating: 0)     // h min (m), h max (m), rayon atmosphère, force atmosphère
    var sunScreen = SIMD4<Float>(repeating: 0)  // uv soleil, visibilité, aspect
    var post = SIMD4<Float>(repeating: 0)       // fondu, fondu blanc (1) / noir (0), bloom, rayons
    var island = SIMD4<Float>(repeating: 0)     // temps île, -, taille île (m), exposition
    var wfTop = SIMD4<Float>(repeating: 0)
    var wfBottom = SIMD4<Float>(repeating: 0)
    var camRight = SIMD4<Float>(repeating: 0)
    var camUp = SIMD4<Float>(repeating: 0)
    var islandModel = matrix_identity_float4x4   // bascule + enfoncement de l'île (jalon D)
    var story = SIMD4<Float>(repeating: 0)       // enfoncement (m), séisme, éruption, ouverture de la faille
    var volcano = SIMD4<Float>(repeating: 0)     // cratère (repère île)
    var fissure = SIMD4<Float>(repeating: 0)     // point de la faille (x, z), direction du large (x, z)
}

enum GlobeMode { case globe, island }

/// État d'une image, produit par GlobeDirector et consommé par GlobeRenderer.
struct GlobeFrame {
    var mode: GlobeMode = .globe
    var phase: GlobePhase = .idle
    var eye = SIMD3<Float>(0, 0, 40)
    var target = SIMD3<Float>(0, 0, 0)
    var up = SIMD3<Float>(0, 1, 0)
    var fovY: Float = 45 * .pi / 180
    var near: Float = 0.01
    var far: Float = 100
    var earthRot: Float = 0
    var cloudRot: Float = 0
    var sunDir = SIMD3<Float>(0, 0, 1)
    var fade: Float = 0
    var fadeWhite = false
    var time: Float = 0
    var islandTime: Float = 0
    var story: StoryFrame? = nil
}

@inline(__always) func gPerspective(fovY: Float, aspect: Float, near: Float, far: Float) -> simd_float4x4 {
    let y = 1 / tan(fovY * 0.5), x = y / aspect, z = far / (near - far)
    return simd_float4x4(columns: (SIMD4(x, 0, 0, 0), SIMD4(0, y, 0, 0), SIMD4(0, 0, z, -1), SIMD4(0, 0, z * near, 0)))
}

@inline(__always) func gLookAt(eye: SIMD3<Float>, center: SIMD3<Float>, up: SIMD3<Float>) -> simd_float4x4 {
    let f = simd_normalize(center - eye)
    var s = simd_cross(f, up)
    if simd_length(s) < 1e-5 { s = simd_cross(f, SIMD3(1, 0, 0)) }
    s = simd_normalize(s)
    let u = simd_cross(s, f)
    return simd_float4x4(columns: (SIMD4(s.x, u.x, -f.x, 0), SIMD4(s.y, u.y, -f.y, 0),
                                   SIMD4(s.z, u.z, -f.z, 0), SIMD4(-simd_dot(s, eye), -simd_dot(u, eye), simd_dot(f, eye), 1)))
}

/// Point du globe : lon=0 -> +X, lat=+90 -> +Y, lon=+90°E -> -Z (même convention que le shader).
@inline(__always) func gSph(lon: Float, lat: Float) -> SIMD3<Float> {
    let c = cos(lat)
    return SIMD3(c * cos(lon), sin(lat), -c * sin(lon))
}

@inline(__always) func gSmooth(_ e0: Float, _ e1: Float, _ x: Float) -> Float {
    let t = min(max((x - e0) / (e1 - e0), 0), 1)
    return t * t * (3 - 2 * t)
}

@inline(__always) func gEase(_ x: Float) -> Float { gSmooth(0, 1, x) }

@inline(__always) func gMix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }

func gSlerp(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> {
    let d = min(max(simd_dot(a, b), -1), 1)
    let th = acos(d)
    if th < 1e-4 { return simd_normalize(a + (b - a) * t) }
    let s = sin(th)
    return simd_normalize(a * (sin((1 - t) * th) / s) + b * (sin(t * th) / s))
}
