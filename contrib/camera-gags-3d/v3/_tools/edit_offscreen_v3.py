# v3 : G3DOffscreen.swift — décor d'aperçu avec profondeur, profondeur passée (ou non) au G3D.
import sys, pathlib
p = pathlib.Path(sys.argv[1]); s = p.read_text()
def rep(old, new):
    global s
    if s.count(old) != 1: sys.exit(f"motif {s.count(old)}× : {old[:70]!r}")
    s = s.replace(old, new)
rep("    public let scene: MTLTexture\n",
    "    public let scene: MTLTexture\n"
    "    /// v3 : profondeur du décor d'aperçu (tient lieu de la profondeur du GlobeRenderer : depth32Float, renderTarget + shaderRead, private).\n"
    "    public let sceneDepthTexture: MTLTexture\n")
rep("        color = c\n        scene = s\n",
    "        color = c\n        scene = s\n"
    "        let zd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: width, height: height, mipmapped: false)\n"
    "        zd.usage = [.renderTarget, .shaderRead]\n"
    "        zd.storageMode = .private\n"
    "        guard let z = renderer.device.makeTexture(descriptor: zd) else { throw G3DError.texture }\n"
    "        z.label = \"g3d.preview.sceneDepth\"\n"
    "        sceneDepthTexture = z\n")
rep("""                       backdrop: Bool = true, options: G3DOptions = G3DOptions()) throws -> [UInt8] {
        guard let cb = queue.makeCommandBuffer() else { throw G3DError.encoder }
        if backdrop {
            try renderer.encodePreviewBackdrop(commandBuffer: cb, target: scene, view: view, lighting: lighting)""",
"""                       backdrop: Bool = true, options: G3DOptions = G3DOptions(),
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
            try renderer.encodePreviewBackdrop(commandBuffer: cb, target: scene, view: view, lighting: lighting)""")
rep("lighting: lighting, options: options)\n        cb.commit()",
    "lighting: lighting, options: options, sceneDepth: sd)\n        cb.commit()")
p.write_text(s); print("G3DOffscreen.swift : modifications v3 appliquées")
