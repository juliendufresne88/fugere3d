// LensOverlay.swift — tout ce qui se passe SUR la lentille de la caméra (espace écran) :
// pigeon écrasé, craques, saleté, nettoyage à la raclette, réparation magique, punk éjecté,
// ailes de Gilligan agrippées, sable, flash du bonk, fondu au noir.
// Fonction pure du temps : build(t:width:height:) → triangles en pixels (convention UIVertex).

import Foundation
import simd

/// Une craque : polyligne qui part du point d'impact.
struct GagCrackRay: Sendable {
    var points: [SIMD2<Float>]
    var length: Float {
        var l: Float = 0
        for i in 1..<points.count { l += simd_length(points[i] - points[i - 1]) }
        return l
    }

    /// Point situé à la distance d (le long de la polyligne).
    func point(at d: Float) -> SIMD2<Float> {
        var rest = d
        for i in 1..<points.count {
            let seg = simd_length(points[i] - points[i - 1])
            if rest <= seg { return gagMix(points[i - 1], points[i], seg > 0 ? rest / seg : 0) }
            rest -= seg
        }
        return points[points.count - 1]
    }
}

enum LensOverlay {
    /// Point d'impact du pigeon (fraction de largeur, fraction de hauteur).
    static let impactFraction = SIMD2<Float>(0.52, 0.42)

    static func impactPoint(aspect: Float) -> SIMD2<Float> { SIMD2(impactFraction.x * aspect, impactFraction.y) }

    // MARK: Requêtes (aussi utilisées par les tests)

    /// 0 = lentille intacte, 1 = craques complètes. Pousse au bonk, rétrécit pendant la réparation.
    static func crackAmount(at t: Float) -> Float {
        let S = GagSchedule.self
        let grow = GagEasing.easeOut.apply(gagRange(t, S.pigeonImpact, S.pigeonImpact + 0.18))
        let repair = GagEasing.easeInOut.apply(gagRange(t, S.wandStart, S.repairDone))
        return grow * (1 - repair)
    }

    /// Opacité du noir final.
    static func blackAlpha(at t: Float) -> Float {
        GagEasing.easeIn.apply(gagRange(t, GagSchedule.span(.fadeToBlack)!.start, GagSchedule.totalDuration))
    }

    static func crackRays(aspect: Float) -> [GagCrackRay] {
        let c = impactPoint(aspect: aspect)
        var rays: [GagCrackRay] = []
        let n = 9
        for i in 0..<n {
            var a = Float(i) / Float(n) * 2 * .pi + (gagHash(41, i) - 0.5) * 0.4
            let total: Float = 0.18 + 0.24 * gagHash(43, i)
            var p = c
            var pts = [p]
            for s in 0..<4 {
                a += (gagHash(47, i * 10 + s) - 0.5) * 0.7
                p += SIMD2(cos(a), sin(a)) * (total / 4)
                pts.append(p)
                if s == 1, i % 2 == 1 {
                    // Branche secondaire.
                    var b = p
                    var ba = a + (gagHash(53, i) > 0.5 ? 0.6 : -0.6)
                    var bpts = [b]
                    for k in 0..<2 {
                        ba += (gagHash(59, i * 3 + k) - 0.5) * 0.5
                        b += SIMD2(cos(ba), sin(ba)) * (total / 5)
                        bpts.append(b)
                    }
                    rays.append(GagCrackRay(points: bpts))
                }
            }
            rays.insert(GagCrackRay(points: pts), at: 0)
        }
        return rays
    }

    private struct Smudge { var c: SIMD2<Float>; var r: SIMD2<Float>; var alpha: Float }

    private static func smudges(aspect: Float, t: Float) -> [Smudge] {
        let S = GagSchedule.self
        let I = impactPoint(aspect: aspect)
        let appear = gagRange(t, S.pigeonImpact, S.pigeonImpact + 0.1)
        var list: [Smudge] = []
        for i in 0..<11 {
            let off = SIMD2(gagHash(61, i) - 0.5, gagHash(67, i) - 0.5) * SIMD2(0.32, 0.26)
            let r = 0.03 + 0.05 * gagHash(71, i)
            list.append(Smudge(c: I + off, r: SIMD2(r, r * 0.7), alpha: 0.32 * appear))
        }
        // Trace de glissade du pigeon.
        let slide = gagRange(t, S.pigeonSlideStart, S.pigeonFallStart)
        if slide > 0 {
            let len = 0.2 * GagEasing.easeIn.apply(slide)
            list.append(Smudge(c: I + SIMD2(0, len * 0.5), r: SIMD2(0.07, max(0.01, len * 0.5 + 0.04)), alpha: 0.22))
        }
        return list
    }

    /// Position x (lentille) de la raclette pendant le coup k, et sens (+1 gauche→droite).
    static func wiperX(stroke k: Int, t: Float, aspect: Float) -> (x: Float, dir: Float) {
        let (s, e) = GagSchedule.washStroke(k)
        let dir: Float = (k % 2 == 0) ? 1 : -1
        let p = GagEasing.easeInOut.apply(gagRange(t, s, e))
        let x = dir > 0 ? gagMix(-0.05, aspect + 0.05, p) : gagMix(aspect + 0.05, -0.05, p)
        return (x, dir)
    }

    /// Facteur de saleté restante d'une tache (0 = nettoyée).
    private static func remaining(_ sm: Smudge, t: Float, aspect: Float) -> Float {
        let n = GagSchedule.washStrokes
        let band = min(n - 1, max(0, Int(sm.c.y * Float(n))))
        let (s, _) = GagSchedule.washStroke(band)
        if t < s { return 1 }
        let (wx, dir) = wiperX(stroke: band, t: t, aspect: aspect)
        let passed = dir > 0 ? (wx - sm.c.x) : (sm.c.x - wx)
        return 1 - gagClamp01(passed / 0.06 + 0.5)
    }

    /// Saleté moyenne restante (0…~0.3). Utilisé par les tests : > 0 après le bonk, ≈ 0 après le lavage.
    static func dirtAmount(at t: Float, aspect: Float = 16.0 / 10.0) -> Float {
        let list = smudges(aspect: aspect, t: t)
        guard !list.isEmpty else { return 0 }
        var sum: Float = 0
        for sm in list { sum += sm.alpha * remaining(sm, t: t, aspect: aspect) }
        return sum / Float(list.count)
    }

    // MARK: États des personnages 2D

    struct PigeonState { var center: SIMD2<Float>; var size: Float; var squash: SIMD2<Float>; var rot: Float; var flap: Float; var dazed: Bool }

    static func pigeonState(at t: Float, aspect: Float) -> PigeonState? {
        let S = GagSchedule.self
        let I = impactPoint(aspect: aspect)
        let size: Float = 0.17
        if t < 0 || t >= S.pigeonGone { return nil }
        if t < S.pigeonImpact {
            let k = t / S.pigeonImpact
            let start = SIMD2<Float>(0.85 * aspect, 0.2)
            return PigeonState(center: gagMix(start, I, GagEasing.easeIn.apply(k)), size: gagMix(0.025, size, k * k),
                               squash: SIMD2(1, 1), rot: 0.3 * (1 - k), flap: sin(t * 30), dazed: false)
        }
        if t < S.pigeonSlideStart {
            let tau = t - S.pigeonImpact
            let wob = exp(-6 * tau) * sin(tau * 40) * 0.12
            return PigeonState(center: I, size: size, squash: SIMD2(1.3 + wob, 0.78 - wob), rot: 0, flap: -0.6, dazed: true)
        }
        if t < S.pigeonFallStart {
            let k = gagRange(t, S.pigeonSlideStart, S.pigeonFallStart)
            return PigeonState(center: I + SIMD2(0, 0.2 * GagEasing.easeIn.apply(k)), size: size,
                               squash: SIMD2(1.25, 0.84), rot: 0.05 * sin(t * 9), flap: -0.6, dazed: true)
        }
        let k = gagRange(t, S.pigeonFallStart, S.pigeonGone)
        return PigeonState(center: I + SIMD2(0.05 * k, 0.2 + 1.2 * k * k), size: size * (1 - 0.4 * k),
                           squash: gagMix(SIMD2<Float>(1.25, 0.84), SIMD2<Float>(1, 1), k), rot: 3 * k, flap: sin(t * 20) * 0.5, dazed: true)
    }

    struct PunkState { var head: SIMD2<Float>; var size: Float; var rot: Float; var visible: Bool }

    static func punkState(at t: Float, aspect: Float) -> PunkState {
        let S = GagSchedule.self
        let size: Float = 0.13
        let rest = SIMD2<Float>(0.82 * aspect, 0.66)
        if t < S.punkEnter { return PunkState(head: rest, size: size, rot: 0, visible: false) }
        if t < S.washStart {
            let k = GagEasing.easeOutBack.apply(gagRange(t, S.punkEnter, S.washStart))
            return PunkState(head: gagMix(SIMD2(0.84 * aspect, 1.35), rest, k), size: size, rot: 0, visible: true)
        }
        if t < S.ejectStart {
            return PunkState(head: rest + SIMD2(0.03 * sin(t * 6), 0.01 * sin(t * 12)), size: size, rot: 0.06 * sin(t * 6), visible: true)
        }
        let tau = t - S.ejectStart
        let p = rest + SIMD2(-1.6, -1.9) * tau + SIMD2(0, 0.5 * tau * tau)
        return PunkState(head: p, size: size * (1 + 1.5 * tau), rot: -9 * tau, visible: tau < 0.75)
    }

    // MARK: Rendu

    static func build(t: Float, width: Float, height: Float) -> [GagUIVertex] {
        var cv = GagCanvas(width: width, height: height)
        let S = GagSchedule.self
        let a = cv.aspect
        let L = cv.lens
        let I = impactPoint(aspect: a)

        // 1. Saleté (sous les craques) + traînée d'eau savonneuse derrière la raclette.
        if t >= S.pigeonImpact, t < S.washEnd + 0.7 {
            for sm in smudges(aspect: a, t: t) {
                let alpha = sm.alpha * remaining(sm, t: t, aspect: a)
                cv.ellipse(L, sm.c, sm.r, SIMD4(0.48, 0.45, 0.40, alpha))
            }
            for k in 0..<S.washStrokes {
                let (s, e) = S.washStroke(k)
                guard t >= s, t < e + 0.6 else { continue }
                let (wx, dir) = wiperX(stroke: k, t: t, aspect: a)
                let y0 = Float(k) / Float(S.washStrokes), y1 = Float(k + 1) / Float(S.washStrokes)
                let fade = 0.16 * (1 - gagRange(t, e, e + 0.6))
                let x0 = dir > 0 ? Float(0) : wx, x1 = dir > 0 ? wx : a
                if x1 > x0 { cv.box(L, SIMD2((x0 + x1) / 2, (y0 + y1) / 2), SIMD2((x1 - x0) / 2, (y1 - y0) / 2), SIMD4(0.7, 0.85, 1.0, fade)) }
            }
        }

        // 2. Craques (croissance au bonk, rétraction depuis les pointes pendant la réparation).
        let crack = crackAmount(at: t)
        var tips: [SIMD2<Float>] = []
        if crack > 0.001 {
            let rays = crackRays(aspect: a)
            for ray in rays {
                let len = ray.length * crack
                var prev = ray.points[0]
                var walked: Float = 0
                for i in 1..<ray.points.count {
                    let seg = simd_length(ray.points[i] - ray.points[i - 1])
                    if walked >= len { break }
                    let end = walked + seg <= len ? ray.points[i] : ray.point(at: len)
                    cv.segment(L, prev, end, 0.007, SIMD4(0.1, 0.12, 0.15, 0.35))
                    cv.segment(L, prev, end, 0.0035, SIMD4(0.92, 0.96, 1.0, 0.9))
                    prev = end
                    walked += seg
                }
                tips.append(ray.point(at: len))
            }
            // Toile d'araignée autour de l'impact.
            let mains = Array(rays.prefix(9))
            for r: Float in [0.05, 0.11] {
                for i in 0..<mains.count {
                    let A = mains[i], B = mains[(i + 1) % mains.count]
                    guard A.length * crack > r, B.length * crack > r else { continue }
                    cv.segment(L, A.point(at: r), B.point(at: r), 0.003, SIMD4(0.92, 0.96, 1.0, 0.75))
                }
            }
        }

        // 3. Reflet « ding » qui balaie la lentille réparée.
        let glint = gagRange(t, S.repairDone, S.repairDone + 0.6)
        if glint > 0, glint < 1 {
            let x = gagMix(-0.3, a + 0.3, glint)
            cv.poly(L, [SIMD2(x - 0.05, 0), SIMD2(x + 0.05, 0), SIMD2(x - 0.15, 1), SIMD2(x - 0.25, 1)], SIMD4(1, 1, 1, 0.3 * sin(.pi * glint)))
        }

        // 4. Pigeon, plumes, étoiles.
        if let ps = pigeonState(at: t, aspect: a) {
            let x = cv.sprite(at: ps.center, size: ps.size, squash: ps.squash, rot: ps.rot)
            GagSprites.pigeon(&cv, x, flap: ps.flap, dazed: ps.dazed)
            if ps.dazed, t < S.pigeonFallStart {
                let headP = x.apply(SIMD2(0, -0.8)) / height
                GagParticles.draw(GagParticles.dizzyStars(t: t, t0: S.pigeonImpact + 0.1, t1: S.pigeonFallStart, center: headP, radius: 0.09), on: &cv)
            }
        }
        GagParticles.draw(GagParticles.featherBurst(t: t, t0: S.pigeonImpact, origin: I, count: 14, seed: 101), on: &cv)
        GagParticles.draw(GagParticles.featherBurst(t: t, t0: S.pigeonFallStart, origin: I + SIMD2(0, 0.2), count: 5, seed: 202, life: 2.0), on: &cv)

        // 5. Punk + outils + étincelles + traits de vitesse.
        let pk = punkState(at: t, aspect: a)
        if pk.visible {
            let x = cv.sprite(at: pk.head, size: pk.size, rot: pk.rot)
            let shoulder = x.apply(SIMD2(0.75, 1.05)) / height
            var hand: SIMD2<Float>?
            if t >= S.washStart, t < S.washEnd {
                let k = min(S.washStrokes - 1, Int((t - S.washStart) / ((S.washEnd - S.washStart) / Float(S.washStrokes))))
                let (wx, _) = wiperX(stroke: k, t: t, aspect: a)
                let blade = SIMD2(min(max(wx, 0.05), a - 0.05), (Float(k) + 0.5) / Float(S.washStrokes))
                GagSprites.squeegee(&cv, blade: blade, h: 0.3)
                hand = blade + SIMD2(0.04, 0)
                cv.segment(L, blade + SIMD2(0.02, 0), blade + SIMD2(0.06, 0), 0.012, SIMD4(0.75, 0.78, 0.82, 1))
            } else if t >= S.wandStart, t < S.ejectStart {
                let tip = I + SIMD2(0.04 * cos(t * 7), 0.04 * sin(t * 7))
                let h = tip + SIMD2(0.12, 0.14)
                GagSprites.wand(&cv, hand: h, tip: tip, t: t)
                hand = h
                GagParticles.draw(GagParticles.sparkles(t: t, t0: S.wandStart, t1: S.repairDone + 0.2, points: tips + [tip], count: 26, seed: 303), on: &cv)
            }
            if let hd = hand {
                cv.segment(L, shoulder, hd, 0.035, SIMD4(0.12, 0.12, 0.14, 1))
                cv.ellipse(L, hd, SIMD2(0.022, 0.022), SIMD4(0.96, 0.76, 0.62, 1), segments: 10)
            }
            GagSprites.punk(&cv, x, grin: t >= S.wandStart ? 1.3 : 1)
        }
        let whoosh = gagRange(t, S.ejectStart, S.ejectStart + 0.6)
        if whoosh > 0, whoosh < 1 {
            let dir = simd_normalize(SIMD2<Float>(-1.6, -1.4))
            for i in 0..<7 {
                let off = SIMD2(-dir.y, dir.x) * (Float(i) - 3) * 0.035
                let start = pk.head + off - dir * (0.15 + 0.05 * Float(i % 3))
                cv.segment(L, start, start - dir * 0.35, 0.006, SIMD4(1, 1, 1, 0.7 * (1 - whoosh)))
            }
        }

        // 6. Ailes de Gilligan agrippées à la lentille.
        if t >= S.drumCrash + 0.05, t < S.release + 0.25 {
            let enter = GagEasing.easeOutBack.apply(gagRange(t, S.drumCrash + 0.05, S.grabMoment + 0.05))
            let pulled = gagRange(t, S.grabMoment, S.release)
            let leave = GagEasing.easeIn.apply(gagRange(t, S.release, S.release + 0.25))
            let y = -0.35 + 0.43 * enter + 0.2 * pulled - 0.8 * leave
            let jit = 0.01 * sin(t * 37)
            GagSprites.gilliganWing(&cv, at: SIMD2(0.36 * a + jit, y), size: 0.15, grip: enter)
            GagSprites.gilliganWing(&cv, at: SIMD2(0.64 * a - jit, y + 0.02), size: 0.15, grip: enter)
        }

        // 7. Sable : talus en bas à gauche (caméra couchée) + grains projetés.
        if t >= S.sandImpact {
            let g = GagEasing.easeOut.apply(gagRange(t, S.sandImpact, S.sandImpact + 0.15))
            cv.poly(L, [SIMD2(0, 1), SIMD2(0, 1 - 0.5 * g), SIMD2(0.25 * a * g, 1 - 0.42 * g), SIMD2(0.55 * a * g, 1)], SIMD4(0.86, 0.73, 0.48, 0.95))
            for i in 0..<30 {
                let p = SIMD2(gagHash(401, i) * a, gagHash(409, i))
                cv.box(L, p, SIMD2(0.004, 0.004), SIMD4(0.8, 0.68, 0.44, 0.8 * g))
            }
        }
        GagParticles.draw(GagParticles.sandBurst(t: t, t0: S.sandImpact, origin: SIMD2(0.25 * a, 0.8), count: 40, seed: 505), on: &cv)

        // 8. Flash du bonk.
        if t >= S.pigeonImpact, t < S.pigeonImpact + 0.15 {
            cv.fullScreen(SIMD4(1, 1, 1, 0.35 * (1 - gagRange(t, S.pigeonImpact, S.pigeonImpact + 0.15))))
        }

        // 9. Fondu au noir (reste noir après la fin, jusqu'à ce que la grille prenne le relais).
        let black = blackAlpha(at: t)
        if black > 0 { cv.fullScreen(SIMD4(0, 0, 0, black)) }

        return cv.vertices
    }
}
