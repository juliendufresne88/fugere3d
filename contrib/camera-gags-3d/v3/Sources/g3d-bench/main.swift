// g3d-bench <dossier v3> [secondes=12] [résolutions=1080p,retina] [configs=sans,avec]
// Banc HORS ÉCRAN v3 (aucune fenêtre, le jeu n'est pas lancé) : coût GPU des gags AVEC et SANS la profondeur de la scène.
// Pour chaque gag : `secondes` de temps simulé à 60 i/s (le temps lentille boucle dans la fenêtre du gag), réfraction .full,
// cible privée .bgra8Unorm non framebufferOnly (comme le drawable après le patch). La « scène » = décor d'aperçu qui écrit
// AUSSI sa profondeur (depth32Float, renderTarget + shaderRead, private, .store — comme le GlobeRenderer après le patch),
// dans LES DEUX configurations : seule la passe des gags change.
//   sans = sceneDepth nil (chemin v2 exact) ; avec = sceneDepth fourni (réfraction selon la profondeur + soft « scène »).
// Mesures réelles : 1re passe à 3 images en vol (débit, sans vsync) → i/s, p1/p50/p99 des temps d'image ; 2e passe
// SÉRIALISÉE (chaque command buffer attendu) → temps GPU des gags et de la scène sans chevauchement ; CPU d'encodage.
// Sorties : _bench/bench.csv, _bench/BENCH.md.
import Foundation
import Metal
import QuartzCore
import simd
import CameraGags3DGilligan
import G3DHarnessUtil

let args = CommandLine.arguments
let root = URL(fileURLWithPath: args.count > 1 ? args[1] : FileManager.default.currentDirectoryPath)
let seconds = args.count > 2 ? (Double(args[2]) ?? 12) : 12
let resNames = (args.count > 3 ? args[3] : "1080p,retina").split(separator: ",").map(String.init)
let cfgNames = (args.count > 4 ? args[4] : "sans,avec").split(separator: ",").map(String.init)
let benchDir = root.appendingPathComponent("_bench")
try? FileManager.default.createDirectory(at: benchDir, withIntermediateDirectories: true)
let log = G3DLog(root.appendingPathComponent("_logs/g3d-bench.log"))

final class Rec: @unchecked Sendable {
    let lock = NSLock()
    var gpu: [Int: Double] = [:]
    var scene: [Int: Double] = [:]
    var errors = 0
    func put(_ i: Int, _ d: Double, scene s: Bool) { lock.lock(); if s { scene[i] = d } else { gpu[i] = d }; lock.unlock() }
    func err() { lock.lock(); errors += 1; lock.unlock() }
}
struct Row {
    var res: String, w: Int, h: Int, cfg: String, gag: String
    var frames: Int, wall: Double
    var ft: [Double], gpu: [Double], scene: [Double], cpu: [Double]
    var depthAware: Int, status: String, errors: Int
}

guard let dev = MTLCreateSystemDefaultDevice(), let queue = dev.makeCommandQueue() else { log("ERREUR : pas de GPU Metal"); exit(2) }
let r = try CameraGags3DRenderer(device: dev, assetsDirectory: root.appendingPathComponent("assets"))
r.refractionMode = .full
log("GPU \(dev.name) ; atlas \(r.usingFallbackAtlas ? "SECOURS" : "réel") ; mémoire de tuile \(r.usesMemorylessAttachments) ; \(seconds) s simulées par gag à 60 i/s ; résolutions \(resNames) ; configurations \(cfgNames)")
let allRes: [String: (Int, Int)] = ["1080p": (1920, 1080), "retina": (3456, 2234)]
let fmt = MTLPixelFormat.bgra8Unorm
let lighting = G3DLighting.tropicalDay
let props = G3DV3Props.plain
let inFlight = DispatchSemaphore(value: 3)
var rows: [Row] = []
let fps = 60.0
let warm = 20

for rn in resNames {
    guard let (W, H) = allRes[rn] else { continue }
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: fmt, width: W, height: H, mipmapped: false)
    d.usage = [.renderTarget, .shaderRead]; d.storageMode = .private
    let color = dev.makeTexture(descriptor: d)!
    let zd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: W, height: H, mipmapped: false)
    zd.usage = [.renderTarget, .shaderRead]; zd.storageMode = .private
    let depth = dev.makeTexture(descriptor: zd)!
    for cn in cfgNames {
        let give = cn == "avec"
        let sd: G3DSceneDepth? = give ? G3DSceneDepth(texture: depth, near: props.near, far: props.far) : nil
        for gag in G3DGag.allCases {
            let span = gag.span
            let dur = Double(max(1.0 / 60.0, span.end - span.start))
            let n = Int(seconds * fps) + warm
            func tAt(_ i: Int) -> Float {
                let simT = Double(max(0, i - warm)) / fps
                return Float(Double(span.start) + simT.truncatingRemainder(dividingBy: dur))
            }
            var stamps: [Double] = [], cpu: [Double] = []
            var aware = 0
            var status = "none"
            stamps.reserveCapacity(n + 1)
            let recA = Rec()
            for i in 0..<n {
                inFlight.wait()
                stamps.append(CACurrentMediaTime())
                guard let cbS = queue.makeCommandBuffer(), let cbG = queue.makeCommandBuffer() else { inFlight.signal(); continue }
                try r.encodePreviewBackdrop(commandBuffer: cbS, target: color, depth: depth, view: matrix_identity_float4x4, lighting: lighting, props: props)
                cbS.commit()
                let c0 = CACurrentMediaTime()
                try r.encode(commandBuffer: cbG, target: color, sceneColor: nil, t: tAt(i), view: matrix_identity_float4x4, lighting: lighting, sceneDepth: sd)
                let c1 = CACurrentMediaTime()
                if i >= warm { cpu.append(c1 - c0); if r.lastStats.depthAwareRefraction { aware += 1 } }
                status = r.lastStats.sceneDepth.rawValue
                cbG.addCompletedHandler { c in
                    if c.error != nil { recA.err() }
                    inFlight.signal()
                }
                cbG.commit()
            }
            for _ in 0..<3 { inFlight.wait() }
            stamps.append(CACurrentMediaTime())
            for _ in 0..<3 { inFlight.signal() }
            let rec = Rec()
            for i in warm..<n {
                guard let cbS = queue.makeCommandBuffer(), let cbG = queue.makeCommandBuffer() else { continue }
                try r.encodePreviewBackdrop(commandBuffer: cbS, target: color, depth: depth, view: matrix_identity_float4x4, lighting: lighting, props: props)
                cbS.commit(); cbS.waitUntilCompleted()
                rec.put(i, cbS.gpuEndTime - cbS.gpuStartTime, scene: true)
                try r.encode(commandBuffer: cbG, target: color, sceneColor: nil, t: tAt(i), view: matrix_identity_float4x4, lighting: lighting, sceneDepth: sd)
                cbG.commit(); cbG.waitUntilCompleted()
                if cbG.error != nil { rec.err() }
                rec.put(i, cbG.gpuEndTime - cbG.gpuStartTime, scene: false)
            }
            rec.errors += recA.errors
            var ft: [Double] = []
            for i in (warm + 1)..<stamps.count { ft.append(stamps[i] - stamps[i - 1]) }
            let gpu = (warm..<n).compactMap { rec.gpu[$0] }, sc = (warm..<n).compactMap { rec.scene[$0] }
            let row = Row(res: rn, w: W, h: H, cfg: cn, gag: gag.rawValue, frames: n - warm, wall: stamps.last! - stamps[warm],
                          ft: ft, gpu: gpu, scene: sc, cpu: cpu, depthAware: aware, status: status, errors: rec.errors)
            rows.append(row)
            log(String(format: "%@ %@ %-10@ %4d images  %7.1f i/s  image p50 %.3f p99 %.3f ms  GPU gags moy %.3f p99 %.3f ms  scène %.3f ms  CPU %.3f ms  réfr.prof %d  profondeur %@%@",
                       rn, cn, gag.rawValue, row.frames, Double(row.frames) / row.wall, G3DStats.percentile(ft, 50) * 1000, G3DStats.percentile(ft, 99) * 1000,
                       G3DStats.mean(gpu) * 1000, G3DStats.percentile(gpu, 99) * 1000, G3DStats.mean(sc) * 1000, G3DStats.mean(cpu) * 1000, aware, status,
                       rec.errors > 0 ? "  ERREURS GPU \(rec.errors)" : ""))
        }
    }
}

var csv = "resolution,largeur,hauteur,profondeur,gag,images,duree_mur_s,ips_moy,image_ms_moy,image_ms_p1,image_ms_p50,image_ms_p99,gpu_gags_ms_moy,gpu_gags_ms_p50,gpu_gags_ms_p99,gpu_scene_ms_moy,cpu_encodage_ms_moy,images_refraction_profondeur,statut_profondeur,erreurs_gpu\n"
func f(_ x: Double) -> String { x.isNaN ? "" : String(format: "%.4f", x) }
for w in rows {
    csv += [w.res, "\(w.w)", "\(w.h)", w.cfg, w.gag, "\(w.frames)", f(w.wall), w.wall > 0 ? f(Double(w.frames) / w.wall) : "",
            f(G3DStats.mean(w.ft) * 1000), f(G3DStats.percentile(w.ft, 1) * 1000), f(G3DStats.percentile(w.ft, 50) * 1000), f(G3DStats.percentile(w.ft, 99) * 1000),
            f(G3DStats.mean(w.gpu) * 1000), f(G3DStats.percentile(w.gpu, 50) * 1000), f(G3DStats.percentile(w.gpu, 99) * 1000),
            f(G3DStats.mean(w.scene) * 1000), f(G3DStats.mean(w.cpu) * 1000), "\(w.depthAware)", w.status, "\(w.errors)"].joined(separator: ",") + "\n"
}
try csv.write(to: benchDir.appendingPathComponent("bench.csv"), atomically: true, encoding: .utf8)

var md = "# Banc hors écran — CameraGags3DGilligan v3 (profondeur de la scène)\n\n"
let df = DateFormatter(); df.dateFormat = "d MMM yyyy HH:mm"; df.locale = Locale(identifier: "fr_CA")
md += "Mesuré le \(df.string(from: Date())) (heure de Toronto) sur **\(dev.name)**, macOS \(ProcessInfo.processInfo.operatingSystemVersionString). "
md += "Hors écran (aucune fenêtre, jeu non lancé), cible privée `.bgra8Unorm` non framebufferOnly, réfraction `full`, 3 images en vol, **sans vsync** "
md += "(i/s = débit maximal, pas un affichage à 60 Hz). \(Int(seconds)) s simulées par gag à 60 i/s (\(Int(seconds * fps)) images, \(warm) de chauffe exclues). "
md += "i/s et temps d'image : 1re passe (3 en vol) ; temps GPU : 2e passe **sérialisée** sur les mêmes instants. "
md += "La « scène » (décor d'aperçu) écrit sa profondeur depth32Float dans les deux configurations ; `sans` = `sceneDepth: nil` (chemin v2 exact), "
md += "`avec` = profondeur fournie (réfraction selon la profondeur quand la vitre est visible + soft particles près de la géométrie).\n\n"
for rn in resNames {
    guard let (W, H) = allRes[rn] else { continue }
    md += "## \(rn) (\(W)×\(H))\n\n| gag | profondeur | i/s moy | image p1 / p50 / p99 (ms) | GPU gags moy / p99 (ms) | CPU encodage (ms) | images réfr. prof. |\n|---|---|---:|---|---|---:|---:|\n"
    for gag in G3DGag.allCases {
        for cn in cfgNames {
            guard let w = rows.first(where: { $0.res == rn && $0.cfg == cn && $0.gag == gag.rawValue }) else { continue }
            md += String(format: "| %@ | %@ | %.0f | %.3f / %.3f / %.3f | %.3f / %.3f | %.3f | %d |\n", gag.rawValue, cn, Double(w.frames) / w.wall,
                         G3DStats.percentile(w.ft, 1) * 1000, G3DStats.percentile(w.ft, 50) * 1000, G3DStats.percentile(w.ft, 99) * 1000,
                         G3DStats.mean(w.gpu) * 1000, G3DStats.percentile(w.gpu, 99) * 1000, G3DStats.mean(w.cpu) * 1000, w.depthAware)
        }
    }
    md += "\n"
}
md += "## Coût GPU de la profondeur (avec − sans)\n\n| résolution | groupe de gags | GPU sans moy (ms) | GPU avec moy (ms) | surcoût (ms) | surcoût (%) | pire surcoût d'un gag (ms) |\n|---|---|---:|---:|---:|---:|---:|\n"
for rn in resNames {
    let vitreGags = G3DGag.allCases.map(\.rawValue).filter { g in rows.contains { $0.res == rn && $0.cfg == "avec" && $0.gag == g && $0.depthAware > 0 } }
    let autres = G3DGag.allCases.map(\.rawValue).filter { !vitreGags.contains($0) }
    for (label, group) in [("vitre visible (\(vitreGags.count) gags)", vitreGags), ("sans vitre (\(autres.count) gags)", autres), ("tous (16)", G3DGag.allCases.map(\.rawValue))] {
        func avg(_ c: String) -> Double {
            let xs = group.compactMap { g in rows.first { $0.res == rn && $0.cfg == c && $0.gag == g } }.map { G3DStats.mean($0.gpu) }
            return xs.isEmpty ? .nan : xs.reduce(0, +) / Double(xs.count)
        }
        var worst = -Double.infinity
        for g in group {
            if let a = rows.first(where: { $0.res == rn && $0.cfg == "avec" && $0.gag == g }), let s = rows.first(where: { $0.res == rn && $0.cfg == "sans" && $0.gag == g }) {
                worst = max(worst, G3DStats.mean(a.gpu) - G3DStats.mean(s.gpu))
            }
        }
        let s = avg("sans"), a = avg("avec")
        func g(_ x: Double) -> String { x.isNaN || x.isInfinite ? "non mesuré" : String(format: "%.3f", x * 1000) }
        md += "| \(rn) | \(label) | \(g(s)) | \(g(a)) | \(g(a - s)) | \(s.isNaN ? "non mesuré" : String(format: "%+.1f", (a - s) / s * 100)) | \(g(worst)) |\n"
    }
}
md += "\nGags « vitre visible » = images où la réfraction selon la profondeur a été active (`images réfr. prof.` > 0).\n"
try md.write(to: benchDir.appendingPathComponent("BENCH.md"), atomically: true, encoding: .utf8)
log("bench.csv et BENCH.md écrits ; FIN DU BANC")
