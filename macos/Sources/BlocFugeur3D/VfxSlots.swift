import CoreGraphics
import Foundation
import ImageIO
import Metal
import simd

/// Atlas PBR et flipbooks. La teinte reste celle de l'instance (palette du jeu) :
/// les textures ne font que le détail (luma, normale, rugosité). Alpha 0 = case vide, ignorée.
///
/// Grille de l'atlas (4×4 cases) :
///   ligne 0 gélatine, 1 vomi, 2 flaque, 3 goutte
///   colonne 0 albedo (luma), 1 normale, 2 rugosité, 3 extra (translucide / déplacement)
///
/// Flipbooks feu et fumée : 8 colonnes × 2 rangées, lus par le shader (kind 12 et 11).
/// Priorité de chargement : dropin/ (packs payants) → cc0/ → repli procédural.
enum VfxLibrary {
    static let cell = 128
    static let slots = 4
    static let maps = 4
    static let flipW = 1280
    static let flipH = 320

    struct Textures {
        var pbr: MTLTexture
        var fire: MTLTexture
        var smoke: MTLTexture
    }

    static func make(device: MTLDevice) -> Textures {
        reportDropinStatus()
        return Textures(
            pbr: makeAtlas(device),
            fire: makeFlip(device, names: [
                "dropin/productioncrate/fire-flipbook.png",
                "cc0/jangafx/simple-fire-flipbook.png"
            ], kind: .fire),
            smoke: makeFlip(device, names: [
                "dropin/productioncrate/smoke-flipbook.png",
                "cc0/jangafx/chimney-smoke-flipbook.png"
            ], kind: .smoke)
        )
    }

    static func roots() -> [URL] {
        var out: [URL] = []
        let fm = FileManager.default
        func add(_ url: URL) {
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                out.append(url)
            }
        }
        if let res = Bundle.main.resourceURL {
            add(res.appendingPathComponent("vfx"))
        }
        let bundle = Bundle.main.bundleURL
        add(bundle.appendingPathComponent("Contents/Resources/vfx"))
        add(bundle.deletingLastPathComponent().appendingPathComponent("vfx-assets"))
        let cwd = URL(fileURLWithPath: fm.currentDirectoryPath)
        add(cwd.appendingPathComponent("macos/vfx-assets"))
        add(cwd.appendingPathComponent("vfx-assets"))
        return out
    }

    static func find(_ relative: String) -> URL? {
        let fm = FileManager.default
        for root in roots() {
            let url = root.appendingPathComponent(relative)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue { return url }
        }
        return nil
    }

    private enum FlipKind { case fire, smoke }

    private enum ProcKind {
        case gelatinAlbedo, gelatinNormal, gelatinRough, gelatinExtra
        case vomitAlbedo, vomitNormal, vomitRough, vomitExtra
        case puddleAlbedo, puddleNormal, puddleRough, puddleExtra
        case dropAlbedo, dropNormal, dropRough, dropExtra
    }

    private static func note(_ msg: String) {
        fputs("VFX: \(msg)\n", stderr)
    }

    private static func dropinPresent(_ folder: String, files: [String]) -> Bool {
        for name in files {
            if find("\(folder)/\(name)") != nil { return true }
            let stem = (name as NSString).deletingPathExtension
            if find("\(folder)/\(stem).jpg") != nil { return true }
            if find("\(folder)/\(stem).png") != nil { return true }
        }
        return false
    }

    private static func reportDropinStatus() {
        if roots().isEmpty {
            note("aucun dossier vfx-assets trouvé — atlas et flipbooks procéduraux")
        }
        let packs: [(String, String, [String])] = [
            ("substance-jello", "dropin/substance-jello", ["albedo.png", "normal.png", "roughness.png", "extra.png"]),
            ("megascans", "dropin/megascans", ["albedo.png", "normal.png", "roughness.png", "extra.png"]),
            ("productioncrate", "dropin/productioncrate", ["fire-flipbook.png", "smoke-flipbook.png"])
        ]
        for (id, folder, files) in packs {
            if dropinPresent(folder, files: files) {
                note("dropin/\(id) présent — prioritaire sur CC0")
            } else {
                note("dropin/\(id) en attente (waiting_on_julien) — CC0 puis repli procédural")
            }
        }
    }

    private static func loadImage(_ url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    /// Essaie chaque chemin : fichier absent = suivant ; fichier illisible = journal + suivant.
    private static func firstImage(_ paths: [String]) -> (String, CGImage)? {
        for path in paths {
            guard let url = find(path) else { continue }
            if let image = loadImage(url) { return (path, image) }
            note("fichier illisible, ignoré : \(path)")
        }
        return nil
    }

    private static func makeAtlas(_ device: MTLDevice) -> MTLTexture {
        let w = cell * maps
        let h = cell * slots
        var buf = [UInt8](repeating: 128, count: w * h * 4)
        for i in stride(from: 3, to: buf.count, by: 4) { buf[i] = 0 }
        for slot in 0..<slots {
            fillSolid(&buf, width: w, slot: slot, map: 1, rgb: (128, 128, 255), present: false)
        }
        let gel = "dropin/substance-jello"
        let mega = "dropin/megascans"
        let gelWait = !dropinPresent(gel, files: ["albedo.png", "normal.png", "roughness.png", "extra.png"])
        let megaWait = !dropinPresent(mega, files: ["albedo.png", "normal.png", "roughness.png", "extra.png"])

        fillSlot(&buf, width: w, slot: 0, map: 0, paths: ["\(gel)/albedo.png", "\(gel)/albedo.jpg", "cc0/ambientcg/Ice001_1K-JPG_Color.jpg"], proc: .gelatinAlbedo, blend: gelWait)
        fillSlot(&buf, width: w, slot: 0, map: 1, paths: ["\(gel)/normal.png", "\(gel)/normal.jpg", "cc0/ambientcg/Ice001_1K-JPG_NormalGL.jpg", "cc0/polyhaven/snow_02_nor_gl_1k.jpg"], proc: .gelatinNormal, blend: gelWait)
        fillSlot(&buf, width: w, slot: 0, map: 2, paths: ["\(gel)/roughness.png", "\(gel)/roughness.jpg", "cc0/ambientcg/Ice001_1K-JPG_Roughness.jpg", "cc0/polyhaven/snow_02_rough_1k.jpg"], proc: .gelatinRough, blend: gelWait)
        fillSlot(&buf, width: w, slot: 0, map: 3, paths: ["\(gel)/extra.png", "\(gel)/extra.jpg", "cc0/polyhaven/snow_02_translucent_1k.jpg", "cc0/ambientcg/Ice001_1K-JPG_Displacement.jpg"], proc: .gelatinExtra, blend: gelWait)

        fillSlot(&buf, width: w, slot: 1, map: 0, paths: [], proc: .vomitAlbedo, blend: false)
        fillSlot(&buf, width: w, slot: 1, map: 1, paths: ["cc0/ambientcg/Ice001_1K-JPG_NormalGL.jpg", "cc0/polyhaven/snow_02_nor_gl_1k.jpg"], proc: .vomitNormal, blend: true)
        fillSlot(&buf, width: w, slot: 1, map: 2, paths: ["cc0/polyhaven/brown_mud_02_rough_1k.jpg", "cc0/ambientcg/Ice001_1K-JPG_Roughness.jpg"], proc: .vomitRough, blend: true)
        fillSlot(&buf, width: w, slot: 1, map: 3, paths: [], proc: .vomitExtra, blend: false)

        fillSlot(&buf, width: w, slot: 2, map: 0, paths: ["\(mega)/albedo.png", "\(mega)/albedo.jpg"], proc: .puddleAlbedo, blend: megaWait)
        fillSlot(&buf, width: w, slot: 2, map: 1, paths: ["\(mega)/normal.png", "\(mega)/normal.jpg", "cc0/polyhaven/brown_mud_02_nor_gl_1k.jpg"], proc: .puddleNormal, blend: megaWait)
        fillSlot(&buf, width: w, slot: 2, map: 2, paths: ["\(mega)/roughness.png", "\(mega)/roughness.jpg", "cc0/polyhaven/brown_mud_02_rough_1k.jpg"], proc: .puddleRough, blend: megaWait)
        fillSlot(&buf, width: w, slot: 2, map: 3, paths: ["\(mega)/extra.png", "\(mega)/extra.jpg"], proc: .puddleExtra, blend: megaWait)

        fillSlot(&buf, width: w, slot: 3, map: 0, paths: ["\(gel)/albedo.png", "\(gel)/albedo.jpg"], proc: .dropAlbedo, blend: gelWait)
        fillSlot(&buf, width: w, slot: 3, map: 1, paths: ["\(gel)/normal.png", "\(gel)/normal.jpg", "cc0/ambientcg/Ice001_1K-JPG_NormalGL.jpg"], proc: .dropNormal, blend: gelWait)
        fillSlot(&buf, width: w, slot: 3, map: 2, paths: ["\(gel)/roughness.png", "\(gel)/roughness.jpg", "cc0/ambientcg/Ice001_1K-JPG_Roughness.jpg"], proc: .dropRough, blend: gelWait)
        fillSlot(&buf, width: w, slot: 3, map: 3, paths: ["\(gel)/extra.png", "\(gel)/extra.jpg"], proc: .dropExtra, blend: gelWait)
        return texture(device, buf, w, h)
    }

    private static func fillSlot(_ buf: inout [UInt8], width: Int, slot: Int, map: Int, paths: [String], proc: ProcKind, blend: Bool) {
        if let (path, image) = firstImage(paths) {
            if blit(&buf, width: width, slot: slot, map: map, image: image) {
                if path.hasPrefix("cc0/") {
                    note("CC0 chargé \(path) → slot \(slot) map \(map)")
                    if blend { mixProcedural(&buf, width: width, slot: slot, map: map, proc: proc, amount: 0.28) }
                } else {
                    note("dropin chargé \(path) → slot \(slot) map \(map)")
                }
                return
            }
            note("échec blit \(path) → slot \(slot) map \(map)")
        } else if !paths.isEmpty {
            note("aucun fichier pour slot \(slot) map \(map) (\(paths.joined(separator: ", "))) — repli procédural")
        } else {
            note("slot \(slot) map \(map) sans fichier — repli procédural")
        }
        stampProcedural(&buf, width: width, slot: slot, map: map, proc: proc)
    }

    private static func fillSolid(_ buf: inout [UInt8], width: Int, slot: Int, map: Int, rgb: (UInt8, UInt8, UInt8), present: Bool) {
        let x0 = map * cell
        let y0 = slot * cell
        for y in 0..<cell {
            for x in 0..<cell {
                let d = ((y0 + y) * width + (x0 + x)) * 4
                buf[d] = rgb.0
                buf[d + 1] = rgb.1
                buf[d + 2] = rgb.2
                buf[d + 3] = present ? 255 : 0
            }
        }
    }

    @discardableResult
    private static func blit(_ buf: inout [UInt8], width: Int, slot: Int, map: Int, image: CGImage) -> Bool {
        let x0 = map * cell
        let y0 = slot * cell
        var pixels = [UInt8](repeating: 0, count: cell * cell * 4)
        var drawn = false
        pixels.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(
                data: raw.baseAddress,
                width: cell,
                height: cell,
                bitsPerComponent: 8,
                bytesPerRow: cell * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            ctx.interpolationQuality = .high
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: cell, height: cell))
            drawn = true
        }
        guard drawn else { return false }
        for y in 0..<cell {
            for x in 0..<cell {
                let s = (y * cell + x) * 4
                var r = Int(pixels[s])
                var g = Int(pixels[s + 1])
                var b = Int(pixels[s + 2])
                let a = Int(pixels[s + 3])
                if a > 0 && a < 255 {
                    r = min(255, r * 255 / a)
                    g = min(255, g * 255 / a)
                    b = min(255, b * 255 / a)
                }
                let d = ((y0 + y) * width + (x0 + x)) * 4
                buf[d] = UInt8(r)
                buf[d + 1] = UInt8(g)
                buf[d + 2] = UInt8(b)
                buf[d + 3] = 255
            }
        }
        return true
    }

    private static func stampProcedural(_ buf: inout [UInt8], width: Int, slot: Int, map: Int, proc: ProcKind) {
        let x0 = map * cell
        let y0 = slot * cell
        for y in 0..<cell {
            for x in 0..<cell {
                let p = proceduralPixel(proc, x: x, y: y)
                let d = ((y0 + y) * width + (x0 + x)) * 4
                buf[d] = p.0
                buf[d + 1] = p.1
                buf[d + 2] = p.2
                buf[d + 3] = 255
            }
        }
    }

    private static func mixByte(_ a: UInt8, _ b: UInt8, _ t: Float) -> UInt8 {
        let v = Float(a) * (1 - t) + Float(b) * t
        return UInt8(max(0, min(255, Int(v.rounded()))))
    }

    private static func mixProcedural(_ buf: inout [UInt8], width: Int, slot: Int, map: Int, proc: ProcKind, amount: Float) {
        let x0 = map * cell
        let y0 = slot * cell
        let t = max(0, min(1, amount))
        for y in 0..<cell {
            for x in 0..<cell {
                let p = proceduralPixel(proc, x: x, y: y)
                let d = ((y0 + y) * width + (x0 + x)) * 4
                buf[d] = mixByte(buf[d], p.0, t)
                buf[d + 1] = mixByte(buf[d + 1], p.1, t)
                buf[d + 2] = mixByte(buf[d + 2], p.2, t)
                buf[d + 3] = 255
            }
        }
    }

    private static func makeFlip(_ device: MTLDevice, names: [String], kind: FlipKind) -> MTLTexture {
        if let (path, image) = firstImage(names) {
            let w = image.width
            let h = image.height
            if w > 8 && h > 8 {
                var pixels = [UInt8](repeating: 0, count: w * h * 4)
                var drawn = false
                pixels.withUnsafeMutableBytes { raw in
                    guard let ctx = CGContext(
                        data: raw.baseAddress,
                        width: w,
                        height: h,
                        bitsPerComponent: 8,
                        bytesPerRow: w * 4,
                        space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                    ) else { return }
                    ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
                    drawn = true
                }
                if drawn {
                    for i in stride(from: 0, to: pixels.count, by: 4) {
                        let a = Int(pixels[i + 3])
                        if a > 0 && a < 255 {
                            pixels[i] = UInt8(min(255, Int(pixels[i]) * 255 / a))
                            pixels[i + 1] = UInt8(min(255, Int(pixels[i + 1]) * 255 / a))
                            pixels[i + 2] = UInt8(min(255, Int(pixels[i + 2]) * 255 / a))
                        }
                    }
                    if path.hasPrefix("cc0/") {
                        note("CC0 flipbook chargé \(path) (\(w)×\(h))")
                    } else {
                        note("dropin flipbook chargé \(path) (\(w)×\(h))")
                    }
                    return texture(device, pixels, w, h)
                }
                note("échec dessin flipbook \(path)")
            } else {
                note("flipbook trop petit \(path) (\(w)×\(h))")
            }
        } else {
            note("flipbook \(kind == .fire ? "feu" : "fumée") absent — repli procédural 8×2")
        }
        return texture(device, proceduralFlip(kind), flipW, flipH)
    }

    private static func texture(_ device: MTLDevice, _ bytes: [UInt8], _ w: Int, _ h: Int) -> MTLTexture {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: false)
        desc.usage = [.shaderRead]
        guard let tex = device.makeTexture(descriptor: desc) else {
            note("Metal n'a pas pu créer une texture \(w)×\(h)")
            let fallback = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
            fallback.usage = [.shaderRead]
            let tex1 = device.makeTexture(descriptor: fallback)!
            var px: [UInt8] = [128, 128, 255, 0]
            px.withUnsafeBytes { raw in
                tex1.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: 4)
            }
            return tex1
        }
        bytes.withUnsafeBytes { raw in
            tex.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: w * 4)
        }
        return tex
    }

    // MARK: - Repli procédural (gélatine, gouttes, particules, fumée)

    private static func hash(_ x: Int, _ y: Int, _ s: Int) -> Float {
        var n = UInt32(truncatingIfNeeded: x) &* 374_761_393
        n = n &+ UInt32(truncatingIfNeeded: y) &* 668_265_263
        n = n &+ UInt32(truncatingIfNeeded: s) &* 1_274_126_177
        n = (n ^ (n >> 13)) &* 1_274_126_177
        n = n ^ (n >> 16)
        return Float(n & 0x00ff_ffff) / Float(0x00ff_ffff)
    }

    private static func fade(_ t: Float) -> Float { t * t * (3 - 2 * t) }

    private static func valueNoise(_ x: Float, _ y: Float, _ seed: Int) -> Float {
        let x0 = Int(floor(x)), y0 = Int(floor(y))
        let fx = fade(x - Float(x0)), fy = fade(y - Float(y0))
        let v00 = hash(x0, y0, seed), v10 = hash(x0 + 1, y0, seed)
        let v01 = hash(x0, y0 + 1, seed), v11 = hash(x0 + 1, y0 + 1, seed)
        let a = v00 + (v10 - v00) * fx
        let b = v01 + (v11 - v01) * fx
        return a + (b - a) * fy
    }

    private static func fbm(_ x: Float, _ y: Float, _ seed: Int) -> Float {
        var amp: Float = 0.5, freq: Float = 1, sum: Float = 0, norm: Float = 0
        for i in 0..<4 {
            sum += amp * valueNoise(x * freq, y * freq, seed + i * 19)
            norm += amp
            amp *= 0.5
            freq *= 2
        }
        return sum / max(norm, 1e-4)
    }

    private static func heightNormal(_ h: (Float, Float) -> Float, _ u: Float, _ v: Float, scale: Float) -> (UInt8, UInt8, UInt8) {
        let e: Float = 1.0 / Float(cell)
        let dx = (h(u + e, v) - h(u - e, v)) * scale
        let dy = (h(u, v + e) - h(u, v - e)) * scale
        var nx = -dx, ny = -dy, nz: Float = 1
        let len = max(1e-4, sqrt(nx * nx + ny * ny + nz * nz))
        nx /= len; ny /= len; nz /= len
        return (
            UInt8(max(0, min(255, Int((nx * 0.5 + 0.5) * 255)))),
            UInt8(max(0, min(255, Int((ny * 0.5 + 0.5) * 255)))),
            UInt8(max(0, min(255, Int((nz * 0.5 + 0.5) * 255))))
        )
    }

    private static func gray(_ v: Float) -> (UInt8, UInt8, UInt8) {
        let c = UInt8(max(0, min(255, Int(v * 255))))
        return (c, c, c)
    }

    private static func gelatinHeight(_ u: Float, _ v: Float) -> Float {
        let wobble = 0.55 * fbm(u * 3.2, v * 3.2, 11)
        let cells = 0.35 * fbm(u * 7.5 + 2.1, v * 7.5, 29)
        let bubble = max(0, 1 - hypot(u - 0.32, v - 0.61) * 4.2)
        return wobble + cells + bubble * 0.25
    }

    private static func dropHeight(_ u: Float, _ v: Float) -> Float {
        let dx = u - 0.5, dy = v - 0.5
        let r = sqrt(dx * dx + dy * dy)
        let dome = max(0, 1 - r * 1.85)
        return dome * dome + 0.08 * fbm(u * 6, v * 6, 41)
    }

    private static func vomitHeight(_ u: Float, _ v: Float) -> Float {
        0.62 * fbm(u * 4.4, v * 4.4, 53) + 0.28 * fbm(u * 11, v * 9, 71)
    }

    private static func puddleHeight(_ u: Float, _ v: Float) -> Float {
        let ripple = 0.5 + 0.5 * sin((u * 9.0 + fbm(u * 3, v * 3, 83) * 2) * Float.pi)
        return 0.45 * fbm(u * 5.2, v * 5.2, 97) + 0.22 * ripple
    }

    private static func particleMask(_ u: Float, _ v: Float, seed: Int) -> Float {
        var acc: Float = 0
        for i in 0..<7 {
            let cx = hash(i, 3, seed)
            let cy = hash(i, 9, seed)
            let rad = 0.04 + hash(i, 5, seed) * 0.07
            let d = hypot(u - cx, v - cy)
            acc += max(0, 1 - d / rad)
        }
        return min(1, acc)
    }

    private static func proceduralPixel(_ kind: ProcKind, x: Int, y: Int) -> (UInt8, UInt8, UInt8) {
        let u = (Float(x) + 0.5) / Float(cell)
        let v = (Float(y) + 0.5) / Float(cell)
        switch kind {
        case .gelatinAlbedo:
            return gray(0.42 + 0.38 * gelatinHeight(u, v) + 0.08 * particleMask(u, v, seed: 3))
        case .gelatinNormal:
            return heightNormal(gelatinHeight, u, v, scale: 2.4)
        case .gelatinRough:
            return gray(0.18 + 0.22 * fbm(u * 5, v * 5, 13))
        case .gelatinExtra:
            return gray(0.55 + 0.35 * gelatinHeight(u, v))
        case .vomitAlbedo:
            return gray(0.38 + 0.40 * vomitHeight(u, v))
        case .vomitNormal:
            return heightNormal(vomitHeight, u, v, scale: 2.8)
        case .vomitRough:
            return gray(0.28 + 0.30 * fbm(u * 6, v * 6, 17))
        case .vomitExtra:
            return gray(0.40 + 0.45 * particleMask(u, v, seed: 21))
        case .puddleAlbedo:
            return gray(0.34 + 0.42 * puddleHeight(u, v))
        case .puddleNormal:
            return heightNormal(puddleHeight, u, v, scale: 2.2)
        case .puddleRough:
            return gray(0.22 + 0.18 * fbm(u * 4, v * 4, 23))
        case .puddleExtra:
            return gray(0.50 + 0.30 * puddleHeight(u, v))
        case .dropAlbedo:
            return gray(0.48 + 0.40 * dropHeight(u, v) + 0.06 * particleMask(u, v, seed: 7))
        case .dropNormal:
            return heightNormal(dropHeight, u, v, scale: 3.1)
        case .dropRough:
            return gray(0.12 + 0.16 * (1 - dropHeight(u, v)))
        case .dropExtra:
            return gray(0.35 + 0.55 * dropHeight(u, v))
        }
    }

    private static func proceduralFlip(_ kind: FlipKind) -> [UInt8] {
        let cols = 8, rows = 2
        let cw = flipW / cols, ch = flipH / rows
        var px = [UInt8](repeating: 0, count: flipW * flipH * 4)
        for frame in 0..<(cols * rows) {
            let col = frame % cols
            let row = frame / cols
            let t = Float(frame) / Float(cols * rows - 1)
            for y in 0..<ch {
                for x in 0..<cw {
                    let u = (Float(x) + 0.5) / Float(cw)
                    let v = (Float(y) + 0.5) / Float(ch)
                    let rgba = kind == .fire ? fireSample(u, v, t) : smokeSample(u, v, t)
                    let dx = (row * ch + y) * flipW + (col * cw + x)
                    let d = dx * 4
                    px[d] = rgba.0
                    px[d + 1] = rgba.1
                    px[d + 2] = rgba.2
                    px[d + 3] = rgba.3
                }
            }
        }
        return px
    }

    private static func fireSample(_ u: Float, _ v: Float, _ t: Float) -> (UInt8, UInt8, UInt8, UInt8) {
        let rise = v + t * 0.18
        let n = fbm(u * 4.0, rise * 5.0 - t * 2.0, 101)
        let cx = 0.50 + 0.08 * sin((t + v) * 9.0)
        let width = 0.16 + 0.10 * (1 - v) + 0.04 * n
        let body = max(0, 1 - abs(u - cx) / width)
        let tip = max(0, 1 - v * 1.05)
        let heat = min(1, body * body * (0.35 + 0.65 * tip) * (0.55 + 0.45 * n))
        let core = pow(heat, 1.6)
        let r = min(1, 0.55 + 0.45 * heat)
        let g = min(1, 0.18 + 0.74 * core)
        let b = min(1, 0.04 + 0.40 * pow(core, 2.2))
        let a = min(1, heat * 1.15)
        return (UInt8(r * 255), UInt8(g * 255), UInt8(b * 255), UInt8(a * 255))
    }

    private static func smokeSample(_ u: Float, _ v: Float, _ t: Float) -> (UInt8, UInt8, UInt8, UInt8) {
        let drift = u - t * 0.12
        let n = fbm(drift * 3.4, v * 3.8 - t * 1.4, 131)
        let cx = 0.48 + 0.10 * sin(t * 6.0 + v * 4.0)
        let puff = max(0, 1 - hypot((u - cx) * 1.15, (v - 0.42 - t * 0.12) * 0.95) * 1.7)
        let cover = min(1, puff * (0.35 + 0.65 * n) * (0.55 + 0.45 * (1 - t)))
        let shade = 0.62 + 0.30 * n
        let c = UInt8(shade * 255)
        return (c, c, c, UInt8(cover * 255))
    }
}
