// GlobeIsland.swift — île tropicale procédurale (mètres, Y vers le haut, mer à y = 0)
// avec une petite falaise, une chute d'eau qui tombe dans une anse reliée au lagon.
import Foundation
import simd

struct GlobeIslandModel {
    static let size: Float = 1600          // côté du terrain (m), centré sur l'origine
    static let n = 401                     // sommets par côté (4 m entre sommets)
    var heights: [Float] = []              // n*n, ligne par ligne (z puis x)
    var vertices: [Float] = []             // 6 floats / sommet : position, normale
    var indices: [UInt32] = []
    var wfVertices: [Float] = []           // 5 floats / sommet : position, s (le long), t (en travers)
    var wfTop = SIMD3<Float>(0, 0, 0)
    var wfBottom = SIMD3<Float>(0, 0, 0)
    var outward = SIMD2<Float>(0.819, 0.574)  // direction sortante de la falaise (vers la mer)
    var plateau: Float = 0
    var palmCount = 0
    var palmVertices: [Float] = []         // (jalon D : vide, les cocotiers sont des maillages texturés)
    var palmSpecs: [(base: SIMD3<Float>, height: Float, lean: SIMD3<Float>, seed: Int)] = []
    static let volcanoCenter = SIMD2<Float>(-90, -70)

    // Bruit de valeur déterministe (aucune dépendance, même rendu à chaque lancement).
    static func hash(_ x: Int32, _ y: Int32) -> Float {
        var h = UInt32(bitPattern: x &* 374761393 &+ y &* 668265263)
        h = (h ^ (h >> 13)) &* 1274126177
        h ^= h >> 16
        return Float(h & 0xFFFFFF) / Float(0xFFFFFF)
    }
    static func noise(_ x: Float, _ y: Float) -> Float {
        let xi = floor(x), yi = floor(y)
        let fx = x - xi, fy = y - yi
        let ux = fx * fx * (3 - 2 * fx), uy = fy * fy * (3 - 2 * fy)
        let ix = Int32(xi), iy = Int32(yi)
        let a = hash(ix, iy), b = hash(ix + 1, iy), c = hash(ix, iy + 1), d = hash(ix + 1, iy + 1)
        return gMix(gMix(a, b, ux), gMix(c, d, ux), uy)
    }
    static func fbm(_ x: Float, _ y: Float) -> Float {
        var s: Float = 0, a: Float = 0.5, px = x, py = y
        for _ in 0..<5 { s += a * noise(px, py); px = px * 2.03 + 11.7; py = py * 2.03 + 5.3; a *= 0.5 }
        return s
    }

    /// Relief naturel avant la falaise.
    static func natural(_ x: Float, _ z: Float) -> Float {
        let r = sqrt(x * x + z * z) / 440
        let dome = 38 * pow(max(0, 1 - r * r), 1.3)
        let px = x + 90, pz = z + 70
        // Jalon D : volcan à cratère (cône + creux) au lieu du simple sommet.
        let dv = sqrt(px * px + pz * pz)
        let cone = 250 * pow(max(0, 1 - dv / 330), 1.25)
        let crater = 48 * gSmooth(44, 10, dv)
        let peak = max(120 * exp(-(px * px + pz * pz) / (2 * 170 * 170)), cone - crater)
        let mask = gSmooth(1.15, 0.6, r)
        let nz = (fbm(x * 0.006 + 3.1, z * 0.006 + 7.7) * 2 - 1) * 16 * mask
        let land = dome + peak * mask + nz
        var sea = -2 - 28 * gSmooth(1.0, 2.2, r)
        let reef = exp(-pow((r - 1.48) / 0.06, 2))
        sea += 8.2 * reef * (0.8 + 0.4 * noise(x * 0.01, z * 0.01))
        return gMix(sea, land, gSmooth(1.22, 0.86, r))
    }

    static func make() -> GlobeIslandModel {
        var m = GlobeIslandModel()
        let dir = simd_normalize(m.outward)
        let perp = SIMD2<Float>(-dir.y, dir.x)
        // Lèvre de la falaise : premier point (en partant du centre) sous 34 m.
        var lip = SIMD2<Float>(0, 0)
        var t: Float = 0
        while t < 440 {
            let p = dir * t
            if t > 120 && natural(p.x, p.y) < 34 { lip = p; break }
            t += 2
        }
        if t >= 440 { lip = dir * 260 }
        let plateau = max(natural(lip.x, lip.y), 18)
        m.plateau = plateau
        let water: Float = -1.6

        func height(_ x: Float, _ z: Float) -> Float {
            var h = natural(x, z)
            let d = SIMD2<Float>(x, z) - lip
            let a = simd_dot(d, dir), b = abs(simd_dot(d, perp))
            // Falaise : plateau derrière la lèvre, chute raide sur ~8 m.
            let wc = gSmooth(48, 26, b) * gSmooth(-80, -45, a) * gSmooth(40, 14, a)
            if wc > 0 {
                let prof: Float
                if a < 0 { prof = max(h, plateau) - (b < 3 ? 1.2 * gSmooth(-60, -6, a) : 0) }
                else { prof = gMix(plateau, water, gSmooth(0, 8, a)) }
                h = gMix(h, prof, wc)
            }
            // Anse : chenal sous le niveau de la mer entre le pied de la chute et le lagon.
            if a > 2 {
                let wch = gSmooth(18, 9, b) * gSmooth(2, 8, a)
                h = gMix(h, min(h, water - 0.6 * gSmooth(9, 0, b)), wch)
            }
            return h
        }

        let n = GlobeIslandModel.n, size = GlobeIslandModel.size
        let step = size / Float(n - 1)
        m.heights = [Float](repeating: 0, count: n * n)
        for j in 0..<n {
            for i in 0..<n {
                let x = -size / 2 + Float(i) * step, z = -size / 2 + Float(j) * step
                m.heights[j * n + i] = height(x, z)
            }
        }
        m.vertices.reserveCapacity(n * n * 6)
        for j in 0..<n {
            for i in 0..<n {
                let x = -size / 2 + Float(i) * step, z = -size / 2 + Float(j) * step
                let h = m.heights[j * n + i]
                let hl = m.heights[j * n + max(i - 1, 0)], hr = m.heights[j * n + min(i + 1, n - 1)]
                let hd = m.heights[max(j - 1, 0) * n + i], hu = m.heights[min(j + 1, n - 1) * n + i]
                let nrm = simd_normalize(SIMD3<Float>(hl - hr, 2 * step, hd - hu))
                m.vertices += [x, h, z, nrm.x, nrm.y, nrm.z]
            }
        }
        m.indices.reserveCapacity((n - 1) * (n - 1) * 6)
        for j in 0..<(n - 1) {
            for i in 0..<(n - 1) {
                let a = UInt32(j * n + i), b = a + 1, c = a + UInt32(n), d = c + 1
                m.indices += [a, c, b, b, c, d]
            }
        }
        // Ruban de la chute d'eau : de la lèvre (plateau) jusqu'à la mer, légère parabole.
        let top3 = SIMD3<Float>(lip.x, plateau + 0.35, lip.y)
        let dir3 = SIMD3<Float>(dir.x, 0, dir.y), perp3 = SIMD3<Float>(perp.x, 0, perp.y)
        let segs = 48
        let width: Float = 9
        let drop = plateau + 0.35 - water - 0.2
        for k in 0...segs {
            let s = Float(k) / Float(segs)
            let c = top3 + dir3 * (1.0 + 9.0 * sqrt(s)) - SIMD3<Float>(0, drop * s, 0)
            let w = width * (0.8 + 0.5 * s)
            let l = c - perp3 * (w / 2), r = c + perp3 * (w / 2)
            m.wfVertices += [l.x, l.y, l.z, s, 0, r.x, r.y, r.z, s, 1]
        }
        m.wfTop = top3 + dir3 * 1.0
        m.wfBottom = top3 + dir3 * 10.0 - SIMD3<Float>(0, drop, 0)
        m.makePalms(lip: lip)
        return m
    }

    /// Cocotiers procéduraux (tronc courbé + palmes tombantes) sur les zones basses et plates.
    mutating func makePalms(lip: SIMD2<Float>) {
        let up = SIMD3<Float>(0, 1, 0)
        var placed = 0
        var k: Int32 = 0
        func tri(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ col: SIMD3<Float>, _ nIn: SIMD3<Float>? = nil) {
            var n = nIn ?? simd_normalize(simd_cross(b - a, c - a))
            if n.y < -0.2 && nIn == nil { n = -n }
            for p in [a, b, c] { palmVertices += [p.x, p.y, p.z, n.x, n.y, n.z, col.x, col.y, col.z] }
        }
        while placed < 90 && k < 4000 {
            k += 1
            let ang = GlobeIslandModel.hash(k, 11) * 2 * .pi
            let rr = sqrt(GlobeIslandModel.hash(k, 23)) * 430
            let x = cos(ang) * rr, z = sin(ang) * rr
            let h = heightAt(x, z)
            if h < 0.9 || h > 14 { continue }
            let sx = heightAt(x + 4, z) - heightAt(x - 4, z), sz = heightAt(x, z + 4) - heightAt(x, z - 4)
            if sqrt(sx * sx + sz * sz) / 8 > 0.35 { continue }
            if simd_length(SIMD2<Float>(x, z) - lip) < 30 { continue }
            placed += 1
            palmCount = placed
            let base = SIMD3<Float>(x, h - 0.3, z)
            let H = 8 + GlobeIslandModel.hash(k, 31) * 6
            let la = GlobeIslandModel.hash(k, 41) * 2 * .pi
            let lean = SIMD3<Float>(cos(la), 0, sin(la)) * (0.15 + 0.25 * GlobeIslandModel.hash(k, 43))
            func trunk(_ t: Float) -> SIMD3<Float> { base + up * (H * t) + lean * (H * t * t) }
            palmSpecs.append((base: base, height: H, lean: lean, seed: Int(k)))
            continue
            let seg = 8, sides = 6
            let bark = SIMD3<Float>(0.33, 0.25, 0.17) * (0.8 + 0.4 * GlobeIslandModel.hash(k, 47))
            for i in 0..<seg {
                let t0 = Float(i) / Float(seg), t1 = Float(i + 1) / Float(seg)
                let c0 = trunk(t0), c1 = trunk(t1)
                let r0 = 0.38 - 0.18 * t0, r1 = 0.38 - 0.18 * t1
                for j in 0..<sides {
                    let a0 = Float(j) / Float(sides) * 2 * .pi, a1 = Float(j + 1) / Float(sides) * 2 * .pi
                    let d0 = SIMD3<Float>(cos(a0), 0, sin(a0)), d1 = SIMD3<Float>(cos(a1), 0, sin(a1))
                    let p00 = c0 + d0 * r0, p01 = c0 + d1 * r0, p10 = c1 + d0 * r1, p11 = c1 + d1 * r1
                    let n = simd_normalize(d0 + d1)
                    tri(p00, p10, p01, bark, n); tri(p01, p10, p11, bark, n)
                }
            }
            let top = trunk(1)
            let fronds = 9
            let green = SIMD3<Float>(0.10, 0.27, 0.05) * (0.8 + 0.4 * GlobeIslandModel.hash(k, 53))
            for f in 0..<fronds {
                let fa = Float(f) / Float(fronds) * 2 * .pi + GlobeIslandModel.hash(k, 61) * 2
                let dir = SIMD3<Float>(cos(fa), 0, sin(fa))
                let side = SIMD3<Float>(-dir.z, 0, dir.x)
                let L = 4.5 + GlobeIslandModel.hash(k &+ Int32(f), 67) * 1.5
                let steps = 6
                for sI in 0..<steps {
                    let s0 = Float(sI) / Float(steps), s1 = Float(sI + 1) / Float(steps)
                    func spine(_ s: Float) -> SIMD3<Float> { top + dir * (L * s) + up * (1.3 * s - 3.2 * s * s) }
                    let w0 = 0.9 * sin(.pi * min(s0 + 0.08, 1)), w1 = 0.9 * sin(.pi * min(s1 + 0.08, 1))
                    let a = spine(s0), b = spine(s1)
                    let al = a - side * w0 - up * (0.25 * w0), ar = a + side * w0 - up * (0.25 * w0)
                    let bl = b - side * w1 - up * (0.25 * w1), br = b + side * w1 - up * (0.25 * w1)
                    tri(a, b, al, green); tri(al, b, bl, green)
                    tri(a, ar, b, green); tri(ar, br, b, green)
                }
            }
        }
    }

    /// Hauteur du terrain (interpolation bilinéaire) en coordonnées monde.
    func heightAt(_ x: Float, _ z: Float) -> Float {
        let n = GlobeIslandModel.n, size = GlobeIslandModel.size
        let fx = (x + size / 2) / size * Float(n - 1), fz = (z + size / 2) / size * Float(n - 1)
        if fx < 0 || fz < 0 || fx >= Float(n - 1) || fz >= Float(n - 1) { return -30 }
        let i = Int(fx), j = Int(fz), tx = fx - Float(i), tz = fz - Float(j)
        let a = heights[j * n + i], b = heights[j * n + i + 1], c = heights[(j + 1) * n + i], d = heights[(j + 1) * n + i + 1]
        return gMix(gMix(a, b, tx), gMix(c, d, tx), tz)
    }
}
