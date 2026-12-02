// Tests v3 : profondeur de la scène de l'app (lecture seule) — réfraction selon la profondeur, soft particles près de
// la géométrie, repli identique à la v2. GPU réel requis. La « scène de l'app » est ici le décor d'aperçu AVEC profondeur
// (G3DOffscreen.sceneDepthTexture : depth32Float, renderTarget + shaderRead, private, comme le GlobeRenderer).
import Foundation
import Metal
import Testing
import simd
@testable import CameraGags3DGilligan
import G3DHarnessUtil

/// Écart moyen (somme |ΔR|+|ΔG|+|ΔB|, 0…765) dans un disque de pixels.
func diskDiff(_ a: [UInt8], _ b: [UInt8], w: Int, h: Int, cx: Float, cy: Float, r: Float) -> Double {
    var s = 0.0, n = 0
    for y in max(0, Int(cy - r))..<min(h, Int(cy + r) + 1) {
        for x in max(0, Int(cx - r))..<min(w, Int(cx + r) + 1) {
            let dx = Float(x) + 0.5 - cx, dy = Float(y) + 0.5 - cy
            guard dx * dx + dy * dy <= r * r else { continue }
            let i = (y * w + x) * 4
            s += Double(abs(Int(a[i]) - Int(b[i])) + abs(Int(a[i + 1]) - Int(b[i + 1])) + abs(Int(a[i + 2]) - Int(b[i + 2])))
            n += 1
        }
    }
    return s / Double(max(1, n))
}
/// Somme de luminance (pour mesurer l'énergie des sprites).
func lumaSum(_ a: [UInt8]) -> Double {
    var s = 0.0, i = 0
    while i < a.count { s += 0.2126 * Double(a[i]) + 0.7152 * Double(a[i + 1]) + 0.0722 * Double(a[i + 2]); i += 4 }
    return s
}
func lumaDelta(_ a: [UInt8], _ b: [UInt8]) -> Double { lumaSum(a) - lumaSum(b) }

/// Instants clés des 16 gags (mêmes que les captures v2).
let v3Shots: [(G3DGag, Float)] = [
    (.pigeon, 0.55), (.flash, 0.93), (.plumes, 1.3), (.vitre, 1.6), (.etoiles, 1.9), (.salete, 4.5), (.punk, 5.0), (.raclette, 5.3),
    (.baguette, 7.4), (.etincelles, 7.9), (.reflet, 8.7), (.vitesse, 8.85), (.tambours, 23.08), (.ailes, 24.0), (.sable, 25.95), (.noir, 26.5),
]

@MainActor @Suite("CameraGags3DGilligan v3 (profondeur de la scène)", .serialized)
struct V3Tests {
    static let W = 640, H = 360

    @Test("v3 : sans profondeur, image IDENTIQUE octet pour octet à la v2 (16 gags, modes full / cracks / off)")
    func noDepthIdenticalToV2() throws {
        let rig = try Rig()
        let v2 = try V2Rig(device: rig.dev, assets: g3dRoot.appendingPathComponent("assets"), width: Self.W, height: Self.H)
        let off = try G3DOffscreen(renderer: rig.r, width: Self.W, height: Self.H)
        var compared = 0
        for (g, t) in v3Shots {
            for m in [G3DRefractionMode.full, .cracks, .off] {
                rig.r.refractionMode = m
                let a = try off.render(t: t)
                #expect(rig.r.lastStats.sceneDepth == .none && !rig.r.lastStats.depthAwareRefraction)
                let b = try v2.render(t: t, mode: m.rawValue)
                #expect(a == b, "\(g.rawValue) t=\(t) mode \(m.rawValue) : \(pixelDiff(a, b, threshold: 0)) pixels diffèrent de la v2")
                compared += 1
            }
        }
        #expect(compared == 48)
        #expect(off.lastGPUError == nil && v2.gpuError == nil)
        rig.r.refractionMode = .full
    }

    @Test("v3 : profondeur inutilisable (taille, usage, format, near/far) → statut explicite et image identique à « sans profondeur »")
    func invalidDepthFallsBack() throws {
        let rig = try Rig()
        let off = try G3DOffscreen(renderer: rig.r, width: Self.W, height: Self.H)
        rig.r.refractionMode = .full
        let ref = try off.render(t: 1.6)
        func tex(_ fmt: MTLPixelFormat, _ w: Int, _ h: Int, _ usage: MTLTextureUsage) throws -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: fmt, width: w, height: h, mipmapped: false)
            d.usage = usage; d.storageMode = .private
            return try #require(rig.dev.makeTexture(descriptor: d))
        }
        let cases: [(G3DSceneDepth, G3DSceneDepthStatus)] = [
            (G3DSceneDepth(texture: try tex(.depth32Float, Self.W / 2, Self.H / 2, [.renderTarget, .shaderRead]), near: 0.05, far: 100), .sizeMismatch),
            (G3DSceneDepth(texture: try tex(.depth32Float, Self.W, Self.H, [.renderTarget]), near: 0.05, far: 100), .notShaderRead),
            (G3DSceneDepth(texture: try tex(.r32Float, Self.W, Self.H, [.renderTarget, .shaderRead]), near: 0.05, far: 100), .unsupportedFormat),
            (G3DSceneDepth(texture: try tex(.depth32Float, Self.W, Self.H, [.renderTarget, .shaderRead]), near: 5, far: 1), .invalidRange),
        ]
        for (sd, want) in cases {
            guard let cb = off.queue.makeCommandBuffer() else { Issue.record("cb"); return }
            try rig.r.encodePreviewBackdrop(commandBuffer: cb, target: off.scene, view: matrix_identity_float4x4, lighting: .tropicalDay)
            let bl = try #require(cb.makeBlitCommandEncoder()); bl.copy(from: off.scene, to: off.color); bl.endEncoding()
            try rig.r.encode(commandBuffer: cb, target: off.color, sceneColor: off.scene, t: 1.6, view: matrix_identity_float4x4,
                             lighting: .tropicalDay, sceneDepth: sd)
            cb.commit(); cb.waitUntilCompleted()
            #expect(cb.error == nil)
            #expect(rig.r.lastStats.sceneDepth == want, "attendu \(want), obtenu \(rig.r.lastStats.sceneDepth)")
            #expect(!rig.r.lastStats.depthAwareRefraction)
            var px = [UInt8](repeating: 0, count: Self.W * Self.H * 4)
            px.withUnsafeMutableBytes { off.color.getBytes($0.baseAddress!, bytesPerRow: Self.W * 4, from: MTLRegionMake2D(0, 0, Self.W, Self.H), mipmapLevel: 0) }
            #expect(px == ref, "\(want) : \(pixelDiff(px, ref, threshold: 0)) pixels diffèrent")
        }
    }

    @Test("v3 : linéarisation de la profondeur — le tampon écrit par le décor relit bien la distance (CPU = GPU)")
    func depthLinearization() throws {
        let rig = try Rig()
        let off = try G3DOffscreen(renderer: rig.r, width: 64, height: 36)
        for wall: Float in [0.31, 0.5, 3.0, 12.0] {   // < 21 m : au centre, la mer d'aperçu est à ~22 m
            let pr = G3DV3Props.wall(wall)
            _ = try off.render(t: 24.0, props: pr)
            // copie de la profondeur (private) vers un tampon partagé
            let cb = try #require(off.queue.makeCommandBuffer())
            let buf = try #require(rig.dev.makeBuffer(length: 64 * 36 * 4, options: .storageModeShared))
            let bl = try #require(cb.makeBlitCommandEncoder())
            bl.copy(from: off.sceneDepthTexture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                    sourceSize: MTLSize(width: 64, height: 36, depth: 1), to: buf, destinationOffset: 0, destinationBytesPerRow: 64 * 4,
                    destinationBytesPerImage: 64 * 36 * 4)
            bl.endEncoding(); cb.commit(); cb.waitUntilCompleted()
            let d = buf.contents().bindMemory(to: Float.self, capacity: 64 * 36)[18 * 64 + 32]
            let sd = G3DSceneDepth(texture: off.sceneDepthTexture, near: pr.near, far: pr.far)
            let z = sd.viewDepthMeters(d)
            #expect(abs(z - wall) / wall < 2e-3, "mur à \(wall) m relu à \(z) m (d = \(d))")
        }
        let sd = G3DSceneDepth(texture: off.sceneDepthTexture, near: 0.05, far: 2000)
        #expect(abs(sd.viewDepthMeters(0) - 0.05) < 1e-5)
        #expect(abs(sd.viewDepthMeters(1) - 2000) / 2000 < 2e-3)   // d = 1 : 1 + A ≈ −2,5e-5 en Float
    }

    @Test("v3 : un objet de la scène tout contre la vitre n'est plus décalé par la réfraction (rocher à 0,31–0,37 m)")
    func closeObjectNotShifted() throws {
        let rig = try Rig()
        let off = try G3DOffscreen(renderer: rig.r, width: Self.W, height: Self.H)
        rig.r.refractionMode = .full
        let t: Float = 4.5                                 // craques visibles, pigeon parti
        let aspect = Float(Self.W) / Float(Self.H)
        let pr = G3DV3Props.rockBehindImpact(t: t, aspect: aspect, depth: 0.34, radius: 0.03)
        let L = G3DLensSpace(aspect: aspect)
        let imp = LensOverlay3D.build(t: t, space: L).glass.impact
        let cx = imp.x / aspect * Float(Self.W), cy = imp.y * Float(Self.H)
        let rpx = 0.03 / 0.34 / (2 * L.tanHalf) * Float(Self.H) * 0.8
        // référence « sans déplacement » : même vitre (craques, liserés, reflets) avec un IOR ≈ 1 et sans dispersion.
        rig.r.glassIOR = 1.0001; rig.r.glassDispersion = 0
        let still = try off.render(t: t, props: pr, giveDepth: true)
        rig.r.glassIOR = 1.52; rig.r.glassDispersion = 0.012
        let v2 = try off.render(t: t, props: pr, giveDepth: false)
        #expect(rig.r.lastStats.sceneDepth == .none && !rig.r.lastStats.depthAwareRefraction)
        let v3 = try off.render(t: t, props: pr, giveDepth: true)
        #expect(rig.r.lastStats.sceneDepth == .used && rig.r.lastStats.depthAwareRefraction)
        let e2 = diskDiff(v2, still, w: Self.W, h: Self.H, cx: cx, cy: cy, r: rpx)
        let e3 = diskDiff(v3, still, w: Self.W, h: Self.H, cx: cx, cy: cy, r: rpx)
        print(String(format: "[v3] rocher contre la vitre : écart au non-décalé v2 = %.2f, v3 = %.2f (rayon %.0f px)", e2, e3, rpx))
        #expect(e2 > 6, "la v2 doit décaler visiblement le rocher (écart \(e2))")
        #expect(e3 < e2 * 0.3, "v3 : écart \(e3) ≥ 30 % de la v2 (\(e2))")
        #expect(off.lastGPUError == nil)
    }

    @Test("v3 : fond lointain (mer, ciel, île) — la réfraction reste celle de la v2")
    func farBackgroundKeepsRefraction() throws {
        let rig = try Rig()
        let off = try G3DOffscreen(renderer: rig.r, width: Self.W, height: Self.H)
        rig.r.refractionMode = .full
        // (pas 1,6 s : le pigeon, objet des gags plaqué sur la vitre, y est volontairement non décalé — voir gagObjectNotShifted)
        for t: Float in [4.5, 6.4] {
            let pr = G3DV3Props.plain
            rig.r.glassIOR = 1.0001; rig.r.glassDispersion = 0
            let still = try off.render(t: t, props: pr, giveDepth: true)
            rig.r.glassIOR = 1.52; rig.r.glassDispersion = 0.012
            let v2 = try off.render(t: t, props: pr, giveDepth: false)
            let v3 = try off.render(t: t, props: pr, giveDepth: true)
            let refr = meanAbs(v2, still), gap = meanAbs(v3, v2)
            print(String(format: "[v3] fond lointain t=%.2f : effet de réfraction %.4f, écart v3/v2 %.4f", t, refr, gap))
            #expect(refr > 0.05, "t=\(t) : la réfraction doit être visible (\(refr))")
            // seuls les objets des gags plaqués sur la vitre (pigeon, punk, taches…) changent : petit écart par rapport à l'effet total
            #expect(gap < refr * 0.5, "t=\(t) : écart v3/v2 \(gap) vs effet \(refr)")
        }
    }

    @Test("v3 : le pigeon plaqué contre la vitre (objet des gags) n'est plus décalé par la réfraction")
    func gagObjectNotShifted() throws {
        let rig = try Rig()
        let off = try G3DOffscreen(renderer: rig.r, width: Self.W, height: Self.H)
        rig.r.refractionMode = .full
        let t: Float = 1.6
        let aspect = Float(Self.W) / Float(Self.H)
        let L = G3DLensSpace(aspect: aspect)
        let imp = LensOverlay3D.build(t: t, space: L).glass.impact
        let cx = imp.x / aspect * Float(Self.W), cy = imp.y * Float(Self.H)
        rig.r.glassIOR = 1.0001; rig.r.glassDispersion = 0
        let still = try off.render(t: t, props: G3DV3Props.plain, giveDepth: true)
        rig.r.glassIOR = 1.52; rig.r.glassDispersion = 0.012
        let v2 = try off.render(t: t, props: G3DV3Props.plain, giveDepth: false)
        let v3 = try off.render(t: t, props: G3DV3Props.plain, giveDepth: true)
        let e2 = diskDiff(v2, still, w: Self.W, h: Self.H, cx: cx, cy: cy, r: 40)
        let e3 = diskDiff(v3, still, w: Self.W, h: Self.H, cx: cx, cy: cy, r: 40)
        print(String(format: "[v3] pigeon sur la vitre : écart au non-décalé v2 = %.2f, v3 = %.2f", e2, e3))
        #expect(e2 > 4 && e3 < e2 * 0.3, "v2 \(e2), v3 \(e3)")
    }

    @Test("v3 : soft particles — les sprites s'estompent près de la géométrie de la scène, pas loin d'elle")
    func softFadeNearSceneGeometry() throws {
        let rig = try Rig()
        let off = try G3DOffscreen(renderer: rig.r, width: Self.W, height: Self.H)
        rig.r.refractionMode = .off                        // isole l'effet des sprites
        // (gag, instant, mur juste derrière les sprites) ; contrôle : mur à 5 m
        // (sable exclu : sa bouffée est derrière le talus opaque, déjà cachée en v2)
        for (g, t, nearWall) in [(G3DGag.etincelles, Float(7.9), Float(0.318)), (.vitesse, 8.85, 0.36), (.tambours, 23.08, 0.40)] {
            var energies: [Double] = []
            for wall: Float in [nearWall, 5.0] {
                let pr = G3DV3Props.wall(wall)
                rig.r.softParticles = true
                let v2 = try off.render(t: t, props: pr, giveDepth: false)
                let v3 = try off.render(t: t, props: pr, giveDepth: true)
                #expect(rig.r.lastStats.sceneDepth == .used && rig.r.lastStats.sprites > 0)
                // soft particles coupées : la profondeur n'a plus aucun effet (réfraction off) → identique à « sans profondeur »
                rig.r.softParticles = false
                let noSoftDepth = try off.render(t: t, props: pr, giveDepth: true)
                let noSoftNoDepth = try off.render(t: t, props: pr, giveDepth: false)
                rig.r.softParticles = true
                #expect(noSoftDepth == noSoftNoDepth, "\(g.rawValue) : soft coupées, la profondeur change l'image")
                energies.append(abs(lumaDelta(v2, v3)) / Double(Self.W * Self.H))
                if wall > 1 { #expect(meanAbs(v2, v3) < 0.02, "\(g.rawValue) mur lointain : écart \(meanAbs(v2, v3))") }
            }
            print(String(format: "[v3] %@ t=%.2f : fondu près (mur %.3f m) %.4f, loin (5 m) %.4f (luminance / pixel)", g.rawValue, t, nearWall, energies[0], energies[1]))
            #expect(energies[0] > 0.02, "\(g.rawValue) : fondu près de la géométrie trop faible (\(energies[0]))")
            #expect(energies[1] < energies[0] * 0.05, "\(g.rawValue) : le mur lointain ne doit rien estomper (\(energies[1]))")
        }
        rig.r.refractionMode = .full
    }

    @Test("v3 : fondu progressif — plus la géométrie de la scène est proche des sprites, plus ils s'estompent")
    func softFadeMonotonic() throws {
        let rig = try Rig()
        let off = try G3DOffscreen(renderer: rig.r, width: Self.W, height: Self.H)
        rig.r.refractionMode = .off
        let t: Float = 8.85                                // traits de vitesse (sprites entre 0,33 et 0,41 m)
        var prev = -1.0
        var lastDelta = 0.0
        for wall: Float in [2.0, 0.6, 0.45, 0.40, 0.36, 0.33, 0.31] {
            let pr = G3DV3Props.wall(wall)
            let v2 = try off.render(t: t, props: pr, giveDepth: false)
            let v3 = try off.render(t: t, props: pr, giveDepth: true)
            let d = lumaDelta(v2, v3) / Double(Self.W * Self.H)
            print(String(format: "[v3] vitesse, mur à %.2f m : luminance retirée %.4f / pixel", wall, d))
            #expect(d >= prev - 1e-3, "fondu non monotone : \(d) après \(prev) (mur \(wall) m)")
            prev = d; lastDelta = d
        }
        #expect(lastDelta > 0.05)
        rig.r.refractionMode = .full
    }

    @Test("v3 : chemins — réfraction selon la profondeur seulement en .full avec vitre ; soft actif sinon ; aucune erreur GPU")
    func depthPaths() throws {
        let rig = try Rig()
        let off = try G3DOffscreen(renderer: rig.r, width: 320, height: 180)
        rig.r.refractionMode = .full
        _ = try off.render(t: 1.6, props: G3DV3Props.plain)
        #expect(rig.r.lastStats.sceneDepth == .used && rig.r.lastStats.depthAwareRefraction && rig.r.lastStats.copiedTarget)
        _ = try off.render(t: 24.0, props: G3DV3Props.plain)         // pas de vitre : pas de 2e passe, profondeur quand même utilisée (sprites)
        #expect(rig.r.lastStats.sceneDepth == .used && !rig.r.lastStats.depthAwareRefraction && rig.r.lastStats.renderEncoders == 1)
        rig.r.refractionMode = .cracks
        _ = try off.render(t: 1.6, props: G3DV3Props.plain)
        #expect(rig.r.lastStats.sceneDepth == .used && !rig.r.lastStats.depthAwareRefraction)
        rig.r.refractionMode = .full
        rig.r.depthAwareRefraction = false
        let a = try off.render(t: 1.6, props: G3DV3Props.plain)
        #expect(rig.r.lastStats.sceneDepth == .used && !rig.r.lastStats.depthAwareRefraction)
        let b = try off.render(t: 1.6, props: G3DV3Props.plain, giveDepth: false)
        // sans réfraction-profondeur et sans sprites à 1,6 s près de la géométrie lointaine : quasi identique à la v2
        #expect(meanAbs(a, b) < 0.05, "écart \(meanAbs(a, b))")
        rig.r.depthAwareRefraction = true
        for (_, t) in v3Shots { _ = try off.render(t: t, props: G3DV3Props.rockBehindImpact(t: t, aspect: 16 / 9)); #expect(off.lastGPUError == nil) }
    }
}
