// G3DMeshes.swift — maillages low-poly PROCÉDURAUX des gags (générés par ce code, CC0 1.0).
// Aucun modèle externe : pigeon, punk, raclette, baguette, tambours, ailes de Gilligan, plumes, sable.
// Sommet = 12 flottants : position(3) normale(3) uv(2) couleur(3) brillance(1). Repère local : y vers le haut,
// +z vers la caméra, 1 unité ≈ l'unité du sprite 2D correspondant (voir GagSprites).

import Foundation
import simd

/// Identifiant de maillage (ordre = index dans la table du renderer).
public enum G3DMeshID: Int, CaseIterable, Sendable {
    case pigeonCore, pigeonEyesOpen, pigeonEyesX, pigeonWing
    case punkHead, punkTorso, punkArm, punkHand
    case squeegee, wandStick, star
    case drum, drumStick, cymbal
    case gilliganPalm, gilliganFinger
    case feather, sandBank, sandGrain
}

struct G3DMeshBuilder {
    var v: [Float] = []
    var vertexCount: Int { v.count / 12 }

    mutating func add(_ p: SIMD3<Float>, _ n: SIMD3<Float>, _ uv: SIMD2<Float>, _ c: SIMD3<Float>, _ gloss: Float) {
        v += [p.x, p.y, p.z, n.x, n.y, n.z, uv.x, uv.y, c.x, c.y, c.z, gloss]
    }

    /// Surface paramétrique (u, v) ∈ [0,1]² → (position, normale, couleur).
    mutating func surface(_ su: Int, _ sv: Int, gloss: Float,
                          _ f: (Float, Float) -> (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)) {
        for j in 0..<sv {
            for i in 0..<su {
                let u0 = Float(i) / Float(su), u1 = Float(i + 1) / Float(su)
                let v0 = Float(j) / Float(sv), v1 = Float(j + 1) / Float(sv)
                let a = f(u0, v0), b = f(u1, v0), c = f(u0, v1), d = f(u1, v1)
                add(a.0, a.1, SIMD2(u0, v0), a.2, gloss); add(b.0, b.1, SIMD2(u1, v0), b.2, gloss); add(d.0, d.1, SIMD2(u1, v1), d.2, gloss)
                add(a.0, a.1, SIMD2(u0, v0), a.2, gloss); add(d.0, d.1, SIMD2(u1, v1), d.2, gloss); add(c.0, c.1, SIMD2(u0, v1), c.2, gloss)
            }
        }
    }

    /// Ellipsoïde ; `color` peut varier avec la normale locale (ventre plus clair, etc.).
    mutating func ellipsoid(_ c: SIMD3<Float>, _ r: SIMD3<Float>, rot: float4x4 = matrix_identity_float4x4, seg: Int = 14,
                            gloss: Float = 0.2, color: (SIMD3<Float>) -> SIMD3<Float>) {
        surface(seg, max(4, seg * 2 / 3), gloss: gloss) { u, vv in
            let th = u * 2 * .pi, ph = vv * .pi
            let n0 = SIMD3<Float>(sin(ph) * cos(th), cos(ph), sin(ph) * sin(th))
            let p4 = rot * SIMD4(n0 * r, 0)
            let n4 = rot * SIMD4(n0 / r, 0)
            return (c + SIMD3(p4.x, p4.y, p4.z), simd_normalize(SIMD3(n4.x, n4.y, n4.z)), color(n0))
        }
    }
    mutating func ellipsoid(_ c: SIMD3<Float>, _ r: SIMD3<Float>, rot: float4x4 = matrix_identity_float4x4, seg: Int = 14,
                            gloss: Float = 0.2, _ col: SIMD3<Float>) {
        ellipsoid(c, r, rot: rot, seg: seg, gloss: gloss) { _ in col }
    }

    /// Tronc de cône fermé de a à b (rayons ra, rb).
    mutating func cone(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ ra: Float, _ rb: Float, sides: Int = 10, gloss: Float = 0.2, _ col: SIMD3<Float>) {
        let axis = b - a
        let len = simd_length(axis)
        guard len > 1e-6 else { return }
        let t = axis / len
        var ref = SIMD3<Float>(0, 0, 1)
        if abs(simd_dot(ref, t)) > 0.9 { ref = SIMD3(1, 0, 0) }
        let n1 = simd_normalize(simd_cross(t, ref)), n2 = simd_cross(t, n1)
        let slope = (ra - rb) / len
        for i in 0..<sides {
            let a0 = Float(i) / Float(sides) * 2 * .pi, a1 = Float(i + 1) / Float(sides) * 2 * .pi
            let d0 = n1 * cos(a0) + n2 * sin(a0), d1 = n1 * cos(a1) + n2 * sin(a1)
            let m0 = simd_normalize(d0 + t * slope), m1 = simd_normalize(d1 + t * slope)
            let p00 = a + d0 * ra, p01 = a + d1 * ra, p10 = b + d0 * rb, p11 = b + d1 * rb
            add(p00, m0, SIMD2(0, 0), col, gloss); add(p01, m1, SIMD2(1, 0), col, gloss); add(p11, m1, SIMD2(1, 1), col, gloss)
            add(p00, m0, SIMD2(0, 0), col, gloss); add(p11, m1, SIMD2(1, 1), col, gloss); add(p10, m0, SIMD2(0, 1), col, gloss)
            if ra > 0 { add(a, -t, .zero, col, gloss); add(p01, -t, .zero, col, gloss); add(p00, -t, .zero, col, gloss) }
            if rb > 0 { add(b, t, .zero, col, gloss); add(p10, t, .zero, col, gloss); add(p11, t, .zero, col, gloss) }
        }
    }

    /// Disque plein (capuchon) de normale n.
    mutating func disc(_ c: SIMD3<Float>, _ n: SIMD3<Float>, _ r: Float, sides: Int = 18, gloss: Float = 0.2, _ col: SIMD3<Float>) {
        var ref = SIMD3<Float>(0, 0, 1)
        if abs(simd_dot(ref, n)) > 0.9 { ref = SIMD3(1, 0, 0) }
        let n1 = simd_normalize(simd_cross(n, ref)), n2 = simd_cross(n, n1)
        for i in 0..<sides {
            let a0 = Float(i) / Float(sides) * 2 * .pi, a1 = Float(i + 1) / Float(sides) * 2 * .pi
            let p0 = c + (n1 * cos(a0) + n2 * sin(a0)) * r, p1 = c + (n1 * cos(a1) + n2 * sin(a1)) * r
            add(c, n, SIMD2(0.5, 0.5), col, gloss); add(p0, n, SIMD2(0.5 + 0.5 * cos(a0), 0.5 + 0.5 * sin(a0)), col, gloss)
            add(p1, n, SIMD2(0.5 + 0.5 * cos(a1), 0.5 + 0.5 * sin(a1)), col, gloss)
        }
    }

    /// Boîte (demi-tailles h) avec rotation.
    mutating func box(_ c: SIMD3<Float>, _ h: SIMD3<Float>, rot: float4x4 = matrix_identity_float4x4, gloss: Float = 0.2, _ col: SIMD3<Float>) {
        let faces: [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)] = [
            (SIMD3(1, 0, 0), SIMD3(0, 0, -1), SIMD3(0, 1, 0)), (SIMD3(-1, 0, 0), SIMD3(0, 0, 1), SIMD3(0, 1, 0)),
            (SIMD3(0, 1, 0), SIMD3(1, 0, 0), SIMD3(0, 0, -1)), (SIMD3(0, -1, 0), SIMD3(1, 0, 0), SIMD3(0, 0, 1)),
            (SIMD3(0, 0, 1), SIMD3(1, 0, 0), SIMD3(0, 1, 0)), (SIMD3(0, 0, -1), SIMD3(-1, 0, 0), SIMD3(0, 1, 0)),
        ]
        func tr(_ p: SIMD3<Float>) -> SIMD3<Float> { let q = rot * SIMD4(p, 0); return c + SIMD3(q.x, q.y, q.z) }
        func tn(_ p: SIMD3<Float>) -> SIMD3<Float> { let q = rot * SIMD4(p, 0); return simd_normalize(SIMD3(q.x, q.y, q.z)) }
        for (n, u, w) in faces {
            let cc = n * h
            let uu = u * h, ww = w * h
            let p0 = cc - abs3(uu) * sgn(u) - abs3(ww) * sgn(w), p1 = cc + abs3(uu) * sgn(u) - abs3(ww) * sgn(w)
            let p2 = cc + abs3(uu) * sgn(u) + abs3(ww) * sgn(w), p3 = cc - abs3(uu) * sgn(u) + abs3(ww) * sgn(w)
            let nn = tn(n)
            add(tr(p0), nn, SIMD2(0, 0), col, gloss); add(tr(p1), nn, SIMD2(1, 0), col, gloss); add(tr(p2), nn, SIMD2(1, 1), col, gloss)
            add(tr(p0), nn, SIMD2(0, 0), col, gloss); add(tr(p2), nn, SIMD2(1, 1), col, gloss); add(tr(p3), nn, SIMD2(0, 1), col, gloss)
        }
    }
    private func abs3(_ v: SIMD3<Float>) -> SIMD3<Float> { simd_abs(v) }
    private func sgn(_ v: SIMD3<Float>) -> SIMD3<Float> { SIMD3(v.x < 0 ? -1 : 1, v.y < 0 ? -1 : 1, v.z < 0 ? -1 : 1) }

    /// Étoile extrudée (prisme bombé) de rayon r, épaisseur e, dans le plan XY.
    mutating func starPrism(points: Int, r: Float, inner: Float, e: Float, gloss: Float = 0.6, _ col: SIMD3<Float>) {
        var ring: [SIMD3<Float>] = []
        for i in 0..<(points * 2) {
            let a = Float(i) / Float(points * 2) * 2 * .pi + .pi / 2
            let rr = i % 2 == 0 ? r : r * inner
            ring.append(SIMD3(cos(a) * rr, sin(a) * rr, 0))
        }
        let front = SIMD3<Float>(0, 0, e), back = SIMD3<Float>(0, 0, -e)
        for i in 0..<ring.count {
            let a = ring[i], b = ring[(i + 1) % ring.count]
            for apex in [front, back] {
                let n = simd_normalize(simd_cross(b - a, apex - a)) * (apex.z > 0 ? 1 : -1)
                let nn = apex.z > 0 ? n : -n
                let fix = simd_dot(nn, apex) < 0 ? -nn : nn
                add(apex, fix, SIMD2(0.5, 0.5), col, gloss); add(a, fix, .zero, col, gloss); add(b, fix, SIMD2(1, 0), col, gloss)
            }
        }
    }
}

enum G3DMeshes {
    // Palette (reprise des couleurs des sprites 2D, GagSprites).
    static let grey = SIMD3<Float>(0.62, 0.65, 0.72), wingGrey = SIMD3<Float>(0.52, 0.55, 0.63)
    static let belly = SIMD3<Float>(0.82, 0.82, 0.87), neck = SIMD3<Float>(0.35, 0.58, 0.52), headC = SIMD3<Float>(0.50, 0.53, 0.62)
    static let orange = SIMD3<Float>(1.0, 0.6, 0.15), ink = SIMD3<Float>(0.05, 0.05, 0.06)
    static let skin = SIMD3<Float>(0.96, 0.76, 0.62), leather = SIMD3<Float>(0.12, 0.12, 0.14), silver = SIMD3<Float>(0.8, 0.82, 0.86)
    static let green = SIMD3<Float>(0.2, 1.0, 0.35), pink = SIMD3<Float>(1.0, 0.3, 0.7)
    static let gold = SIMD3<Float>(1.0, 0.82, 0.2), wood = SIMD3<Float>(0.35, 0.2, 0.08)
    static let sand = SIMD3<Float>(0.86, 0.73, 0.48)

    static func build(_ id: G3DMeshID) -> [Float] {
        var b = G3DMeshBuilder()
        switch id {
        case .pigeonCore:
            // Corps + ventre clair + cou irisé + tête + bec + pattes + queue (vu de face, y vers le haut).
            b.ellipsoid(SIMD3(0, 0, 0), SIMD3(0.75, 0.56, 0.55), gloss: 0.15) { n in
                n.z > 0.35 && n.y < 0.2 ? belly : grey
            }
            b.ellipsoid(SIMD3(0, 0.45, 0.08), SIMD3(0.42, 0.24, 0.36), gloss: 0.55, neck)
            b.ellipsoid(SIMD3(0, 0.76, 0.12), SIMD3(0.36, 0.33, 0.33), gloss: 0.2, headC)
            b.cone(SIMD3(0, 0.68, 0.40), SIMD3(0, 0.6, 0.62), 0.08, 0.0, sides: 8, gloss: 0.4, orange)
            for s: Float in [-1, 1] {
                b.cone(SIMD3(0.2 * s, -0.48, 0.1), SIMD3(0.26 * s, -0.8, 0.15), 0.035, 0.03, sides: 6, orange)
                b.cone(SIMD3(0.26 * s, -0.8, 0.15), SIMD3(0.26 * s, -0.82, 0.32), 0.03, 0.015, sides: 6, orange)
            }
            b.ellipsoid(SIMD3(0, -0.35, -0.45), SIMD3(0.42, 0.12, 0.35), rot: g3dRotX(0.5), gloss: 0.1, wingGrey)
        case .pigeonEyesOpen:
            for s: Float in [-1, 1] {
                b.ellipsoid(SIMD3(0.15 * s, 0.84, 0.36), SIMD3(0.09, 0.09, 0.06), seg: 10, gloss: 0.7, SIMD3(1, 1, 1))
                b.ellipsoid(SIMD3(0.15 * s, 0.83, 0.415), SIMD3(0.045, 0.045, 0.02), seg: 8, gloss: 0.9, ink)
            }
        case .pigeonEyesX:
            for s: Float in [-1, 1] {
                b.box(SIMD3(0.15 * s, 0.84, 0.38), SIMD3(0.085, 0.018, 0.02), rot: g3dRotZ(.pi / 4), ink)
                b.box(SIMD3(0.15 * s, 0.84, 0.38), SIMD3(0.085, 0.018, 0.02), rot: g3dRotZ(-.pi / 4), ink)
            }
        case .pigeonWing:
            // Charnière à l'origine, l'aile s'étend vers +x (miroir par échelle x = -1 pour l'aile gauche).
            b.ellipsoid(SIMD3(0.62, 0, 0), SIMD3(0.62, 0.24, 0.08), gloss: 0.15) { n in n.y < -0.5 ? SIMD3(0.42, 0.44, 0.52) : wingGrey }
            for k in 0..<3 {
                b.ellipsoid(SIMD3(1.0 + 0.1 * Float(k), -0.12 - 0.06 * Float(k), -0.01), SIMD3(0.28, 0.07, 0.03), rot: g3dRotZ(-0.3 - 0.15 * Float(k)),
                            seg: 8, gloss: 0.1, SIMD3(0.3, 0.32, 0.38))
            }
        case .punkHead:
            b.ellipsoid(.zero, SIMD3(0.55, 0.64, 0.52), gloss: 0.25, skin)
            b.ellipsoid(SIMD3(0, -0.02, 0.52), SIMD3(0.08, 0.1, 0.08), seg: 8, gloss: 0.3, SIMD3(0.92, 0.66, 0.54))
            for s: Float in [-1, 1] { b.box(SIMD3(0.23 * s, 0.06, 0.47), SIMD3(0.18, 0.09, 0.04), gloss: 1.0, ink) }
            b.box(SIMD3(0, 0.08, 0.5), SIMD3(0.06, 0.02, 0.02), gloss: 1.0, ink)
            b.box(SIMD3(0, -0.3, 0.45), SIMD3(0.24, 0.06, 0.04), SIMD3(0.35, 0.05, 0.08))
            b.box(SIMD3(0, -0.27, 0.48), SIMD3(0.18, 0.025, 0.02), gloss: 0.6, SIMD3(1, 1, 1))
            b.ellipsoid(SIMD3(0.56, -0.15, 0), SIMD3(0.05, 0.05, 0.05), seg: 8, gloss: 1.0, gold)
            // Crête : rangée de pointes coniques sur le crâne, vert fluo à bout rose.
            for k in 0..<5 {
                let z = 0.3 - Float(k) * 0.16
                let h: Float = 0.75 - abs(Float(k) - 1.5) * 0.12
                let base = SIMD3<Float>(0, 0.5 + 0.08 * (1 - abs(z)), z)
                let tip = base + SIMD3(0, h, -0.12)
                b.cone(base, tip, 0.13, 0.0, sides: 7, gloss: 0.3, green)
                b.ellipsoid(tip, SIMD3(0.05, 0.05, 0.05), seg: 6, gloss: 0.5, pink)
            }
        case .punkTorso:
            b.cone(SIMD3(0, -0.6, 0), SIMD3(0, -0.95, 0), 0.2, 0.22, gloss: 0.2, skin)
            b.ellipsoid(SIMD3(0, -1.65, -0.05), SIMD3(0.95, 0.8, 0.55), gloss: 0.7, leather)
            b.box(SIMD3(0, -1.6, 0.53), SIMD3(0.025, 0.65, 0.02), gloss: 1.0, silver)
            for k in 0..<4 {
                let x = -0.6 + Float(k) * 0.4
                b.ellipsoid(SIMD3(x, -1.0, 0.36 + 0.1 * (1 - abs(x))), SIMD3(0.05, 0.05, 0.05), seg: 6, gloss: 1.0, silver)
            }
        case .punkArm:
            // Bras de 0 → (0, 1, 0), manche de cuir.
            b.cone(.zero, SIMD3(0, 1, 0), 0.5, 0.42, sides: 10, gloss: 0.7, leather)
        case .punkHand:
            b.ellipsoid(.zero, SIMD3(1, 1, 1), seg: 10, gloss: 0.25, skin)
        case .squeegee:
            // Lame verticale (y ∈ [-0.5, 0.5]), manche vers +x. 1 unité = hauteur de lame.
            b.box(SIMD3(0, 0, 0), SIMD3(0.04, 0.5, 0.05), gloss: 0.3, SIMD3(0.08, 0.08, 0.09))
            b.box(SIMD3(-0.05, 0, 0), SIMD3(0.015, 0.48, 0.03), gloss: 0.9, SIMD3(0.05, 0.05, 0.06))
            b.box(SIMD3(0.06, 0, 0), SIMD3(0.03, 0.47, 0.04), gloss: 1.0, silver)
            b.cone(SIMD3(0.08, 0, 0), SIMD3(0.6, 0, -0.08), 0.035, 0.03, sides: 8, gloss: 0.9, SIMD3(0.75, 0.78, 0.82))
        case .wandStick:
            b.cone(.zero, SIMD3(0, 1, 0), 0.5, 0.35, sides: 8, gloss: 0.4, wood)
        case .star:
            b.starPrism(points: 5, r: 1, inner: 0.45, e: 0.3, gloss: 0.7, SIMD3(1.0, 0.88, 0.15))
        case .drum:
            // Caisse claire : fût rouge, peaux blanches, cercles argentés. Axe y, rayon 1, hauteur 0.6.
            b.cone(SIMD3(0, -0.3, 0), SIMD3(0, 0.3, 0), 1, 1, sides: 20, gloss: 0.8, SIMD3(0.75, 0.08, 0.1))
            b.disc(SIMD3(0, 0.3, 0), SIMD3(0, 1, 0), 0.98, sides: 20, gloss: 0.1, SIMD3(0.95, 0.93, 0.86))
            b.disc(SIMD3(0, -0.3, 0), SIMD3(0, -1, 0), 0.98, sides: 20, gloss: 0.1, SIMD3(0.95, 0.93, 0.86))
            for y: Float in [-0.3, 0.3] { b.cone(SIMD3(0, y - 0.04, 0), SIMD3(0, y + 0.04, 0), 1.04, 1.04, sides: 20, gloss: 1.0, silver) }
            for k in 0..<8 {
                let a = Float(k) / 8 * 2 * .pi
                b.box(SIMD3(cos(a) * 1.02, 0, sin(a) * 1.02), SIMD3(0.03, 0.26, 0.03), gloss: 1.0, silver)
            }
        case .drumStick:
            // Baguette de 0 → (0, 1, 0), olive au bout.
            b.cone(.zero, SIMD3(0, 1, 0), 0.03, 0.02, sides: 8, gloss: 0.4, SIMD3(0.85, 0.7, 0.45))
            b.ellipsoid(SIMD3(0, 1, 0), SIMD3(0.04, 0.05, 0.04), seg: 8, gloss: 0.4, SIMD3(0.85, 0.7, 0.45))
        case .cymbal:
            b.cone(SIMD3(0, 0, 0), SIMD3(0, 0.12, 0), 1, 0.12, sides: 24, gloss: 1.0, SIMD3(0.95, 0.75, 0.3))
            b.cone(SIMD3(0, 0.12, 0), SIMD3(0, 0.2, 0), 0.12, 0.0, sides: 12, gloss: 1.0, SIMD3(0.95, 0.75, 0.3))
        case .gilliganPalm:
            b.ellipsoid(SIMD3(0, 0.4, 0), SIMD3(1.0, 0.7, 0.4), gloss: 0.5, SIMD3(0.06, 0.06, 0.07))
        case .gilliganFinger:
            // Plume-doigt de 0 → (0, -1, 0) (vers le bas), bout blanc.
            b.ellipsoid(SIMD3(0, -0.5, 0), SIMD3(0.16, 0.5, 0.1), seg: 10, gloss: 0.5, SIMD3(0.06, 0.06, 0.07))
            b.ellipsoid(SIMD3(0, -0.95, 0.01), SIMD3(0.12, 0.1, 0.08), seg: 8, gloss: 0.3, SIMD3(0.96, 0.95, 0.9))
        case .feather:
            // Plume : rachis + deux vexilles, bande de 8 segments le long de x ∈ [-1, 1.15] (fléchie dans le shader).
            let n = 8
            for i in 0..<n {
                let x0 = -1 + 2.15 * Float(i) / Float(n), x1 = -1 + 2.15 * Float(i + 1) / Float(n)
                func w(_ x: Float) -> Float { let k = (x + 1) / 2.15; return 0.32 * sin(.pi * min(1, k * 1.05)) + 0.02 }
                for s: Float in [-1, 1] {
                    let a = SIMD3<Float>(x0, 0, 0.0), b2 = SIMD3<Float>(x1, 0, 0.0)
                    let c = SIMD3<Float>(x0, s * w(x0), -0.04 * abs(w(x0))), d = SIMD3<Float>(x1, s * w(x1), -0.04 * abs(w(x1)))
                    let nn = SIMD3<Float>(0, 0, 1)
                    let col = SIMD3<Float>(0.9, 0.9, 0.94)
                    b.add(a, nn, SIMD2((x0 + 1) / 2.15, 0.5), col, 0.15); b.add(b2, nn, SIMD2((x1 + 1) / 2.15, 0.5), col, 0.15); b.add(d, nn, SIMD2((x1 + 1) / 2.15, 0.5 + 0.5 * s), col, 0.15)
                    b.add(a, nn, SIMD2((x0 + 1) / 2.15, 0.5), col, 0.15); b.add(d, nn, SIMD2((x1 + 1) / 2.15, 0.5 + 0.5 * s), col, 0.15); b.add(c, nn, SIMD2((x0 + 1) / 2.15, 0.5 + 0.5 * s), col, 0.15)
                }
            }
            b.box(SIMD3(0.075, 0, 0.01), SIMD3(1.08, 0.025, 0.012), gloss: 0.3, SIMD3(0.55, 0.55, 0.6))
        case .sandBank:
            // Talus bosselé (demi-dôme aplati) posé sur la vitre : base dans le plan z = 0, bombé vers -z (dehors).
            b.surface(28, 10, gloss: 0.05) { u, vv in
                let th = u * .pi, ph = vv * .pi * 0.5
                let bump = 1 + 0.04 * sin(th * 5 + 0.7) * sin(ph * 3) + 0.015 * sin(th * 23 + ph * 9)
                let n0 = SIMD3<Float>(cos(th) * cos(ph), sin(th) * cos(ph), -sin(ph))
                let p = SIMD3<Float>(n0.x * bump, n0.y * bump, n0.z * 0.35 * bump)
                let shade = 0.92 + 0.05 * sin(th * 9 + 1.3) * sin(ph * 7) + 0.03 * sin(th * 21) * sin(ph * 17)
                return (p, simd_normalize(SIMD3(n0.x, n0.y, n0.z / 0.35)), sand * shade)
            }
        case .sandGrain:
            b.box(.zero, SIMD3(0.5, 0.45, 0.5), rot: g3dRotate(SIMD3(1, 1, 0), 0.6), gloss: 0.1, sand)
        }
        return b.v
    }
}
