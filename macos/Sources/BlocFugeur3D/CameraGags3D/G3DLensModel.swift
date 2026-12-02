// G3DLensModel.swift — modèle analytique des gags (fonctions pures du temps), porté À L'IDENTIQUE de
// LensOverlay.swift / GagParticles.swift du module 2D (mêmes formules, mêmes graines de hachage).
// C'est ce qui garantit le même minutage et les mêmes trajectoires à l'écran ; G3DScene.swift en fait
// ensuite de vrais objets 3D. Les noms de requêtes publiques sont ceux du 2D (crackAmount, dirtAmount…).

import Foundation
import simd

public struct G3DCrackRay: Sendable {
    public var points: [SIMD2<Float>]
    public var length: Float {
        var l: Float = 0
        for i in 1..<points.count { l += simd_length(points[i] - points[i - 1]) }
        return l
    }
    public func point(at d: Float) -> SIMD2<Float> {
        var rest = d
        for i in 1..<points.count {
            let seg = simd_length(points[i] - points[i - 1])
            if rest <= seg { return g3dMix(points[i - 1], points[i], seg > 0 ? rest / seg : 0) }
            rest -= seg
        }
        return points[points.count - 1]
    }
}

/// État 2D d'un personnage (mêmes champs que LensOverlay.PigeonState / PunkState).
public struct G3DPigeonState: Sendable, Equatable {
    public var center: SIMD2<Float>; public var size: Float; public var squash: SIMD2<Float>
    public var rot: Float; public var flap: Float; public var dazed: Bool
}
public struct G3DPunkState: Sendable, Equatable {
    public var head: SIMD2<Float>; public var size: Float; public var rot: Float; public var visible: Bool
}

/// Particule analytique (positions en coordonnées lentille, comme GagParticle).
public struct G3DParticle: Sendable, Equatable {
    public var pos: SIMD2<Float>; public var size: Float; public var rot: Float; public var color: SIMD4<Float>
}

struct G3DSmudge: Sendable { var c: SIMD2<Float>; var r: SIMD2<Float>; var alpha: Float }

/// Même nom de requêtes que `LensOverlay` (2D) : voir le tableau de correspondance du README.
public enum LensOverlay3D {
    public static let impactFraction = SIMD2<Float>(0.52, 0.42)
    public static func impactPoint(aspect: Float) -> SIMD2<Float> { SIMD2(impactFraction.x * aspect, impactFraction.y) }

    public static func crackAmount(at t: Float) -> Float {
        let S = G3DSchedule.self
        let grow = G3DEasing.easeOut.apply(g3dRange(t, S.pigeonImpact, S.pigeonImpact + 0.18))
        let repair = G3DEasing.easeInOut.apply(g3dRange(t, S.wandStart, S.repairDone))
        return grow * (1 - repair)
    }

    public static func blackAlpha(at t: Float) -> Float {
        G3DEasing.easeIn.apply(g3dRange(t, G3DSchedule.fadeStart, G3DSchedule.totalDuration))
    }

    public static func crackRays(aspect: Float) -> [G3DCrackRay] {
        let c = impactPoint(aspect: aspect)
        var rays: [G3DCrackRay] = []
        let n = 9
        for i in 0..<n {
            var a = Float(i) / Float(n) * 2 * .pi + (g3dHash(41, i) - 0.5) * 0.4
            let total: Float = 0.18 + 0.24 * g3dHash(43, i)
            var p = c
            var pts = [p]
            for s in 0..<4 {
                a += (g3dHash(47, i * 10 + s) - 0.5) * 0.7
                p += SIMD2(cos(a), sin(a)) * (total / 4)
                pts.append(p)
                if s == 1, i % 2 == 1 {
                    var b = p
                    var ba = a + (g3dHash(53, i) > 0.5 ? 0.6 : -0.6)
                    var bpts = [b]
                    for k in 0..<2 {
                        ba += (g3dHash(59, i * 3 + k) - 0.5) * 0.5
                        b += SIMD2(cos(ba), sin(ba)) * (total / 5)
                        bpts.append(b)
                    }
                    rays.append(G3DCrackRay(points: bpts))
                }
            }
            rays.insert(G3DCrackRay(points: pts), at: 0)
        }
        return rays
    }

    static func smudges(aspect: Float, t: Float) -> [G3DSmudge] {
        let S = G3DSchedule.self
        let I = impactPoint(aspect: aspect)
        let appear = g3dRange(t, S.pigeonImpact, S.pigeonImpact + 0.1)
        var list: [G3DSmudge] = []
        for i in 0..<11 {
            let off = SIMD2(g3dHash(61, i) - 0.5, g3dHash(67, i) - 0.5) * SIMD2(0.32, 0.26)
            let r = 0.03 + 0.05 * g3dHash(71, i)
            list.append(G3DSmudge(c: I + off, r: SIMD2(r, r * 0.7), alpha: 0.32 * appear))
        }
        let slide = g3dRange(t, S.pigeonSlideStart, S.pigeonFallStart)
        if slide > 0 {
            let len = 0.2 * G3DEasing.easeIn.apply(slide)
            list.append(G3DSmudge(c: I + SIMD2(0, len * 0.5), r: SIMD2(0.07, max(0.01, len * 0.5 + 0.04)), alpha: 0.22))
        }
        return list
    }

    public static func wiperX(stroke k: Int, t: Float, aspect: Float) -> (x: Float, dir: Float) {
        let (s, e) = G3DSchedule.washStroke(k)
        let dir: Float = (k % 2 == 0) ? 1 : -1
        let p = G3DEasing.easeInOut.apply(g3dRange(t, s, e))
        let x = dir > 0 ? g3dMix(-0.05, aspect + 0.05, p) : g3dMix(aspect + 0.05, -0.05, p)
        return (x, dir)
    }

    static func remaining(_ sm: G3DSmudge, t: Float, aspect: Float) -> Float {
        let n = G3DSchedule.washStrokes
        let band = min(n - 1, max(0, Int(sm.c.y * Float(n))))
        let (s, _) = G3DSchedule.washStroke(band)
        if t < s { return 1 }
        let (wx, dir) = wiperX(stroke: band, t: t, aspect: aspect)
        let passed = dir > 0 ? (wx - sm.c.x) : (sm.c.x - wx)
        return 1 - g3dClamp01(passed / 0.06 + 0.5)
    }

    public static func dirtAmount(at t: Float, aspect: Float = 16.0 / 10.0) -> Float {
        let list = smudges(aspect: aspect, t: t)
        guard !list.isEmpty else { return 0 }
        var sum: Float = 0
        for sm in list { sum += sm.alpha * remaining(sm, t: t, aspect: aspect) }
        return sum / Float(list.count)
    }

    public static func pigeonState(at t: Float, aspect: Float) -> G3DPigeonState? {
        let S = G3DSchedule.self
        let I = impactPoint(aspect: aspect)
        let size: Float = 0.17
        if t < 0 || t >= S.pigeonGone { return nil }
        if t < S.pigeonImpact {
            let k = t / S.pigeonImpact
            let start = SIMD2<Float>(0.85 * aspect, 0.2)
            return G3DPigeonState(center: g3dMix(start, I, G3DEasing.easeIn.apply(k)), size: g3dMix(0.025, size, k * k),
                                  squash: SIMD2(1, 1), rot: 0.3 * (1 - k), flap: sin(t * 30), dazed: false)
        }
        if t < S.pigeonSlideStart {
            let tau = t - S.pigeonImpact
            let wob = exp(-6 * tau) * sin(tau * 40) * 0.12
            return G3DPigeonState(center: I, size: size, squash: SIMD2(1.3 + wob, 0.78 - wob), rot: 0, flap: -0.6, dazed: true)
        }
        if t < S.pigeonFallStart {
            let k = g3dRange(t, S.pigeonSlideStart, S.pigeonFallStart)
            return G3DPigeonState(center: I + SIMD2(0, 0.2 * G3DEasing.easeIn.apply(k)), size: size,
                                  squash: SIMD2(1.25, 0.84), rot: 0.05 * sin(t * 9), flap: -0.6, dazed: true)
        }
        let k = g3dRange(t, S.pigeonFallStart, S.pigeonGone)
        return G3DPigeonState(center: I + SIMD2(0.05 * k, 0.2 + 1.2 * k * k), size: size * (1 - 0.4 * k),
                              squash: g3dMix(SIMD2<Float>(1.25, 0.84), SIMD2<Float>(1, 1), k), rot: 3 * k, flap: sin(t * 20) * 0.5, dazed: true)
    }

    public static func punkState(at t: Float, aspect: Float) -> G3DPunkState {
        let S = G3DSchedule.self
        let size: Float = 0.13
        let rest = SIMD2<Float>(0.82 * aspect, 0.66)
        if t < S.punkEnter { return G3DPunkState(head: rest, size: size, rot: 0, visible: false) }
        if t < S.washStart {
            let k = G3DEasing.easeOutBack.apply(g3dRange(t, S.punkEnter, S.washStart))
            return G3DPunkState(head: g3dMix(SIMD2(0.84 * aspect, 1.35), rest, k), size: size, rot: 0, visible: true)
        }
        if t < S.ejectStart {
            return G3DPunkState(head: rest + SIMD2(0.03 * sin(t * 6), 0.01 * sin(t * 12)), size: size, rot: 0.06 * sin(t * 6), visible: true)
        }
        let tau = t - S.ejectStart
        let p = rest + SIMD2(-1.6, -1.9) * tau + SIMD2(0, 0.5 * tau * tau)
        return G3DPunkState(head: p, size: size * (1 + 1.5 * tau), rot: -9 * tau, visible: tau < 0.75)
    }

    // MARK: Particules (GagParticles, mêmes formules)

    public static func featherBurst(t: Float, t0: Float, origin: SIMD2<Float>, count: Int, seed: Int, life: Float = 3.0) -> [G3DParticle] {
        let tau = t - t0
        guard tau >= 0, tau <= life else { return [] }
        var out: [G3DParticle] = []
        let alpha = 1 - g3dRange(tau, life - 0.8, life)
        for i in 0..<count {
            let a = g3dHash(seed, i) * 2 * .pi
            let sp = 0.15 + 0.35 * g3dHash(seed + 1, i)
            let vel = SIMD2(cos(a), sin(a) - 0.35) * sp
            let travel = (1 - exp(-2.5 * tau)) / 2.5
            var p = origin + vel * travel
            p.y += 0.06 * tau * tau
            p.x += 0.03 * sin(3 * tau + Float(i))
            let grey = 0.82 + 0.15 * g3dHash(seed + 2, i)
            out.append(G3DParticle(pos: p, size: 0.03 + 0.015 * g3dHash(seed + 3, i),
                                   rot: a + 0.8 * sin(2 * tau + Float(i)), color: SIMD4(grey, grey, grey + 0.04, alpha)))
        }
        return out
    }

    public static func dizzyStars(t: Float, t0: Float, t1: Float, center: SIMD2<Float>, radius: Float, count: Int = 4) -> [G3DParticle] {
        guard t >= t0, t <= t1 else { return [] }
        let appear = g3dRange(t, t0, t0 + 0.2) * (1 - g3dRange(t, t1 - 0.15, t1))
        var out: [G3DParticle] = []
        for i in 0..<count {
            let a = (t - t0) * 5 + Float(i) * 2 * .pi / Float(count)
            let depth = 0.75 + 0.25 * sin(a)
            let p = center + SIMD2(cos(a) * radius, sin(a) * radius * 0.35)
            // rot porte l'angle orbital (utilisé en 3D pour placer l'étoile sur un vrai cercle).
            out.append(G3DParticle(pos: p, size: 0.024 * depth * appear, rot: a, color: SIMD4(1.0, 0.88, 0.15, appear)))
        }
        return out
    }

    public static func sparkles(t: Float, t0: Float, t1: Float, points: [SIMD2<Float>], count: Int, seed: Int) -> [G3DParticle] {
        guard t >= t0, t <= t1, !points.isEmpty else { return [] }
        let env = g3dRange(t, t0, t0 + 0.15) * (1 - g3dRange(t, t1 - 0.2, t1))
        var out: [G3DParticle] = []
        let period: Float = 0.4
        for k in 0..<count {
            let cyc = (t - t0) / period + g3dHash(seed, k)
            let n = Int(floor(cyc))
            let ph = g3dFract(cyc)
            let idx = min(points.count - 1, Int(g3dHash(seed + 7, k &* 131 &+ n) * Float(points.count)))
            let jitter = SIMD2(g3dHash(seed + 3, k &+ n &* 17) - 0.5, g3dHash(seed + 5, k &+ n &* 29) - 0.5) * 0.05
            let p = points[idx] + jitter + SIMD2(0, -0.04 * ph)
            let white = (k % 3 == 0)
            out.append(G3DParticle(pos: p, size: 0.026 * sin(.pi * ph) * env, rot: ph * 3,
                                   color: white ? SIMD4(1, 1, 1, env) : SIMD4(1.0, 0.85, 0.25, env)))
        }
        return out
    }

    public static func sandBurst(t: Float, t0: Float, origin: SIMD2<Float>, count: Int, seed: Int, life: Float = 1.2) -> [G3DParticle] {
        let tau = t - t0
        guard tau >= 0, tau <= life else { return [] }
        var out: [G3DParticle] = []
        let alpha = 1 - g3dRange(tau, life - 0.3, life)
        for i in 0..<count {
            let a = -Float.pi * (0.1 + 0.8 * g3dHash(seed, i))
            let sp = 0.6 + 0.9 * g3dHash(seed + 1, i)
            var p = origin + SIMD2(cos(a), sin(a)) * sp * tau
            p.y += 1.8 * tau * tau
            out.append(G3DParticle(pos: p, size: 0.006 + 0.008 * g3dHash(seed + 2, i), rot: 0, color: SIMD4(0.86, 0.73, 0.48, alpha)))
        }
        return out
    }
}
