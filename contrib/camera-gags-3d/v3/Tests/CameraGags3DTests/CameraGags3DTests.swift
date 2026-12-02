// Tests de CameraGags3DGilligan (swift-testing). GPU réel requis (Metal).
// v2 : copie des tests v1 (inchangés sauf le chemin racine) ; les tests v2 sont dans V2Tests.swift.
// Référence 2D : module CameraGags2DRef = copie non modifiée de contrib/camera-gags/Sources + Ref2DShim.
import Foundation
import Metal
import Testing
import simd
@testable import CameraGags3DGilligan
import CameraGags2DRef

// v2 : Tests/CameraGags3DTests/x.swift → v2/ (3 niveaux ; la v1 en avait 4 depuis _harness/)
let g3dRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent()

/// Instant représentatif de chaque gag (aussi utilisé par les aperçus).
let representative: [G3DGag: Float] = [
    .pigeon: 0.55, .vitre: 1.6, .plumes: 1.3, .etoiles: 1.9, .salete: 4.5, .punk: 5.0, .raclette: 5.3,
    .baguette: 7.4, .etincelles: 7.9, .reflet: 8.7, .vitesse: 8.85, .tambours: 22.82, .ailes: 24.0,
    .sable: 25.95, .flash: 0.93, .noir: 26.5,
]

@MainActor
struct Rig {
    let dev: MTLDevice
    let r: CameraGags3DRenderer
    init(assets: URL? = g3dRoot.appendingPathComponent("assets")) throws {
        dev = try #require(MTLCreateSystemDefaultDevice())
        r = try CameraGags3DRenderer(device: dev, assetsDirectory: assets)
    }
}

func fnv(_ px: [UInt8]) -> UInt64 {
    var h: UInt64 = 0xcbf29ce484222325
    for b in px { h = (h ^ UInt64(b)) &* 0x100000001b3 }
    return h
}

@MainActor @Suite("CameraGags3DGilligan", .serialized)
struct CameraGags3DTests {
    @Test("shaders compilés à l'exécution + pipelines (3 formats) + atlas CC0 réel")
    func shaders() throws {
        let rig = try Rig()
        #expect(!rig.r.usingFallbackAtlas)
        for n in ["g3dLitVS", "g3dLitFS", "g3dSpriteVS", "g3dSpriteFS", "g3dGlassVS", "g3dGlassFS", "g3dFullVS", "g3dFullFS", "g3dBackFS"] {
            #expect(rig.r.library.makeFunction(name: n) != nil, "fonction \(n)")
        }
        for f: MTLPixelFormat in [.bgra8Unorm, .rgba8Unorm, .rgba16Float] { try rig.r.preparePipelines(colorPixelFormat: f) }
        #expect(rig.r.atlas.width == 1024 && rig.r.atlas.height == 1024)
    }

    @Test("atlas de secours si le PNG manque")
    func fallback() throws {
        let rig = try Rig(assets: URL(fileURLWithPath: "/nonexistent-camera-gags-3d"))
        #expect(rig.r.usingFallbackAtlas)
    }

    @Test("maillages : tous non vides, sommets finis")
    func meshes() throws {
        let rig = try Rig()
        for id in G3DMeshID.allCases {
            #expect(rig.r.vertexCount(id) >= 3, "maillage \(id)")
            let v = G3DMeshes.build(id)
            #expect(v.allSatisfy { $0.isFinite }, "NaN dans \(id)")
            #expect(v.count % 36 == 0, "triangles complets \(id)")
        }
    }

    @Test("horaire identique au module 2D (GagSchedule / CameraGagTimeline)")
    func scheduleMatches2D() {
        let c = Ref2D.constants
        let S = G3DSchedule.self
        let mine: [String: Float] = ["pigeonImpact": S.pigeonImpact, "pigeonSlideStart": S.pigeonSlideStart, "pigeonFallStart": S.pigeonFallStart,
                                     "pigeonGone": S.pigeonGone, "punkEnter": S.punkEnter, "washStart": S.washStart, "washEnd": S.washEnd,
                                     "wandStart": S.wandStart, "repairDone": S.repairDone, "ejectStart": S.ejectStart, "drumCrash": S.drumCrash,
                                     "grabMoment": S.grabMoment, "buttImpact": S.buttImpact, "release": S.release, "sandImpact": S.sandImpact,
                                     "totalDuration": S.totalDuration, "fadeStart": S.fadeStart]
        #expect(c.count == mine.count)
        for (k, v) in c { #expect(mine[k] == v, "constante \(k) : 2D \(v) / 3D \(String(describing: mine[k]))") }
        #expect(Ref2D.drumHits == S.drumHits)
        #expect(Ref2D.washStrokes == S.washStrokes)
        let w = Ref2D.drumShakeWindow
        #expect(w.start == G3DGag.tambours.span.start && abs(w.end - G3DGag.tambours.span.end) < 1e-5)
    }

    @Test("chaque gag présent avec le même début et la même durée qu'en 2D", arguments: G3DGag.allCases)
    func spans(_ gag: G3DGag) {
        let aspect: Float = 16.0 / 10.0
        let step: Float = 1.0 / 240.0
        var first2D: Float?, last2D: Float?, first3D: Float?, last3D: Float?
        var mismatches = 0
        var i = -120
        while true {
            let t = Float(i) * step
            if t > 28 { break }
            let p2 = Ref2D.present(gag.rawValue, t: t, aspect: aspect)
            let p3 = LensOverlay3D.build(t: t, space: G3DLensSpace(aspect: aspect)).active.contains(gag)
            if p2 { if first2D == nil { first2D = t }; last2D = t }
            if p3 { if first3D == nil { first3D = t }; last3D = t }
            if p2 != p3 { mismatches += 1 }
            i += 1
        }
        #expect(first2D != nil && first3D != nil, "\(gag) jamais présent (2D \(String(describing: first2D)) / 3D \(String(describing: first3D)))")
        guard let f2 = first2D, let f3 = first3D, let l2 = last2D, let l3 = last3D else { return }
        #expect(abs(f2 - f3) <= step + 1e-4, "\(gag) début 2D \(f2) / 3D \(f3)")
        #expect(abs(l2 - l3) <= step + 1e-4, "\(gag) fin 2D \(l2) / 3D \(l3)")
        #expect(abs(f3 - gag.span.start) <= step + 1e-4, "\(gag) début 3D \(f3) vs span \(gag.span.start)")
        if gag == .vitre {
            // la craque s'efface par easing : < 0,001 dès ≈ 8,30 s, la réparation finit à 8,4 s (span)
            #expect(l3 <= gag.span.end && l3 > gag.span.end - 0.15, "vitre fin \(l3)")
        } else if gag.span.end < 27 {
            #expect(abs(l3 + step - gag.span.end) <= 2 * step + 1e-4, "\(gag) fin 3D \(l3) vs span \(gag.span.end)")
        }
        #expect(mismatches <= 2, "\(gag) : \(mismatches) instants en désaccord")
    }

    @Test("requêtes miroir identiques au 2D (crackAmount, blackAlpha, dirtAmount, pigeonState, punkState)")
    func queries() {
        for a: Float in [4.0 / 3.0, 16.0 / 10.0, 16.0 / 9.0] {
            var t: Float = -0.5
            while t <= 27.5 {
                #expect(abs(LensOverlay3D.crackAmount(at: t) - Ref2D.crackAmount(t)) < 1e-6)
                #expect(abs(LensOverlay3D.blackAlpha(at: t) - Ref2D.blackAlpha(t)) < 1e-6)
                #expect(abs(LensOverlay3D.dirtAmount(at: t, aspect: a) - Ref2D.dirtAmount(t, aspect: a)) < 1e-6)
                let p3 = LensOverlay3D.pigeonState(at: t, aspect: a), p2 = Ref2D.pigeon(t, aspect: a)
                #expect((p3 == nil) == (p2 == nil))
                if let p3, let p2 { #expect(simd_length(p3.center - p2.center) < 1e-5 && abs(p3.size - p2.size) < 1e-6 && p3.dazed == p2.dazed) }
                let k3 = LensOverlay3D.punkState(at: t, aspect: a), k2 = Ref2D.punk(t, aspect: a)
                #expect(k3.visible == k2.visible && simd_length(k3.head - k2.head) < 1e-5)
                t += 0.05
            }
        }
    }

    @Test("objets 3D projetés au même endroit que les sprites 2D (pigeon, punk)")
    func screenPlacement() {
        let a: Float = 16.0 / 10.0
        let L = G3DLensSpace(aspect: a)
        var t: Float = 0
        var checked = 0
        while t < 9.3 {
            let f = LensOverlay3D.build(t: t, space: L)
            if let p2 = Ref2D.pigeon(t, aspect: a), let core = f.draws.first(where: { $0.mesh == .pigeonCore }) {
                let c = core.model.columns.3
                let lens = L.lens(SIMD3(c.x, c.y, c.z))
                #expect(simd_length(lens - p2.center) < 1e-3, "pigeon t=\(t) 3D \(lens) / 2D \(p2.center)")
                checked += 1
            }
            let k2 = Ref2D.punk(t, aspect: a)
            if k2.visible, let head = f.draws.first(where: { $0.mesh == .punkHead }) {
                let c = head.model.columns.3
                #expect(simd_length(L.lens(SIMD3(c.x, c.y, c.z)) - k2.head) < 1e-3, "punk t=\(t)")
                checked += 1
            }
            t += 1.0 / 30.0
        }
        #expect(checked > 250)
    }

    @Test("placement en espace caméra : tout devant le plan proche et derrière la vitre")
    func cameraSpace() {
        let L = G3DLensSpace(aspect: 16.0 / 10.0)
        var bounds: [G3DMeshID: (SIMD3<Float>, SIMD3<Float>)] = [:]
        for id in G3DMeshID.allCases { let b = CameraGags3DRenderer.localBounds(id); bounds[id] = (b.min, b.max) }
        var t: Float = 0
        var draws = 0, nearViol = 0, farViol = 0, paneViol = 0, nan = 0
        var worstPane: Float = 0
        var byMesh: [String: Int] = [:]
        while t <= 27 {
            let f = LensOverlay3D.build(t: t, space: L)
            for d in f.draws {
                let (lo, hi) = bounds[d.mesh]!
                for k in 0..<8 {
                    let p = SIMD3<Float>(k & 1 == 0 ? lo.x : hi.x, k & 2 == 0 ? lo.y : hi.y, k & 4 == 0 ? lo.z : hi.z)
                    let q = d.model * SIMD4(p, 1)
                    if !(q.x.isFinite && q.y.isFinite && q.z.isFinite) { nan += 1; continue }
                    if -q.z <= L.near { nearViol += 1 }
                    if -q.z >= L.far { farViol += 1 }
                    if -q.z < L.paneDepth - 0.004 { paneViol += 1; worstPane = max(worstPane, L.paneDepth - (-q.z)); byMesh["\(d.mesh)", default: 0] += 1 }
                }
                draws += 1
            }
            for s in f.sprites where -s.center.z <= L.near || !s.center.z.isFinite { nearViol += 1 }
            t += 1.0 / 30.0
        }
        #expect(draws > 5000)
        #expect(nan == 0)
        #expect(nearViol == 0, "\(nearViol) coins devant le plan proche")
        #expect(farViol == 0)
        // Boîtes englobantes (conservatrices) : tolérance de 4 mm devant la vitre.
        #expect(paneViol == 0, "\(paneViol) coins de boîte devant la vitre (pire \(worstPane) m) \(byMesh)")
    }

    @Test("déterminisme : même t → même image (aussi après un seek)")
    func determinism() throws {
        let rig = try Rig()
        let off = try G3DOffscreen(renderer: rig.r, width: 320, height: 200)
        for t: Float in [1.6, 7.9, 22.82, 25.95] {
            let f1 = LensOverlay3D.build(t: t, space: G3DLensSpace(aspect: 1.6)), f2 = LensOverlay3D.build(t: t, space: G3DLensSpace(aspect: 1.6))
            #expect(f1.draws.count == f2.draws.count && f1.sprites.count == f2.sprites.count)
            for (a, b) in zip(f1.draws, f2.draws) { #expect(a.model == b.model && a.tint == b.tint) }
            let h1 = fnv(try off.render(t: t))
            _ = try off.render(t: t + 3.3)
            let h2 = fnv(try off.render(t: t))
            #expect(h1 == h2, "image t=\(t)")
        }
    }

    @Test("rendu hors écran de chaque gag sans erreur GPU, et visible", arguments: G3DGag.allCases)
    func renderEachGag(_ gag: G3DGag) throws {
        let rig = try Rig()
        let off = try G3DOffscreen(renderer: rig.r, width: 480, height: 300)
        let t = representative[gag]!
        let f = LensOverlay3D.build(t: t, space: G3DLensSpace(aspect: 1.6))
        #expect(f.active.contains(gag), "\(gag) actif à t=\(t)")
        let empty = try off.render(t: -1)
        let px = try off.render(t: t)
        #expect(off.lastGPUError == nil)
        var diff = 0
        var i = 0
        while i < px.count { if abs(Int(px[i]) - Int(empty[i])) + abs(Int(px[i + 1]) - Int(empty[i + 1])) + abs(Int(px[i + 2]) - Int(empty[i + 2])) > 24 { diff += 1 }; i += 4 }
        #expect(diff > 200, "\(gag) : seulement \(diff) pixels changés")
    }

    @Test("éclairage de la scène : soleil, éclair et lave changent l'image")
    func lighting() throws {
        let rig = try Rig()
        let off = try G3DOffscreen(renderer: rig.r, width: 320, height: 200)
        var left = G3DLighting.tropicalDay; left.sunDirection = simd_normalize(SIMD3(-0.8, 0.4, 0.4))
        var right = G3DLighting.tropicalDay; right.sunDirection = simd_normalize(SIMD3(0.8, 0.4, 0.4))
        let a = try off.render(t: 5.0, lighting: left, backdrop: false), b = try off.render(t: 5.0, lighting: right, backdrop: false)
        #expect(fnv(a) != fnv(b))
        var fl = G3DLighting.tropicalDay; fl.flashIntensity = 1
        var lv = G3DLighting.tropicalDay; lv.lavaIntensity = 1; lv.lavaDirection = SIMD3(0, 0, 1)
        func mean(_ p: [UInt8]) -> Double { var s = 0.0; var i = 0; while i < p.count { s += Double(p[i]) + Double(p[i + 1]) + Double(p[i + 2]); i += 4 }; return s }
        let base = try off.render(t: 5.0, backdrop: false)
        #expect(mean(try off.render(t: 5.0, lighting: fl, backdrop: false)) > mean(base))
        #expect(mean(try off.render(t: 5.0, lighting: lv, backdrop: false)) > mean(base))
        // La matrice de vue de la scène fait tourner le soleil en espace caméra.
        let view = g3dLookAt(eye: .zero, target: SIMD3(1, 0, 0), up: SIMD3(0, 1, 0))
        #expect(fnv(try off.render(t: 5.0, view: view, backdrop: false)) != fnv(base))
    }

    @Test("API miroir : build(t:width:height:) et tambours optionnels")
    func apiMirror() {
        let f = LensOverlay3D.build(t: 1.6, width: 1280, height: 800)
        #expect(abs(f.space.aspect - 1.6) < 1e-6)
        #expect(f.active.contains(.pigeon) && f.active.contains(.vitre))
        var o = G3DOptions(); o.showDrums = false
        #expect(!LensOverlay3D.build(t: 21, width: 1280, height: 800, options: o).active.contains(.tambours))
        #expect(LensOverlay3D.build(t: 21, width: 1280, height: 800).active.contains(.tambours))
        // couche 2D non vide aux mêmes instants (sanity de la référence)
        #expect(Ref2D.lensVertexCount(t: 1.6, width: 1280, height: 800) > 0)
    }
}
