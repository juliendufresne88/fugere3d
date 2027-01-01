import AVFoundation
import AppKit
import CoreText
import Foundation
import simd

/// Éclat de glace pilée pour le générique d'intro (position déjà animée).
struct IceShard {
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
}

/// Intro en code : carton « Krackhead Productions », puis titre « Bloc Fugère 3D »
/// en blocs de glace qui tombent, s'assemblent, puis tournent autour de l'axe X
/// horizontal (gauche-droite). Une seule note de guitare électrique à l'assemblage.
/// Aucune rotation autour de l'axe vertical Y pour le titre.
@MainActor
final class IceIntroController {
    static let creditDuration: Float = 3.0
    static let fallDuration: Float = 4.4
    static let rotateDuration: Float = 5.2

    private(set) var elapsed: Float = 0
    private(set) var active = false
    private var guitarPlayed = false
    private var guitar: AVAudioPlayer?
    private var onDone: (() -> Void)?
    private var creditShards: [PlannedShard] = []
    private var titleShards: [PlannedShard] = []

    private struct PlannedShard {
        var tx: Float
        var ty: Float
        var tz: Float
        var drop: Float
        var delay: Float
        var lrx: Float
        var lry: Float
        var lrz: Float
        var sx: Float
        var sy: Float
        var sz: Float
        var rgb: SIMD3<Float>
        var rough: Float
        var metal: Float
        var emis0: Float
        var transparent: Bool
        var seed: UInt32
    }

    func start(done: @escaping () -> Void) {
        onDone = done
        elapsed = 0
        active = true
        guitarPlayed = false
        creditShards = planLines(["Krackhead", "Productions"], worldW: 13.6, worldH: 6.2, credit: true)
        titleShards = planLines(["Bloc Fugère", "3D"], worldW: 20.8, worldH: 7.4)
        loadGuitar()
    }

    func skip() {
        finish()
    }

    func tick(_ dt: Float) {
        guard active else { return }
        elapsed += min(0.10, max(0, dt))
        let assembledAt = Self.creditDuration + Self.fallDuration
        if !guitarPlayed, elapsed >= assembledAt - 0.04 {
            playGuitarOnce()
            guitarPlayed = true
        }
        if elapsed >= assembledAt + Self.rotateDuration {
            finish()
        }
    }

    func shards() -> [IceShard] {
        var out: [IceShard] = []
        let ct = elapsed
        if ct < Self.creditDuration + 0.85 {
            var fade: Float = 1
            if ct > Self.creditDuration {
                fade = max(0, 1 - (ct - Self.creditDuration) / 0.85)
            }
            let fallP = min(1, max(0, ct / 1.35))
            // Le carton crédit n'applique aucune rotation de groupe.
            out += realize(creditShards, fallProgress: fallP, rotateX: 0, fade: fade, sparkleT: ct)
        }
        let t0 = Self.creditDuration - 0.25
        if ct >= t0 {
            let lt = ct - t0
            let fallP = min(1, max(0, lt / Self.fallDuration))
            // Axe X uniquement (horizontal, gauche-droite). Pas d'axe Y.
            var rotateX: Float = 0
            if fallP >= 0.999 {
                rotateX = (lt - Self.fallDuration) * 0.85
            }
            let fade: Float = min(1, max(0, lt / 0.28))
            out += realize(titleShards, fallProgress: fallP, rotateX: rotateX, fade: fade, sparkleT: ct)
        }
        return out
    }

    private func finish() {
        guard active else { return }
        active = false
        guitar?.stop()
        guitar = nil
        let cb = onDone
        onDone = nil
        cb?()
    }

    private func realize(_ src: [PlannedShard], fallProgress: Float, rotateX: Float, fade: Float, sparkleT: Float) -> [IceShard] {
        if fade <= 0.01 { return [] }
        let c = cos(rotateX)
        let s = sin(rotateX)
        var out: [IceShard] = []
        out.reserveCapacity(src.count)
        for p in src {
            let local = max(0, min(1, (fallProgress - p.delay) / max(0.001, 1 - p.delay)))
            let e = local * local * (3 - 2 * local)
            let bounce = (local >= 1) ? 0 : (sin(local * Float.pi) * (1 - local) * 0.12)
            var x = p.tx
            var y = p.ty + p.drop * (1 - e) + bounce
            var z = p.tz
            // Rotation de groupe autour de X seulement : x reste, y/z tournent.
            if rotateX != 0 {
                let yr = y * c - z * s
                let zr = y * s + z * c
                y = yr
                z = zr
            }
            let twinkle = 0.5 + 0.5 * sin(sparkleT * 7.5 + Float(p.seed) * 0.017)
            var rgb = p.rgb * fade
            let emis = (p.emis0 + twinkle * 0.35) * fade
            // Orientation locale figée des éclats (glace irrégulière), pas une rotation du titre.
            // L'orientation de groupe (rotateX) s'ajoute sur l'axe X uniquement.
            out.append(IceShard(
                x: x, y: y, z: z,
                rx: p.lrx + rotateX, ry: p.lry, rz: p.lrz,
                sx: p.sx, sy: p.sy, sz: p.sz,
                rgb: rgb, rough: p.rough, metal: p.metal, emis: emis,
                transparent: p.transparent
            ))
        }
        return out
    }

    private func planLines(_ lines: [String], worldW: Float, worldH: Float, credit: Bool = false) -> [PlannedShard] {
        let pw = 720
        let ph = 240
        var bitmap = [UInt8](repeating: 0, count: pw * ph)
        let ok = bitmap.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(
                data: raw.baseAddress,
                width: pw,
                height: ph,
                bitsPerComponent: 8,
                bytesPerRow: pw,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            ctx.translateBy(x: 0, y: CGFloat(ph))
            ctx.scaleBy(x: 1, y: -1)
            ctx.setFillColor(gray: 0, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: pw, height: ph))
            ctx.setFillColor(gray: 1, alpha: 1)
            let n = max(lines.count, 1)
            let maxTextW = CGFloat(pw) - 36
            func lineWidth(_ text: String, _ size: CGFloat) -> CGFloat {
                let f = CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
                let attr = NSAttributedString(string: text, attributes: [.font: f])
                let line = CTLineCreateWithAttributedString(attr)
                return CTLineGetBoundsWithOptions(line, [.useGlyphPathBounds]).width
            }
            var fontSize = min(96, (CGFloat(ph) / CGFloat(n + 1)) * 0.85)
            while fontSize > 16 {
                if lines.allSatisfy({ lineWidth($0, fontSize) <= maxTextW }) { break }
                fontSize -= 1
            }
            let font = CTFontCreateWithName("Helvetica-Bold" as CFString, fontSize, nil)
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: NSColor.white,
                .paragraphStyle: paragraph
            ]
            let lineH = CGFloat(ph) / CGFloat(n)
            for (i, text) in lines.enumerated() {
                let attr = NSAttributedString(string: text, attributes: attrs)
                let line = CTLineCreateWithAttributedString(attr)
                let b = CTLineGetBoundsWithOptions(line, [.useGlyphPathBounds])
                let y = lineH * (CGFloat(i) + 0.5) - b.midY
                let x = CGFloat(pw) * 0.5 - b.midX
                ctx.textPosition = CGPoint(x: x, y: y)
                CTLineDraw(line, ctx)
            }
            return true
        }
        if !ok { return [] }

        var planned: [PlannedShard] = []
        /* Carton crédit : un cube plus petit par échantillon, peu de jitter et
           de rotation, contraste plus clair — même lisibilité que Windows/Linux. */
        let step = 2
        let jitter: Float = credit ? 0.035 : 0.16
        let spin: Float = credit ? 0.18 : 0.7
        let zJitter: Float = credit ? 0.08 : 0.22
        for y in stride(from: 0, to: ph, by: step) {
            for x in stride(from: 0, to: pw, by: step) {
                let v = bitmap[y * pw + x]
                if v < 48 { continue }
                let u = (Float(x) / Float(pw - 1) - 0.5) * worldW
                let w = (0.5 - Float(y) / Float(ph - 1)) * worldH
                let seed = UInt32(x * 131 + y * 17 + Int(v) * 9 + planned.count * 3)
                let bits = credit ? 1 : 2 + Int(hash01(seed) * 1.7)
                for k in 0..<bits {
                    let s2 = seed &+ UInt32(k * 97)
                    let jx = (hash01(s2) - 0.5) * jitter
                    let jy = (hash01(s2 &+ 3) - 0.5) * jitter
                    let jz = (hash01(s2 &+ 7) - 0.5) * zJitter
                    let edge = hash01(s2 &+ 11)
                    let sz = credit ? (0.048 + edge * 0.028) : (0.11 + edge * 0.16)
                    let icy = SIMD3<Float>(
                        credit ? 0.90 + hash01(s2 &+ 13) * 0.10 : 0.72 + hash01(s2 &+ 13) * 0.26,
                        credit ? 0.95 + hash01(s2 &+ 17) * 0.05 : 0.90 + hash01(s2 &+ 17) * 0.10,
                        credit ? 1.0 : 0.98
                    )
                    let frost = !credit && hash01(s2 &+ 19) < 0.22
                    let rgb: SIMD3<Float> = frost ? SIMD3(0.93, 0.97, 1.0) : icy
                    let trans = hash01(s2 &+ 23) > 0.38
                    let delay = 0.04 * abs(u) / max(worldW, 1) + hash01(s2 &+ 29) * 0.38
                    let scaleXY: Float = credit ? 0.28 : 0.8
                    let scaleBase: Float = credit ? 0.82 : 0.7
                    let scaleZ: Float = credit ? 0.30 : 0.8
                    let scaleZBase: Float = credit ? 0.70 : 0.7
                    planned.append(PlannedShard(
                        tx: u + jx,
                        ty: w + jy,
                        tz: jz,
                        drop: 7.5 + hash01(s2 &+ 31) * 5.5,
                        delay: delay,
                        lrx: (hash01(s2 &+ 37) - 0.5) * spin,
                        lry: (hash01(s2 &+ 41) - 0.5) * spin,
                        lrz: (hash01(s2 &+ 43) - 0.5) * spin,
                        sx: sz * (scaleBase + hash01(s2 &+ 47) * scaleXY),
                        sy: sz * (scaleBase + hash01(s2 &+ 53) * scaleXY),
                        sz: sz * (scaleZBase + hash01(s2 &+ 59) * scaleZ),
                        rgb: rgb,
                        rough: trans ? 0.10 + hash01(s2 &+ 61) * 0.16 : 0.18 + hash01(s2 &+ 61) * 0.22,
                        metal: 0.02 + hash01(s2 &+ 67) * 0.08,
                        emis0: (v > 200 ? 0.22 : 0.08) + (frost ? 0.12 : 0),
                        transparent: trans,
                        seed: s2
                    ))
                }
            }
        }
        return planned
    }

    private func hash01(_ s: UInt32) -> Float {
        var x = s &* 0x9E3779B1
        x = (x ^ (x >> 16)) &* 0x85EBCA6B
        x = (x ^ (x >> 13)) &* 0xC2B2AE35
        x = x ^ (x >> 16)
        return Float(x >> 8) / 16777215.0
    }

    private func loadGuitar() {
        var urls: [URL] = []
        if let u = Bundle.main.url(forResource: "intro-guitar-note", withExtension: "wav") {
            urls.append(u)
        }
        let sibling = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("sounds/intro-guitar-note.wav")
        if FileManager.default.fileExists(atPath: sibling.path) { urls.append(sibling) }
        for u in urls {
            if let p = try? AVAudioPlayer(contentsOf: u) {
                p.volume = 1
                p.numberOfLoops = 0
                p.prepareToPlay()
                guitar = p
                return
            }
        }
    }

    private func playGuitarOnce() {
        guard let guitar else { return }
        guitar.currentTime = 0
        guitar.play()
    }

    /// 1 pendant la chute (comète), puis retour au repos une fois le titre assemblé.
    func cometThrust() -> Float {
        let fallStart = Self.creditDuration * 0.35
        let assembled = Self.creditDuration + Self.fallDuration
        if elapsed < fallStart { return 0.28 }
        if elapsed < assembled { return 0.94 }
        let u = min(1, max(0, (elapsed - assembled) / 1.15))
        let s = u * u * (3 - 2 * u)
        return (1 - s) * 0.94
    }

    /// Caméra et lumières du générique. Les couleurs sont celles déjà utilisées
    /// (clé 1.35/1.42/1.55, rim 0.55/0.80/1.05, fill 0.16/0.26/0.38) : seule l'intensité bouge.
    func cinematic() -> (eye: SIMD3<Float>, target: SIMD3<Float>, fov: Float, key: SIMD3<Float>, rim: SIMD3<Float>, fill: SIMD3<Float>, light: SIMD3<Float>) {
        let t = elapsed
        let thrust = cometThrust()
        let credit = Self.creditDuration
        let assembled = credit + Self.fallDuration
        func sm(_ x: Float) -> Float { let u = min(1, max(0, x)); return u * u * (3 - 2 * u) }
        let far = SIMD3<Float>(0.15, 1.35, 21.5)
        let hunt = SIMD3<Float>(-2.4, -0.85, 12.2)
        let hero = SIMD3<Float>(0.28, 0.48, 13.4)
        let eye: SIMD3<Float>
        let fov: Float
        if t < credit {
            let u = sm(t / credit)
            eye = far + (hunt - far) * (u * 0.28)
            fov = 30 + u * 3
        } else if t < assembled {
            let u = sm((t - credit) / Self.fallDuration)
            var e = far + (hunt - far) * u
            e.x += sin(t * 1.6) * 0.32 * thrust
            e.y += cos(t * 1.05) * 0.18
            eye = e
            fov = 33 + thrust * 9
        } else {
            let u = sm(min(1, (t - assembled) / max(0.2, Self.rotateDuration)))
            eye = hunt + (hero - hunt) * u
            fov = 42 + (31 - 42) * u
        }
        let target = SIMD3<Float>(0, sin(t * 0.75) * 0.12, 0)
        let pulse = 0.84 + 0.26 * sin(t * 2.8) + thrust * 0.42
        let flash: Float = abs(t - assembled) < 0.32 ? 1 - abs(t - assembled) / 0.32 : 0
        let key = SIMD3<Float>(1.35, 1.42, 1.55) * (pulse + flash * 0.85)
        let rim = SIMD3<Float>(0.55, 0.80, 1.05) * (1.05 + thrust * 0.75 + flash * 0.6)
        let fill = SIMD3<Float>(0.16, 0.26, 0.38) * (1 + 0.35 * sin(t * 0.65))
        let ang = t * 0.33
        let light = simd_normalize(SIMD3<Float>(cos(ang) * 0.85, 0.72 + 0.12 * sin(t * 0.9), sin(ang) * 0.5 + 0.45))
        return (eye, target, fov, key, rim, fill, light)
    }
}
