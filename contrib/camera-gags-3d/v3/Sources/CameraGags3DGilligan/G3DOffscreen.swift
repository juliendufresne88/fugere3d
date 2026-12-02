// G3DOffscreen.swift — rendu hors écran (aperçus, tests) : décor de prévisualisation → copie « scène »
// → passe des gags par-dessus (avec réfraction) → lecture des pixels. N'affiche aucune fenêtre.

import Foundation
import Metal
import simd
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

public final class G3DOffscreen {
    /// v2 : temps GPU (s) du dernier rendu (gpuEndTime − gpuStartTime du command buffer).
    public private(set) var lastGPUTime: Double = 0
    public let renderer: CameraGags3DRenderer
    public let queue: MTLCommandQueue
    public let width: Int
    public let height: Int
    public let color: MTLTexture
    public let scene: MTLTexture
    /// v3 : profondeur du décor d'aperçu (tient lieu de la profondeur du GlobeRenderer : depth32Float, renderTarget + shaderRead, private).
    public let sceneDepthTexture: MTLTexture
    /// Erreur GPU du dernier rendu (nil = aucune).
    public private(set) var lastGPUError: Error?

    public init(renderer: CameraGags3DRenderer, width: Int, height: Int) throws {
        self.renderer = renderer
        self.width = width
        self.height = height
        guard let q = renderer.device.makeCommandQueue() else { throw G3DError.encoder }
        queue = q
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: width, height: height, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .shared
        guard let c = renderer.device.makeTexture(descriptor: d), let s = renderer.device.makeTexture(descriptor: d) else { throw G3DError.texture }
        color = c
        scene = s
        let zd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: width, height: height, mipmapped: false)
        zd.usage = [.renderTarget, .shaderRead]
        zd.storageMode = .private
        guard let z = renderer.device.makeTexture(descriptor: zd) else { throw G3DError.texture }
        z.label = "g3d.preview.sceneDepth"
        sceneDepthTexture = z
    }

    /// Rend les gags de l'instant t. `backdrop` = décor de prévisualisation (sinon fond noir transparent).
    public func render(t: Float, lighting: G3DLighting = .tropicalDay, view: float4x4 = matrix_identity_float4x4,
                       backdrop: Bool = true, options: G3DOptions = G3DOptions(),
                       props: G3DPreviewProps? = nil, giveDepth: Bool = true) throws -> [UInt8] {
        // v3 : props ≠ nil → décor AVEC profondeur (rocher / mur optionnels) ; giveDepth = la passer au G3D (sinon chemin v2).
        guard let cb = queue.makeCommandBuffer() else { throw G3DError.encoder }
        var sd: G3DSceneDepth? = nil
        if backdrop, let pr = props {
            try renderer.encodePreviewBackdrop(commandBuffer: cb, target: scene, depth: sceneDepthTexture, view: view, lighting: lighting, props: pr)
            if giveDepth { sd = G3DSceneDepth(texture: sceneDepthTexture, near: pr.near, far: pr.far) }
            guard let bl = cb.makeBlitCommandEncoder() else { throw G3DError.encoder }
            bl.copy(from: scene, to: color)
            bl.endEncoding()
        } else if backdrop {
            try renderer.encodePreviewBackdrop(commandBuffer: cb, target: scene, view: view, lighting: lighting)
            guard let bl = cb.makeBlitCommandEncoder() else { throw G3DError.encoder }
            bl.copy(from: scene, to: color)
            bl.endEncoding()
        } else {
            let rp = MTLRenderPassDescriptor()
            rp.colorAttachments[0].texture = color
            rp.colorAttachments[0].loadAction = .clear
            rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
            rp.colorAttachments[0].storeAction = .store
            cb.makeRenderCommandEncoder(descriptor: rp)?.endEncoding()
        }
        try renderer.encode(commandBuffer: cb, target: color, sceneColor: backdrop ? scene : nil, t: t, view: view, lighting: lighting, options: options, sceneDepth: sd)
        cb.commit()
        cb.waitUntilCompleted()
        lastGPUError = cb.error
        lastGPUTime = cb.gpuEndTime - cb.gpuStartTime
        if let e = cb.error { throw e }
        var px = [UInt8](repeating: 0, count: width * height * 4)
        px.withUnsafeMutableBytes { raw in
            color.getBytes(raw.baseAddress!, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }
        return px
    }

    /// Écrit des pixels RGBA8 en PNG.
    public static func writePNG(_ px: [UInt8], width: Int, height: Int, to url: URL) throws {
        var data = px
        let img: CGImage? = data.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            return ctx.makeImage()
        }
        guard let im = img, let dst = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { throw G3DError.texture }
        CGImageDestinationAddImage(dst, im, nil)
        guard CGImageDestinationFinalize(dst) else { throw G3DError.texture }
    }
}
