// G3DScene.swift — mise en scène 3D des gags : à partir du modèle analytique (G3DLensModel, identique au 2D),
// on place de vrais maillages en ESPACE CAMÉRA, devant l'objectif (derrière la vitre pour ce qui est dehors).
// Animation : hiérarchies rigides (1 os par pièce : ailes, bras, doigts, baguettes de tambour) + battement
// des plumes dans le vertex shader. Fonction pure de t : même t → même image (seek / skip sûrs).
// G3D_V2 : polissage (options.polish) — apparition douce des plumes, poussière de verre à l'impact, halos des
// étincelles, traits de vitesse en fondu, éclats de la cymbale, densité réglable (options.particleDensity).
// Aucune constante d'horaire ni borne de gag modifiée (les tests de synchro 2D restent identiques).

import Foundation
import simd

/// Un maillage à dessiner (instance).
public struct G3DDraw: Sendable {
    public var gag: G3DGag
    public var mesh: G3DMeshID
    /// Modèle → espace caméra des gags.
    public var model: float4x4
    public var tint: SIMD4<Float>
    public var emissive: Float = 0
    /// Battement (amplitude, phase) — plumes uniquement.
    public var flutter: SIMD2<Float> = .zero
}

/// Cases de l'atlas de textures (assets/gags3d_atlas.png, 4×4).
public enum G3DAtlasCell: Int, CaseIterable, Sendable {
    case dirtA = 0, dirtB, scratch, star, sparkle, glow, trace, smoke, soft, magic
    case feather, sandNoise, crackNoise, unused13, unused14, unused15
}

/// Quadrilatère texturé face caméra (étincelles, lueurs, traits de vitesse, bouffée de sable).
public struct G3DSprite: Sendable {
    public var gag: G3DGag
    public var center: SIMD3<Float>
    /// Demi-largeur / demi-hauteur en mètres caméra.
    public var half: SIMD2<Float>
    public var rot: Float
    public var cell: G3DAtlasCell
    public var color: SIMD4<Float>
    public var additive: Bool
}

/// État de la vitre (dessinée en dernier, avec réfraction de l'image de la scène si fournie).
public struct G3DGlassState: Sendable {
    public var crackAmount: Float = 0
    /// Segments de craque (ax, ay, bx, by) en coordonnées lentille + (largeur, opacité, 0, 0).
    public var segments: [SIMD4<Float>] = []
    public var segmentParams: [SIMD4<Float>] = []
    /// Taches : (cx, cy, rx, ry) + (opacité, case atlas, 0, 0).
    public var smudges: [SIMD4<Float>] = []
    public var smudgeParams: [SIMD4<Float>] = []
    /// Bandes de mousse de la raclette : (x0, y0, x1, y1) + (opacité, 0, 0, 0).
    public var washBands: [SIMD4<Float>] = []
    public var washParams: [SIMD4<Float>] = []
    /// Position 0…1 du reflet « ding » (-1 = aucun).
    public var glint: Float = -1
    public var impact: SIMD2<Float> = .zero
    public var isEmpty: Bool { segments.isEmpty && smudges.isEmpty && washBands.isEmpty && glint < 0 }
}

/// Options d'intégration.
public struct G3DOptions: Sendable {
    /// Montrer les tambours 3D (le 2D n'avait que le son et les secousses pour ce gag).
    public var showDrums = true
    /// Instants des coups (par défaut ceux de GagSchedule) — l'histoire peut passer ses propres temps.
    public var drumHits: [Float] = G3DSchedule.drumHits
    public var drumCrash: Float = G3DSchedule.drumCrash
    /// v2 : polissage visuel (false = image identique à la v1).
    public var polish = true
    /// v2 : densité des particules secondaires (étincelles, grains de sable, poussière de verre, éclats). 1 = défaut v2.
    public var particleDensity: Float = 1
    public init() {}
    /// Options qui reproduisent exactement la v1.
    public static var v1: G3DOptions { var o = G3DOptions(); o.polish = false; return o }
}

/// Image des gags à l'instant t.
public struct G3DFrame: Sendable {
    public var t: Float
    public var space: G3DLensSpace
    public var draws: [G3DDraw] = []
    public var sprites: [G3DSprite] = []
    public var glass = G3DGlassState()
    public var flash: Float = 0
    public var black: Float = 0
    /// Gags qui ont produit au moins un élément dans cette image.
    public var active: Set<G3DGag> = []
}

extension LensOverlay3D {
    /// Même signature que `LensOverlay.build(t:width:height:)` du 2D, mais renvoie une image 3D.
    public static func build(t: Float, width: Float, height: Float, options: G3DOptions = G3DOptions()) -> G3DFrame {
        build(t: t, space: G3DLensSpace(aspect: max(1, width) / max(1, height)), options: options)
    }

    public static func build(t: Float, space L: G3DLensSpace, options: G3DOptions = G3DOptions()) -> G3DFrame {
        var f = G3DFrame(t: t, space: L)
        let S = G3DSchedule.self
        let a = L.aspect
        let I = impactPoint(aspect: a)
        let pane = L.paneDepth
        let th = L.tanHalf

        func mark(_ g: G3DGag) { f.active.insert(g) }
        /// Profondeur du centre d'un objet dont l'avant (z local = front·taille) touche juste la vitre.
        func contactDepth(size: Float, front: Float, gap: Float = 0.002) -> Float {
            (pane + gap) / max(0.2, 1 - front * size * 2 * th)
        }
        func place(_ p: SIMD2<Float>, _ d: Float) -> SIMD3<Float> { L.point(p, depth: d) }
        func trs(_ p: SIMD3<Float>, _ r: float4x4, _ s: SIMD3<Float>) -> float4x4 { g3dTranslate(p) * r * g3dScale(s) }
        /// Repère qui aligne l'axe +y local sur a→b (bras, bâtons).
        func along(_ p: SIMD3<Float>, _ q: SIMD3<Float>, radius: Float) -> float4x4 {
            let d = q - p
            let len = max(1e-5, simd_length(d))
            let y = d / len
            let rot = float4x4(simd_quatf(from: SIMD3(0, 1, 0), to: y))
            return g3dTranslate(p) * rot * g3dScale(SIMD3(radius, len, radius))
        }

        // ── 1. Vitre : taches, mousse, craques, reflet ────────────────────────────────────────
        f.glass.impact = I
        if t >= S.pigeonImpact, t < S.washEnd + 0.7 {
            mark(.salete)
            for (i, sm) in smudges(aspect: a, t: t).enumerated() {
                let al = sm.alpha * remaining(sm, t: t, aspect: a)
                guard al > 0.002 else { continue }
                f.glass.smudges.append(SIMD4(sm.c.x, sm.c.y, sm.r.x, sm.r.y))
                f.glass.smudgeParams.append(SIMD4(al, Float(i % 2 == 0 ? G3DAtlasCell.dirtA.rawValue : G3DAtlasCell.dirtB.rawValue), Float(i), 0))
            }
            for k in 0..<S.washStrokes {
                let (s, e) = S.washStroke(k)
                guard t >= s, t < e + 0.6 else { continue }
                let (wx, dir) = wiperX(stroke: k, t: t, aspect: a)
                let y0 = Float(k) / Float(S.washStrokes), y1 = Float(k + 1) / Float(S.washStrokes)
                let fade = 0.16 * (1 - g3dRange(t, e, e + 0.6))
                let x0 = dir > 0 ? Float(0) : wx, x1 = dir > 0 ? wx : a
                if x1 > x0, fade > 0.002 {
                    f.glass.washBands.append(SIMD4(x0, y0, x1, y1))
                    f.glass.washParams.append(SIMD4(fade, 0, 0, 0))
                }
            }
        }
        let crack = crackAmount(at: t)
        f.glass.crackAmount = crack
        var tips: [SIMD2<Float>] = []
        if crack > 0.001 {
            mark(.vitre)
            let rays = crackRays(aspect: a)
            for ray in rays {
                let len = ray.length * crack
                var prev = ray.points[0]
                var walked: Float = 0
                for i in 1..<ray.points.count {
                    let seg = simd_length(ray.points[i] - ray.points[i - 1])
                    if walked >= len { break }
                    let end = walked + seg <= len ? ray.points[i] : ray.point(at: len)
                    f.glass.segments.append(SIMD4(prev.x, prev.y, end.x, end.y))
                    f.glass.segmentParams.append(SIMD4(0.0035, 0.95, 0, 0))
                    prev = end
                    walked += seg
                }
                tips.append(ray.point(at: len))
            }
            let mains = Array(rays.prefix(9))
            for r: Float in [0.05, 0.11] {
                for i in 0..<mains.count {
                    let A = mains[i], B = mains[(i + 1) % mains.count]
                    guard A.length * crack > r, B.length * crack > r else { continue }
                    let p = A.point(at: r), q = B.point(at: r)
                    f.glass.segments.append(SIMD4(p.x, p.y, q.x, q.y))
                    f.glass.segmentParams.append(SIMD4(0.003, 0.8, 0, 0))
                }
            }
        }
        if options.polish, crack > 0.001, t < S.pigeonImpact + 0.45 {
            let tau = t - S.pigeonImpact
            let n = max(0, Int((18 * options.particleDensity).rounded()))
            let fade = 1 - G3DEasing.easeIn.apply(g3dRange(tau, 0.15, 0.45))
            for k in 0..<n {
                let ang = g3dHash(611, k) * 2 * .pi
                let sp = 0.25 + 0.45 * g3dHash(613, k)
                var q = I + SIMD2(cos(ang), sin(ang)) * sp * (1 - exp(-6 * tau)) / 6
                q.y += 0.5 * tau * tau
                let dd = pane + 0.003 + 0.004 * g3dHash(617, k)
                let hs = (0.008 + 0.010 * g3dHash(619, k)) * L.unit(at: dd)
                f.sprites.append(G3DSprite(gag: .vitre, center: place(q, dd), half: SIMD2(hs, hs), rot: ang + tau * 9,
                                           cell: .sparkle, color: SIMD4(0.9, 0.96, 1.0, 1.0 * fade), additive: true))
            }
        }
        let glint = g3dRange(t, S.repairDone, S.repairDone + 0.6)
        if glint > 0, glint < 1 { f.glass.glint = glint; mark(.reflet) }

        // ── 2. Pigeon (vrai volume, écrasé contre la vitre), étoiles 3D, plumes ───────────────
        if let ps = pigeonState(at: t, aspect: a) {
            mark(.pigeon)
            let flatZ: Float = ps.dazed ? (t < S.pigeonFallStart ? 0.38 : g3dMix(0.38, 1, g3dRange(t, S.pigeonFallStart, S.pigeonGone))) : 1
            let dContact = contactDepth(size: 0.17, front: 0.62 * 0.38)
            var d: Float
            if t < S.pigeonImpact {
                d = contactDepth(size: 0.17, front: 0.62) * 0.17 / max(0.01, ps.size)   // vient du large
            } else if t < S.pigeonFallStart {
                d = dContact
            } else {
                d = dContact * 0.17 / max(0.01, ps.size)                                  // retombe en s'éloignant
            }
            d = max(d, pane + 0.01)
            let sCam = ps.size * L.unit(at: d)
            let c3 = place(ps.center, d)
            let fall = g3dRange(t, S.pigeonFallStart, S.pigeonGone)
            let tumble = g3dRotX(-2.2 * fall) * g3dRotY(0.6 * sin(t * 7) * fall)
            let approach = t < S.pigeonImpact ? g3dRotY(-0.5 * (1 - t / S.pigeonImpact)) * g3dRotX(0.25 * (1 - t / S.pigeonImpact)) : matrix_identity_float4x4
            let R = g3dRotZ(-ps.rot) * tumble * approach
            let scale = SIMD3(ps.squash.x, ps.squash.y, flatZ) * sCam
            let body = g3dTranslate(c3) * R * g3dScale(scale)
            let white = SIMD4<Float>(1, 1, 1, 1)
            f.draws.append(G3DDraw(gag: .pigeon, mesh: .pigeonCore, model: body, tint: white))
            f.draws.append(G3DDraw(gag: .pigeon, mesh: ps.dazed ? .pigeonEyesX : .pigeonEyesOpen, model: body, tint: white))
            let ang = 0.25 + 0.75 * ps.flap
            for side: Float in [-1, 1] {
                let hinge = g3dTranslate(SIMD3(0.35 * side, 0.08, -0.05))
                let wing = body * hinge * g3dScale(SIMD3(side, 1, 1)) * g3dRotZ(ang) * g3dRotY(0.25 * ps.flap)
                f.draws.append(G3DDraw(gag: .pigeon, mesh: .pigeonWing, model: wing, tint: white))
            }
            // Étoiles de vertige : vrai cercle incliné autour de la tête, toujours derrière la vitre.
            if ps.dazed, t < S.pigeonFallStart {
                let headLens = ps.center + SIMD2(0, -0.8 * ps.size * ps.squash.y)
                let stars = dizzyStars(t: t, t0: S.pigeonImpact + 0.1, t1: S.pigeonFallStart, center: headLens, radius: 0.09)
                if !stars.isEmpty { mark(.etoiles) }
                let rCam = 0.09 * L.unit(at: d)
                let orbitC = place(headLens, d) + SIMD3(0, 0, -(rCam + 0.012))
                for st in stars {
                    let p = orbitC + SIMD3(cos(st.rot) * rCam, sin(st.rot) * rCam * 0.35, -sin(st.rot) * rCam * 0.9)
                    let s = st.size * L.unit(at: -p.z)
                    let m = trs(p, g3dRotZ(t * 6) * g3dRotY(st.rot), SIMD3(repeating: max(s, 1e-5)))
                    f.draws.append(G3DDraw(gag: .etoiles, mesh: .star, model: m, tint: SIMD4(1, 1, 1, max(0.001, st.color.w)), emissive: 0.55))
                }
            }
        }
        let feathers = featherBurst(t: t, t0: S.pigeonImpact, origin: I, count: 14, seed: 101, life: S.featherLife1)
            + featherBurst(t: t, t0: S.pigeonFallStart, origin: I + SIMD2(0, 0.2), count: 5, seed: 202, life: S.featherLife2)
        if !feathers.isEmpty { mark(.plumes) }
        for (i, p) in feathers.enumerated() {
            let seed = i < 14 ? 101 : 202
            let k = i < 14 ? i : i - 14
            let tau = t - (i < 14 ? S.pigeonImpact : S.pigeonFallStart)
            let fin: Float = options.polish ? G3DEasing.easeOut.apply(g3dRange(tau, 0, 0.08)) : 1
            let d = pane + 0.012 + 0.22 * g3dHash(seed + 5, k) * (1 - exp(-1.8 * tau))
            let pos = place(p.pos, d)
            let s = p.size * L.unit(at: d)
            let R = g3dRotZ(-p.rot) * g3dRotX(1.1 * sin(2.3 * tau + Float(k))) * g3dRotY(0.6 * sin(1.7 * tau + Float(k) * 0.7))
            f.draws.append(G3DDraw(gag: .plumes, mesh: .feather, model: trs(pos, R, SIMD3(repeating: s)),
                                   tint: SIMD4(p.color.x / 0.9, p.color.y / 0.9, p.color.z / 0.94, max(0.001, p.color.w * fin)),
                                   flutter: SIMD2(0.22, Float(k) * 1.7 + tau * 9)))
        }

        // ── 3. Punk, raclette, baguette, étincelles, traits de vitesse ────────────────────────
        let pk = punkState(at: t, aspect: a)
        if pk.visible {
            mark(.punk)
            let tau = max(0, t - S.ejectStart)
            let eject = t >= S.ejectStart
            // Éjecté : il grossit à l'écran comme en 2D ; on le recule d'autant pour qu'il reste dehors (derrière la vitre).
            let d = contactDepth(size: pk.size, front: eject ? 1.0 : 0.75, gap: 0.03)
            let s = pk.size * L.unit(at: d)
            let head3 = place(pk.head, d)
            let look = g3dRotY(0.25 * sin(t * 3)) * g3dRotX(-0.08)
            let R = g3dRotZ(-pk.rot) * (eject ? g3dRotY(5 * tau) : look)
            let headM = trs(head3, R, SIMD3(repeating: s))
            let grin = t >= S.wandStart ? SIMD3<Float>(1.08, 0.97, 1) : SIMD3<Float>(1, 1, 1)
            f.draws.append(G3DDraw(gag: .punk, mesh: .punkHead, model: headM * g3dScale(grin), tint: SIMD4(1, 1, 1, 1)))
            let torsoM = trs(head3, g3dRotZ(-pk.rot) * (eject ? g3dRotY(5 * tau) : g3dRotY(0.1 * sin(t * 3))), SIMD3(repeating: s))
            f.draws.append(G3DDraw(gag: .punk, mesh: .punkTorso, model: torsoM, tint: SIMD4(1, 1, 1, 1)))
            let shoulder4 = torsoM * SIMD4<Float>(-0.75, -1.05, 0.25, 1)
            let shoulder = SIMD3(shoulder4.x, shoulder4.y, shoulder4.z)
            var hand: SIMD3<Float>?
            if t >= S.washStart, t < S.washEnd {
                mark(.raclette)
                let k = min(S.washStrokes - 1, Int((t - S.washStart) / ((S.washEnd - S.washStart) / Float(S.washStrokes))))
                let (wx, dir) = wiperX(stroke: k, t: t, aspect: a)
                let blade = SIMD2(min(max(wx, 0.05), a - 0.05), (Float(k) + 0.5) / Float(S.washStrokes))
                let dB = pane + 0.004 + 0.3 * L.unit(at: pane) * 0.05
                let sq = trs(place(blade, dB), g3dRotY(0.35) * g3dRotZ(0.04 * sin(t * 20) * dir), SIMD3(repeating: 0.3 * L.unit(at: dB)))
                f.draws.append(G3DDraw(gag: .raclette, mesh: .squeegee, model: sq, tint: SIMD4(1, 1, 1, 1)))
                let h4 = sq * SIMD4<Float>(0.6, 0, -0.08, 1)
                hand = SIMD3(h4.x, h4.y, h4.z)
            } else if t >= S.wandStart, t < S.ejectStart {
                mark(.baguette)
                let tip = I + SIMD2(0.04 * cos(t * 7), 0.04 * sin(t * 7))
                let h = tip + SIMD2(0.12, 0.14)
                let tip3 = place(tip, pane + 0.01), h3 = place(h, pane + 0.035)
                f.draws.append(G3DDraw(gag: .baguette, mesh: .wandStick, model: along(h3, tip3, radius: 0.012 * L.unit(at: pane)), tint: SIMD4(1, 1, 1, 1)))
                let ss = 0.03 * L.unit(at: -tip3.z)
                f.draws.append(G3DDraw(gag: .baguette, mesh: .star, model: trs(tip3, g3dRotZ(-t * 4) * g3dRotY(t * 2.5), SIMD3(repeating: ss)),
                                       tint: SIMD4(1, 1, 1, 1), emissive: 0.9))
                f.sprites.append(G3DSprite(gag: .baguette, center: tip3, half: SIMD2(repeating: 0.06 * L.unit(at: -tip3.z)), rot: t,
                                           cell: .glow, color: SIMD4(1.0, 0.95, 0.5, 0.55), additive: true))
                hand = h3
                let sp = sparkles(t: t, t0: S.wandStart, t1: S.repairDone + 0.2, points: tips + [tip], count: options.polish ? max(1, Int((26 * options.particleDensity).rounded())) : 26, seed: 303)
                if !sp.isEmpty { mark(.etincelles) }
                for (k, p) in sp.enumerated() {
                    let dd = pane + 0.005 + 0.01 * g3dHash(307, k)
                    let hs = max(1e-5, p.size * L.unit(at: dd) * 1.6)
                    f.sprites.append(G3DSprite(gag: .etincelles, center: place(p.pos, dd), half: SIMD2(hs, hs), rot: p.rot,
                                               cell: .sparkle, color: p.color, additive: true))
                    if options.polish, k % 3 == 0 {
                        f.sprites.append(G3DSprite(gag: .etincelles, center: place(p.pos, dd + 0.002), half: SIMD2(hs, hs) * 2.6, rot: 0,
                                                   cell: .glow, color: SIMD4(p.color.x, p.color.y, p.color.z, p.color.w * 0.22), additive: true))
                    }
                }
            }
            if let hd = hand {
                f.draws.append(G3DDraw(gag: .punk, mesh: .punkArm, model: along(shoulder, hd, radius: 0.035 * L.unit(at: -hd.z)), tint: SIMD4(1, 1, 1, 1)))
                let hr = 0.022 * L.unit(at: -hd.z)
                f.draws.append(G3DDraw(gag: .punk, mesh: .punkHand, model: trs(hd + SIMD3(0, 0, -hr * 0.3), matrix_identity_float4x4, SIMD3(repeating: hr)), tint: SIMD4(1, 1, 1, 1)))
            }
        }
        let whoosh = g3dRange(t, S.ejectStart, S.ejectStart + 0.6)
        if whoosh > 0, whoosh < 1 {
            mark(.vitesse)
            let dir = simd_normalize(SIMD2<Float>(-1.6, -1.4))
            for i in 0..<7 {
                let off = SIMD2(-dir.y, dir.x) * (Float(i) - 3) * 0.035
                let start = pk.head + off - dir * (0.15 + 0.05 * Float(i % 3))
                let mid = start - dir * 0.175
                let dd = pane + 0.03 + 0.04 * Float(i % 3)
                let u = L.unit(at: dd)
                f.sprites.append(G3DSprite(gag: .vitesse, center: place(mid, dd), half: SIMD2(0.175 * u, 0.012 * u),
                                           rot: atan2(dir.y, dir.x) * -1, cell: .trace, color: SIMD4(1, 1, 1, options.polish ? 0.75 * g3dRange(whoosh, 0, 0.083) * pow(1 - whoosh, 1.6) : 0.7 * (1 - whoosh)), additive: true))
            }
        }

        // ── 4. Tambours 3D (percussions de la poussée + cymbale) ──────────────────────────────
        if options.showDrums, let first = options.drumHits.first {
            let endT = options.drumCrash + G3DSchedule.drumCrashShake
            if t >= first, t < endT {
                mark(.tambours)
                let rise = G3DEasing.easeOutBack.apply(g3dRange(t, first, first + 0.25))
                let leave = G3DEasing.easeIn.apply(g3dRange(t, endT - 0.3, endT))
                let lift = 0.42 * rise - 0.5 * leave
                let dd: Float = 0.62
                let u = L.unit(at: dd)
                let hits = options.drumHits
                for side in 0..<2 {
                    let base = SIMD2<Float>(side == 0 ? 0.16 * a : 0.84 * a, 1.30 - lift)
                    // Dernier coup de CE tambour (coups alternés gauche/droite), intensité croissante.
                    var last: Float = -10, lastK: Float = 0, next: Float = 100
                    for (i, h) in hits.enumerated() where i % 2 == side {
                        if h <= t { last = h; lastK = Float(i + 1) / Float(hits.count) } else if next > 99 { next = h }
                    }
                    let since = t - last
                    let pulse = since >= 0 && since < 2 ? exp(-14 * since) : 0
                    let drumS = 0.12 * u * (1 + 0.1 * lastK * pulse)
                    let c3 = place(base, dd)
                    let tilt = g3dRotX(0.95) * g3dRotZ(side == 0 ? 0.25 : -0.25)
                    let drumM = trs(c3, tilt, SIMD3(repeating: drumS))
                    f.draws.append(G3DDraw(gag: .tambours, mesh: .drum, model: drumM, tint: SIMD4(1, 1, 1, 1), emissive: 0.15 * pulse * lastK))
                    // Baguette : lève après le coup, s'abat juste avant le suivant.
                    let up = 1 - exp(-10 * max(0, since))
                    let down = g3dRange(t, next - 0.09, next)
                    let ang = 1.1 * up * (1 - down)
                    // Baguette dans le repère du tambour : pivot au-dessus, vers le centre de l'écran ; le bout frappe la peau.
                    let inward: Float = side == 0 ? 1 : -1
                    let pv4 = drumM * SIMD4<Float>(1.5 * inward, 0.55 + 0.6 * ang, 0.9, 1)
                    let tp4 = drumM * SIMD4<Float>(0.1 * inward, 0.34 + 1.1 * ang, 0.1, 1)
                    let stickM = along(SIMD3(pv4.x, pv4.y, pv4.z), SIMD3(tp4.x, tp4.y, tp4.z), radius: drumS * 1.3)
                    f.draws.append(G3DDraw(gag: .tambours, mesh: .drumStick, model: stickM, tint: SIMD4(1, 1, 1, 1)))
                    if pulse > 0.02 {
                        let head4 = drumM * SIMD4<Float>(0, 0.35, 0, 1)
                        f.sprites.append(G3DSprite(gag: .tambours, center: SIMD3(head4.x, head4.y, head4.z), half: SIMD2(repeating: drumS * (1.2 + lastK)),
                                                   rot: Float(side), cell: .glow, color: SIMD4(1, 0.9, 0.6, 0.5 * pulse * lastK), additive: true))
                    }
                }
                // Cymbale centrale : apparaît avant la cymbale, vibre au crash.
                let cy = G3DEasing.easeOutBack.apply(g3dRange(t, options.drumCrash - 0.25, options.drumCrash))
                if cy > 0 {
                    let since = max(0, t - options.drumCrash)
                    let wob = t >= options.drumCrash ? 0.35 * exp(-6 * since) * sin(since * 38) : 0
                    let cm = trs(place(SIMD2(0.5 * a, 1.25 - 0.35 * cy + 0.5 * leave), dd), g3dRotX(0.9 + wob) * g3dRotZ(wob * 0.5),
                                 SIMD3(repeating: 0.15 * u * max(0.001, cy)))
                    f.draws.append(G3DDraw(gag: .tambours, mesh: .cymbal, model: cm, tint: SIMD4(1, 1, 1, 1),
                                           emissive: t >= options.drumCrash ? 0.5 * exp(-8 * since) : 0))
                    if options.polish, t >= options.drumCrash, since < 0.45 {
                        let c4 = cm * SIMD4<Float>(0, 0, 0, 1)
                        let cc = SIMD3(c4.x, c4.y, c4.z)
                        let n = max(0, Int((14 * options.particleDensity).rounded()))
                        let fade = 1 - g3dRange(since, 0.1, 0.45)
                        for k in 0..<n {
                            let ang = g3dHash(701, k) * 2 * .pi
                            let r = (0.6 + 0.8 * g3dHash(703, k)) * 0.15 * u * (1 - exp(-7 * since)) * 3
                            let pp = cc + SIMD3(cos(ang) * r, sin(ang) * r * 0.6 - 0.5 * u * since * since, 0.002)
                            let hs = (0.025 + 0.025 * g3dHash(707, k)) * u
                            f.sprites.append(G3DSprite(gag: .tambours, center: pp, half: SIMD2(hs, hs), rot: ang + since * 6,
                                                       cell: .star, color: SIMD4(1, 0.92, 0.55, 0.9 * fade), additive: true))
                        }
                    }
                }
            }
        }

        // ── 5. Ailes de Gilligan agrippées à la lentille ──────────────────────────────────────
        if t >= S.drumCrash + 0.05, t < S.release + 0.25 {
            mark(.ailes)
            let enter = G3DEasing.easeOutBack.apply(g3dRange(t, S.drumCrash + 0.05, S.grabMoment + 0.05))
            let pulled = g3dRange(t, S.grabMoment, S.release)
            let leave = G3DEasing.easeIn.apply(g3dRange(t, S.release, S.release + 0.25))
            let y = -0.35 + 0.43 * enter + 0.2 * pulled - 0.8 * leave
            let jit = 0.01 * sin(t * 37)
            for (k, p) in [SIMD2(0.36 * a + jit, y), SIMD2(0.64 * a - jit, y + 0.02)].enumerated() {
                let size: Float = 0.15
                let d = contactDepth(size: size, front: 0.42, gap: 0.004)
                let s = size * L.unit(at: d)
                let side: Float = k == 0 ? -1 : 1
                let palm = trs(place(p, d), g3dRotZ(side * 0.08) * g3dRotX(-0.15), SIMD3(repeating: s))
                f.draws.append(G3DDraw(gag: .ailes, mesh: .gilliganPalm, model: palm, tint: SIMD4(1, 1, 1, 1)))
                for i in 0..<4 {
                    let fx = -0.6 + Float(i) * 0.4
                    let len = 0.55 + 0.25 * enter
                    // os du doigt : base sous la paume, éventail qui se referme et se plaque sur la vitre quand il agrippe.
                    let bone = g3dTranslate(SIMD3(fx, -0.15, 0.05)) * g3dRotZ(-(Float(i) - 1.5) * 0.12 * (1 - enter))
                        * g3dRotX(-0.7 * (1 - enter) + 0.15) * g3dScale(SIMD3(1, len, 1))
                    f.draws.append(G3DDraw(gag: .ailes, mesh: .gilliganFinger, model: palm * bone, tint: SIMD4(1, 1, 1, 1)))
                }
            }
        }

        // ── 6. Sable : talus contre la vitre (caméra couchée) + grains projetés ───────────────
        if t >= S.sandImpact {
            mark(.sable)
            let g = G3DEasing.easeOut.apply(g3dRange(t, S.sandImpact, S.sandImpact + 0.15))
            // Talus bombé VERS la lentille (on voit le dôme éclairé), base posée juste derrière la vitre.
            let bulge: Float = 0.05 * L.unit(at: pane) * max(g, 0.001)
            let d = pane + 0.003 + bulge
            let u = L.unit(at: d)
            let bank = trs(place(SIMD2(0.04 * a, 1.0), d), g3dRotZ(-0.12), SIMD3(0.5 * a * u * max(g, 0.001), 0.48 * u * max(g, 0.001), -bulge / 0.35))
            f.draws.append(G3DDraw(gag: .sable, mesh: .sandBank, model: bank, tint: SIMD4(1, 1, 1, 1)))
            for i in 0..<30 {
                let p = SIMD2(g3dHash(401, i) * a, g3dHash(409, i))
                let dd = pane + 0.004
                let sz = 0.004 * L.unit(at: dd) * (0.7 + 0.6 * g3dHash(411, i))
                f.draws.append(G3DDraw(gag: .sable, mesh: .sandGrain, model: trs(place(p, dd), g3dRotZ(Float(i)), SIMD3(repeating: max(1e-5, sz * g))),
                                       tint: SIMD4(0.93, 0.93, 0.92, 1)))
            }
        }
        let grains = sandBurst(t: t, t0: S.sandImpact, origin: SIMD2(0.25 * a, 0.8), count: options.polish ? max(1, Int((60 * options.particleDensity).rounded())) : 40, seed: 505, life: S.sandLife)
        if !grains.isEmpty { mark(.sable) }
        for (i, p) in grains.enumerated() {
            let tau = t - S.sandImpact
            let dd = pane + 0.01 + 0.35 * tau * g3dHash(509, i)
            let sz = p.size * L.unit(at: dd)
            f.draws.append(G3DDraw(gag: .sable, mesh: .sandGrain, model: trs(place(p.pos, dd), g3dRotate(SIMD3(1, 0.3, 0.2), tau * 12 + Float(i)), SIMD3(repeating: sz)),
                                   tint: SIMD4(1, 1, 1, max(0.001, p.color.w))))
        }
        if t >= S.sandImpact, t < S.sandImpact + 0.6 {
            let k = g3dRange(t, S.sandImpact, S.sandImpact + 0.6)
            for i in 0..<5 {
                let p = SIMD2(0.12 * a + 0.12 * Float(i) * a * k, 0.92 - 0.15 * k * g3dHash(513, i))
                let dd = pane + 0.05 + 0.05 * Float(i)
                let hs = (0.1 + 0.15 * k) * L.unit(at: dd)
                f.sprites.append(G3DSprite(gag: .sable, center: place(p, dd), half: SIMD2(hs, hs), rot: Float(i) * 1.3 + k,
                                           cell: .smoke, color: SIMD4(0.86, 0.75, 0.55, 0.55 * (1 - k)), additive: false))
            }
        }

        // ── 7. Flash du bonk et fondu au noir (plein écran) ───────────────────────────────────
        if t >= S.pigeonImpact, t < S.pigeonImpact + 0.15 {
            f.flash = 0.35 * (1 - g3dRange(t, S.pigeonImpact, S.pigeonImpact + 0.15))
            mark(.flash)
        }
        f.black = blackAlpha(at: t)
        if f.black > 0 { mark(.noir) }
        return f
    }
}
