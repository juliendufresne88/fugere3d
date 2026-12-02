// Rendu hors écran de la VRAIE scène de l'île (sources de la copie de travail, lecture seule) avec et sans feuilles.
// Ne lance pas l'app. Écrit dans le dossier passé en argument.
import Foundation
import Metal
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

func tgLog(_ msg: String) { print("[jeu] " + msg) }

setvbuf(stdout, nil, _IOLBF, 0)
let root = CommandLine.arguments[1], out = CommandLine.arguments[2]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
setenv("TG_PERSO_DIR", root + "/macos/personnages-v3-assets", 1)
setenv("PARTICULES_ASSETS_DIR", root + "/macos/particules-assets", 1)
let W = 1600, H = 900
let dev = MTLCreateSystemDefaultDevice()!, q = dev.makeCommandQueue()!
let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: W, height: H, mipmapped: false)
td.usage = [.renderTarget, .shaderRead]; td.storageMode = .shared
let tex = dev.makeTexture(descriptor: td)!

func save(_ path: String) -> [UInt8] {
    var px = [UInt8](repeating: 0, count: W * H * 4)
    tex.getBytes(&px, bytesPerRow: W * 4, from: MTLRegionMake2D(0, 0, W, H), mipmapLevel: 0)
    var rgba = px
    for i in stride(from: 0, to: px.count, by: 4) { rgba[i] = px[i + 2]; rgba[i + 2] = px[i]; rgba[i + 3] = 255 }
    let img = CGImage(width: W, height: H, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                      provider: CGDataProvider(data: CFDataCreate(nil, rgba, rgba.count)!)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(d, img, nil); CGImageDestinationFinalize(d)
    print("écrit : \(path)")
    return rgba
}

MainActor.assumeIsolated {
    var results: [String: [UInt8]] = [:]
    for (label, feuilles) in [("avec-feuilles", true), ("sans-feuilles", false)] {
        setenv("TG_FEUILLES", feuilles ? "1" : "0", 1)
        var cfg = GlobeConfig(); cfg.assetsDirectory = URL(fileURLWithPath: root + "/macos/globe-assets"); cfg.autoPlay = false
        let scene = try! GlobeScene(device: dev, config: cfg)
        let t0 = 1000.0
        scene.start(at: t0)
        scene.seekStory(8.0, now: t0)
        var gpu = 0.0, n = 0
        let shots: [Double] = [20.0, 21.0, 21.6, 22.5, 24.0]
        var t = t0
        for k in 0..<(60 * 15) {
            t = t0 + Double(k) / 60
            let s = 8.0 + Double(k) / 60
            let cb = q.makeCommandBuffer()!
            scene.encode(to: tex, commandBuffer: cb, time: t)
            cb.commit(); cb.waitUntilCompleted()
            if s >= 19 { gpu += cb.gpuEndTime - cb.gpuStartTime; n += 1 }
            if let sh = shots.first(where: { abs($0 - s) < 0.5 / 60 }) {
                results["\(label)-\(sh)"] = save(out + String(format: "/%@_histoire-%04.1fs.png", label, sh))
            }
        }
        print(String(format: "%@ : GPU moyen de la scène complète (histoire 19–23 s, 1600×900) : %.2f ms sur %d images", label, gpu / Double(max(n, 1)) * 1000, n))
    }
    if let a = results["avec-feuilles-21.6"], let b = results["sans-feuilles-21.6"] {
        var c = 0; for i in stride(from: 0, to: a.count, by: 4) where abs(Int(a[i]) - Int(b[i])) + abs(Int(a[i + 1]) - Int(b[i + 1])) > 24 { c += 1 }
        print(String(format: "pixels différents avec/sans feuilles (21,6 s) : %.2f %%", Double(c) / Double(W * H) * 100))
    }
}
print("SCENE_DONE")
