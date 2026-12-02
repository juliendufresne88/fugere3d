// Tests v2 : réfraction complète, soft particles, polissage, sons, outils du banc. GPU réel requis.
import Foundation
import Metal
import QuartzCore
import Testing
import simd
@testable import CameraGags3DGilligan
import CameraGags2DRef
import G3DHarnessUtil

func pixelDiff(_ a: [UInt8], _ b: [UInt8], threshold: Int = 12) -> Int {
    var n = 0, i = 0
    while i < min(a.count, b.count) {
        if abs(Int(a[i]) - Int(b[i])) + abs(Int(a[i + 1]) - Int(b[i + 1])) + abs(Int(a[i + 2]) - Int(b[i + 2])) > threshold { n += 1 }
        i += 4
    }
    return n
}
func meanAbs(_ a: [UInt8], _ b: [UInt8]) -> Double {
    var s = 0.0
    for i in 0..<min(a.count, b.count) { s += Double(abs(Int(a[i]) - Int(b[i]))) }
    return s / Double(max(1, a.count))
}

@MainActor @Suite("CameraGags3DGilligan v2", .serialized)
struct V2Tests {
    @Test("v2 : chemins de réfraction (off / cracks / full) sur une cible non framebufferOnly")
    func refractionPaths() throws {
        let rig = try Rig()
        let off = try G3DOffscreen(renderer: rig.r, width: 320, height: 200)
        rig.r.refractionMode = .full
        _ = try off.render(t: 1.6)
        #expect(rig.r.lastStats.refractionPath == .full)
        #expect(rig.r.lastStats.copiedTarget && rig.r.lastStats.renderEncoders == 2)
        _ = try off.render(t: 24.0)                       // vitre absente : pas de copie, une seule passe
        #expect(rig.r.lastStats.refractionPath == .full && !rig.r.lastStats.copiedTarget && rig.r.lastStats.renderEncoders == 1)
        rig.r.refractionMode = .cracks
        _ = try off.render(t: 1.6)
        #expect(rig.r.lastStats.refractionPath == .cracks && !rig.r.lastStats.copiedTarget)
        _ = try off.render(t: 1.6, backdrop: false)       // pas de sceneColor → rien
        #expect(rig.r.lastStats.refractionPath == .none)
        rig.r.refractionMode = .off
        _ = try off.render(t: 1.6)
        #expect(rig.r.lastStats.refractionPath == .none)
        #expect(off.lastGPUError == nil)
    }

    @Test("v2 : drawable framebufferOnly → repli sans copie ; framebufferOnly = false → réfraction full")
    func framebufferOnlyFallback() throws {
        let rig = try Rig()
        for fbOnly in [true, false] {
            let layer = CAMetalLayer()
            layer.device = rig.dev
            layer.pixelFormat = .bgra8Unorm
            layer.framebufferOnly = fbOnly
            layer.drawableSize = CGSize(width: 256, height: 160)
            let d = try #require(layer.nextDrawable(), "CAMetalLayer.nextDrawable() hors fenêtre")
            #expect(d.texture.isFramebufferOnly == fbOnly)
            let q = try #require(rig.dev.makeCommandQueue())
            let cb = try #require(q.makeCommandBuffer())
            rig.r.refractionMode = .full
            try rig.r.encode(commandBuffer: cb, target: d.texture, sceneColor: nil, t: 1.6, view: matrix_identity_float4x4, lighting: .tropicalDay)
            cb.commit(); cb.waitUntilCompleted()
            #expect(cb.error == nil)
            #expect(rig.r.lastStats.refractionPath == (fbOnly ? .unavailableFramebufferOnly : .full))
            #expect(rig.r.lastStats.copiedTarget == !fbOnly)
        }
    }

    @Test("v2 : la réfraction full déforme l'image le long des craques, et rien quand la vitre est absente")
    func fullRefractionEffect() throws {
        let rig = try Rig()
        let off = try G3DOffscreen(renderer: rig.r, width: 640, height: 400)
        rig.r.refractionMode = .off
        let a = try off.render(t: 1.6)
        let a0 = try off.render(t: 24.0), b0 = try off.render(t: 0.5)
        rig.r.refractionMode = .full
        let f = try off.render(t: 1.6)
        #expect(pixelDiff(a, f) > 300, "full vs off à 1,6 s : \(pixelDiff(a, f)) pixels")
        #expect(fnv(a0) == fnv(try off.render(t: 24.0)), "vitre absente : image identique off/full")
        #expect(fnv(b0) == fnv(try off.render(t: 0.5)), "avant l'impact : image identique off/full")
        // v1 (.cracks) masquait la réfraction sur les objets des gags ; full réfracte aussi le pigeon derrière la vitre.
        rig.r.refractionMode = .cracks
        let c = try off.render(t: 1.6)
        #expect(pixelDiff(c, f) > 100, "full vs cracks : \(pixelDiff(c, f))")
    }

    @Test("v2 : IOR et dispersion pilotent la déviation")
    func iorAndDispersion() throws {
        let rig = try Rig()
        let off = try G3DOffscreen(renderer: rig.r, width: 640, height: 400)
        rig.r.refractionMode = .off
        let base = try off.render(t: 2.0)
        rig.r.refractionMode = .full
        rig.r.glassIOR = 1.0001; rig.r.glassDispersion = 0
        let weak = meanAbs(base, try off.render(t: 2.0))
        rig.r.glassIOR = 1.52
        let strong0 = try off.render(t: 2.0)
        rig.r.glassDispersion = 0.012
        let strong = try off.render(t: 2.0)
        #expect(meanAbs(base, strong) > 0, "réfraction visible")
        #expect(meanAbs(base, strong0) > weak * 1.5, "IOR 1,52 (\(meanAbs(base, strong0))) dévie plus qu'IOR≈1 (\(weak))")
        #expect(fnv(strong0) != fnv(strong), "la dispersion change l'image")
        #expect(off.lastGPUError == nil)
    }

    @Test("v2 : soft particles (profondeur de vue en mémoire de tuile) changent les sprites qui touchent des objets")
    func softParticles() throws {
        let rig = try Rig()
        #expect(rig.r.usesMemorylessAttachments, "GPU Apple : profondeur et color(1) en mémoire de tuile")
        let off = try G3DOffscreen(renderer: rig.r, width: 640, height: 400)
        var changed = 0
        for t: Float in [25.85, 7.9, 22.82, 1.0] {
            rig.r.softParticles = false
            let hard = try off.render(t: t)
            rig.r.softParticles = true
            let soft = try off.render(t: t)
            changed += pixelDiff(hard, soft, threshold: 3)
        }
        #expect(changed > 50, "soft particles : \(changed) pixels changés")
        // sans aucun sprite : identique
        let f = LensOverlay3D.build(t: 24.0, space: G3DLensSpace(aspect: 1.6))
        if f.sprites.isEmpty {
            rig.r.softParticles = false
            let h = try off.render(t: 24.0)
            rig.r.softParticles = true
            #expect(fnv(h) == fnv(try off.render(t: 24.0)))
        }
    }

    @Test("v2 : polissage — options.v1 sans ajouts, v2 avec poussière de verre, halos, éclats, densité réglable")
    func polish() {
        let L = G3DLensSpace(aspect: 1.6)
        func n(_ t: Float, _ o: G3DOptions, _ g: G3DGag) -> Int { LensOverlay3D.build(t: t, space: L, options: o).sprites.filter { $0.gag == g }.count }
        #expect(n(1.0, .v1, .vitre) == 0)
        #expect(n(1.0, G3DOptions(), .vitre) == 18)
        #expect(n(23.1, G3DOptions(), .tambours) > n(23.1, .v1, .tambours))
        #expect(n(7.9, G3DOptions(), .etincelles) > n(7.9, .v1, .etincelles))
        var dense = G3DOptions(); dense.particleDensity = 2
        var none = G3DOptions(); none.particleDensity = 0
        #expect(n(1.0, dense, .vitre) == 36 && n(1.0, none, .vitre) == 0)
        let grains = { (o: G3DOptions) in LensOverlay3D.build(t: 26.1, space: L, options: o).draws.filter { $0.mesh == .sandGrain }.count }
        #expect(grains(G3DOptions()) > grains(.v1))
        // plumes : apparition douce (alpha croissant pendant 80 ms), sans changer les positions
        let p0 = LensOverlay3D.build(t: 0.905, space: L).draws.filter { $0.mesh == .feather }
        let p0v1 = LensOverlay3D.build(t: 0.905, space: L, options: .v1).draws.filter { $0.mesh == .feather }
        #expect(p0.count == p0v1.count && p0.count > 0)
        for (a, b) in zip(p0, p0v1) { #expect(a.model == b.model && a.tint.w < b.tint.w) }
        // gags actifs identiques avec ou sans polissage (synchro 2D inchangée)
        var t: Float = 0
        var diff = 0
        while t < 27 { if LensOverlay3D.build(t: t, space: L).active != LensOverlay3D.build(t: t, space: L, options: .v1).active { diff += 1 }; t += 1.0 / 60.0 }
        #expect(diff == 0, "\(diff) instants où les gags actifs diffèrent")
    }

    @Test("v2 : sons — un son par gag, déclenchés aux instants du 2D")
    func soundCues() {
        let cues = G3DSounds.cues()
        for g in G3DGag.allCases { #expect(cues.contains { $0.gag == g }, "aucun son pour \(g)") }
        let ref = Ref2D.audioCues
        for c in cues {
            guard let e = c.event2D else { continue }
            #expect(ref.contains { $0.event == e && abs($0.time - c.time) < 1e-6 }, "\(c.gag) à \(c.time) s : pas d'événement 2D \(e) au même instant")
        }
        #expect(cues.filter { $0.event2D == nil }.map(\.gag).sorted() == [.salete, .noir])
        // chaque son tombe dans la fenêtre visible de son gag (sauf l'avant-impact du pigeon, déjà visible)
        for c in cues { let s = c.gag.span; #expect(c.time >= s.start - 1e-4 && c.time <= s.end + 1e-4, "\(c.gag) \(c.time) hors [\(s.start), \(s.end)]") }
        #expect(G3DSounds.cues(after: 5, through: 2).isEmpty)
        #expect(G3DSounds.cues(after: -1, through: 27).count == cues.count)
        #expect(G3DSounds.cues(after: 0.9, through: 0.96).map(\.gag) == [.vitre, .salete, .plumes])
        #expect(cues.map(\.time) == cues.map(\.time).sorted())
    }

    @Test("v2 : synthèse des sons (finie, crête ≤ 0,9, déterministe) et WAV à jour dans assets/sounds", arguments: G3DGag.allCases)
    func soundSamples(_ g: G3DGag) throws {
        for v in G3DSounds.variants(of: g) {
            let x = G3DSounds.samples(for: g, variant: v)
            #expect(x.count > 4000 && x.count < Int(G3DSounds.sampleRate * 2))
            #expect(x.allSatisfy { $0.isFinite && abs($0) <= 0.9 })
            #expect(x.reduce(Float(0)) { max($0, abs($1)) } > 0.5)
            #expect(x == G3DSounds.samples(for: g, variant: v))
            let wav = G3DSounds.wavData(x)
            #expect(wav.count == 44 + x.count * 2)
            let disk = try Data(contentsOf: g3dRoot.appendingPathComponent("assets/sounds/" + G3DSounds.fileName(g, variant: v)))
            #expect(disk == wav, "assets/sounds/\(G3DSounds.fileName(g, variant: v)) à régénérer (g3d-tools sons)")
        }
    }

    @Test("v2 : temps GPU mesuré par le rendu hors écran, percentiles du banc")
    func benchTools() throws {
        let rig = try Rig()
        let off = try G3DOffscreen(renderer: rig.r, width: 320, height: 200)
        _ = try off.render(t: 1.6)
        #expect(off.lastGPUTime > 0 && off.lastGPUTime < 1)
        #expect(G3DStats.percentile([1, 2, 3, 4, 5], 50) == 3)
        #expect(abs(G3DStats.percentile([0, 10], 99) - 9.9) < 1e-9)
        #expect(G3DStats.percentile([], 50).isNaN)
        #expect(G3DStats.mean([2, 4]) == 3)
    }

    @Test("v2 : l'optimisation de la vitre (disque englobant des craques) ne change pas l'image")
    func crackCullingInvisible() throws {
        let rig = try Rig()
        let off = try G3DOffscreen(renderer: rig.r, width: 640, height: 400)
        for m in [G3DRefractionMode.cracks, .full] {
            rig.r.refractionMode = m
            for t: Float in [0.95, 1.6, 4.5, 5.3, 8.0] {
                rig.r.crackCulling = false
                let a = try off.render(t: t)
                rig.r.crackCulling = true
                let b = try off.render(t: t)
                #expect(pixelDiff(a, b, threshold: 2) == 0, "\(m) t=\(t) : \(pixelDiff(a, b, threshold: 2)) pixels")
            }
        }
    }

    @Test("v2 : nouvelles fonctions Metal compilées à l'exécution, pipelines pour 3 formats")
    func shadersV2() throws {
        let rig = try Rig()
        #expect(G3DShaderSource.metal.contains("G3D_V2"))
        for f: MTLPixelFormat in [.bgra8Unorm, .rgba8Unorm, .rgba16Float, .bgra8Unorm_srgb] { try rig.r.preparePipelines(colorPixelFormat: f) }
        let off = try G3DOffscreen(renderer: rig.r, width: 320, height: 200)
        for t: Float in stride(from: 0, through: 27, by: 0.75) { _ = try off.render(t: t); #expect(off.lastGPUError == nil, "t=\(t)") }
    }
}
