// PersoMath.swift — Tetris Gilligan · contrib/personnages
// Maths autonomes (sans simd ni Apple) : compile aussi sous Linux.
// Convention : matrices colonne-major (comme simd float4x4 et bf_mat4_* du cœur C),
// repère main droite, Y vers le haut, personnages tournés vers +Z, pieds à y = 0.

import Foundation

public typealias PVec3 = SIMD3<Float>
public typealias PVec4 = SIMD4<Float>

@inlinable public func pClamp01(_ x: Float) -> Float { min(max(x, 0), 1) }
@inlinable public func pLerp(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
@inlinable public func pLerp(_ a: PVec3, _ b: PVec3, _ t: Float) -> PVec3 { a + (b - a) * t }
@inlinable public func pLerp(_ a: PVec4, _ b: PVec4, _ t: Float) -> PVec4 { a + (b - a) * t }
@inlinable public func pLength(_ v: PVec3) -> Float { (v * v).sum().squareRoot() }
@inlinable public func pNormalize(_ v: PVec3) -> PVec3 { let l = pLength(v); return l > 1e-12 ? v / l : PVec3(0, 1, 0) }
@inlinable public func pCross(_ a: PVec3, _ b: PVec3) -> PVec3 {
    PVec3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}
@inlinable public func pDot(_ a: PVec3, _ b: PVec3) -> Float { (a * b).sum() }

/// Couleur RVB(A) linéaire 0…1.
@inlinable public func rgb(_ r: Float, _ g: Float, _ b: Float, _ a: Float = 1) -> PVec4 { PVec4(r, g, b, a) }

/// Matrice 4×4 colonne-major. `c3` porte la translation.
public struct PMat4: Sendable, Equatable {
    public var c0: PVec4, c1: PVec4, c2: PVec4, c3: PVec4
    public init(_ c0: PVec4, _ c1: PVec4, _ c2: PVec4, _ c3: PVec4) { self.c0 = c0; self.c1 = c1; self.c2 = c2; self.c3 = c3 }

    public static let identity = PMat4(PVec4(1, 0, 0, 0), PVec4(0, 1, 0, 0), PVec4(0, 0, 1, 0), PVec4(0, 0, 0, 1))

    public static func translation(_ t: PVec3) -> PMat4 {
        PMat4(PVec4(1, 0, 0, 0), PVec4(0, 1, 0, 0), PVec4(0, 0, 1, 0), PVec4(t.x, t.y, t.z, 1))
    }
    public static func scale(_ s: PVec3) -> PMat4 {
        PMat4(PVec4(s.x, 0, 0, 0), PVec4(0, s.y, 0, 0), PVec4(0, 0, s.z, 0), PVec4(0, 0, 0, 1))
    }
    public static func rotationX(_ a: Float) -> PMat4 {
        let c = cos(a), s = sin(a)
        return PMat4(PVec4(1, 0, 0, 0), PVec4(0, c, s, 0), PVec4(0, -s, c, 0), PVec4(0, 0, 0, 1))
    }
    public static func rotationY(_ a: Float) -> PMat4 {
        let c = cos(a), s = sin(a)
        return PMat4(PVec4(c, 0, -s, 0), PVec4(0, 1, 0, 0), PVec4(s, 0, c, 0), PVec4(0, 0, 0, 1))
    }
    public static func rotationZ(_ a: Float) -> PMat4 {
        let c = cos(a), s = sin(a)
        return PMat4(PVec4(c, s, 0, 0), PVec4(-s, c, 0, 0), PVec4(0, 0, 1, 0), PVec4(0, 0, 0, 1))
    }
    /// Euler en radians, appliqué X puis Y puis Z.
    public static func rotationEuler(_ r: PVec3) -> PMat4 { rotationZ(r.z) * rotationY(r.y) * rotationX(r.x) }
    /// Translation · Rotation · Échelle.
    public static func trs(_ t: PVec3, _ r: PVec3, _ s: PVec3) -> PMat4 { translation(t) * rotationEuler(r) * scale(s) }

    /// Base orthonormée dont l'axe Y pointe vers `dir` (sert aux capsules « entre deux points »).
    public static func basisY(_ dir: PVec3) -> PMat4 {
        let y = pNormalize(dir)
        let ref: PVec3 = abs(y.y) < 0.95 ? PVec3(0, 1, 0) : PVec3(1, 0, 0)
        let x = pNormalize(pCross(y, ref))
        let z = pCross(x, y)
        return PMat4(PVec4(x.x, x.y, x.z, 0), PVec4(y.x, y.y, y.z, 0), PVec4(z.x, z.y, z.z, 0), PVec4(0, 0, 0, 1))
    }

    public func mul(_ v: PVec4) -> PVec4 { c0 * v.x + c1 * v.y + c2 * v.z + c3 * v.w }
    public func transformPoint(_ p: PVec3) -> PVec3 { let r = mul(PVec4(p.x, p.y, p.z, 1)); return PVec3(r.x, r.y, r.z) }
    public func transformDirection(_ d: PVec3) -> PVec3 { let r = mul(PVec4(d.x, d.y, d.z, 0)); return PVec3(r.x, r.y, r.z) }

    public static func * (a: PMat4, b: PMat4) -> PMat4 { PMat4(a.mul(b.c0), a.mul(b.c1), a.mul(b.c2), a.mul(b.c3)) }

    /// 16 flottants colonne-major, directement utilisables avec bf_mat4_* ou float4x4(columns:).
    public var floats: [Float] { [c0.x, c0.y, c0.z, c0.w, c1.x, c1.y, c1.z, c1.w, c2.x, c2.y, c2.z, c2.w, c3.x, c3.y, c3.z, c3.w] }

    /// Transposée de l'inverse du bloc 3×3 (normales sous échelle non uniforme). Renvoie 3 colonnes.
    public var normalMatrix3: (PVec3, PVec3, PVec3) {
        let a = PVec3(c0.x, c0.y, c0.z), b = PVec3(c1.x, c1.y, c1.z), c = PVec3(c2.x, c2.y, c2.z)
        let bc = pCross(b, c), ca = pCross(c, a), ab = pCross(a, b)
        let det = pDot(a, bc)
        let inv: Float = abs(det) > 1e-20 ? 1 / det : 0
        // inverse = [bc ca ab]^T / det ; sa transposée a pour colonnes bc, ca, ab.
        return (bc * inv, ca * inv, ab * inv)
    }
}

/// Courbes d'easing pour la transformation et les animations.
public enum PersoEase: Sendable, CaseIterable {
    case linear, smoothstep, smootherstep, inOutCubic, inOutSine, outBack

    public func apply(_ x0: Float) -> Float {
        let x = pClamp01(x0)
        switch self {
        case .linear: return x
        case .smoothstep: return x * x * (3 - 2 * x)
        case .smootherstep: return x * x * x * (x * (x * 6 - 15) + 10)
        case .inOutCubic: return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2
        case .inOutSine: return -(cos(Float.pi * x) - 1) / 2
        case .outBack:
            let c1: Float = 1.70158, c3 = c1 + 1
            return 1 + c3 * pow(x - 1, 3) + c1 * pow(x - 1, 2)
        }
    }
}

/// Bruit déterministe 0…1 (pas d'état global : sûr en Swift 6).
@inlinable public func pHash(_ i: Int) -> Float {
    var h = UInt32(truncatingIfNeeded: i &* 0x9E3779B1)
    h ^= h >> 15; h = h &* 0x85EB_CA77; h ^= h >> 13; h = h &* 0xC2B2_AE3D; h ^= h >> 16
    return Float(h & 0xFFFF) / 65535
}

/// Clignement : renvoie l'ouverture de paupière 0…1.
@inlinable public func pBlink(_ t: Float, seed: Int) -> Float {
    let period: Float = 2.8 + pHash(seed) * 2.2
    let ph = (t + pHash(seed + 7) * period).truncatingRemainder(dividingBy: period) / period
    return ph < 0.035 ? 0.12 : 1
}
