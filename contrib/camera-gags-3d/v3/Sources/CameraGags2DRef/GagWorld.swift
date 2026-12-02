// GagWorld.swift — décor 3D en placeholders (boîtes) : mer, île, palmiers, cabane,
// et Gilligan joué par Sam le toucan. Même convention que IceShard (IceIntro.swift) :
// position, rotations Euler en radians, échelles passées telles quelles à trs(...).

import Foundation
import simd

/// Une boîte à dessiner (calquée champ pour champ sur IceShard pour un branchement direct).
struct GagPrimitive: Sendable {
    var x: Float
    var y: Float
    var z: Float
    var rx: Float
    var ry: Float
    var rz: Float
    var sx: Float
    var sy: Float
    var sz: Float
    var rgb: SIMD3<Float>
    var rough: Float
    var metal: Float
    var emis: Float
    var transparent: Bool

    init(_ p: SIMD3<Float>, _ s: SIMD3<Float>, _ rgb: SIMD3<Float>, rot: SIMD3<Float> = .zero,
         rough: Float = 0.8, metal: Float = 0, emis: Float = 0, transparent: Bool = false) {
        x = p.x; y = p.y; z = p.z
        rx = rot.x; ry = rot.y; rz = rot.z
        sx = s.x; sy = s.y; sz = s.z
        self.rgb = rgb
        self.rough = rough
        self.metal = metal
        self.emis = emis
        self.transparent = transparent
    }

    var position: SIMD3<Float> { SIMD3(x, y, z) }
}

enum GagWorld {
    /// Pieds de Gilligan, sur la plage, face au large (+Z).
    static let gilliganBase = SIMD3<Float>(0, 0.1, 10)
    /// Centre de l'orbite 360°.
    static let orbitCenter = SIMD3<Float>(0, 1.5, 10)
    /// Point visé par la poussée : le front de Gilligan (sous le bord du chapeau).
    static let foreheadPoint = SIMD3<Float>(0, 2.32, 10.40)
    /// Rayon approximatif de l'île (pour les tests et le cadrage).
    static let islandRadius: Float = 14

    static func primitives(at t: Float) -> [GagPrimitive] {
        var out: [GagPrimitive] = []
        out.reserveCapacity(220)
        addSky(&out)
        addSea(&out, t)
        addIsland(&out)
        addPalms(&out, t)
        addHut(&out)
        addGilligan(&out, t)
        return out
    }

    // MARK: Décor

    private static func addSky(_ out: inout [GagPrimitive]) {
        // Soleil émissif loin derrière l'île.
        out.append(GagPrimitive(SIMD3(-60, 45, -150), SIMD3(14, 14, 14), SIMD3(1.0, 0.86, 0.45), emis: 3.0))
    }

    private static func addSea(_ out: inout [GagPrimitive], _ t: Float) {
        out.append(GagPrimitive(SIMD3(0, -0.6, 0), SIMD3(420, 0.4, 420), SIMD3(0.05, 0.32, 0.55), rough: 0.25, metal: 0.1))
        // Écume autour de l'île.
        for i in 0..<18 {
            let a = Float(i) / 18 * 2 * .pi + 0.2
            let r: Float = 15.2 + 0.6 * gagHash(i, 3)
            let bob = 0.06 * sin(t * 1.7 + Float(i))
            out.append(GagPrimitive(SIMD3(r * sin(a), -0.38 + bob, r * cos(a)), SIMD3(2.2, 0.08, 0.5),
                                    SIMD3(0.95, 0.97, 1.0), rot: SIMD3(0, a + .pi / 2, 0), rough: 0.6))
        }
    }

    private static func addIsland(_ out: inout [GagPrimitive]) {
        let sandC = SIMD3<Float>(0.93, 0.82, 0.58)
        for k in 0..<6 {
            let ry = Float(k) * .pi / 6
            out.append(GagPrimitive(SIMD3(0, -0.15, 0), SIMD3(28, 0.5, 11), sandC, rot: SIMD3(0, ry, 0), rough: 0.95))
        }
        out.append(GagPrimitive(SIMD3(0, 0.4, -2), SIMD3(14, 1.2, 12), SIMD3(0.25, 0.6, 0.25), rot: SIMD3(0, 0.3, 0), rough: 0.9))
        out.append(GagPrimitive(SIMD3(-3, 1.2, -4), SIMD3(7, 1.2, 6), SIMD3(0.18, 0.48, 0.2), rot: SIMD3(0, -0.4, 0), rough: 0.9))
    }

    /// Palmiers placés hors du cercle d'orbite (rayon 7 autour de orbitCenter) pour ne pas traverser la caméra.
    static let palmSpots: [SIMD3<Float>] = [
        SIMD3(-8, 0.1, 4), SIMD3(8.5, 0.1, 4.5), SIMD3(-9, 0.1, -3), SIMD3(5, 0.1, -7), SIMD3(10, 0.1, -1), SIMD3(-3.5, 0.1, 8.5),
    ]

    private static func addPalms(_ out: inout [GagPrimitive], _ t: Float) {
        let trunkC = SIMD3<Float>(0.45, 0.30, 0.15)
        let leafC = SIMD3<Float>(0.15, 0.55, 0.18)
        for (pi, base) in palmSpots.enumerated() {
            let lean = (gagHash(pi, 11) - 0.5) * 0.5
            var top = base
            for i in 0..<6 {
                let fi = Float(i)
                let p = base + SIMD3(lean * fi * fi * 0.06, 0.45 + fi * 0.9, 0)
                out.append(GagPrimitive(p, SIMD3(0.35 - fi * 0.02, 0.95, 0.35 - fi * 0.02), trunkC, rot: SIMD3(0, 0, -lean * fi * 0.12), rough: 0.9))
                top = p + SIMD3(0, 0.5, 0)
            }
            let sway = 0.08 * sin(t * 1.3 + Float(pi))
            for k in 0..<7 {
                let a = Float(k) / 7 * 2 * .pi + sway + Float(pi)
                let c = top + SIMD3(cos(a) * 1.1, -0.15, sin(a) * 1.1)
                out.append(GagPrimitive(c, SIMD3(2.2, 0.08, 0.5), leafC, rot: SIMD3(0, -a, -0.3), rough: 0.8))
            }
            for k in 0..<3 {
                let a = Float(k) * 2.1 + Float(pi)
                out.append(GagPrimitive(top + SIMD3(cos(a) * 0.25, -0.3, sin(a) * 0.25), SIMD3(0.26, 0.26, 0.26), SIMD3(0.35, 0.22, 0.1), rough: 0.7))
            }
        }
    }

    private static func addHut(_ out: inout [GagPrimitive]) {
        let wood = SIMD3<Float>(0.55, 0.38, 0.2)
        let thatch = SIMD3<Float>(0.8, 0.68, 0.35)
        out.append(GagPrimitive(SIMD3(-7, 1.0, 1), SIMD3(3, 1.8, 2.6), wood, rough: 0.9))
        out.append(GagPrimitive(SIMD3(-7, 2.35, 0.45), SIMD3(3.6, 0.2, 1.9), thatch, rot: SIMD3(0.5, 0, 0), rough: 0.95))
        out.append(GagPrimitive(SIMD3(-7, 2.35, 1.55), SIMD3(3.6, 0.2, 1.9), thatch, rot: SIMD3(-0.5, 0, 0), rough: 0.95))
        out.append(GagPrimitive(SIMD3(-7, 0.75, 2.31), SIMD3(0.8, 1.3, 0.05), SIMD3(0.2, 0.12, 0.06), rough: 0.9))
    }

    // MARK: Gilligan = Sam le toucan (placeholder)

    private struct Part {
        var p: SIMD3<Float>
        var s: SIMD3<Float>
        var c: SIMD3<Float>
        var rx: Float = 0
        var emis: Float = 0
    }

    /// Animation : léger dandinement ; yeux écarquillés en fin de poussée ; à l'agrippement,
    /// il bascule en arrière sur les fesses (rebond), les ailes tendues vers la caméra ; après le
    /// lâcher, il reste assis, ailes qui retombent.
    private static func addGilligan(_ out: inout [GagPrimitive], _ t: Float) {
        let S = GagSchedule.self
        let black = SIMD3<Float>(0.06, 0.06, 0.07)
        let white = SIMD3<Float>(0.97, 0.96, 0.92)
        let orange = SIMD3<Float>(1.0, 0.55, 0.1)
        let red = SIMD3<Float>(0.85, 0.12, 0.12)

        let fall = GagEasing.bounceOut.apply(gagRange(t, S.grabMoment - 0.05, S.buttImpact))
        let tilt = -0.55 * fall
        let drop = 0.45 * fall
        let reach = gagRange(t, S.drumCrash, S.grabMoment + 0.05) * (1 - gagRange(t, S.release, S.release + 0.35))
        let surprise = gagRange(t, 22.4, 22.9)
        let bob = t < S.drumCrash ? 0.03 * sin(t * 4) : 0
        let eyeS: Float = 0.15 * (1 + 0.45 * surprise)
        let pupS: Float = 0.07 * (1 - 0.35 * surprise)

        var parts: [Part] = [
            Part(p: SIMD3(-0.18, 0.25, 0), s: SIMD3(0.12, 0.5, 0.12), c: orange),
            Part(p: SIMD3(0.18, 0.25, 0), s: SIMD3(0.12, 0.5, 0.12), c: orange),
            Part(p: SIMD3(-0.18, 0.03, 0.12), s: SIMD3(0.22, 0.06, 0.32), c: orange),
            Part(p: SIMD3(0.18, 0.03, 0.12), s: SIMD3(0.22, 0.06, 0.32), c: orange),
            Part(p: SIMD3(0, 0.62, 0), s: SIMD3(0.62, 0.32, 0.5), c: SIMD3(0.92, 0.92, 0.88)),      // pantalon blanc
            Part(p: SIMD3(0, 1.15, 0), s: SIMD3(0.8, 0.8, 0.6), c: red),                           // polo rouge
            Part(p: SIMD3(0, 1.32, 0.31), s: SIMD3(0.3, 0.22, 0.03), c: SIMD3(0.95, 0.2, 0.2)),    // col
            Part(p: SIMD3(0, 2.05, 0.05), s: SIMD3(0.7, 0.68, 0.66), c: black),                    // tête
            Part(p: SIMD3(0, 2.0, 0.39), s: SIMD3(0.46, 0.38, 0.04), c: white),                    // joues
            Part(p: SIMD3(-0.14, 2.14, 0.42), s: SIMD3(eyeS, eyeS, 0.04), c: white),
            Part(p: SIMD3(0.14, 2.14, 0.42), s: SIMD3(eyeS, eyeS, 0.04), c: white),
            Part(p: SIMD3(-0.14, 2.14, 0.445), s: SIMD3(pupS, pupS, 0.03), c: black),
            Part(p: SIMD3(0.14, 2.14, 0.445), s: SIMD3(pupS, pupS, 0.03), c: black),
            Part(p: SIMD3(0, 1.9, 0.85), s: SIMD3(0.34, 0.3, 0.9), c: SIMD3(1.0, 0.72, 0.1)),      // bec
            Part(p: SIMD3(0, 2.0, 0.85), s: SIMD3(0.35, 0.07, 0.9), c: SIMD3(0.95, 0.35, 0.1)),    // bande du bec
            Part(p: SIMD3(0, 1.88, 1.33), s: SIMD3(0.2, 0.2, 0.1), c: black),                      // pointe
            Part(p: SIMD3(0, 2.62, 0.03), s: SIMD3(0.62, 0.26, 0.62), c: white),                   // chapeau (calotte)
            Part(p: SIMD3(0, 2.5, 0.03), s: SIMD3(0.92, 0.05, 0.92), c: white),                    // bord du chapeau
        ]
        // Ailes : le long du corps, puis tendues vers la caméra pendant l'agrippement.
        for side: Float in [-1, 1] {
            let rest = SIMD3<Float>(0.5 * side, 1.2, 0)
            let grab = SIMD3<Float>(0.42 * side, 1.62, 0.42)
            parts.append(Part(p: gagMix(rest, grab, reach), s: SIMD3(0.16, 0.75, 0.45), c: black, rx: -1.35 * reach))
            parts.append(Part(p: gagMix(rest, grab, reach) + SIMD3(0, -0.36 + 0.7 * reach, 0.05 + 0.3 * reach),
                              s: SIMD3(0.17, 0.12, 0.3), c: white, rx: -1.35 * reach))          // bout d'aile clair
        }

        let pivot = SIMD3<Float>(0, 0.55, 0)
        let c = cos(tilt), s = sin(tilt)
        for part in parts {
            let r = part.p - pivot
            let rot = SIMD3<Float>(r.x, r.y * c - r.z * s, r.y * s + r.z * c)
            let w = gilliganBase + pivot + rot + SIMD3(0, bob - drop, 0)
            out.append(GagPrimitive(w, part.s, part.c, rot: SIMD3(part.rx + tilt, 0, 0), rough: 0.6, emis: part.emis))
        }
    }
}
