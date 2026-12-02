// Banc d'essai hors écran des feuilles tropicales (contrib/feuilles). N'utilise pas l'app :
// fond = capture figée du jeu (plage des naufragés, éclairage de La Tannante), feuilles 3D par-dessus.
// Écrit uniquement dans contrib/feuilles/captures et contrib/feuilles/build.
import Foundation
import Metal
import simd
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers

setvbuf(stdout, nil, _IOLBF, 0)
let args = CommandLine.arguments
guard args.count >= 3 else { print("usage : feu-banc <fond.png> <dossier captures>"); exit(2) }
let bgPath = args[1], outDir = args[2]
let fm = FileManager.default
for d in ["", "/sequence", "/variantes"] { try? fm.createDirectory(atPath: outDir + d, withIntermediateDirectories: true) }
var failures = 0
func check(_ ok: Bool, _ msg: String) { print((ok ? "  OK   " : "  ÉCHEC ") + msg); if !ok { failures += 1 } }

guard let dev = MTLCreateSystemDefaultDevice(), let queue = dev.makeCommandQueue() else { print("pas de GPU Metal"); exit(1) }
print("GPU : \(dev.name)")

// ---------- Image de fond ----------
func loadRGBA(_ path: String) -> (pixels: [UInt8], w: Int, h: Int)? {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
    let w = img.width, h = img.height
    var px = [UInt8](repeating: 0, count: w * h * 4)
    let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
    return (px, w, h)
}
func cgImage(_ px: [UInt8], _ w: Int, _ h: Int) -> CGImage {
    let data = CFDataCreate(nil, px, px.count)!
    return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                   bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: CGDataProvider(data: data)!,
                   decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
}
func writePNG(_ img: CGImage, _ path: String) {
    let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(d, img, nil); CGImageDestinationFinalize(d)
}
guard let bg = loadRGBA(bgPath) else { print("fond illisible : \(bgPath)"); exit(1) }
let W = bg.w, H = bg.h
print("fond : \(bgPath) (\(W)×\(H))")

func makeTex(_ fmt: MTLPixelFormat, _ w: Int, _ h: Int, shared: Bool) -> MTLTexture {
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: fmt, width: w, height: h, mipmapped: false)
    d.usage = [.renderTarget, .shaderRead]; d.storageMode = shared ? .shared : .private
    return dev.makeTexture(descriptor: d)!
}
let bgTex = makeTex(.rgba8Unorm, W, H, shared: true)
bgTex.replace(region: MTLRegionMake2D(0, 0, W, H), mipmapLevel: 0, withBytes: bg.pixels, bytesPerRow: W * 4)
let target = makeTex(.rgba8Unorm, W, H, shared: true)

// ---------- Caméra et émetteurs (couronnes des cocotiers repérées sur la capture) ----------
let cam = FeuCamera(eye: SIMD3(0, 14, 60), target: SIMD3(0, 9, 0), fovY: 50 * .pi / 180, aspect: Float(W) / Float(H))
let sx = Float(W) / 1600, sy = Float(H) / 900
// (x, y) de la couronne dans une image 1600×900, distance estimée (m)
let couronnes: [(Float, Float, Float)] = [(36, 316, 75), (244, 330, 72), (690, 350, 66), (780, 432, 60), (960, 456, 58), (880, 480, 58),
                                          (510, 464, 58), (1106, 426, 60), (1090, 480, 58), (1300, 350, 66), (1550, 530, 55), (1590, 350, 72)]
let emit: [SIMD4<Float>] = couronnes.map { c in
    let top = cam.feuPoint(px: c.0 * sx, py: c.1 * sy, w: Float(W), h: Float(H), distance: c.2)
    let base = cam.feuPoint(px: c.0 * sx, py: (c.1 + 140 * 58 / c.2) * sy, w: Float(W), h: Float(H), distance: c.2)
    return SIMD4(top.x, top.y, top.z, base.y)
}
print("émetteurs : \(emit.count) couronnes de cocotiers")

func makeLeaves(_ cfg: FeuConfig) -> FeuFeuilles {
    let f = try! FeuFeuilles(device: dev, config: cfg)
    f.setEmitters(emit)
    f.sunIntensity = 1.2
    f.sunDir = SIMD3(-0.6, 0.65, 0.45)      // soleil à gauche, un peu derrière la caméra (ombres vers la droite)
    return f
}
var simTime: Float = 0
func step(_ f: FeuFeuilles, _ n: Int, _ t: inout Float) {
    let dt: Float = 1.0 / 60
    var i = 0
    while i < n {
        let cb = queue.makeCommandBuffer()!
        for _ in 0..<min(120, n - i) { f.encodeSimulation(commandBuffer: cb, camera: cam, time: t, dt: dt); t += dt; i += 1 }
        cb.commit(); cb.waitUntilCompleted()
    }
}
func render(_ f: FeuFeuilles) -> [UInt8] {
    let cb = queue.makeCommandBuffer()!
    let b = cb.makeBlitCommandEncoder()!
    b.copy(from: bgTex, to: target); b.endEncoding()
    f.encodeOverlay(commandBuffer: cb, target: target, srgbOut: true)
    cb.commit(); cb.waitUntilCompleted()
    var px = [UInt8](repeating: 0, count: W * H * 4)
    target.getBytes(&px, bytesPerRow: W * 4, from: MTLRegionMake2D(0, 0, W, H), mipmapLevel: 0)
    return px
}
func save(_ px: [UInt8], _ name: String) { writePNG(cgImage(px, W, H), outDir + "/" + name); print("écrit : \(outDir)/\(name)") }

// ---------- 1. Simulation par défaut + tests ----------
print("\n== 1. Simulation (500 feuilles, vent 3,4 m/s + rafales), préchauffage 30 s")
let leaves = makeLeaves(FeuConfig())
step(leaves, 30 * 60, &simTime)
let raw = leaves.readBack(commandQueue: queue)
var finite = true, visible = 0, landed = 0, airborne = 0, speedSum: Float = 0, vMax: Float = 0, fallSum: Float = 0
var perType = [Int](repeating: 0, count: 4)
for i in 0..<leaves.capacity {
    let pos = raw[i * 6], vel = raw[i * 6 + 1], info = raw[i * 6 + 3], ext = raw[i * 6 + 5]
    for k in 0..<6 { let v = raw[i * 6 + k]; if !(v.x.isFinite && v.y.isFinite && v.z.isFinite && v.w.isFinite) { finite = false } }
    if ext.z > 0.05 { visible += 1; perType[min(max(Int(info.x), 0), 3)] += 1 }
    if ext.y >= 0 { landed += 1 } else if pos.w >= 0 {
        airborne += 1; let s = simd_length(SIMD3(vel.x, vel.y, vel.z)); speedSum += s; vMax = max(vMax, s); fallSum += -vel.y
    }
}
let meanSpeed = airborne > 0 ? speedSum / Float(airborne) : 0, meanFall = airborne > 0 ? fallSum / Float(airborne) : 0
print(String(format: "  feuilles visibles %d / %d · en vol %d · posées %d · vitesse moy %.2f m/s (max %.2f) · chute moy %.2f m/s",
             visible, leaves.capacity, airborne, landed, meanSpeed, vMax, meanFall))
print("  par type (visibles) : palme \(perType[0]) · monstera \(perType[1]) · bananier \(perType[2]) · petite \(perType[3])")
check(finite, "aucune valeur NaN/infinie après 30 s")
check(visible > leaves.capacity / 3, "au moins un tiers des feuilles visibles en régime établi")
check(meanFall > 0.3 && meanFall < 4.0, "chute moyenne réaliste pour une feuille (0,3 à 4 m/s)")
check(vMax < 25.01, "vitesse bornée")
check(perType.allSatisfy { $0 > 10 }, "les 4 types de feuilles sont présents")

// ---------- 2. Captures ----------
print("\n== 2. Captures")
save(bg.pixels, "avant-sans-feuilles.png")
var frames: [[UInt8]] = []
var frameTimes: [Float] = []
for i in 0..<8 {
    if i > 0 { step(leaves, 12, &simTime) }
    let px = render(leaves); frames.append(px); frameTimes.append(simTime)
    save(px, String(format: "sequence/f%02d_t%05.2fs.png", i + 1, simTime))
}
var changed = 0
for i in stride(from: 0, to: W * H * 4, by: 4) where abs(Int(frames[0][i]) - Int(bg.pixels[i])) + abs(Int(frames[0][i + 1]) - Int(bg.pixels[i + 1])) > 24 { changed += 1 }
print(String(format: "  pixels changés par les feuilles (image 1) : %.2f %%", Double(changed) / Double(W * H) * 100))
check(changed > W * H / 200 && changed < W * H / 3, "les feuilles couvrent une part raisonnable de l'image (0,5 % à 33 %)")
check(frames[0] != frames[1], "les feuilles bougent d'une image à l'autre")
// image principale = image 6 (choisie à l'œil : palme lisible au premier plan) ; comparaison avant/après ; zoom
let best = frames[5]
save(best, "feuilles-plage.png")
func compose(_ w: Int, _ h: Int, _ draw: (CGContext) -> Void) -> CGImage {
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.setFillColor(CGColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    ctx.interpolationQuality = .high
    draw(ctx); return ctx.makeImage()!
}
func label(_ ctx: CGContext, _ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat) {
    let font = CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
    let attr = NSAttributedString(string: s, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font,
                                                           NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(red: 1, green: 1, blue: 1, alpha: 1)])
    let line = CTLineCreateWithAttributedString(attr)
    let b = CTLineGetBoundsWithOptions(line, [])
    ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.55))
    ctx.fill(CGRect(x: x - 6, y: y - 6, width: b.width + 12, height: b.height + 10))
    ctx.textPosition = CGPoint(x: x, y: y); CTLineDraw(line, ctx)
}
let gap = 16
writePNG(compose(W * 2 + gap, H) { c in
    c.draw(cgImage(bg.pixels, W, H), in: CGRect(x: 0, y: 0, width: W, height: H))
    c.draw(cgImage(best, W, H), in: CGRect(x: W + gap, y: 0, width: W, height: H))
    label(c, "AVANT (sans feuilles)", 20, CGFloat(H) - 50, 30); label(c, "APRÈS (prototype feuilles)", CGFloat(W + gap + 20), CGFloat(H) - 50, 30)
}, outDir + "/comparaison_avant-gauche_apres-droite.png")
print("écrit : \(outDir)/comparaison_avant-gauche_apres-droite.png")
if let full = Optional(cgImage(best, W, H)), let crop = full.cropping(to: CGRect(x: W / 4, y: H / 4, width: W / 2, height: H / 2)) {
    writePNG(compose(W, H) { c in c.draw(crop, in: CGRect(x: 0, y: 0, width: W, height: H)); label(c, "zoom ×2 (centre)", 20, CGFloat(H) - 50, 30) },
             outDir + "/zoom-x2-centre.png")
    print("écrit : \(outDir)/zoom-x2-centre.png")
}
// planche contact 4 × 2
let tw = W / 2, th = H / 2, pad = 12, titleH = 70
writePNG(compose(4 * tw + 5 * pad, 2 * th + 3 * pad + titleH) { c in
    let total = 2 * th + 3 * pad + titleH
    label(c, "Tetris Gilligan 3D — prototype feuilles tropicales (8 images, 0,2 s d'écart, 500 feuilles, vent 3,4 m/s)", CGFloat(pad + 6), CGFloat(total - titleH + 22), 30)
    for i in 0..<8 {
        let col = i % 4, row = i / 4
        let x = pad + col * (tw + pad), y = total - titleH - (row + 1) * (th + pad)
        c.draw(cgImage(frames[i], W, H), in: CGRect(x: x, y: y, width: tw, height: th))
        label(c, String(format: "%d · t = %.2f s", i + 1, frameTimes[i]), CGFloat(x + 12), CGFloat(y + 14), 22)
    }
}, outDir + "/planche-contact.png")
print("écrit : \(outDir)/planche-contact.png")

// ---------- 3. Variantes ----------
print("\n== 3. Variantes")
var cFort = FeuConfig(); cFort.count = 2000; cFort.wind = SIMD3(7.5, 0, 2.0); cFort.gust = 1.0; cFort.ambientShare = 0.45
var cCalme = FeuConfig(); cCalme.count = 350; cCalme.wind = SIMD3(1.0, 0, 0.3); cCalme.gust = 0.3; cCalme.ambientShare = 0.25
for (nom, cfg) in [("vent-fort_2000-feuilles", cFort), ("calme_350-feuilles", cCalme)] {
    let f = makeLeaves(cfg); var t: Float = 0
    step(f, 30 * 60, &t)
    save(render(f), "variantes/\(nom).png")
}
var cOff = FeuConfig(); cOff.enabled = false
let off = makeLeaves(cOff); var tOff: Float = 0; step(off, 60, &tOff)
check(render(off) == bg.pixels, "interrupteur : enabled = false ne dessine rien (image identique au fond)")

// ---------- 4. Coût GPU ----------
print("\n== 4. Coût GPU (simulation + dessin des feuilles seuls, cible HDR rgba16Float comme GlobeRenderer)")
var perfLines: [String] = []
for (rw, rh) in [(1600, 900), (3456, 2234)] {
    let tgt = makeTex(.rgba16Float, rw, rh, shared: false)
    let pcam = FeuCamera(eye: cam.eye, target: SIMD3(0, 9, 0), fovY: cam.fovY, aspect: Float(rw) / Float(rh))
    for n in [500, 2000, 5000] {
        var cfg = FeuConfig(); cfg.count = n
        let f = makeLeaves(cfg); var t: Float = 0
        step(f, 20 * 60, &t)
        var gsum = 0.0, gmax = 0.0, cnt = 0
        for k in 0..<270 {
            let cb = queue.makeCommandBuffer()!
            f.encodeSimulation(commandBuffer: cb, camera: pcam, time: t, dt: 1.0 / 60); t += 1.0 / 60
            f.encodeOverlay(commandBuffer: cb, target: tgt, srgbOut: false)
            cb.commit(); cb.waitUntilCompleted()
            if k >= 30 { let d = cb.gpuEndTime - cb.gpuStartTime; gsum += d; gmax = max(gmax, d); cnt += 1 }
        }
        let line = String(format: "%d×%d · %4d feuilles : GPU moy %.3f ms · max %.3f ms (budget 60 i/s : 16,67 ms)", rw, rh, n, gsum / Double(cnt) * 1000, gmax * 1000)
        print("  " + line); perfLines.append(line)
        if n == 500 { check(gsum / Double(cnt) * 1000 < 1.5, "500 feuilles à \(rw)×\(rh) : moins de 1,5 ms GPU") }
    }
}
try? perfLines.joined(separator: "\n").appending("\n").write(toFile: outDir + "/perf-gpu.txt", atomically: true, encoding: .utf8)

print("")
print(failures == 0 ? "BILAN BANC : TOUT OK (0 échec)" : "BILAN BANC : \(failures) ÉCHEC(S)")
exit(failures == 0 ? 0 : 1)
