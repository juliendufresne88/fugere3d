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
enum VfxLibrary {
    static let cell = 128
    static let slots = 4
    static let maps = 4

    struct Textures {
        var pbr: MTLTexture
        var fire: MTLTexture
        var smoke: MTLTexture
    }

    static func make(device: MTLDevice) -> Textures {
        Textures(
            pbr: makeAtlas(device),
            fire: makeFlip(device, names: [
                "dropin/productioncrate/fire-flipbook.png",
                "cc0/jangafx/simple-fire-flipbook.png"
            ], fallback: SIMD4<UInt8>(40, 16, 4, 255)),
            smoke: makeFlip(device, names: [
                "dropin/productioncrate/smoke-flipbook.png",
                "cc0/jangafx/chimney-smoke-flipbook.png"
            ], fallback: SIMD4<UInt8>(255, 255, 255, 0))
        )
    }

    static func roots() -> [URL] {
        var out: [URL] = []
        let fm = FileManager.default
        func add(_ url: URL) {
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: url.path, isDirectory: &isDir) { out.append(url) }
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
            if fm.fileExists(atPath: url.path) { return url }
        }
        return nil
    }

    private static func first(_ paths: [String]) -> URL? {
        for path in paths {
            if let url = find(path) { return url }
        }
        return nil
    }

    private static func loadImage(_ url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    private static func makeAtlas(_ device: MTLDevice) -> MTLTexture {
        let w = cell * maps
        let h = cell * slots
        var buf = [UInt8](repeating: 128, count: w * h * 4)
        for i in stride(from: 3, to: buf.count, by: 4) { buf[i] = 0 }
        // Normale plate si une case est lue par erreur.
        for slot in 0..<slots {
            fillSolid(&buf, width: w, slot: slot, map: 1, rgb: (128, 128, 255), present: false)
        }
        let gel = "dropin/substance-jello"
        let mega = "dropin/megascans"
        blit(&buf, width: w, slot: 0, map: 0, paths: ["\(gel)/albedo.png", "\(gel)/albedo.jpg", "cc0/ambientcg/Ice001_1K-JPG_Color.jpg"])
        blit(&buf, width: w, slot: 0, map: 1, paths: ["\(gel)/normal.png", "\(gel)/normal.jpg", "cc0/ambientcg/Ice001_1K-JPG_NormalGL.jpg", "cc0/polyhaven/snow_02_nor_gl_1k.jpg"])
        blit(&buf, width: w, slot: 0, map: 2, paths: ["\(gel)/roughness.png", "\(gel)/roughness.jpg", "cc0/ambientcg/Ice001_1K-JPG_Roughness.jpg", "cc0/polyhaven/snow_02_rough_1k.jpg"])
        blit(&buf, width: w, slot: 0, map: 3, paths: ["\(gel)/extra.png", "\(gel)/extra.jpg", "cc0/polyhaven/snow_02_translucent_1k.jpg", "cc0/ambientcg/Ice001_1K-JPG_Displacement.jpg"])
        // Vomi : détail mouillé (glace) + rugosité organique (boue), sans changer le vert néon.
        blit(&buf, width: w, slot: 1, map: 1, paths: ["cc0/ambientcg/Ice001_1K-JPG_NormalGL.jpg", "cc0/polyhaven/snow_02_nor_gl_1k.jpg"])
        blit(&buf, width: w, slot: 1, map: 2, paths: ["cc0/polyhaven/brown_mud_02_rough_1k.jpg", "cc0/ambientcg/Ice001_1K-JPG_Roughness.jpg"])
        // Flaque : Megascans en priorité, sinon boue Poly Haven (détail seulement).
        blit(&buf, width: w, slot: 2, map: 0, paths: ["\(mega)/albedo.png", "\(mega)/albedo.jpg"])
        blit(&buf, width: w, slot: 2, map: 1, paths: ["\(mega)/normal.png", "\(mega)/normal.jpg", "cc0/polyhaven/brown_mud_02_nor_gl_1k.jpg"])
        blit(&buf, width: w, slot: 2, map: 2, paths: ["\(mega)/roughness.png", "\(mega)/roughness.jpg", "cc0/polyhaven/brown_mud_02_rough_1k.jpg"])
        blit(&buf, width: w, slot: 2, map: 3, paths: ["\(mega)/extra.png", "\(mega)/extra.jpg"])
        blit(&buf, width: w, slot: 3, map: 1, paths: ["\(gel)/normal.png", "\(gel)/normal.jpg", "cc0/ambientcg/Ice001_1K-JPG_NormalGL.jpg"])
        blit(&buf, width: w, slot: 3, map: 2, paths: ["\(gel)/roughness.png", "\(gel)/roughness.jpg", "cc0/ambientcg/Ice001_1K-JPG_Roughness.jpg"])
        return texture(device, buf, w, h)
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

    private static func blit(_ buf: inout [UInt8], width: Int, slot: Int, map: Int, paths: [String]) {
        guard let url = first(paths), let image = loadImage(url) else { return }
        let x0 = map * cell
        let y0 = slot * cell
        var pixels = [UInt8](repeating: 0, count: cell * cell * 4)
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
        }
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
    }

    private static func makeFlip(_ device: MTLDevice, names: [String], fallback: SIMD4<UInt8>) -> MTLTexture {
        if let url = first(names), let image = loadImage(url) {
            let w = image.width
            let h = image.height
            var pixels = [UInt8](repeating: 0, count: w * h * 4)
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
            }
            for i in stride(from: 0, to: pixels.count, by: 4) {
                let a = Int(pixels[i + 3])
                if a > 0 && a < 255 {
                    pixels[i] = UInt8(min(255, Int(pixels[i]) * 255 / a))
                    pixels[i + 1] = UInt8(min(255, Int(pixels[i + 1]) * 255 / a))
                    pixels[i + 2] = UInt8(min(255, Int(pixels[i + 2]) * 255 / a))
                }
            }
            return texture(device, pixels, w, h)
        }
        return texture(device, [fallback.x, fallback.y, fallback.z, fallback.w], 1, 1)
    }

    private static func texture(_ device: MTLDevice, _ bytes: [UInt8], _ w: Int, _ h: Int) -> MTLTexture {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: false)
        desc.usage = [.shaderRead]
        let tex = device.makeTexture(descriptor: desc)!
        bytes.withUnsafeBytes { raw in
            tex.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: w * 4)
        }
        return tex
    }
}
