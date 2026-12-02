// GlobeView.swift — vue AppKit/MetalKit prête à l'emploi.
//   let v = GlobeView(frame: bounds, config: cfg)!
//   v.onFinished = { /* revenir au jeu */ }
//   window.contentView?.addSubview(v); v.start()
import Foundation
import AppKit
import Metal
import MetalKit
import QuartzCore

@MainActor
public final class GlobeView: MTKView, MTKViewDelegate {
    public let scene: GlobeScene
    private let commandQueue: MTLCommandQueue

    public var onFinished: (() -> Void)? {
        get { scene.onFinished }
        set { scene.onFinished = newValue }
    }
    public var onPhaseChange: ((GlobePhase) -> Void)? {
        get { scene.onPhaseChange }
        set { scene.onPhaseChange = newValue }
    }

    /// nil si Metal ou les assets sont indisponibles (voir `lastError`).
    public init?(frame: CGRect, config: GlobeConfig = GlobeConfig(), device: MTLDevice? = MTLCreateSystemDefaultDevice()) {
        guard let dev = device, let q = dev.makeCommandQueue() else { GlobeView.lastError = GlobeError.metal("pas de GPU"); return nil }
        do { scene = try GlobeScene(device: dev, config: config) }
        catch { GlobeView.lastError = error; return nil }
        commandQueue = q
        super.init(frame: frame, device: dev)
        colorPixelFormat = .bgra8Unorm
        depthStencilPixelFormat = .invalid
        framebufferOnly = false   // gags 3D v2 : réfraction complète de la vitre (copie de la cible après les gags)
        preferredFramesPerSecond = 60
        delegate = self
    }

    required init(coder: NSCoder) { fatalError("GlobeView : init(coder:) non pris en charge") }

    public private(set) static var lastError: Error?

    private func now() -> Double { CACurrentMediaTime() }
    public func start() { scene.start(at: now()) }
    public func zoom(toDistance d: Float, duration: Double) { scene.zoom(toDistance: d, duration: duration, at: now()) }
    public func beginDescent() { scene.beginDescent(at: now()) }
    public func skipToIsland() { scene.skipToIsland(at: now()) }
    func seekStory(_ s: Double) { scene.seekStory(s, now: now()) }

    public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    public func draw(in view: MTKView) {
        guard let drawable = currentDrawable, let cb = commandQueue.makeCommandBuffer() else { return }
        scene.encode(to: drawable.texture, commandBuffer: cb, time: now())
        cb.present(drawable)
        cb.commit()
    }
}
