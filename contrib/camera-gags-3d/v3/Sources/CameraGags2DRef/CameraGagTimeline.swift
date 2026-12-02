// CameraGagTimeline.swift — timeline de caméra (keyframes, easing, orbite, tremblements).
// Fonction pure du temps : pose(at:) peut être échantillonnée hors ligne (tests, seek, capture).

import Foundation
import simd

/// Pose de caméra prête pour look(eye, target, up) + perspective(fovDegrees, …) du renderer.
struct GagCameraPose: Sendable, Equatable {
    var eye: SIMD3<Float>
    var target: SIMD3<Float>
    /// Roulis en radians autour de l'axe de visée (positif = horizon qui penche vers la droite).
    var roll: Float = 0
    /// Champ vertical en degrés (même unité que perspective() de Renderer.swift).
    var fovDegrees: Float = 40

    var forward: SIMD3<Float> { simd_normalize(target - eye) }

    /// Vecteur « haut » qui tient compte du roulis.
    var up: SIMD3<Float> {
        let f = forward
        var world = SIMD3<Float>(0, 1, 0)
        if abs(simd_dot(f, world)) > 0.985 { world = SIMD3<Float>(0, 0, -1) }
        let right = simd_normalize(simd_cross(f, world))
        let up0 = simd_cross(right, f)
        return simd_normalize(up0 * cos(roll) + right * sin(roll))
    }

    var eyeArray: [Float] { [eye.x, eye.y, eye.z] }
    var targetArray: [Float] { [target.x, target.y, target.z] }
    var upArray: [Float] { let u = up; return [u.x, u.y, u.z] }

    func viewMatrix() -> float4x4 { gagLookAt(eye: eye, target: target, up: up) }

    func viewProjection(aspect: Float, near: Float = 0.08, far: Float = 420) -> float4x4 {
        gagPerspective(fovDegrees: fovDegrees, aspect: aspect, near: near, far: far) * viewMatrix()
    }

    var isFinite: Bool {
        eye.x.isFinite && eye.y.isFinite && eye.z.isFinite &&
            target.x.isFinite && target.y.isFinite && target.z.isFinite &&
            roll.isFinite && fovDegrees.isFinite && simd_length(target - eye) > 1e-4
    }

    static func mix(_ a: GagCameraPose, _ b: GagCameraPose, _ k: Float) -> GagCameraPose {
        GagCameraPose(eye: gagMix(a.eye, b.eye, k), target: gagMix(a.target, b.target, k),
                      roll: gagMix(a.roll, b.roll, k), fovDegrees: gagMix(a.fovDegrees, b.fovDegrees, k))
    }
}

/// Tremblement amorti (impact, percussion, agrippement…).
struct GagShake: Sendable {
    var start: Float
    var duration: Float
    /// Amplitude de translation (unités monde), appliquée à l'œil ET à la cible.
    var amplitude: Float
    /// Amplitude de roulis (radians).
    var rollAmplitude: Float = 0
    /// Fréquence (Hz).
    var frequency: Float = 18
}

enum GagCameraMove: Sendable {
    /// Pose fixe.
    case hold(GagCameraPose)
    /// Interpolation entre deux poses avec easing.
    case tween(from: GagCameraPose, to: GagCameraPose, easing: GagEasing)
    /// Orbite autour d'un centre : œil = centre + (r·sin a, hauteur, r·cos a), cible = centre.
    case orbit(center: SIMD3<Float>, radius: Float, height: Float, startAngle: Float, sweep: Float, fovDegrees: Float, easing: GagEasing)
    /// Trajectoire lisse (Catmull-Rom) passant par toutes les poses, temps réparti uniformément entre elles.
    case spline([GagCameraPose], easing: GagEasing)
    /// Vol stationnaire d'hélicoptère (léger balancement, retombe à zéro aux multiples de 1/f).
    case hover(GagCameraPose, amplitude: Float, frequency: Float)
}

struct GagCameraSegment: Sendable {
    var start: Float
    var end: Float
    var move: GagCameraMove
}

struct CameraGagTimeline: Sendable {
    var segments: [GagCameraSegment]
    var shakes: [GagShake]

    var duration: Float { segments.last?.end ?? 0 }

    /// Pose finale (base + tremblements) à l'instant t (borné à [0, duration]).
    func pose(at t: Float) -> GagCameraPose {
        var p = basePose(at: t)
        let (off, roll) = shakeOffset(at: t)
        p.eye += off
        p.target += off
        p.roll += roll
        return p
    }

    func basePose(at time: Float) -> GagCameraPose {
        guard let first = segments.first else {
            return GagCameraPose(eye: SIMD3(0, 0, 10), target: .zero)
        }
        let t = min(max(time, first.start), duration)
        let seg = segments.first { t < $0.end } ?? segments[segments.count - 1]
        let local = t - seg.start
        let k = gagRange(t, seg.start, seg.end)
        switch seg.move {
        case let .hold(p):
            return p
        case let .tween(a, b, e):
            return GagCameraPose.mix(a, b, e.apply(k))
        case let .orbit(c, r, h, a0, sweep, fov, e):
            let a = a0 + sweep * e.apply(k)
            return GagCameraPose(eye: c + SIMD3(r * sin(a), h, r * cos(a)), target: c, roll: 0, fovDegrees: fov)
        case let .spline(ps, e):
            return Self.catmullRom(ps, e.apply(k))
        case let .hover(p, amp, f):
            var q = p
            let w = 2 * Float.pi * f * local
            q.eye += SIMD3(sin(w * 0.5) * amp * 0.6, sin(w) * amp, 0)
            q.roll += 0.02 * sin(w * 0.5)
            return q
        }
    }

    func shakeOffset(at t: Float) -> (SIMD3<Float>, Float) {
        var off = SIMD3<Float>(repeating: 0)
        var roll: Float = 0
        for s in shakes {
            let tau = t - s.start
            guard tau >= 0, tau < s.duration else { continue }
            let d = 1 - tau / s.duration
            let a = s.amplitude * d * d
            let w = 2 * Float.pi * s.frequency * tau
            off += SIMD3(sin(w + 0.3), sin(w * 1.37 + 1.1), sin(w * 0.71 + 2.3) * 0.5) * a
            roll += s.rollAmplitude * d * d * sin(w * 0.9 + 0.7)
        }
        return (off, roll)
    }

    static func catmullRom(_ ps: [GagCameraPose], _ u: Float) -> GagCameraPose {
        guard ps.count > 1 else { return ps.first ?? GagCameraPose(eye: SIMD3(0, 0, 10), target: .zero) }
        let n = ps.count - 1
        let x = gagClamp01(u) * Float(n)
        let i = min(n - 1, Int(floor(x)))
        let f = x - Float(i)
        let p0 = ps[max(0, i - 1)], p1 = ps[i], p2 = ps[i + 1], p3 = ps[min(n, i + 2)]
        func cr(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>) -> SIMD3<Float> {
            let f2: Float = f * f
            let f3: Float = f2 * f
            let t0: SIMD3<Float> = b * 2
            let t1: SIMD3<Float> = (c - a) * f
            var q2: SIMD3<Float> = a * 2
            q2 -= b * 5
            q2 += c * 4
            q2 -= d
            var q3: SIMD3<Float> = b * 3
            q3 -= a
            q3 -= c * 3
            q3 += d
            let sum: SIMD3<Float> = t0 + t1 + q2 * f2 + q3 * f3
            return sum * 0.5
        }
        func crs(_ a: Float, _ b: Float, _ c: Float, _ d: Float) -> Float { cr(SIMD3(repeating: a), SIMD3(repeating: b), SIMD3(repeating: c), SIMD3(repeating: d)).x }
        return GagCameraPose(eye: cr(p0.eye, p1.eye, p2.eye, p3.eye), target: cr(p0.target, p1.target, p2.target, p3.target),
                             roll: crs(p0.roll, p1.roll, p2.roll, p3.roll), fovDegrees: crs(p0.fovDegrees, p1.fovDegrees, p2.fovDegrees, p3.fovDegrees))
    }

    /// Phase de caméra active à t (alias de GagSchedule.phase).
    func phase(at t: Float) -> GagPhase { GagSchedule.phase(at: t) }

    // MARK: Timeline de l'intro Tetris Gilligan

    static func gilliganIntro() -> CameraGagTimeline {
        let S = GagSchedule.self
        let center = GagWorld.orbitCenter
        let radius: Float = 7
        let height: Float = 2.2

        // Hélico en vol stationnaire au large : on voit l'île pendant les gags de lentille.
        let hover = GagCameraPose(eye: SIMD3(0, 26, 70), target: SIMD3(0, 1.5, 0), roll: 0, fovDegrees: 42)
        // Survol : on passe au-dessus de l'île en virage incliné.
        let over = GagCameraPose(eye: SIMD3(4, 16, 12), target: SIMD3(0, 0, -10), roll: 0.18, fovDegrees: 46)
        let bank = GagCameraPose(eye: SIMD3(-18, 11, -6), target: SIMD3(0, 1, 4), roll: -0.15, fovDegrees: 44)
        // On contourne l'île par l'ouest pour revenir par le large, face à Gilligan (sans lui passer sur la tête).
        let seaward = GagCameraPose(eye: SIMD3(-16, 6, 16), target: SIMD3(0, 1.5, 10), roll: -0.08, fovDegrees: 42)
        // Fin de descente = départ exact de l'orbite (angle 0).
        let beach = GagCameraPose(eye: center + SIMD3(0, height, radius), target: center, roll: 0, fovDegrees: 40)
        // Poussée vers le front de Gilligan (Sam le toucan) + zoom.
        let forehead = GagWorld.foreheadPoint
        let push = GagCameraPose(eye: forehead + SIMD3(0, 0.08, 0.85), target: forehead, roll: 0, fovDegrees: 24)
        // Gilligan tombe sur les fesses et tire la caméra vers lui.
        let grabbed = GagCameraPose(eye: SIMD3(0, 1.35, 11.3), target: SIMD3(0, 1.15, 9.4), roll: 0.35, fovDegrees: 40)
        // Caméra lâchée : elle tombe sur le côté dans le sable.
        let sand = GagCameraPose(eye: SIMD3(0.35, 0.16, 11.3), target: SIMD3(2.2, 0.1, 12.6), roll: 1.2, fovDegrees: 30)

        let segs: [GagCameraSegment] = [
            GagCameraSegment(start: 0, end: 10, move: .hover(hover, amplitude: 0.35, frequency: 0.6)),
            // Survol (10–13.5) + descente (13.5–16) en une seule courbe lisse.
            GagCameraSegment(start: 10, end: 16, move: .spline([hover, over, bank, seaward, beach], easing: .easeInOut)),
            GagCameraSegment(start: 16, end: 20, move: .orbit(center: center, radius: radius, height: height, startAngle: 0, sweep: 2 * .pi, fovDegrees: 40, easing: .easeInOut)),
            GagCameraSegment(start: 20, end: 23, move: .tween(from: beach, to: push, easing: .easeIn)),
            GagCameraSegment(start: 23, end: 25.2, move: .tween(from: push, to: grabbed, easing: .easeOutBack)),
            GagCameraSegment(start: 25.2, end: 26, move: .tween(from: grabbed, to: sand, easing: .bounceOut)),
            GagCameraSegment(start: 26, end: 27, move: .hold(sand)),
        ]

        var shakes: [GagShake] = [
            GagShake(start: S.pigeonImpact, duration: 0.55, amplitude: 0.30, rollAmplitude: 0.035, frequency: 17),
            GagShake(start: S.ejectStart, duration: 0.40, amplitude: 0.18, rollAmplitude: 0.02, frequency: 14),
            GagShake(start: S.drumCrash, duration: 0.60, amplitude: 0.10, rollAmplitude: 0.04, frequency: 20),
            GagShake(start: S.grabMoment, duration: S.release - S.grabMoment, amplitude: 0.05, rollAmplitude: 0.05, frequency: 7),
            GagShake(start: S.buttImpact, duration: 0.35, amplitude: 0.09, rollAmplitude: 0.04, frequency: 16),
            GagShake(start: S.sandImpact, duration: 0.35, amplitude: 0.06, rollAmplitude: 0.05, frequency: 19),
        ]
        for (i, t) in S.drumHits.enumerated() {
            let k = Float(i + 1) / Float(S.drumHits.count)
            shakes.append(GagShake(start: t, duration: 0.18, amplitude: 0.012 + 0.03 * k, rollAmplitude: 0.004 + 0.012 * k, frequency: 24))
        }
        return CameraGagTimeline(segments: segs, shakes: shakes)
    }
}
