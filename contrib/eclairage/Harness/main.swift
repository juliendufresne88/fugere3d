// Banc d'essai « avant / après » : rend la VRAIE scène de l'île (GlobeDirector + GlobeRenderer de l'app)
// hors écran, à des instants clés de l'histoire, et mesure le temps GPU par image.
// Compilé deux fois par verifier.command :
//   avant = sources de l'app telles quelles ;
//   après = mêmes sources, mais GlobeRenderer.swift / GlobeShaders.swift remplacés par les copies patchées
//           de apercu-integration/patche/ + Sources/ + Integration/ du module.
// Usage : eclairage-harness <dossier de sortie> <avant|apres> [largeur hauteur]
import Foundation
import Metal
import simd
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

func ecrirePNG(_ tex: MTLTexture, _ url: URL) -> Bool {
    let w = tex.width, h = tex.height
    var px = [UInt8](repeating: 0, count: w * h * 4)
    tex.getBytes(&px, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
    for i in stride(from: 0, to: px.count, by: 4) { px.swapAt(i, i + 2) }          // BGRA -> RGBA
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let prov = CGDataProvider(data: Data(px) as CFData),
          let img = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: cs,
                            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: prov,
                            decode: nil, shouldInterpolate: false, intent: .defaultIntent),
          let d = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return false }
    CGImageDestinationAddImage(d, img, nil)
    return CGImageDestinationFinalize(d)
}

@MainActor func principal() -> Int32 {
    let a = CommandLine.arguments
    guard a.count >= 3 else { print("usage : eclairage-harness <sortie> <avant|apres> [w h]"); return 2 }
    let sortie = URL(fileURLWithPath: a[1]), label = a[2]
    let W = a.count >= 5 ? Int(a[3]) ?? 1600 : 1600, H = a.count >= 5 ? Int(a[4]) ?? 900 : 900
    let root = ProcessInfo.processInfo.environment["TG_ROOT"] ?? FileManager.default.currentDirectoryPath
    var cfg = GlobeConfig()
    cfg.assetsDirectory = URL(fileURLWithPath: root + "/macos/globe-assets")
    guard let dev = MTLCreateSystemDefaultDevice(), let q = dev.makeCommandQueue() else { print("pas de GPU"); return 1 }
    let director = GlobeDirector(config: cfg)
    let renderer: GlobeRenderer
    let t0 = CFAbsoluteTimeGetCurrent()
    do { renderer = try GlobeRenderer(device: dev, assetsDirectory: cfg.assetsDirectory!, island: director.island) }
    catch { print("ÉCHEC GlobeRenderer : \(error)"); return 1 }
    renderer.reliefExaggeration = cfg.reliefExaggeration
    renderer.atmosphereStrength = cfg.atmosphereStrength
    renderer.exposure = cfg.exposure
    renderer.bloomStrength = cfg.bloomStrength
    renderer.raysStrength = cfg.sunRaysStrength
    print(String(format: "[%@] GlobeRenderer prêt en %.0f ms sur %@ — particules : %@ — personnages : %@", label,
                 (CFAbsoluteTimeGetCurrent() - t0) * 1000, dev.name, GilliganStoryFX.status, renderer.persos == nil ? "ABSENTS" : "ok"))
    let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: W, height: H, mipmapped: false)
    td.usage = [.renderTarget, .shaderRead]; td.storageMode = .shared
    let target = dev.makeTexture(descriptor: td)!
    try? FileManager.default.createDirectory(at: sortie, withIntermediateDirectories: true)

    var horloge = 1000.0
    director.start(at: horloge)
    var gpu: [Double] = []
    func image() -> Double {
        let f = director.update(time: horloge)
        let cb = q.makeCommandBuffer()!
        renderer.encode(frame: f, target: target, commandBuffer: cb)
        cb.commit(); cb.waitUntilCompleted()
        if cb.status == .error { print("  erreur GPU : \(String(describing: cb.error))") }
        return (cb.gpuEndTime - cb.gpuStartTime) * 1000
    }
    func aller(_ s: Double, chauffe: Double = 1.5) {
        horloge += 10
        director.seekStory(max(s - chauffe, 0), now: horloge)
        let n = Int(chauffe * 30)
        for _ in 0..<n { gpu.append(image()); horloge += 1.0 / 30 }
    }
    var lignes: [String] = []
    func capture(_ nom: String) {
        let g = image()
        gpu.append(g)
        let ok = ProcessInfo.processInfo.environment["ECL_SANS_PNG"] != nil ? true : ecrirePNG(target, sortie.appendingPathComponent("\(nom).png"))
        let st = director.lastStory
        let fx = renderer.storyFX?.fx
        let ligne = String(format: "%@ : s=%.2f phase=%@ éclair=%.2f lave=%.2f GPU=%.2f ms %@", nom, st?.time ?? -1, "\(st?.phase ?? .arrival)",
                           fx?.flashIntensity ?? 0, fx?.lavaGlow ?? 0, g, ok ? "" : "(PNG NON ÉCRIT)")
        print("  " + ligne); lignes.append(ligne)
    }
    let plans: [(String, Double)] = [("01-arrivee-06s", 6), ("02-plage-naufrages-21s", 21), ("03-plage-22s5", 22.5),
                                     ("04-seisme-lave-25s", 25), ("05-radeau-31s", 31), ("06-orbite-radeau-35s", 35),
                                     ("07-debarquement-46s", 46), ("08-sam-radeau-49s", 49), ("09-coup-de-fesses-54s5", 54.5)]
    for (nom, s) in plans { aller(s); capture(nom) }
    // éclair : on parcourt 27–37 s et on garde la première image où le flash dépasse 0,6
    aller(27, chauffe: 4.5)    // depuis 22,5 s : la lueur de lave (23,5 s) est bien programmée
    var trouve = false
    var meilleur: Float = 0, tMeilleur = 0.0
    var s = 27.0
    while s < 37 {
        let g = image(); gpu.append(g)
        let fl = renderer.storyFX?.fx.flashIntensity ?? 0
        if fl > meilleur { meilleur = fl; tMeilleur = s }
        if fl > 0.6 { capture("10-eclair"); trouve = true; break }
        horloge += 1.0 / 30; s += 1.0 / 30
    }
    if !trouve { print("  pas d'éclair > 0,6 entre 27 et 37 s (max \(meilleur) à \(tMeilleur) s)") }
    // performance : statistiques sur toutes les images rendues de l'île
    let v = gpu.filter { $0 > 0 }.sorted()
    if !v.isEmpty {
        let moy = v.reduce(0, +) / Double(v.count)
        let p95 = v[min(v.count - 1, Int(Double(v.count) * 0.95))]
        let l = String(format: "PERF %@ %d×%d : %d images, GPU moyen %.2f ms, médian %.2f ms, p95 %.2f ms, max %.2f ms (budget 60 i/s = 16,67 ms)",
                       label, W, H, v.count, moy, v[v.count / 2], p95, v.last!)
        print(l); lignes.append(l)
    }
    try? (lignes.joined(separator: "\n") + "\n").write(to: sortie.appendingPathComponent("mesures-\(label).txt"), atomically: true, encoding: .utf8)
    return 0
}

let code = MainActor.assumeIsolated { principal() }
exit(code)
