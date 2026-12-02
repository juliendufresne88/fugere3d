// EnglFXBackdrop.swift — décor de PRÉVISUALISATION (ciel orageux, mer, île + volcan lancés en rayons).
// Sert au banc d'essai et à EngloutissementView ; l'app utilisera plutôt sa propre scène 3D.
// Écrit couleur + profondeur (depth32Float) pour que les particules douces / l'occlusion fonctionnent.
import Foundation
import Metal

@MainActor
public final class EnglFXBackdrop {
    private let device: MTLDevice
    private let library: MTLLibrary
    private var psos: [String: MTLRenderPipelineState] = [:]
    private let depthState: MTLDepthStencilState

    public init(device: MTLDevice) throws {
        self.device = device
        library = try EngloutissementFX.makeLibrary(device: device)
        let ds = MTLDepthStencilDescriptor()
        ds.depthCompareFunction = .always
        ds.isDepthWriteEnabled = true
        guard let s = device.makeDepthStencilState(descriptor: ds) else { throw EnglFXError.metal("état de profondeur") }
        depthState = s
    }

    private func pso(color: MTLPixelFormat, depth: MTLPixelFormat) throws -> MTLRenderPipelineState {
        let key = "\(color.rawValue)-\(depth.rawValue)"
        if let p = psos[key] { return p }
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = library.makeFunction(name: "englBackVS")
        d.fragmentFunction = library.makeFunction(name: "englBackFS")
        d.colorAttachments[0].pixelFormat = color
        d.depthAttachmentPixelFormat = depth
        do { let p = try device.makeRenderPipelineState(descriptor: d); psos[key] = p; return p }
        catch { throw EnglFXError.shader("pipeline décor : \(error)") }
    }

    /// Efface et dessine le décor dans `color` + `depth` (même monde que `fx` : enfoncement, eau, lave, flash).
    public func encode(fx: EngloutissementFX, color: MTLTexture, depth: MTLTexture, commandBuffer: MTLCommandBuffer, camera: EnglFXCamera) throws {
        let p = try pso(color: color.pixelFormat, depth: depth.pixelFormat)
        var fr = fx.frameForBackdrop(camera: camera, width: color.width, height: color.height)
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = color
        rp.colorAttachments[0].loadAction = .clear
        rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        rp.colorAttachments[0].storeAction = .store
        rp.depthAttachment.texture = depth
        rp.depthAttachment.loadAction = .clear
        rp.depthAttachment.clearDepth = 1
        rp.depthAttachment.storeAction = .store
        guard let re = commandBuffer.makeRenderCommandEncoder(descriptor: rp) else { return }
        re.label = "engl.decor"
        re.setRenderPipelineState(p)
        re.setDepthStencilState(depthState)
        re.setFragmentBytes(&fr, length: MemoryLayout<EnglFrameGPU>.stride, index: 1)
        re.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        re.endEncoding()
    }
}
