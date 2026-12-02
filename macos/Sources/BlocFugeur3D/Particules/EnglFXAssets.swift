// EnglFXAssets.swift — chargement de l'atlas de particules (4x4 cases de 256 px).
// Ordre de recherche : config.assetsDirectory → Bundle.main.resourceURL/particules → $PARTICULES_ASSETS_DIR.
// Si rien n'est trouvé : atlas de secours généré en mémoire (disques doux) + `usingFallbackAtlas = true`.
import Foundation
import Metal
import MetalKit

enum EnglAssetLoader {
    static let atlasName = "particules_atlas.png"
    static let manifestName = "particules_atlas.json"

    static func resolveDirectory(_ explicit: URL?) -> URL? {
        var candidates: [URL] = []
        if let e = explicit { candidates.append(e) }
        if let r = Bundle.main.resourceURL { candidates.append(r.appendingPathComponent("particules")) }
        if let env = ProcessInfo.processInfo.environment["PARTICULES_ASSETS_DIR"] { candidates.append(URL(fileURLWithPath: env)) }
        for c in candidates where FileManager.default.fileExists(atPath: c.appendingPathComponent(manifestName).path)
            && FileManager.default.fileExists(atPath: c.appendingPathComponent(atlasName).path) {
            return c
        }
        return nil
    }

    @MainActor static func loadAtlas(device: MTLDevice, directory: URL) throws -> MTLTexture {
        let loader = MTKTextureLoader(device: device)
        let opts: [MTKTextureLoader.Option: Any] = [
            .SRGB: false, .generateMipmaps: true,
            .textureUsage: MTLTextureUsage.shaderRead.rawValue,
            .textureStorageMode: MTLStorageMode.private.rawValue,
        ]
        do { return try loader.newTexture(URL: directory.appendingPathComponent(atlasName), options: opts) }
        catch { throw EnglFXError.asset("atlas illisible : \(error)") }
    }

    /// Atlas de secours : 16 disques doux blancs (sans fichier).
    static func fallbackAtlas(device: MTLDevice) throws -> MTLTexture {
        let n = 1024, c = 256
        var px = [UInt8](repeating: 0, count: n * n * 4)
        for y in 0..<n {
            for x in 0..<n {
                let u = (Float(x % c) + 0.5) / Float(c) * 2 - 1, v = (Float(y % c) + 0.5) / Float(c) * 2 - 1
                let r = (u * u + v * v).squareRoot()
                let a = englSmooth(1.0, 0.2, r)
                let i = (y * n + x) * 4
                px[i] = 255; px[i + 1] = 255; px[i + 2] = 255; px[i + 3] = UInt8(a * 255)
            }
        }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: n, height: n, mipmapped: false)
        d.usage = .shaderRead
        guard let t = device.makeTexture(descriptor: d) else { throw EnglFXError.metal("texture de secours") }
        t.replace(region: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0, withBytes: px, bytesPerRow: n * 4)
        return t
    }
}
