// GagCGRenderer.swift — rendu CoreGraphics de la cinématique (décor 3D projeté + couche lentille).
// Pensé pour GilliganView (GilliganMode.swift), qui dessine en CoreGraphics dans une vue
// isFlipped = true : le contexte reçu doit donc avoir l'origine EN HAUT À GAUCHE.
// Le décor est rendu en silhouettes (enveloppe convexe des 8 coins de chaque boîte, tri par
// profondeur, ombrage plat) : style « cartoon à aplats », sans Metal.

import CoreGraphics
import Foundation
import simd

enum GagCGRenderer {
    /// Dessine l'image de l'instant t dans `rect` (coordonnées y vers le bas).
    static func draw(_ ctx: CGContext, in rect: CGRect, t: Float, timeline: CameraGagTimeline = CameraGagTimeline.gilliganIntro()) {
        let w = Float(rect.width), h = Float(rect.height)
        guard w > 1, h > 1 else { return }
        let ox = Float(rect.minX), oy = Float(rect.minY)
        ctx.saveGState()
        ctx.clip(to: rect)

        func fill(_ pts: [SIMD2<Float>], _ c: SIMD4<Float>) {
            guard pts.count >= 3, c.w > 0.002 else { return }
            ctx.setFillColor(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: CGFloat(min(1, c.w)))
            ctx.beginPath()
            ctx.move(to: CGPoint(x: CGFloat(ox + pts[0].x), y: CGFloat(oy + pts[0].y)))
            for p in pts.dropFirst() { ctx.addLine(to: CGPoint(x: CGFloat(ox + p.x), y: CGFloat(oy + p.y))) }
            ctx.closePath()
            ctx.fillPath()
        }

        let pose = timeline.pose(at: t)
        let vp = pose.viewProjection(aspect: w / h)
        let view = pose.viewMatrix()

        // Ciel, puis mer sous l'horizon (on tient compte du roulis en projetant deux points de l'horizon).
        fill([SIMD2(0, 0), SIMD2(w, 0), SIMD2(w, h), SIMD2(0, h)], SIMD4(0.55, 0.78, 0.95, 1))
        var fwd = pose.forward
        fwd.y = 0
        if simd_length(fwd) > 1e-3 {
            fwd = simd_normalize(fwd)
            let side = SIMD3<Float>(-fwd.z, 0, fwd.x)
            func horizon(_ s: Float) -> SIMD2<Float>? {
                let wp = SIMD3(pose.eye.x, -0.4, pose.eye.z) + fwd * 1000 + side * s
                let c = vp * SIMD4(wp, 1)
                guard c.w > 0 else { return nil }
                return SIMD2((c.x / c.w + 1) * 0.5 * w, (1 - c.y / c.w) * 0.5 * h)
            }
            // Point de mer proche : il indique de quel côté de l'horizon peindre la mer (marche avec n'importe quel roulis).
            let refW = SIMD3(pose.eye.x, -0.4, pose.eye.z) + fwd * 30
            let refC = vp * SIMD4(refW, 1)
            if let a = horizon(-300), let b = horizon(300), refC.w > 0, simd_length(b - a) > 1e-3 {
                let ref = SIMD2((refC.x / refC.w + 1) * 0.5 * w, (1 - refC.y / refC.w) * 0.5 * h)
                let d = simd_normalize(b - a)
                var n = SIMD2(-d.y, d.x)
                if simd_dot(ref - a, n) < 0 { n = -n }
                let big: Float = 8 * max(w, h)
                fill([a - d * big, b + d * big, b + d * big + n * big, a - d * big + n * big], SIMD4(0.05, 0.32, 0.55, 1))
            }
        }

        // Boîtes du décor, de la plus lointaine à la plus proche.
        var polys: [(Float, [SIMD2<Float>], SIMD4<Float>)] = []
        let near: Float = 0.05
        func toScreen(_ c: SIMD4<Float>) -> SIMD2<Float> { SIMD2((c.x / c.w + 1) * 0.5 * w, (1 - c.y / c.w) * 0.5 * h) }
        for p in GagWorld.primitives(at: t) where p.sx < 100 {
            let R = rotation(p.rx, p.ry, p.rz)
            var clips: [SIMD4<Float>] = []
            clips.reserveCapacity(8)
            var behind = 0
            var depth: Float = 0
            for cx: Float in [-0.5, 0.5] {
                for cy: Float in [-0.5, 0.5] {
                    for cz: Float in [-0.5, 0.5] {
                        let wpos = p.position + R * SIMD3(cx * p.sx, cy * p.sy, cz * p.sz)
                        let clip = vp * SIMD4(wpos, 1)
                        if clip.w < near { behind += 1 }
                        clips.append(clip)
                        depth += (view * SIMD4(wpos, 1)).z
                    }
                }
            }
            if behind == 8 { continue }
            // Ombrage plat : boîte plus claire quand sa face supérieure regarde le ciel.
            let upness = abs((R * SIMD3<Float>(0, 1, 0)).y)
            let shade: Float = 0.72 + 0.28 * upness
            let col = SIMD4(simd_min(p.rgb * shade + SIMD3(repeating: p.emis * 0.12), SIMD3(repeating: 1)), 1)
            if behind == 0 {
                polys.append((depth / 8, convexHull(clips.map(toScreen)), col))
            } else {
                // Boîte qui traverse le plan proche (sol sous une caméra couchée, etc.) :
                // on découpe chaque face contre w = near (Sutherland-Hodgman) puis on remplit.
                var pts: [SIMD2<Float>] = []
                for f in boxFaces {
                    let poly = f.map { clips[$0] }
                    var outP: [SIMD4<Float>] = []
                    for i in 0..<poly.count {
                        let a = poly[i], b = poly[(i + 1) % poly.count]
                        let ina = a.w >= near, inb = b.w >= near
                        if ina { outP.append(a) }
                        if ina != inb {
                            let k = (near - a.w) / (b.w - a.w)
                            outP.append(a + (b - a) * k)
                        }
                    }
                    pts += outP.map(toScreen)
                }
                if pts.count >= 3 { polys.append((depth / 8, convexHull(pts), col)) }
            }
        }
        polys.sort { $0.0 < $1.0 }
        for (_, pts, c) in polys { fill(pts, c) }

        // Couche lentille (déjà en pixels, haut-gauche).
        let lv = LensOverlay.build(t: t, width: w, height: h)
        var k = 0
        while k + 2 < lv.count {
            fill([lv[k].xy, lv[k + 1].xy, lv[k + 2].xy], lv[k].rgba)
            k += 3
        }
        ctx.restoreGState()
    }

    /// Variante pratique : dessine l'état courant d'un contrôleur.
    @MainActor
    static func draw(_ ctx: CGContext, in rect: CGRect, controller: GilliganIntroController) {
        draw(ctx, in: rect, t: controller.elapsed, timeline: controller.timeline)
    }

    /// Faces d'une boîte (indices des coins dans l'ordre x, y, z de la triple boucle).
    static let boxFaces: [[Int]] = [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]

    /// Rotation Euler (X puis Y puis Z) — convention approximative de trs() pour l'aperçu CPU.
    static func rotation(_ rx: Float, _ ry: Float, _ rz: Float) -> float3x3 {
        let X = float3x3(rows: [SIMD3(1, 0, 0), SIMD3(0, cos(rx), -sin(rx)), SIMD3(0, sin(rx), cos(rx))])
        let Y = float3x3(rows: [SIMD3(cos(ry), 0, sin(ry)), SIMD3(0, 1, 0), SIMD3(-sin(ry), 0, cos(ry))])
        let Z = float3x3(rows: [SIMD3(cos(rz), -sin(rz), 0), SIMD3(sin(rz), cos(rz), 0), SIMD3(0, 0, 1)])
        return Z * Y * X
    }

    static func convexHull(_ input: [SIMD2<Float>]) -> [SIMD2<Float>] {
        let p = input.sorted { $0.x != $1.x ? $0.x < $1.x : $0.y < $1.y }
        guard p.count > 2 else { return p }
        func cross(_ o: SIMD2<Float>, _ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float { (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x) }
        var lower: [SIMD2<Float>] = []
        for q in p {
            while lower.count >= 2, cross(lower[lower.count - 2], lower[lower.count - 1], q) <= 0 { lower.removeLast() }
            lower.append(q)
        }
        var upper: [SIMD2<Float>] = []
        for q in p.reversed() {
            while upper.count >= 2, cross(upper[upper.count - 2], upper[upper.count - 1], q) <= 0 { upper.removeLast() }
            upper.append(q)
        }
        return Array(lower.dropLast() + upper.dropLast())
    }
}
