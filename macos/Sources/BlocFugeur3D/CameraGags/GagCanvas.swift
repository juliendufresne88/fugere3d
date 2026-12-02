// GagCanvas.swift — dessin 2D en triangles pour la couche « lentille ».
// Sortie : sommets en PIXELS, origine en haut à gauche, liste de triangles —
// exactement la convention de UIVertex / uiVS dans Renderer.swift (uv = (-1,-1) → couleur pleine).

import Foundation
import simd

/// Sommet 2D (pixels, haut-gauche) + couleur RGBA non prémultipliée.
struct GagUIVertex: Sendable {
    var xy: SIMD2<Float>
    var rgba: SIMD4<Float>
}

/// Transformation 2D : origine en pixels, échelle (pixels par unité locale, x/y séparés pour l'écrasement), rotation.
struct GagXform: Sendable {
    var origin: SIMD2<Float>
    var scale: SIMD2<Float>
    var rot: Float = 0

    func apply(_ p: SIMD2<Float>) -> SIMD2<Float> {
        let s = p * scale
        let c = cos(rot), sn = sin(rot)
        return origin + SIMD2(s.x * c - s.y * sn, s.x * sn + s.y * c)
    }
}

struct GagCanvas {
    let width: Float
    let height: Float
    var vertices: [GagUIVertex] = []

    init(width: Float, height: Float) {
        self.width = max(1, width)
        self.height = max(1, height)
        vertices.reserveCapacity(4096)
    }

    /// Rapport largeur/hauteur. Les coordonnées « lentille » vont de x ∈ [0, aspect], y ∈ [0, 1].
    var aspect: Float { width / height }

    /// Repère « lentille » : 1 unité = hauteur de l'écran, cercles ronds quel que soit le format.
    var lens: GagXform { GagXform(origin: .zero, scale: SIMD2(height, height), rot: 0) }

    /// Sous-repère local placé en coordonnées lentille.
    func sprite(at p: SIMD2<Float>, size: Float, squash: SIMD2<Float> = SIMD2(1, 1), rot: Float = 0) -> GagXform {
        GagXform(origin: p * height, scale: squash * size * height, rot: rot)
    }

    mutating func triPx(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>, _ col: SIMD4<Float>) {
        guard col.w > 0.002 else { return }
        vertices.append(GagUIVertex(xy: a, rgba: col))
        vertices.append(GagUIVertex(xy: b, rgba: col))
        vertices.append(GagUIVertex(xy: c, rgba: col))
    }

    /// Polygone convexe (éventail).
    mutating func poly(_ x: GagXform, _ pts: [SIMD2<Float>], _ col: SIMD4<Float>) {
        guard pts.count >= 3 else { return }
        let p0 = x.apply(pts[0])
        var prev = x.apply(pts[1])
        for i in 2..<pts.count {
            let cur = x.apply(pts[i])
            triPx(p0, prev, cur, col)
            prev = cur
        }
    }

    mutating func box(_ x: GagXform, _ c: SIMD2<Float>, _ half: SIMD2<Float>, _ col: SIMD4<Float>) {
        poly(x, [c + SIMD2(-half.x, -half.y), c + SIMD2(half.x, -half.y), c + SIMD2(half.x, half.y), c + SIMD2(-half.x, half.y)], col)
    }

    mutating func ellipse(_ x: GagXform, _ c: SIMD2<Float>, _ r: SIMD2<Float>, _ col: SIMD4<Float>, rot: Float = 0, segments: Int = 18) {
        var pts: [SIMD2<Float>] = []
        pts.reserveCapacity(segments)
        let cr = cos(rot), sr = sin(rot)
        for i in 0..<segments {
            let a = Float(i) / Float(segments) * 2 * .pi
            let l = SIMD2(cos(a) * r.x, sin(a) * r.y)
            pts.append(c + SIMD2(l.x * cr - l.y * sr, l.x * sr + l.y * cr))
        }
        poly(x, pts, col)
    }

    /// Segment épais (rectangle orienté) ; épaisseur en unités locales.
    mutating func segment(_ x: GagXform, _ a: SIMD2<Float>, _ b: SIMD2<Float>, _ thick: Float, _ col: SIMD4<Float>) {
        let d = b - a
        let len = simd_length(d)
        guard len > 1e-6 else { return }
        let n = SIMD2(-d.y, d.x) / len * (thick * 0.5)
        poly(x, [a + n, b + n, b - n, a - n], col)
    }

    mutating func star(_ x: GagXform, _ c: SIMD2<Float>, _ r: Float, _ col: SIMD4<Float>, rot: Float = 0, points: Int = 5, inner: Float = 0.45) {
        var pts: [SIMD2<Float>] = []
        for i in 0..<(points * 2) {
            let a = rot + Float(i) / Float(points * 2) * 2 * .pi - .pi / 2
            let rr = (i % 2 == 0) ? r : r * inner
            pts.append(c + SIMD2(cos(a), sin(a)) * rr)
        }
        // Étoile non convexe : éventail depuis le centre.
        let pc = x.apply(c)
        for i in 0..<pts.count {
            triPx(pc, x.apply(pts[i]), x.apply(pts[(i + 1) % pts.count]), col)
        }
    }

    mutating func fullScreen(_ col: SIMD4<Float>) {
        triPx(SIMD2(0, 0), SIMD2(width, 0), SIMD2(width, height), col)
        triPx(SIMD2(0, 0), SIMD2(width, height), SIMD2(0, height), col)
    }
}

// MARK: - Personnages 2D (placeholders cartoon dessinés en code)

enum GagSprites {
    /// Pigeon vu de face. Unité ≈ demi-largeur du corps. `flap` ∈ [-1, 1], `dazed` = yeux en croix.
    static func pigeon(_ cv: inout GagCanvas, _ x: GagXform, flap: Float, dazed: Bool, alpha: Float = 1) {
        let grey = SIMD4<Float>(0.62, 0.65, 0.72, alpha)
        let wing = SIMD4<Float>(0.52, 0.55, 0.63, alpha)
        let belly = SIMD4<Float>(0.82, 0.82, 0.87, alpha)
        let neck = SIMD4<Float>(0.35, 0.58, 0.52, alpha)
        let head = SIMD4<Float>(0.50, 0.53, 0.62, alpha)
        let orange = SIMD4<Float>(1.0, 0.6, 0.15, alpha)
        let ink = SIMD4<Float>(0.05, 0.05, 0.06, alpha)
        for side: Float in [-1, 1] {
            cv.ellipse(x, SIMD2(0.75 * side, -0.1 - 0.25 * flap), SIMD2(0.62, 0.24), wing, rot: side * (0.45 + 0.5 * flap))
        }
        cv.ellipse(x, SIMD2(0, 0), SIMD2(0.75, 0.56), grey)
        cv.ellipse(x, SIMD2(0, 0.16), SIMD2(0.45, 0.32), belly)
        cv.ellipse(x, SIMD2(0, -0.45), SIMD2(0.42, 0.22), neck)
        cv.ellipse(x, SIMD2(0, -0.76), SIMD2(0.36, 0.33), head)
        cv.poly(x, [SIMD2(-0.08, -0.7), SIMD2(0.08, -0.7), SIMD2(0, -0.5)], orange)
        for side: Float in [-1, 1] {
            let e = SIMD2<Float>(0.15 * side, -0.84)
            if dazed {
                cv.segment(x, e + SIMD2(-0.06, -0.06), e + SIMD2(0.06, 0.06), 0.035, ink)
                cv.segment(x, e + SIMD2(-0.06, 0.06), e + SIMD2(0.06, -0.06), 0.035, ink)
            } else {
                cv.ellipse(x, e, SIMD2(0.09, 0.09), SIMD4(1, 1, 1, alpha), segments: 12)
                cv.ellipse(x, e + SIMD2(0, 0.01), SIMD2(0.045, 0.045), ink, segments: 10)
            }
            cv.segment(x, SIMD2(0.2 * side, 0.52), SIMD2(0.26 * side, 0.78), 0.06, orange)
        }
    }

    /// Punk à crête : tête/épaules vues de face. Unité ≈ demi-hauteur de la tête. Renvoie la position (locale) de l'épaule droite.
    @discardableResult
    static func punk(_ cv: inout GagCanvas, _ x: GagXform, grin: Float = 1, alpha: Float = 1) -> SIMD2<Float> {
        let skin = SIMD4<Float>(0.96, 0.76, 0.62, alpha)
        let leather = SIMD4<Float>(0.12, 0.12, 0.14, alpha)
        let silver = SIMD4<Float>(0.8, 0.82, 0.86, alpha)
        let green = SIMD4<Float>(0.2, 1.0, 0.35, alpha)
        let pink = SIMD4<Float>(1.0, 0.3, 0.7, alpha)
        let ink = SIMD4<Float>(0.03, 0.03, 0.04, alpha)
        cv.box(x, SIMD2(0, 1.6), SIMD2(0.9, 0.78), leather)                // blouson
        cv.segment(x, SIMD2(0, 0.9), SIMD2(0, 2.3), 0.05, silver)           // fermeture éclair
        for i in 0..<4 { cv.ellipse(x, SIMD2(-0.6 + Float(i) * 0.4, 1.0), SIMD2(0.05, 0.05), silver, segments: 8) }
        cv.box(x, SIMD2(0, 0.78), SIMD2(0.2, 0.16), skin)                  // cou
        // Crête : trois pointes empilées, vert fluo à bouts roses.
        cv.poly(x, [SIMD2(-0.15, -0.45), SIMD2(0.15, -0.45), SIMD2(0.0, -1.35)], green)
        cv.poly(x, [SIMD2(-0.13, -0.4), SIMD2(0.1, -0.5), SIMD2(-0.32, -1.15)], green)
        cv.poly(x, [SIMD2(-0.1, -0.5), SIMD2(0.13, -0.4), SIMD2(0.34, -1.12)], green)
        cv.star(x, SIMD2(0, -1.3), 0.08, pink, points: 4)
        cv.ellipse(x, SIMD2(0, 0), SIMD2(0.55, 0.64), skin)                 // tête
        cv.box(x, SIMD2(-0.23, -0.06), SIMD2(0.18, 0.09), ink)             // lunettes noires
        cv.box(x, SIMD2(0.23, -0.06), SIMD2(0.18, 0.09), ink)
        cv.segment(x, SIMD2(-0.05, -0.08), SIMD2(0.05, -0.08), 0.04, ink)
        cv.box(x, SIMD2(0, 0.3), SIMD2(0.24 * grin, 0.06), SIMD4(0.35, 0.05, 0.08, alpha)) // sourire
        cv.box(x, SIMD2(0, 0.27), SIMD2(0.18 * grin, 0.025), SIMD4(1, 1, 1, alpha))
        cv.ellipse(x, SIMD2(0.56, 0.15), SIMD2(0.05, 0.05), SIMD4(1.0, 0.82, 0.2, alpha), segments: 8) // boucle d'oreille
        return SIMD2(0.75, 1.05)
    }

    /// Raclette (squeegee) verticale en coordonnées lentille : lame centrée en `blade`, de hauteur `h`.
    static func squeegee(_ cv: inout GagCanvas, blade: SIMD2<Float>, h: Float, alpha: Float = 1) {
        let L = cv.lens
        cv.box(L, blade, SIMD2(0.012, h * 0.5), SIMD4(0.08, 0.08, 0.09, alpha))
        cv.box(L, blade + SIMD2(0.018, 0), SIMD2(0.01, h * 0.48), SIMD4(0.75, 0.78, 0.82, alpha))
    }

    /// Baguette magique : bâton de `hand` à `tip`, étoile tournante au bout.
    static func wand(_ cv: inout GagCanvas, hand: SIMD2<Float>, tip: SIMD2<Float>, t: Float, alpha: Float = 1) {
        let L = cv.lens
        cv.segment(L, hand, tip, 0.012, SIMD4(0.35, 0.2, 0.08, alpha))
        cv.ellipse(L, tip, SIMD2(0.05, 0.05), SIMD4(1.0, 0.95, 0.5, 0.25 * alpha))
        cv.star(L, tip, 0.03, SIMD4(1.0, 0.9, 0.2, alpha), rot: t * 4)
    }

    /// Bout d'aile de Gilligan (toucan) qui agrippe la lentille par le haut.
    static func gilliganWing(_ cv: inout GagCanvas, at p: SIMD2<Float>, size: Float, grip: Float, alpha: Float = 1) {
        let x = cv.sprite(at: p, size: size)
        let black = SIMD4<Float>(0.06, 0.06, 0.07, alpha)
        let white = SIMD4<Float>(0.96, 0.95, 0.9, alpha)
        cv.ellipse(x, SIMD2(0, -0.4), SIMD2(1.0, 0.7), black)
        for i in 0..<4 {
            let fx = -0.6 + Float(i) * 0.4
            let len = 0.55 + 0.25 * grip
            cv.ellipse(x, SIMD2(fx, 0.15 + len * 0.5), SIMD2(0.16, len * 0.5), black, rot: (Float(i) - 1.5) * 0.12 * (1 - grip))
            cv.ellipse(x, SIMD2(fx, 0.15 + len * 0.95), SIMD2(0.12, 0.1), white)
        }
    }
}
