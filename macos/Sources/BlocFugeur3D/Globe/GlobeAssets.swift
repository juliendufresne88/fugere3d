// GlobeAssets.swift — chargement des textures NASA/NOAA (dossier assets/).
import Foundation
import Metal
import MetalKit
import ImageIO
import CoreGraphics

struct GlobeTextures {
    let albedo: MTLTexture   // RGBA8 sRGB, mipmaps
    let height: MTLTexture   // R16Unorm (ETOPO 2022, m = min + v*(max-min))
    let water: MTLTexture    // R8Unorm, mipmaps (1 = eau)
    let clouds: MTLTexture   // R8Unorm, mipmaps
    let hMin: Float
    let hMax: Float
}

@MainActor
enum GlobeAssetLoader {
    static func resolveDirectory(_ given: URL?) throws -> URL {
        let fm = FileManager.default
        var candidates: [URL] = []
        if let g = given { candidates.append(g) }
        if let r = Bundle.main.resourceURL { candidates.append(r.appendingPathComponent("globe")) }
        if let e = ProcessInfo.processInfo.environment["GLOBE_ASSETS_DIR"] { candidates.append(URL(fileURLWithPath: e)) }
        for c in candidates where fm.fileExists(atPath: c.appendingPathComponent("globe_assets.json").path) { return c }
        throw GlobeError.noAssetsDirectory
    }

    static func load(device: MTLDevice, queue: MTLCommandQueue, directory: URL) throws -> GlobeTextures {
        let metaURL = directory.appendingPathComponent("globe_assets.json")
        guard let metaData = try? Data(contentsOf: metaURL),
              let meta = try? JSONSerialization.jsonObject(with: metaData) as? [String: Any],
              let hp = meta["height_png"] as? [String: Any],
              let hMin = (hp["min_m"] as? NSNumber)?.floatValue,
              let hMax = (hp["max_m"] as? NSNumber)?.floatValue else {
            throw GlobeError.badAsset("globe_assets.json")
        }
        let loader = MTKTextureLoader(device: device)
        let albedoURL = directory.appendingPathComponent("earth_albedo_4096.jpg")
        guard FileManager.default.fileExists(atPath: albedoURL.path) else { throw GlobeError.missingAsset(albedoURL.lastPathComponent) }
        let albedo: MTLTexture
        do {
            albedo = try loader.newTexture(URL: albedoURL, options: [
                .SRGB: true, .generateMipmaps: true,
                .textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue),
                .textureStorageMode: NSNumber(value: MTLStorageMode.private.rawValue)])
        } catch { throw GlobeError.badAsset("earth_albedo_4096.jpg : \(error)") }
        let height = try gray(device: device, queue: queue, url: directory.appendingPathComponent("earth_height_2048.png"), sixteen: true, mips: false)
        let water = try gray(device: device, queue: queue, url: directory.appendingPathComponent("earth_water_4096.png"), sixteen: false, mips: true)
        let clouds = try gray(device: device, queue: queue, url: directory.appendingPathComponent("earth_clouds_2048.png"), sixteen: false, mips: true)
        return GlobeTextures(albedo: albedo, height: height, water: water, clouds: clouds, hMin: hMin, hMax: hMax)
    }

    /// PNG en niveaux de gris (8 ou 16 bits) -> texture R8Unorm / R16Unorm, sans conversion de couleur.
    static func gray(device: MTLDevice, queue: MTLCommandQueue, url: URL, sixteen: Bool, mips: Bool) throws -> MTLTexture {
        guard FileManager.default.fileExists(atPath: url.path) else { throw GlobeError.missingAsset(url.lastPathComponent) }
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { throw GlobeError.badAsset(url.lastPathComponent) }
        let w = img.width, h = img.height
        let bpp = sixteen ? 2 : 1
        var pixels = [UInt8](repeating: 0, count: w * h * bpp)
        var done = false
        if img.bitsPerPixel == bpp * 8, img.bitsPerComponent == bpp * 8,
           let cf = img.dataProvider?.data, let base = CFDataGetBytePtr(cf) {
            let row = img.bytesPerRow
            let little = (img.bitmapInfo.rawValue & CGBitmapInfo.byteOrderMask.rawValue) == CGBitmapInfo.byteOrder16Little.rawValue
            for y in 0..<h {
                for x in 0..<w {
                    if sixteen {
                        let a = base[y * row + x * 2], b = base[y * row + x * 2 + 1]
                        // R16Unorm attend du petit-boutiste.
                        if little { pixels[(y * w + x) * 2] = a; pixels[(y * w + x) * 2 + 1] = b }
                        else { pixels[(y * w + x) * 2] = b; pixels[(y * w + x) * 2 + 1] = a }
                    } else {
                        pixels[y * w + x] = base[y * row + x]
                    }
                }
            }
            done = true
        }
        if !done {
            // Repli : redessiner dans un contexte gris (peut appliquer une conversion de couleur).
            let info = CGImageAlphaInfo.none.rawValue | (sixteen ? CGBitmapInfo.byteOrder16Little.rawValue : 0)
            let ok: Bool = pixels.withUnsafeMutableBytes { buf in
                guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: bpp * 8,
                                          bytesPerRow: w * bpp, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: info) else { return false }
                ctx.interpolationQuality = .none
                ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
                return true
            }
            if !ok { throw GlobeError.badAsset(url.lastPathComponent) }
        }
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: sixteen ? .r16Unorm : .r8Unorm,
                                                            width: w, height: h, mipmapped: mips)
        desc.usage = [.shaderRead]
        desc.storageMode = .shared
        guard let tex = device.makeTexture(descriptor: desc) else { throw GlobeError.metal("texture \(url.lastPathComponent)") }
        pixels.withUnsafeBytes { buf in
            tex.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: buf.baseAddress!, bytesPerRow: w * bpp)
        }
        if mips, let cb = queue.makeCommandBuffer(), let blit = cb.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: tex)
            blit.endEncoding()
            cb.commit()
            cb.waitUntilCompleted()
        }
        return tex
    }
}
