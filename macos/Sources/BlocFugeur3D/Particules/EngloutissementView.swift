// EngloutissementView.swift — vue MetalKit prête à l'emploi : décor de prévisualisation + effets + séquence.
//   let v = EngloutissementView(frame: bounds)!
//   v.onFinished = { /* suite */ }
//   window.contentView?.addSubview(v); v.start()
// Dans l'app, on utilisera plutôt EngloutissementFX.encode(...) dans la boucle de rendu existante.
import Foundation
import AppKit
import Metal
import MetalKit
import QuartzCore

@MainActor
public final class EngloutissementView: MTKView, MTKViewDelegate {
    public let fx: EngloutissementFX
    public let sequence: EngloutissementSequence
    public let backdrop: EnglFXBackdrop
    /// Dessine le décor de prévisualisation (désactiver si l'hôte dessine sa propre scène dessous).
    public var showBackdrop = true
    /// Caméra personnalisée (sinon caméra suggérée de la séquence).
    public var cameraProvider: ((Double, Float) -> EnglFXCamera)?
    public var onFinished: (() -> Void)? {
        get { sequence.onFinished }
        set { sequence.onFinished = newValue }
    }
    public static var lastError: Error?
    private let queue: MTLCommandQueue

    public init?(frame: CGRect, config: EnglFXConfig = EnglFXConfig(), device: MTLDevice? = MTLCreateSystemDefaultDevice()) {
        guard let dev = device, let q = dev.makeCommandQueue() else { EngloutissementView.lastError = EnglFXError.metal("pas de GPU"); return nil }
        do {
            fx = try EngloutissementFX(device: dev, config: config)
            backdrop = try EnglFXBackdrop(device: dev)
        } catch { EngloutissementView.lastError = error; return nil }
        sequence = EngloutissementSequence(fx: fx)
        queue = q
        super.init(frame: frame, device: dev)
        colorPixelFormat = .bgra8Unorm
        depthStencilPixelFormat = .depth32Float
        depthStencilStorageMode = .private
        framebufferOnly = false          // nécessaire au miroitement de chaleur
        preferredFramesPerSecond = 60
        isPaused = true
        enableSetNeedsDisplay = false
        delegate = self
    }

    required init(coder: NSCoder) { fatalError("init(coder:) non pris en charge") }

    /// Lance la séquence suggérée.
    public func start() {
        sequence.start(at: CACurrentMediaTime())
        isPaused = false
    }
    public func stopRendering() { isPaused = true }

    public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    public func draw(in view: MTKView) {
        guard let drawable = currentDrawable, let depth = depthStencilTexture, let cb = queue.makeCommandBuffer() else { return }
        let t = CACurrentMediaTime()
        sequence.update(time: t)
        let aspect = Float(drawableSize.width / max(drawableSize.height, 1))
        let cam = cameraProvider?(t, aspect) ?? sequence.suggestedCamera(at: t, aspect: aspect)
        fx.update(commandBuffer: cb, time: t)
        if showBackdrop { try? backdrop.encode(fx: fx, color: drawable.texture, depth: depth, commandBuffer: cb, camera: cam) }
        fx.draw(to: drawable.texture, depth: depth, commandBuffer: cb, camera: cam)
        cb.present(drawable)
        cb.commit()
    }
}
