// FeuTypes.swift — Tetris Gilligan 3D, décor de feuilles tropicales (prototype, non intégré).
// Réglages publics, caméra et uniformes. Préfixe « Feu »/« feu » partout.
import Foundation
import simd

/// Réglages du décor de feuilles. Tout a une valeur par défaut.
public struct FeuConfig: Sendable {
    /// Interrupteur général. Désactivable sans recompiler : variable d'environnement TG_FEUILLES=0.
    public var enabled: Bool = true
    /// Nombre de feuilles simulées (toutes sur GPU). 500 ≈ ambiance, 2000 ≈ tempête de feuilles.
    public var count: Int = 500
    /// Part des feuilles qui flottent devant la caméra (le reste tombe des cocotiers).
    public var ambientShare: Float = 0.25
    /// Vent moyen (m/s, repère monde) et force des rafales (0…1).
    public var wind = SIMD3<Float>(3.2, 0, 1.0)
    public var gust: Float = 0.7
    /// Échelle des feuilles (1 = taille réelle ; >1 = lisibles à la distance de la caméra du jeu).
    public var scale: Float = 1.35
    /// Durée de vie d'une feuille (s), min et max.
    public var lifeMin: Float = 9
    public var lifeMax: Float = 16
    /// Zone des feuilles ambiantes : distance à la caméra (m) et hauteur du sol (m).
    public var ambientNear: Float = 10
    public var ambientFar: Float = 42
    public var ambientGround: Float = 0
    /// Brouillard (même ordre de grandeur que la brume de l'île) et opacité globale (fondus de scène).
    public var fogDensity: Float = 0.0015
    public var opacity: Float = 1
    /// Couleurs (linéaires) du ciel et du soleil, pour se fondre dans l'éclairage de l'île.
    public var skyColor = SIMD3<Float>(0.62, 0.74, 0.90)
    public var sunColor = SIMD3<Float>(1.0, 0.95, 0.85)
    public init() {
        if let v = ProcessInfo.processInfo.environment["TG_FEUILLES"], v == "0" || v.lowercased() == "non" { enabled = false }
    }
}

/// Caméra courante (repère monde de l'île).
public struct FeuCamera: Sendable {
    public var viewProj: simd_float4x4
    public var eye: SIMD3<Float>
    public var right: SIMD3<Float>
    public var up: SIMD3<Float>
    public var forward: SIMD3<Float>
    public var fovY: Float
    public var aspect: Float
    public init(eye: SIMD3<Float>, target: SIMD3<Float>, up: SIMD3<Float> = SIMD3(0, 1, 0), fovY: Float, aspect: Float, near: Float = 0.1, far: Float = 3000) {
        self.eye = eye; self.fovY = fovY; self.aspect = aspect
        let f = simd_normalize(target - eye)
        var s = simd_cross(f, up); if simd_length(s) < 1e-5 { s = simd_cross(f, SIMD3(1, 0, 0)) }
        s = simd_normalize(s); let u = simd_cross(s, f)
        forward = f; right = s; self.up = u
        let view = simd_float4x4(columns: (SIMD4(s.x, u.x, -f.x, 0), SIMD4(s.y, u.y, -f.y, 0),
                                           SIMD4(s.z, u.z, -f.z, 0), SIMD4(-simd_dot(s, eye), -simd_dot(u, eye), simd_dot(f, eye), 1)))
        let y = 1 / tan(fovY * 0.5), x = y / aspect, z = far / (near - far)
        let proj = simd_float4x4(columns: (SIMD4(x, 0, 0, 0), SIMD4(0, y, 0, 0), SIMD4(0, 0, z, -1), SIMD4(0, 0, z * near, 0)))
        viewProj = proj * view
    }
    /// Point du monde sur le rayon du pixel (px, py) d'une image w×h, à la distance d.
    public func feuPoint(px: Float, py: Float, w: Float, h: Float, distance d: Float) -> SIMD3<Float> {
        let nx = px / w * 2 - 1, ny = 1 - py / h * 2
        let th = tan(fovY * 0.5)
        let dir = simd_normalize(forward + right * (nx * th * aspect) + up * (ny * th))
        return eye + dir * d
    }
}

/// Copie octet pour octet de `struct FeuU` (FeuShaders.swift).
struct FeuUniforms {
    var viewProj = matrix_identity_float4x4
    var camPos = SIMD4<Float>(repeating: 0)
    var camRight = SIMD4<Float>(repeating: 0)
    var camUp = SIMD4<Float>(repeating: 0)
    var camFwd = SIMD4<Float>(repeating: 0)
    var sunDir = SIMD4<Float>(repeating: 0)
    var wind = SIMD4<Float>(repeating: 0)
    var params = SIMD4<Float>(repeating: 0)
    var params2 = SIMD4<Float>(repeating: 0)
    var ambient = SIMD4<Float>(repeating: 0)
    var skyCol = SIMD4<Float>(repeating: 0)
    var sunCol = SIMD4<Float>(repeating: 0)
}

/// Taille d'une feuille dans le tampon GPU (6 × float4 = 96 octets, `struct FeuP`).
let feuParticleStride = 96
/// Sommets par feuille : grille 4 × 8 cases, 2 triangles par case.
let feuVerticesPerLeaf = 4 * 8 * 6
