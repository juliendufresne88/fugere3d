// Banc « saccades des immeubles qui tombent » (30 nov 2026).
// Reproduit la logique de position de Renderer.placeFallingApartments / aptRange
// avec les vraies caméras du cœur C (balancement du menu, tremblement en partie),
// à 60 images/s, et mesure le mouvement à l'écran de chaque immeuble.
// Mode "avant" : cache de bornes invalidé à 0,002 près + période liée à la course courante.
// Mode "apres" : bornes gardées stables (seul un vrai changement de caméra > 15 % les remplace).
// Mesure principale : mouvement en Y MONDE (le tremblement voulu de la caméra est exclu).
import Foundation
import simd

func hash(_ n: Int) -> Float {
    var x = UInt32(bitPattern: Int32(truncatingIfNeeded: n &* 1_103_515_245 &+ 12345))
    x ^= x >> 16; x = x &* 0x7feb352d; x ^= x >> 15
    return Float(x) * (1.0 / 4294967295.0)
}
func m4(_ a: [Float]) -> float4x4 { float4x4(columns: (SIMD4(a[0],a[1],a[2],a[3]),SIMD4(a[4],a[5],a[6],a[7]),SIMD4(a[8],a[9],a[10],a[11]),SIMD4(a[12],a[13],a[14],a[15]))) }
func viewProj(eye: [Float], target: [Float], fov: Float, aspect: Float, proj: [Float]?) -> float4x4 {
    var v = [Float](repeating: 0, count: 16), p = [Float](repeating: 0, count: 16), o = [Float](repeating: 0, count: 16)
    let up: [Float] = [0, 1, 0]
    bf_mat4_look_at(&v, eye, target, up)
    if let proj { p = proj } else { bf_mat4_perspective(&p, fov, aspect, 0.12, 160) }
    bf_mat4_mul(&o, p, v)
    return m4(o)
}

final class Sim {
    let fixed: Bool
    var cache: [Int: (top: Float, bot: Float, sig: Float)] = [:]
    init(fixed: Bool) { self.fixed = fixed }
    func range(_ m: float4x4, key: Int, near: Bool) -> (top: Float, bot: Float) {
        let sig = m.columns.0.x + m.columns.1.y * 7
        if let c = cache[key], abs(c.sig - sig) < 0.002 { return (c.top, c.bot) }
        func solveY(_ x: Float, _ z: Float, _ k: Float) -> Float? {
            let a = m.columns.1.y - k * m.columns.1.w
            let b = m.columns.0.y * x + m.columns.2.y * z + m.columns.3.y - k * (m.columns.0.w * x + m.columns.2.w * z + m.columns.3.w)
            if abs(a) < 1e-6 { return nil }
            return -b / a
        }
        let xs: [Float] = near ? [-14.6, -11.2, 11.2, 14.6] : [-30, -16, 16, 30]
        let zs: [Float] = near ? [-7.5, -13.0] : [-22, -38]
        let hMax: Float = near ? 15.5 : 20.0
        var bot: Float = 1e9, top: Float = -1e9
        for x in xs { for z in zs {
            if let yb = solveY(x, z, -1) { bot = min(bot, yb) }
            if let yt = solveY(x, z, 1) { top = max(top, yt) }
        } }
        var r = (top: top + 1.0, bot: bot - hMax - 2.0)
        if !(r.top.isFinite && r.bot.isFinite) || r.top - r.bot < 12 { r = near ? (20.0, -9.0 - hMax) : (24.0, -13.0 - hMax) }
        if fixed {
            /* Après : marge de balancement, et bornes gardées tant que la caméra ne change pas vraiment
               (balancement du menu, tremblement) ; seul un vrai changement (> 15 % de la course) les remplace. */
            r = (top: r.top + 1.5, bot: r.bot - 1.5)
            if let c = cache[key] {
                let tr = max(8, c.top - c.bot)
                if abs(r.top - c.top) < 0.15 * tr && abs(r.bot - c.bot) < 0.15 * tr {
                    cache[key] = (c.top, c.bot, sig)
                    return (c.top, c.bot)
                }
            }
        }
        cache[key] = (r.top, r.bot, sig)
        return r
    }
    /// Renvoie (y monde du centre, génération) de la voie i.
    func lane(_ i: Int, time: Float, m: float4x4, key: Int, near: Bool) -> (Float, Int, Float) {
        let r = range(m, key: key, near: near)
        let travel = max(8, r.top - r.bot)
        func fallPeriod(_ g: Int) -> Float {
            let k = 0.68 + 0.72 * hash((i &+ 5) &* 977 &+ g &* 131 &+ (near ? 31 : 7))
            return travel / max(0.4, (near ? 2.1 : 2.0) * k)
        }
        var acc: Float = 0, gen = 0
        var guess = max(0, Int(time / (travel / 2.05)) - 2)
        if guess > 0 {
            var t0: Float = 0
            for g in 0..<guess { t0 += fallPeriod(g) }
            while guess > 0 && t0 > time { guess -= 1; t0 -= fallPeriod(guess) }
            acc = t0; gen = guess
        }
        while acc + fallPeriod(gen) <= time && gen < 100000 { acc += fallPeriod(gen); gen += 1 }
        let period = fallPeriod(gen)
        let frac = min(1, max(0, period > 0.001 ? (time - acc) / period : 0))
        return (r.top + (r.bot - r.top) * frac, gen, frac)
    }
}

struct Stats { var frames = 0; var stalls = 0; var backward = 0; var jumps = 0; var worst: Float = 0; var expected: Float = 0 }

/// scenario 0 = menu (balancement caméra), 1 = partie (tremblement à chaque effondrement / ligne)
func run(_ fixed: Bool, scenario: Int, seconds: Float) -> Stats {
    let sim = Sim(fixed: fixed)
    var st = Stats()
    let dt: Float = 1.0 / 60.0
    let lanes = scenario == 0 ? 7 : 6
    let near = scenario == 1
    var prev = [(Float, Int)](repeating: (0, -1), count: lanes)
    var shake: Float = 0
    var playEye = [Float](repeating: 0, count: 3), playTarget = [Float](repeating: 0, count: 3), playUp = [Float](repeating: 0, count: 3)
    var fov: Float = 42
    var proj = [Float](repeating: 0, count: 16)
    var field = BfRect(x: 600, y: 60, w: 520, h: 1000)
    bf_camera_playfield(nil, 1728, 1117, &field, &playEye, &playTarget, &playUp, &fov, &proj)
    var t: Float = 0
    var sumSpeed: Float = 0
    while t < seconds {
        t += dt
        if scenario == 1 {
            // effondrement / lignes toutes les 8 s (tremblement 1.0 qui décroît de 0,0011/ms comme le cœur)
            if Int(t / 8) != Int((t - dt) / 8) { shake = 1.0 }
            shake = max(0, shake - dt * 1000 * 0.0011)
        }
        let m: float4x4
        if scenario == 0 {
            let yaw = sin(t * 0.35) * 0.08
            let eye: [Float] = [sin(yaw) * 24, 11.5 + sin(t * 0.8) * 0.25, cos(yaw) * 24]
            m = viewProj(eye: eye, target: [0, 9, 0], fov: 38, aspect: 1728.0 / 1117.0, proj: nil)
        } else {
            var e = playEye
            e[0] += sin(t * 47 + 1.3) * shake * 0.35
            e[1] += cos(t * 53 + 0.7) * shake * 0.25
            m = viewProj(eye: e, target: playTarget, fov: fov, aspect: 1728.0 / 1117.0, proj: proj)
        }
        let key = (scenario == 0 ? 0 : 2) * 2 + (near ? 1 : 0)
        for i in 0..<lanes {
            let side: Float = (i % 2 == 0) ? -1 : 1
            let pz: Float = near ? -10 : -30
            let px: Float = side * (near ? 12.8 : 23)
            let (y, gen, _) = sim.lane(i, time: t, m: m, key: key, near: near)
            _ = (px, pz)
            let sy = y   // y monde du centre de l'immeuble
            if prev[i].1 == gen && t > 1 {
                let d = prev[i].0 - sy        // > 0 : descend à l'écran
                st.frames += 1
                sumSpeed += d
                let exp = st.frames > 0 ? sumSpeed / Float(st.frames) : d
                if d < 0 { st.backward += 1 }
                if abs(d) < 0.25 * abs(exp) { st.stalls += 1 }
                if abs(d) > 4 * abs(exp) { st.jumps += 1 }
                st.worst = max(st.worst, abs(d))
                st.expected = exp
            }
            prev[i] = (sy, gen)
        }
    }
    return st
}

let secs = Float(CommandLine.arguments.count > 1 ? Double(CommandLine.arguments[1]) ?? 600 : 600)
var ok = true
for sc in 0...1 {
    let a = run(false, scenario: sc, seconds: secs), b = run(true, scenario: sc, seconds: secs)
    let name = sc == 0 ? "menu (caméra qui se balance)" : "partie (tremblement à chaque effondrement)"
    func line(_ s: Stats, _ tag: String) -> String {
        String(format: "  %@ : %d images-immeuble, arrêts %d (%.1f %%), reculs %d, sauts >4x %d, pire déplacement %.4f unités monde/image (normal %.4f)",
               tag, s.frames, s.stalls, 100 * Float(s.stalls) / Float(max(1, s.frames)), s.backward, s.jumps, s.worst, s.expected)
    }
    print("\(name), \(Int(secs)) s à 60 i/s :")
    print(line(a, "AVANT"))
    print(line(b, "APRES"))
    if b.backward > 0 || b.jumps > 0 || b.stalls > b.frames / 200 { ok = false }
}
print(ok ? "SACCADES_OK" : "SACCADES_ECHEC")
exit(ok ? 0 : 1)
