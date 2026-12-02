// GagParticles.swift — particules cartoon SANS ÉTAT (fonctions analytiques du temps) :
// plumes, étoiles de vertige, étincelles magiques, grains de sable.
// Sans état = seek/skip/rejouer donnent exactement la même image ; aucun tick nécessaire.
// Coordonnées « lentille » : x ∈ [0, aspect], y ∈ [0, 1] (haut-gauche), tailles en hauteurs d'écran.

import Foundation
import simd

enum GagParticleKind: Sendable { case feather, star, sparkle, sand }

struct GagParticle: Sendable {
    var kind: GagParticleKind
    var pos: SIMD2<Float>
    var size: Float
    var rot: Float
    var color: SIMD4<Float>
}

enum GagParticles {
    /// Gerbe de plumes au moment t0 (bonk), qui flottent et retombent en se dandinant.
    static func featherBurst(t: Float, t0: Float, origin: SIMD2<Float>, count: Int, seed: Int, life: Float = 3.0) -> [GagParticle] {
        let tau = t - t0
        guard tau >= 0, tau <= life else { return [] }
        var out: [GagParticle] = []
        out.reserveCapacity(count)
        let alpha = 1 - gagRange(tau, life - 0.8, life)
        for i in 0..<count {
            let a = gagHash(seed, i) * 2 * .pi
            let sp = 0.15 + 0.35 * gagHash(seed + 1, i)
            let vel = SIMD2(cos(a), sin(a) - 0.35) * sp
            let travel = (1 - exp(-2.5 * tau)) / 2.5
            var p = origin + vel * travel
            p.y += 0.06 * tau * tau
            p.x += 0.03 * sin(3 * tau + Float(i))
            let grey = 0.82 + 0.15 * gagHash(seed + 2, i)
            out.append(GagParticle(kind: .feather, pos: p, size: 0.03 + 0.015 * gagHash(seed + 3, i),
                                   rot: a + 0.8 * sin(2 * tau + Float(i)), color: SIMD4(grey, grey, grey + 0.04, alpha)))
        }
        return out
    }

    /// Étoiles qui tournent autour de la tête (pigeon sonné).
    static func dizzyStars(t: Float, t0: Float, t1: Float, center: SIMD2<Float>, radius: Float, count: Int = 4) -> [GagParticle] {
        guard t >= t0, t <= t1 else { return [] }
        let appear = gagRange(t, t0, t0 + 0.2) * (1 - gagRange(t, t1 - 0.15, t1))
        var out: [GagParticle] = []
        for i in 0..<count {
            let a = (t - t0) * 5 + Float(i) * 2 * .pi / Float(count)
            let depth = 0.75 + 0.25 * sin(a)
            let p = center + SIMD2(cos(a) * radius, sin(a) * radius * 0.35)
            out.append(GagParticle(kind: .star, pos: p, size: 0.024 * depth * appear, rot: t * 6 + Float(i),
                                   color: SIMD4(1.0, 0.88, 0.15, appear)))
        }
        return out
    }

    /// Étincelles magiques qui pétillent sur une liste de points (pointes des craques, bout de baguette).
    static func sparkles(t: Float, t0: Float, t1: Float, points: [SIMD2<Float>], count: Int, seed: Int) -> [GagParticle] {
        guard t >= t0, t <= t1, !points.isEmpty else { return [] }
        let env = gagRange(t, t0, t0 + 0.15) * (1 - gagRange(t, t1 - 0.2, t1))
        var out: [GagParticle] = []
        let period: Float = 0.4
        for k in 0..<count {
            let cyc = (t - t0) / period + gagHash(seed, k)
            let n = Int(floor(cyc))
            let ph = gagFract(cyc)
            let idx = min(points.count - 1, Int(gagHash(seed + 7, k &* 131 &+ n) * Float(points.count)))
            let jitter = SIMD2(gagHash(seed + 3, k &+ n &* 17) - 0.5, gagHash(seed + 5, k &+ n &* 29) - 0.5) * 0.05
            let p = points[idx] + jitter + SIMD2(0, -0.04 * ph)
            let white = (k % 3 == 0)
            out.append(GagParticle(kind: .sparkle, pos: p, size: 0.026 * sin(.pi * ph) * env, rot: ph * 3,
                                   color: white ? SIMD4(1, 1, 1, env) : SIMD4(1.0, 0.85, 0.25, env)))
        }
        return out
    }

    /// Grains de sable projetés quand la caméra tombe (gravité forte).
    static func sandBurst(t: Float, t0: Float, origin: SIMD2<Float>, count: Int, seed: Int, life: Float = 1.2) -> [GagParticle] {
        let tau = t - t0
        guard tau >= 0, tau <= life else { return [] }
        var out: [GagParticle] = []
        let alpha = 1 - gagRange(tau, life - 0.3, life)
        for i in 0..<count {
            let a = -Float.pi * (0.1 + 0.8 * gagHash(seed, i))
            let sp = 0.6 + 0.9 * gagHash(seed + 1, i)
            var p = origin + SIMD2(cos(a), sin(a)) * sp * tau
            p.y += 1.8 * tau * tau
            out.append(GagParticle(kind: .sand, pos: p, size: 0.006 + 0.008 * gagHash(seed + 2, i), rot: 0,
                                   color: SIMD4(0.86, 0.73, 0.48, alpha)))
        }
        return out
    }

    /// Dessine une liste de particules sur le canevas (repère lentille).
    static func draw(_ ps: [GagParticle], on cv: inout GagCanvas) {
        let L = cv.lens
        for p in ps where p.size > 0.0005 && p.color.w > 0.002 {
            switch p.kind {
            case .feather:
                cv.ellipse(L, p.pos, SIMD2(p.size, p.size * 0.32), p.color, rot: p.rot, segments: 10)
                let d = SIMD2(cos(p.rot), sin(p.rot)) * p.size
                cv.segment(L, p.pos - d, p.pos + d * 1.15, p.size * 0.08, SIMD4(0.55, 0.55, 0.6, p.color.w))
            case .star:
                cv.star(L, p.pos, p.size, p.color, rot: p.rot)
            case .sparkle:
                cv.star(L, p.pos, p.size, p.color, rot: p.rot, points: 4, inner: 0.25)
            case .sand:
                cv.box(L, p.pos, SIMD2(p.size, p.size) * 0.5, p.color)
            }
        }
    }
}
