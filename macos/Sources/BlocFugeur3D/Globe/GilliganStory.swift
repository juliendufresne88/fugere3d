// GilliganStory.swift — Tetris Gilligan, jalon D : scène continue (même scène Metal que le globe)
// arrivée sur l'île à la chute d'eau → gags de lentille en vol stationnaire → plage des naufragés →
// séisme + subduction (l'île s'enfonce) → Sam s'étire en radeau et sauve tout le monde PENDANT
// l'engloutissement → 360° autour du radeau → débarquement sur le banc de sable au bébé cocotier →
// 360° autour de Sam qui redevient toucan → la caméra lui frappe les fesses, tombe dans le sable → noir.
// Pur calcul (aucun Metal) : déterministe pour un temps donné, testé par tests-story/main.swift.
//
// Points d'accroche pour les autres modules :
//   • personnages : contrib/personnages/v2 (Mardàmanger) : maillages TGM1 texturés + morph radeau de Sam (SamRadeau) ;
//     le morph radeau de Sam vient de SamRadeau (v2) : déformation continue des sommets, 5 ancres pour les passagers.
//   • audio : StoryCue.hook = nom du son attendu de contrib/audio ; `fallback` = son synthé existant.
//   • particules : fumée/cendres = passe « smoke » placeholder du renderer (u.volcano / u.story).
import Foundation
import simd

// MARK: - Petits outils

@inline(__always) func stT(_ p: SIMD3<Float>) -> float4x4 {
    var m = matrix_identity_float4x4
    m.columns.3 = SIMD4<Float>(p.x, p.y, p.z, 1)
    return m
}
@inline(__always) func stS(_ s: SIMD3<Float>) -> float4x4 { float4x4(diagonal: SIMD4<Float>(s.x, s.y, s.z, 1)) }
@inline(__always) func stRot(_ axis: SIMD3<Float>, _ a: Float) -> float4x4 { float4x4(simd_quatf(angle: a, axis: simd_normalize(axis))) }
@inline(__always) func stRange(_ t: Float, _ a: Float, _ b: Float) -> Float { b <= a ? (t >= b ? 1 : 0) : min(1, max(0, (t - a) / (b - a))) }
@inline(__always) func stEase(_ x: Float) -> Float { let t = min(1, max(0, x)); return t * t * (3 - 2 * t) }
@inline(__always) func stEaseIn(_ x: Float) -> Float { let t = min(1, max(0, x)); return t * t * t }
@inline(__always) func stMix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ k: Float) -> SIMD3<Float> { a + (b - a) * k }
@inline(__always) func stXYZ(_ v: SIMD4<Float>) -> SIMD3<Float> { SIMD3<Float>(v.x, v.y, v.z) }
func stBounceOut(_ x0: Float) -> Float {
    let x = min(1, max(0, x0)), n: Float = 7.5625, d: Float = 2.75
    if x < 1 / d { return n * x * x }
    if x < 2 / d { let y = x - 1.5 / d; return n * y * y + 0.75 }
    if x < 2.5 / d { let y = x - 2.25 / d; return n * y * y + 0.9375 }
    let y = x - 2.625 / d; return n * y * y + 0.984375
}
func stPoint(_ m: float4x4, _ p: SIMD3<Float>) -> SIMD3<Float> { stXYZ(m * SIMD4<Float>(p.x, p.y, p.z, 1)) }
func stHash(_ i: Int, _ k: Int) -> Float {
    var h = UInt32(truncatingIfNeeded: i &* 374761393 &+ k &* 668265263)
    h = (h ^ (h >> 13)) &* 1274126177
    h ^= h >> 16
    return Float(h & 0xFFFFFF) / Float(0xFFFFFF)
}

// MARK: - Matériaux (couches des tableaux de textures CC0, voir CREDITS-GILLIGAN.md)

enum StMat {
    static let sand: Float = 0, wetSand: Float = 1, jungle: Float = 2, rock: Float = 3, bark: Float = 4
    static let leaf: Float = 5, fabric: Float = 6, skin: Float = 7, fleece: Float = 8, planks: Float = 9
    static let lava: Float = 10, glossy: Float = 11
    static let layerCount = 10
    static let files = ["00", "01", "02", "03", "04", "05", "06", "07", "08", "09"]
}

// MARK: - Construction de maillages (12 flottants / sommet : position, normale, uv, teinte, matériau)

struct StRange: Sendable, Hashable { var start: Int; var count: Int }

struct StMeshBuilder {
    var v: [Float] = []
    var vertexCount: Int { v.count / 12 }

    mutating func add(_ p: SIMD3<Float>, _ n: SIMD3<Float>, _ uv: SIMD2<Float>, _ c: SIMD3<Float>, _ mat: Float) {
        v += [p.x, p.y, p.z, n.x, n.y, n.z, uv.x, uv.y, c.x, c.y, c.z, mat]
    }

    /// Surface paramétrique (u, v) ∈ [0,1]² → (position, normale).
    mutating func surface(_ su: Int, _ sv: Int, _ c: SIMD3<Float>, _ mat: Float, uvRep: SIMD2<Float> = SIMD2(1, 1),
                          _ f: (Float, Float) -> (SIMD3<Float>, SIMD3<Float>)) {
        for j in 0..<sv {
            for i in 0..<su {
                let u0 = Float(i) / Float(su), u1 = Float(i + 1) / Float(su)
                let v0 = Float(j) / Float(sv), v1 = Float(j + 1) / Float(sv)
                let a = f(u0, v0), b = f(u1, v0), cc = f(u0, v1), d = f(u1, v1)
                let ua = SIMD2(u0, v0) * uvRep, ub = SIMD2(u1, v0) * uvRep, uc = SIMD2(u0, v1) * uvRep, ud = SIMD2(u1, v1) * uvRep
                add(a.0, a.1, ua, c, mat); add(b.0, b.1, ub, c, mat); add(d.0, d.1, ud, c, mat)
                add(a.0, a.1, ua, c, mat); add(d.0, d.1, ud, c, mat); add(cc.0, cc.1, uc, c, mat)
            }
        }
    }

    mutating func ellipsoid(_ center: SIMD3<Float>, _ radii: SIMD3<Float>, rot: float4x4 = matrix_identity_float4x4,
                            seg: Int = 24, _ c: SIMD3<Float>, _ mat: Float, uvRep: SIMD2<Float> = SIMD2(2, 1),
                            bump: ((SIMD3<Float>) -> Float)? = nil) {
        surface(seg, max(4, seg * 2 / 3), c, mat, uvRep: uvRep) { u, vv in
            let th = u * 2 * .pi, ph = vv * .pi
            let n0 = SIMD3<Float>(sin(ph) * cos(th), cos(ph), sin(ph) * sin(th))
            let k = 1 + (bump?(n0) ?? 0)
            let p = center + stXYZ(rot * SIMD4(n0 * radii * k, 0))
            let n = simd_normalize(stXYZ(rot * SIMD4(n0 / radii, 0)))
            return (p, n)
        }
    }

    /// Tube le long d'une courbe (tronc, palme, bûche), extrémités ouvertes.
    mutating func tube(sides: Int, segs: Int, _ c: SIMD3<Float>, _ mat: Float, uvRep: SIMD2<Float>,
                       path: (Float) -> SIMD3<Float>, radius: (Float) -> Float) {
        surface(sides, segs, c, mat, uvRep: uvRep) { u, s in
            let p = path(s)
            let e: Float = 0.01
            var t = path(min(1, s + e)) - path(max(0, s - e))
            if simd_length(t) < 1e-6 { t = SIMD3(0, 1, 0) }
            t = simd_normalize(t)
            var ref = SIMD3<Float>(0, 0, 1)
            if abs(simd_dot(ref, t)) > 0.9 { ref = SIMD3(1, 0, 0) }
            let n1 = simd_normalize(simd_cross(t, ref)), n2 = simd_cross(t, n1)
            let a = u * 2 * .pi
            let nn = n1 * cos(a) + n2 * sin(a)
            return (p + nn * radius(s), nn)
        }
    }

    /// Boîte texturée (planches de la cabane).
    mutating func box(_ center: SIMD3<Float>, _ half: SIMD3<Float>, rot: float4x4 = matrix_identity_float4x4,
                      _ c: SIMD3<Float>, _ mat: Float, uvPerM: Float = 0.5) {
        let axes: [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)] = [
            (SIMD3(1, 0, 0), SIMD3(0, 0, -1), SIMD3(0, 1, 0)), (SIMD3(-1, 0, 0), SIMD3(0, 0, 1), SIMD3(0, 1, 0)),
            (SIMD3(0, 1, 0), SIMD3(1, 0, 0), SIMD3(0, 0, -1)), (SIMD3(0, -1, 0), SIMD3(1, 0, 0), SIMD3(0, 0, 1)),
            (SIMD3(0, 0, 1), SIMD3(1, 0, 0), SIMD3(0, 1, 0)), (SIMD3(0, 0, -1), SIMD3(-1, 0, 0), SIMD3(0, 1, 0)),
        ]
        for (n, a, b) in axes {
            let ha = simd_length(a * half), hb = simd_length(b * half), hn = simd_length(n * half)
            func P(_ x: Float, _ y: Float) -> SIMD3<Float> { center + stXYZ(rot * SIMD4(n * hn + a * (x * ha) + b * (y * hb), 0)) }
            let wn = simd_normalize(stXYZ(rot * SIMD4(n, 0)))
            let uvA = 2 * ha * uvPerM, uvB = 2 * hb * uvPerM
            let p00 = P(-1, -1), p10 = P(1, -1), p11 = P(1, 1), p01 = P(-1, 1)
            add(p00, wn, SIMD2(0, uvB), c, mat); add(p10, wn, SIMD2(uvA, uvB), c, mat); add(p11, wn, SIMD2(uvA, 0), c, mat)
            add(p00, wn, SIMD2(0, uvB), c, mat); add(p11, wn, SIMD2(uvA, 0), c, mat); add(p01, wn, SIMD2(0, 0), c, mat)
        }
    }

    /// Cocotier texturé : tronc (écorce de palmier), palmes à folioles (feuille), noix de coco.
    mutating func palm(base: SIMD3<Float>, height H: Float, lean: SIMD3<Float>, seed: Int, scale: Float = 1, fronds: Int = 9) {
        let up = SIMD3<Float>(0, 1, 0)
        func trunk(_ t: Float) -> SIMD3<Float> { base + up * (H * t) + lean * (H * t * t) }
        let barkTint = SIMD3<Float>(1, 1, 1) * (0.85 + 0.3 * stHash(seed, 47))
        tube(sides: 10, segs: 8, barkTint, StMat.bark, uvRep: SIMD2(1, max(1, H / 1.2)), path: trunk) { t in (0.36 - 0.16 * t) * scale }
        let top = trunk(1)
        let leafTint = SIMD3<Float>(0.85, 1.0, 0.75) * (0.8 + 0.35 * stHash(seed, 53))
        for f in 0..<fronds {
            let fa = Float(f) / Float(fronds) * 2 * .pi + stHash(seed, 61) * 2
            let dir = SIMD3<Float>(cos(fa), 0, sin(fa)), side = SIMD3<Float>(-dir.z, 0, dir.x)
            let L = (4.5 + stHash(seed &+ f, 67) * 1.5) * scale
            let lift = (1.1 + 0.5 * stHash(seed &+ f, 71)) * scale
            func spine(_ s: Float) -> SIMD3<Float> { top + dir * (L * s) + up * (lift * s - 3.0 * scale * s * s) }
            tube(sides: 4, segs: 6, SIMD3(0.7, 0.75, 0.45), StMat.bark, uvRep: SIMD2(1, 3), path: spine) { s in (0.07 - 0.05 * s) * scale }
            let n = 16
            for k in 0..<n {
                let s = 0.1 + 0.9 * Float(k) / Float(n - 1)
                let p = spine(s)
                let s2 = min(1, s + 0.02)
                let tdir = simd_normalize(spine(s2) - spine(max(0, s - 0.02)))
                for sgn: Float in [-1, 1] {
                    let lw = (1.25 * sin(.pi * min(1, s * 0.95 + 0.05)) + 0.2) * scale
                    let out = simd_normalize(side * sgn - up * 0.45 + tdir * 0.35)
                    let tip = p + out * lw
                    let wv = tdir * (0.09 * scale)
                    let nrm = simd_normalize(simd_cross(out, tdir) * sgn + up * 0.3)
                    add(p - wv, nrm, SIMD2(0, 0), leafTint, StMat.leaf); add(p + wv, nrm, SIMD2(0, 1), leafTint, StMat.leaf)
                    add(tip, nrm, SIMD2(1, 0.5), leafTint, StMat.leaf)
                    let mid = p + out * (lw * 0.5) + up * (0.05 * scale)
                    add(p + wv, nrm, SIMD2(0, 1), leafTint, StMat.leaf); add(mid + wv * 0.6, nrm, SIMD2(0.5, 0.9), leafTint, StMat.leaf)
                    add(tip, nrm, SIMD2(1, 0.5), leafTint, StMat.leaf)
                }
            }
        }
        for k in 0..<3 {
            let a = Float(k) * 2.1 + Float(seed)
            ellipsoid(top + SIMD3(cos(a) * 0.28, -0.32, sin(a) * 0.28) * scale, SIMD3(repeating: 0.2 * scale), seg: 10,
                      SIMD3(0.45, 0.32, 0.2), StMat.bark, uvRep: SIMD2(1, 1))
        }
    }
}

// MARK: - Disposition de la scène (calculée une fois à partir de l'île du globe)

struct StLayout: Sendable {
    var center = SIMD3<Float>(0, 0, 0)        // centre de l'île (axe de bascule)
    var beach = SIMD3<Float>(0, 0, 0)         // Bp : plage des naufragés (au ras de l'eau)
    var f = SIMD3<Float>(0, 0, 1)             // vers le large depuis la plage
    var r = SIMD3<Float>(1, 0, 0)             // le long du rivage
    var patch = SIMD3<Float>(0, 0, 0)         // P : banc de sable restant (bébé cocotier)
    var raftSpot = SIMD3<Float>(0, 0, 0)      // R : radeau au large
    var dock = SIMD3<Float>(0, 0, 0)          // D : radeau accosté au banc
    var samSpot = SIMD3<Float>(0, 0, 0)       // Sam debout sur le banc à la fin
    var crater = SIMD3<Float>(0, 0, 0)        // sommet du volcan (repère île)
    var hut = SIMD3<Float>(0, 0, 0)
    var waterfall = SIMD3<Float>(0, 0, 0)

    static func make(island: GlobeIslandModel) -> StLayout {
        var L = StLayout()
        let o = simd_normalize(island.outward)
        let a: Float = 0.62                                   // plage à ~35° de la chute d'eau
        let d = SIMD2<Float>(o.x * cos(a) - o.y * sin(a), o.x * sin(a) + o.y * cos(a))
        var t: Float = 150
        while t < 700 { if island.heightAt(d.x * t, d.y * t) < 0.55 { break }; t += 1 }
        let bp = d * (t - 4)
        L.beach = SIMD3(bp.x, max(0.3, island.heightAt(bp.x, bp.y)), bp.y)
        L.f = simd_normalize(SIMD3(d.x, 0, d.y))
        L.r = simd_normalize(simd_cross(L.f, SIMD3(0, 1, 0)))
        L.center = SIMD3(0, 0, 0)
        L.patch = SIMD3(L.beach.x, 0, L.beach.z) + L.f * 34 + L.r * 10
        L.raftSpot = SIMD3(L.beach.x, 0, L.beach.z) + L.f * 70 - L.r * 16
        L.dock = L.patch + L.f * 5.6
        L.samSpot = L.patch + L.f * 1.4
        do { let dx = (L.f.x * 1.4) / 4.8, dz = (L.f.z * 1.4) / 4.0; L.samSpot.y = L.patch.y - 0.3 + 0.65 * (max(0, 1 - dx * dx - dz * dz)).squareRoot() - 0.03 }
        let cx = GlobeIslandModel.volcanoCenter
        L.crater = SIMD3(cx.x, island.heightAt(cx.x + 30, cx.y), cx.y)
        L.hut = L.beach - L.f * 16 + L.r * 11
        L.hut.y = island.heightAt(L.hut.x, L.hut.z)
        L.waterfall = (island.wfTop + island.wfBottom) * 0.5
        return L
    }
}

// MARK: - Chronologie

enum StoryPhase: Int, CaseIterable, Sendable, CustomStringConvertible {
    case arrival, hover, beach, quake, raftOrbit, disembark, samOrbit, buttBonk, fadeOut, finished
    var description: String {
        ["arrivee-ile", "vol-stationnaire-gags", "plage-naufrages", "seisme-sauvetage", "orbite-radeau",
         "debarquement-banc", "orbite-sam", "coup-de-fesses", "fondu-noir", "fin"][rawValue]
    }
}

struct StoryCue: Sendable {
    var time: Float
    var hook: String               // son attendu de contrib/audio
    var fallback: GagAudioEvent?   // son synthé existant (GagAudio) en attendant
}

enum StoryTimeline {
    static let starts: [Float] = [0, 10, 20, 23, 37, 43, 48, 53, 56]
    static let total: Float = 57
    static let lensStart: Float = 10, lensEnd: Float = 20
    static let quakeStart: Float = 23
    static let stretchStart: Float = 24, stretchEnd: Float = 26
    static let hopStart: Float = 26, hopGap: Float = 0.4, hopDur: Float = 0.6
    static let raftLeave: Float = 28.4, raftArrive: Float = 33
    static let sinkStart: Float = 26.4, sinkEnd: Float = 37
    static let sinkDepth: Float = 330
    static let dockStart: Float = 43, dockEnd: Float = 45.5
    static let hop2Start: Float = 45.6, hop2Gap: Float = 0.45
    static let unstretchStart: Float = 48.2, unstretchEnd: Float = 50.6
    static let bonk: Float = 54.2
    static let sandHit: Float = 55.1

    static func phase(at s: Float) -> StoryPhase {
        if s >= total { return .finished }
        var p = StoryPhase.arrival
        for (i, st) in starts.enumerated() where s >= st { p = StoryPhase(rawValue: i)! }
        return p
    }

    static let cues: [StoryCue] = {
        var c: [StoryCue] = []
        for g in GagSchedule.audioCues where g.time < 10 {
            if case .rotorStart = g.event { continue }
            c.append(StoryCue(time: lensStart + g.time, hook: "gag-lentille", fallback: g.event))
        }
        c.append(StoryCue(time: quakeStart, hook: "seisme", fallback: .drumCrash))
        c.append(StoryCue(time: quakeStart + 0.3, hook: "volcan-eruption", fallback: .windGust))
        c.append(StoryCue(time: stretchStart, hook: "etirement-sam", fallback: .whoosh))
        c.append(StoryCue(time: stretchEnd, hook: "radeau-pret", fallback: .wandSparkle))
        for i in 0..<5 { c.append(StoryCue(time: hopStart + Float(i) * hopGap + hopDur, hook: "saut-radeau", fallback: .featherPuff)) }
        c.append(StoryCue(time: sinkStart, hook: "subduction", fallback: .drumCrash))
        c.append(StoryCue(time: 31, hook: "subduction", fallback: .windGust))
        c.append(StoryCue(time: 34, hook: "subduction", fallback: .drumCrash))
        for i in 0..<8 { c.append(StoryCue(time: 37.4 + Float(i) * 0.7, hook: "fete-percussion", fallback: .drumHit(index: i))) }
        for i in 0..<5 { c.append(StoryCue(time: hop2Start + Float(i) * hop2Gap + hopDur, hook: "saut-banc", fallback: .featherPuff)) }
        c.append(StoryCue(time: unstretchStart, hook: "retour-toucan", fallback: .whoosh))
        c.append(StoryCue(time: unstretchEnd, hook: "retour-toucan", fallback: .wandSparkle))
        c.append(StoryCue(time: 53.6, hook: "approche-camera", fallback: .drumHit(index: 6)))
        c.append(StoryCue(time: 53.9, hook: "approche-camera", fallback: .drumHit(index: 7)))
        c.append(StoryCue(time: bonk, hook: "camera-coup", fallback: .bonk))
        c.append(StoryCue(time: bonk + 0.05, hook: "sam-cri", fallback: .gilliganYelp))
        c.append(StoryCue(time: bonk + 0.2, hook: "camera-coup", fallback: .buttThump))
        c.append(StoryCue(time: bonk + 0.45, hook: "camera-chute", fallback: .cameraDrop))
        c.append(StoryCue(time: sandHit, hook: "camera-sable", fallback: .sandThud))
        c.append(StoryCue(time: 56, hook: "fondu", fallback: .fadeOut))
        return c.sorted { $0.time < $1.time }
    }()

    /// Sons de contrib/audio (Madame Proprette, TgSfxPlayer) calés sur l'histoire.
    static let sfx: [(time: Float, action: TgSfxAction)] = [
        (0.0, .start(.atmosphereWind, volume: 0.9, fadeIn: 0.5)),
        (1.5, .start(.oceanWaves, volume: 0.8, fadeIn: 4)),
        (4.0, .start(.waterfall, volume: 0.5, fadeIn: 4)),
        (6.0, .setVolume(.atmosphereWind, volume: 0.3, ramp: 4)),
        (20.0, .stop(.atmosphereWind, fadeOut: 3)),
        (23.0, .trigger(.tectonicCrack, volume: 1)),
        (23.0, .start(.earthquakeRumble, volume: 1, fadeIn: 0.3)),
        (23.3, .trigger(.volcanoEruption, volume: 1)),
        (23.3, .start(.volcanoRumble, volume: 0.9, fadeIn: 1.5)),
        (24.0, .trigger(.samRaftStretch, volume: 1)),
        (26.4, .trigger(.islandSinking, volume: 1)),
        (29.0, .trigger(.tectonicCrack, volume: 0.8)),
        (31.0, .trigger(.islandSinking, volume: 0.8)),
        (34.0, .trigger(.tectonicCrack, volume: 0.6)),
        (35.0, .stop(.waterfall, fadeOut: 2)),
        (37.0, .stop(.earthquakeRumble, fadeOut: 3)),
        (37.0, .setVolume(.volcanoRumble, volume: 0.4, ramp: 3)),
        (43.0, .stop(.volcanoRumble, fadeOut: 4)),
        (45.6, .trigger(.landing, volume: 1)),
        (48.2, .trigger(.samToToucan, volume: 1)),
        (bonk, .trigger(.cameraButtKick, volume: 1)),
        (56.0, .stopAll(fadeOut: 1.0)),
    ]
    /// Accroches couvertes par contrib/audio : on ne joue alors pas le son synthé de secours.
    static let hooksCoveredBySfx: Set<String> = ["seisme", "volcan-eruption", "etirement-sam", "subduction", "saut-banc", "retour-toucan", "camera-coup", "fondu"]
}

// MARK: - Image de l'histoire

enum StMeshKey: Hashable, Sendable {
    case patch, babyPalm
}

/// Un personnage v2 (contrib/personnages/v2, maillage TGM1 texturé) à dessiner.
struct StPerso {
    var id: PersoID
    var world: float4x4      // repère monde du personnage (échelle comprise)
    var time: Float          // temps de l'animation de repos
    var morph: Float         // Sam : 0 = toucan, 1 = radeau
    var pos: SIMD3<Float>    // pour le choix du LOD
}

struct StDrawReq {
    var key: StMeshKey
    var model: float4x4
    var tint: SIMD3<Float>
    var mat: Float          // -1 = matériau des sommets
    var emis: Float
}

struct StoryFrame {
    var time: Float = 0
    var phase: StoryPhase = .arrival
    var eye = SIMD3<Float>(0, 100, 100)
    var target = SIMD3<Float>(0, 0, 0)
    var up = SIMD3<Float>(0, 1, 0)
    var roll: Float = 0
    var fovDeg: Float = 50
    var fade: Float = 0
    var fadeWhite = false
    var islandModel = matrix_identity_float4x4
    var sink: Float = 0
    var quake: Float = 0
    var eruption: Float = 0
    var fissure: Float = 0
    var lensTime: Float? = nil
    var samMorph: Float = 0           // 0 = toucan debout, 1 = radeau
    var raftPos = SIMD3<Float>(0, 0, 0)
    var samPos = SIMD3<Float>(0, 0, 0)
    var castaways: [SIMD3<Float>] = []
    var draws: [StDrawReq] = []
    var persos: [StPerso] = []
}

enum GilliganStory {
    static let charScale: Float = 0.8
    static let humans: [PersoID] = [.capitaine, .professeur, .ginger, .maryAnn, .danielSan]
    /// Repères des 5 ancres du radeau-Sam (repère modèle de Sam, morph = 1), fournis par SamRadeau au chargement.
    /// Vide = places de secours `seatsRaft`.
    nonisolated(unsafe) static var raftAnchors: [PersoID: float4x4] = [:]
    static func seat(_ i: Int) -> float4x4 {
        if let a = raftAnchors[humans[i]] { return a }
        return stT(seatsRaft[i] / charScale)
    }
    /// Repère monde de Sam en radeau (sans saut ni tangage).
    static func raftWorld(_ raft: SIMD3<Float>, _ L: StLayout) -> float4x4 {
        stT(raft) * stRot(SIMD3(0, 1, 0), raftYaw(L)) * stS(SIMD3(repeating: charScale))
    }

    // Repère île (bascule + enfoncement) : la plage s'enfonce en premier, l'île glisse vers l'intérieur.
    static func sinkAmount(_ s: Float) -> Float {
        let k = stRange(s, StoryTimeline.sinkStart, StoryTimeline.sinkEnd)
        return StoryTimeline.sinkDepth * k * k
    }
    static func islandModel(_ s: Float, _ L: StLayout) -> float4x4 {
        let k = stRange(s, StoryTimeline.sinkStart, StoryTimeline.sinkEnd)
        let sink = sinkAmount(s)
        let tilt = 0.10 * stEase(k * 1.3)
        let slide = 70 * k * k
        let q = quakeAmount(s)
        let jit = SIMD3<Float>(sin(s * 23.0), sin(s * 31.0) * 0.5, cos(s * 19.0)) * (0.35 * q)
        let axis = simd_cross(SIMD3<Float>(0, 1, 0), L.f)
        return stT(-L.f * slide - SIMD3(0, sink, 0) + jit) * stT(L.center) * stRot(axis, tilt) * stT(-L.center)
    }
    static func quakeAmount(_ s: Float) -> Float {
        stRange(s, StoryTimeline.quakeStart, StoryTimeline.quakeStart + 0.4) * (1 - stRange(s, StoryTimeline.sinkEnd - 1.5, StoryTimeline.sinkEnd + 1))
    }

    static func raftPosition(_ s: Float, _ L: StLayout) -> SIMD3<Float> {
        let shore = SIMD3(L.beach.x, 0, L.beach.z) + L.f * 4.5
        var p: SIMD3<Float>
        if s < StoryTimeline.raftLeave { p = shore }
        else if s < StoryTimeline.dockStart {
            p = stMix(shore, L.raftSpot, stEase(stRange(s, StoryTimeline.raftLeave, StoryTimeline.raftArrive)))
        } else {
            p = stMix(L.raftSpot, L.dock, stEase(stRange(s, StoryTimeline.dockStart, StoryTimeline.dockEnd)))
        }
        p.y = 0.05 + 0.06 * sin(s * 1.8)
        return p
    }
    static func raftYaw(_ L: StLayout) -> Float { atan2(L.f.x, L.f.z) + .pi }

    static func samMorph(_ s: Float) -> Float {
        stEase(stRange(s, StoryTimeline.stretchStart, StoryTimeline.stretchEnd)) * (1 - stEase(stRange(s, StoryTimeline.unstretchStart, StoryTimeline.unstretchEnd)))
    }

    static let seatsRaft: [SIMD3<Float>] = [SIMD3(-0.6, 0.24, -1.1), SIMD3(0.6, 0.24, -1.1), SIMD3(-0.65, 0.24, 0.35), SIMD3(0.65, 0.24, 0.35), SIMD3(0, 0.24, 1.5)]
    static func patchSpots(_ L: StLayout) -> [SIMD3<Float>] {
        let base = L.patch - L.f * 1.6
        return [base - L.r * 2.2, base - L.r * 1.1, base, base + L.r * 1.1, base - L.r * 0.5 + L.f * 1.1].map { onPatch($0, L) }
    }
    /// Pieds posés sur le dôme du banc de sable (ellipsoïde centre y −0,3, rayons 4,8 × 0,65 × 4,0) : plus de lévitation.
    static func onPatch(_ p: SIMD3<Float>, _ L: StLayout) -> SIMD3<Float> {
        let dx = (p.x - L.patch.x) / 4.8, dz = (p.z - L.patch.z) / 4.0
        let y = -0.3 + 0.65 * (max(0, 1 - dx * dx - dz * dz)).squareRoot() - 0.03
        return SIMD3(p.x, L.patch.y + y, p.z)
    }
    static func beachSpots(_ L: StLayout) -> [SIMD3<Float>] {
        (0..<5).map { i in L.beach - L.f * 1.5 + L.r * (Float(i) - 2.5) * 1.5 }
    }
    static func patchLift(_ s: Float) -> Float { -2.2 + 2.2 * stEase(stRange(s, StoryTimeline.sinkStart + 1, StoryTimeline.sinkStart + 5)) }

    // MARK: Caméra

    private struct Pose { var eye: SIMD3<Float>; var target: SIMD3<Float>; var fov: Float; var roll: Float = 0 }
    private static func mix(_ a: Pose, _ b: Pose, _ k: Float) -> Pose {
        Pose(eye: stMix(a.eye, b.eye, k), target: stMix(a.target, b.target, k), fov: a.fov + (b.fov - a.fov) * k, roll: a.roll + (b.roll - a.roll) * k)
    }
    private static func bez(_ p0: SIMD3<Float>, _ p1: SIMD3<Float>, _ p2: SIMD3<Float>, _ p3: SIMD3<Float>, _ u: Float) -> SIMD3<Float> {
        let v = 1 - u
        return p0 * (v * v * v) + p1 * (3 * v * v * u) + p2 * (3 * v * u * u) + p3 * (u * u * u)
    }
    private static func angleOf(_ d: SIMD3<Float>) -> Float { atan2(d.x, d.z) }
    private static func orbit(_ c: SIMD3<Float>, _ radius: Float, _ h: Float, _ a: Float) -> SIMD3<Float> { c + SIMD3(sin(a) * radius, h, cos(a) * radius) }

    static func hoverPose(_ s: Float, _ L: StLayout) -> (SIMD3<Float>, SIMD3<Float>) {
        let sway = SIMD3<Float>(sin(s * 0.9) * 0.6, sin(s * 1.3) * 0.35, cos(s * 0.7) * 0.4)
        return (L.beach + L.f * 78 + SIMD3(0, 22, 0) + L.r * 12 + sway, L.beach + SIMD3(0, 9, 0) - L.f * 90)
    }

    private static func segment(_ k: Int, _ s: Float, _ L: StLayout, _ raft: SIMD3<Float>, _ sam: SIMD3<Float>) -> Pose {
        let up = SIMD3<Float>(0, 1, 0)
        let (hE, hT) = hoverPose(s, L)
        let beachE = L.beach + L.f * 10 + up * 2.3 + L.r * 2.5
        let beachT = L.beach + up * 1.2 - L.f * 1.5
        let wideE = L.beach + L.f * 150 + up * 60 + L.r * 95
        let wideT = L.beach - L.f * 170 + up * 45
        let trackE = raft + L.f * 30 + up * 11 + L.r * 22
        let trackT = stMix(raft + up * 1.0, L.center + up * 20, 0.3)
        switch k {
        case 0: // arrivée : du nuage au-dessus de l'île jusqu'au vol stationnaire, une seule courbe
            let u = stEase(stRange(s, 0, 10))
            let p0 = L.center + up * 1500 + L.f * 260
            let p1 = L.center + up * 700 + L.f * 650 - L.r * 380
            let p2 = L.beach + L.f * 260 + up * 90 + L.r * 140
            let eye = bez(p0, p1, p2, hE, u)
            let tgt = stMix(L.center + up * 40, hT, stEase(stRange(s, 2, 9.5)))
            return Pose(eye: eye, target: tgt, fov: 55 - 10 * u)
        case 1: return Pose(eye: hE, target: hT, fov: 45)
        case 2: return mix(Pose(eye: hE, target: hT, fov: 45), Pose(eye: beachE, target: beachT, fov: 48), stEase(stRange(s, 20, 23)))
        case 3: // séisme + sauvetage : plan large sur l'île qui s'enfonce, puis on suit le radeau
            let w = mix(Pose(eye: beachE, target: beachT, fov: 48), Pose(eye: wideE, target: wideT, fov: 52), stEase(stRange(s, 23.2, 28.5)))
            return mix(w, Pose(eye: trackE, target: trackT, fov: 50), stEase(stRange(s, 29.5, 32.5)))
        case 4:
            let a0 = angleOf(trackE - raft)
            let a = a0 + 2 * .pi * stEase(stRange(s, 37, 43))
            let c = raft + up * 1.1
            return Pose(eye: orbit(c, 9 + 25 * (1 - stEase(stRange(s, 37, 39))), 3.4 + 8 * (1 - stEase(stRange(s, 37, 39))), a), target: c, fov: 46)
        case 5:
            return Pose(eye: L.patch + L.f * 15 + L.r * 10 + up * 5, target: stMix(raft, L.patch, 0.6) + up * 0.9, fov: 46)
        case 6:
            let c = sam + up * 0.95
            let a0 = angleOf((L.patch + L.f * 15 + L.r * 10) - sam)
            var a1 = angleOf(L.f)
            while a1 < a0 { a1 += 2 * .pi }
            a1 += 2 * .pi
            let k7 = stEase(stRange(s, 48, 53))
            let rad = 7 - 3.5 * k7
            return Pose(eye: orbit(c, rad, 1.8 - 0.6 * k7, a0 + (a1 - a0) * k7), target: c, fov: 44)
        default:
            let behind = sam + L.f * 3.5 + up * 1.2
            let butt = sam + SIMD3(0, 0.55, 0) + L.f * 0.32
            let hitE = sam + L.f * 0.62 + up * 0.62
            if s < StoryTimeline.bonk {
                let k = stEaseIn(stRange(s, 53, StoryTimeline.bonk))
                return Pose(eye: stMix(behind, hitE, k), target: stMix(sam + up * 0.95, butt, k), fov: 44 - 8 * k)
            }
            // choc : recul, culbute, chute sur le côté dans le sable
            let k = stBounceOut(stRange(s, StoryTimeline.bonk + 0.15, StoryTimeline.sandHit))
            let rec = stEase(stRange(s, StoryTimeline.bonk, StoryTimeline.bonk + 0.15))
            let a = stMix(hitE, hitE + L.f * 0.6 + up * 0.25, rec)
            let sandE = sam + L.f * 1.9 + L.r * 0.7 + up * 0.14
            let sandT = sam + L.f * 2.2 + L.r * 3.5 + up * 0.08
            return Pose(eye: stMix(a, sandE, k), target: stMix(butt, sandT, k), fov: 36 - 6 * k, roll: 1.2 * k)
        }
    }

    /// Vérification seulement : TG_PORTRAIT=<0…5> (ordre PersoID) cadre un personnage de face ; TG_PORTRAIT_SIDE=-1 inverse.
    nonisolated(unsafe) static var portrait: Int? = ProcessInfo.processInfo.environment["TG_PORTRAIT"].flatMap { Int($0) }
    /// Vérification seulement : TG_STORY_FREEZE=<s> fige l'histoire à s secondes (captures avant/après au même cadrage).
    nonisolated(unsafe) static var freeze: Float? = ProcessInfo.processInfo.environment["TG_STORY_FREEZE"].flatMap { Float($0) }
    nonisolated(unsafe) static var portraitSide: Float = Float(ProcessInfo.processInfo.environment["TG_PORTRAIT_SIDE"] ?? "1") ?? 1

    static func frame(s: Float, layout L: StLayout) -> StoryFrame {
        var f = StoryFrame()
        f.time = s
        f.phase = StoryTimeline.phase(at: s)
        f.islandModel = islandModel(s, L)
        f.sink = sinkAmount(s)
        f.quake = quakeAmount(s)
        f.eruption = stRange(s, StoryTimeline.quakeStart + 0.3, StoryTimeline.quakeStart + 2.5) * (1 - stRange(s, 40, 46))
        f.fissure = stEase(stRange(s, StoryTimeline.quakeStart + 0.5, StoryTimeline.sinkStart + 1))
        f.samMorph = samMorph(s)
        f.lensTime = LensWindow.lensTime(story: s)   // correctif durée lentille : vol stationnaire + tambours, ailes, sable, noir
        let raft = raftPosition(s, L)
        f.raftPos = raft
        f.samPos = samPosition(s, L, raft)

        // Caméra : segments enchaînés + fondus de 1,5 s entre segments (aucune coupe).
        let starts = StoryTimeline.starts
        var k = 0
        for (i, st) in starts.enumerated() where s >= st { k = i }
        k = min(k, 8)
        var pose = segment(k, s, L, raft, f.samPos)
        let blend: Float = k >= 7 ? 0.8 : 1.5
        if k > 0 && k != 1 && s < starts[k] + blend {
            let prev = segment(k - 1, s, L, raft, f.samPos)
            pose = mix(prev, pose, stEase((s - starts[k]) / blend))
        }
        // secousses : séisme, coup de fesses, chute
        var shake = SIMD3<Float>(sin(s * 37), sin(s * 41 + 1), cos(s * 29)) * (0.45 * f.quake)
        let hit = 1 - stRange(s, StoryTimeline.bonk, StoryTimeline.bonk + 0.35)
        if s >= StoryTimeline.bonk { shake += SIMD3(sin(s * 60), cos(s * 53), 0) * (0.06 * hit) }
        let sand = 1 - stRange(s, StoryTimeline.sandHit, StoryTimeline.sandHit + 0.3)
        if s >= StoryTimeline.sandHit { shake += SIMD3(0, sin(s * 70), 0) * (0.03 * sand) }
        f.eye = pose.eye + shake
        f.target = pose.target + shake * 0.6
        f.fovDeg = pose.fov
        f.roll = pose.roll + sin(s * 27) * 0.02 * f.quake
        let fw = simd_normalize(f.target - f.eye)
        var right = simd_cross(fw, SIMD3(0, 1, 0))
        if simd_length(right) < 1e-4 { right = SIMD3(1, 0, 0) }
        right = simd_normalize(right)
        let up0 = simd_cross(right, fw)
        f.up = simd_normalize(up0 * cos(f.roll) + right * sin(f.roll))
        // fondus : sortie du nuage (blanc) et noir final
        if s < 1.6 { f.fade = 1 - s / 1.6; f.fadeWhite = true }
        if s >= 56 { f.fade = stRange(s, 56, 57); f.fadeWhite = false }

        f.persos = characters(s, L, raft, f)
        f.draws = []
        f.castaways = castawayPositions(s, L, raft, f.islandModel)
        // banc de sable + bébé cocotier : restent quand l'île s'enfonce autour
        let lift = patchLift(s)
        f.draws.append(StDrawReq(key: .patch, model: stT(L.patch + SIMD3(0, lift, 0)), tint: SIMD3(1, 1, 1), mat: -1, emis: 0))
        f.draws.append(StDrawReq(key: .babyPalm, model: stT(L.patch + SIMD3(0, lift + 0.3, 0) + L.r * 2.4 - L.f * 0.4), tint: SIMD3(1, 1, 1), mat: -1, emis: 0))
        return f
    }

    static func samPosition(_ s: Float, _ L: StLayout, _ raft: SIMD3<Float>) -> SIMD3<Float> {
        let im = islandModel(s, L)
        let start = stPoint(im, L.beach + L.r * 4.2 - L.f * 1.2)
        if s < StoryTimeline.stretchStart { return start }
        if s < StoryTimeline.unstretchStart {
            return stMix(start, raft, stEase(stRange(s, StoryTimeline.stretchStart, StoryTimeline.stretchStart + 1.2)))
        }
        return stMix(raft, L.samSpot, stEase(stRange(s, StoryTimeline.unstretchStart, StoryTimeline.unstretchEnd)))
    }

    static func castawayPositions(_ s: Float, _ L: StLayout, _ raft: SIMD3<Float>, _ im: float4x4) -> [SIMD3<Float>] {
        let beach = beachSpots(L), patch = patchSpots(L)
        let raftM = raftWorld(raft, L)
        return (0..<5).map { i in
            let h1 = StoryTimeline.hopStart + Float(i) * StoryTimeline.hopGap
            let h2 = StoryTimeline.hop2Start + Float(i) * StoryTimeline.hop2Gap
            let onBeach = stPoint(im, beach[i])
            let seat = stXYZ((raftM * seat(i)).columns.3)
            if s < h1 { return onBeach }
            if s < h1 + StoryTimeline.hopDur {
                let k = stRange(s, h1, h1 + StoryTimeline.hopDur)
                return stMix(onBeach, seat, k) + SIMD3(0, 2.2 * sin(.pi * k), 0)
            }
            if s < h2 { return seat }
            if s < h2 + StoryTimeline.hopDur {
                let k = stRange(s, h2, h2 + StoryTimeline.hopDur)
                return stMix(seat, patch[i], k) + SIMD3(0, 1.6 * sin(.pi * k), 0)
            }
            return patch[i]
        }
    }

    // MARK: Personnages (contrib/personnages v2 : maillages TGM1 texturés, dessinés par GilliganPersoGPU)

    static func characters(_ s: Float, _ L: StLayout, _ raft: SIMD3<Float>, _ f: StoryFrame) -> [StPerso] {
        var out: [StPerso] = []
        out.reserveCapacity(6)
        let pos = castawayPositions(s, L, raft, f.islandModel)
        let sea = atan2(L.f.x, L.f.z)
        let sc = stS(SIMD3(repeating: charScale))
        for (i, id) in humans.enumerated() {
            var yaw = sea                                         // face au large (caméra en mer)
            if s >= StoryTimeline.hopStart + Float(i) * StoryTimeline.hopGap { yaw = sea + .pi * 0.5 * sin(s * 0.6 + Float(i)) * 0.3 }
            if s >= StoryTimeline.hop2Start + Float(i) * StoryTimeline.hop2Gap + StoryTimeline.hopDur { yaw = sea }  // regardent Sam
            // joie sur le radeau et en voyant le coup de fesses : petits bonds
            var bounce: Float = 0
            if s > 37 && s < 43 { bounce = 0.18 * max(0, sin(s * 7 + Float(i) * 1.3)) }
            if s > StoryTimeline.bonk + 0.2 && s < 56 { bounce = 0.22 * max(0, sin(s * 9 + Float(i))) }
            // sur le radeau : posés sur l'ancre (orientée avec le radeau)
            let h1 = StoryTimeline.hopStart + Float(i) * StoryTimeline.hopGap + StoryTimeline.hopDur
            let h2 = StoryTimeline.hop2Start + Float(i) * StoryTimeline.hop2Gap
            if s >= h1 && s < h2 {
                let a = seat(i)
                var rot = a; rot.columns.3 = SIMD4(0, 0, 0, 1)
                let sway = stRot(SIMD3(0, 1, 0), 0.25 * sin(s * 0.6 + Float(i)))
                let root = stT(pos[i] + SIMD3(0, bounce, 0)) * stRot(SIMD3(0, 1, 0), raftYaw(L)) * rot * sway * sc
                out.append(StPerso(id: id, world: root, time: s + Float(i) * 0.37, morph: 0, pos: pos[i]))
                continue
            }
            let root = stT(pos[i] + SIMD3(0, bounce, 0)) * stRot(SIMD3(0, 1, 0), yaw) * sc
            out.append(StPerso(id: id, world: root, time: s + Float(i) * 0.37, morph: 0, pos: pos[i]))
        }
        // Sam : debout → radeau → debout ; saut + main aux fesses après le coup
        let sam = f.samPos
        var samYaw = sea
        if s >= StoryTimeline.stretchStart { samYaw = raftYaw(L) }
        if s >= StoryTimeline.unstretchStart { samYaw = raftYaw(L) + (sea + .pi - raftYaw(L)) * stEase(stRange(s, StoryTimeline.unstretchStart, StoryTimeline.unstretchEnd)) }
        var jump: Float = 0, pitch: Float = 0
        if s >= StoryTimeline.bonk {
            let k = stRange(s, StoryTimeline.bonk, StoryTimeline.bonk + 0.8)
            jump = 1.1 * sin(.pi * k)
            pitch = -0.45 * sin(.pi * k)
        }
        let root = stT(sam + SIMD3(0, jump, 0)) * stRot(SIMD3(0, 1, 0), samYaw) * stRot(SIMD3(1, 0, 0), pitch) * sc
        out.append(StPerso(id: .sam, world: root, time: s, morph: f.samMorph, pos: sam))
        return out
    }
}
