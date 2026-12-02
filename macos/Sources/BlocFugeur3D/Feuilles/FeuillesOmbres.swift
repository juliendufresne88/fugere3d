// FeuillesOmbres.swift — Tetris Gilligan · contrib/feuilles-plus/1-ombres
// Les feuilles tropicales qui tombent (FeuFeuilles, contrib/feuilles) projettent une ombre dans la shadow map
// du soleil (EclairageGPU, contrib/eclairage).
//
// Principe : on rejoue LE MÊME vertex shader que le dessin visible (feu_feuilleVS : position, rotation en
// quaternion, courbure et battement), avec la matrice du soleil à la place de celle de la caméra, puis un
// fragment shader qui découpe le contour exact de la feuille (feu_forme = alpha-test) et qui applique le fondu
// d'apparition/disparition par une trame stable. L'ombre a donc toujours la forme, la rotation et la position
// de la feuille de l'image.
//
// La passe est ajoutée APRÈS la simulation des feuilles (même image, pas de décalage) et charge la carte déjà
// remplie par l'éclairage (cocotiers, personnages…) : elle ne fait qu'y ajouter les feuilles.
import Foundation
import Metal
import simd

enum FeuillesOmbresErreur: Error, CustomStringConvertible {
    case metal(String)
    var description: String { if case .metal(let s) = self { return "ombres des feuilles : " + s }; return "ombres des feuilles" }
}

/// Réglages (modifiables à chaud).
struct FeuillesOmbresReglages: Sendable, Equatable {
    var actif = true
    /// Biais de pente (comme EclReglages.biaisPente) : évite l'« acné » sur les feuilles elles-mêmes.
    var biaisPente: Float = 1.5
    /// Les feuilles qui apparaissent / s'effacent ont une ombre tramée (false = ombre pleine dès qu'elles sont visibles).
    var fonduTrame = true
}

/// Fragment shader ajouté à feuMetalSource (mêmes types FeuVOut / feu_forme).
let feuillesOmbresMetalFS = #"""
// ---- contrib/feuilles-plus/1-ombres ----
// Ombre d'une feuille : contour exact (alpha-test feu_forme) + fondu par trame stable dans le repère de la feuille.
fragment void feuillesombres_FS(FeuVOut in [[stage_in]], constant float4& r [[buffer(0)]]) {
    float nerv, bord;
    if (feu_forme(uint(in.type), in.uv, in.var, nerv, bord) < 0.5) discard_fragment();
    if (r.x > 0.5) {
        float2 g = floor(float2(in.uv.x * 40.0, in.uv.y * 64.0)) + in.var * 97.0;
        float tr = fract(52.9829189 * fract(dot(g, float2(0.06711056, 0.00583715))));
        if (tr > in.fade) discard_fragment();
    }
}
"""#

/// Copie de FeuU (FeuShaders.swift) avec la matrice du soleil : seuls viewProj, camPos (position + temps)
/// et params.z (opacité) sont lus par feu_feuilleVS.
func feuillesOmbresUniformes(lumiereVP: simd_float4x4, camera: SIMD3<Float>, temps: Float, opacite: Float, nombre: Int) -> FeuUniforms {
    var u = FeuUniforms()
    u.viewProj = lumiereVP
    u.camPos = SIMD4(camera, temps)
    u.params = SIMD4(0, 1, opacite, Float(nombre))
    return u
}

final class FeuillesOmbres {
    let device: MTLDevice
    var reglages: FeuillesOmbresReglages
    let pipeline: MTLRenderPipelineState
    /// Variante SANS alpha-test (rectangles pleins), seulement pour les tests.
    let pipelineSansContour: MTLRenderPipelineState
    private let ds: MTLDepthStencilState
    /// Nombre de passes encodées (statistiques du banc d'essai).
    private(set) var passes = 0

    init(device: MTLDevice, reglages: FeuillesOmbresReglages = FeuillesOmbresReglages(), formatProfondeur: MTLPixelFormat = .depth32Float) throws {
        self.device = device
        self.reglages = reglages
        let lib: MTLLibrary
        do { lib = try device.makeLibrary(source: feuMetalSource + "\n" + feuillesOmbresMetalFS, options: nil) }
        catch { throw FeuillesOmbresErreur.metal("compilation : \(error)") }
        guard let vs = lib.makeFunction(name: "feu_feuilleVS"), let fs = lib.makeFunction(name: "feuillesombres_FS") else {
            throw FeuillesOmbresErreur.metal("feu_feuilleVS / feuillesombres_FS introuvables")
        }
        func pipe(_ f: MTLFunction?) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.label = f == nil ? "feuilles ombre (sans contour)" : "feuilles ombre"
            d.vertexFunction = vs
            d.fragmentFunction = f
            d.depthAttachmentPixelFormat = formatProfondeur
            do { return try device.makeRenderPipelineState(descriptor: d) }
            catch { throw FeuillesOmbresErreur.metal("pipeline : \(error)") }
        }
        pipeline = try pipe(fs)
        pipelineSansContour = try pipe(nil)
        let dd = MTLDepthStencilDescriptor()
        dd.depthCompareFunction = .lessEqual
        dd.isDepthWriteEnabled = true
        guard let s = device.makeDepthStencilState(descriptor: dd) else { throw FeuillesOmbresErreur.metal("état de profondeur") }
        ds = s
    }

    /// Ajoute l'ombre des feuilles dans `carte` (déjà remplie par la passe d'ombre de l'éclairage : chargée, pas effacée).
    /// À appeler APRÈS feuilles.encodeSimulation(...) de la même image, avec le même `temps` et la même caméra.
    func encoder(_ cb: MTLCommandBuffer, feuilles: FeuFeuilles, carte: MTLTexture, lumiereVP: simd_float4x4,
                 camera: SIMD3<Float>, temps: Float, sansContour: Bool = false) {
        guard reglages.actif, feuilles.config.enabled, feuilles.config.opacity > 0.001 else { return }
        let rp = MTLRenderPassDescriptor()
        rp.depthAttachment.texture = carte
        rp.depthAttachment.loadAction = .load
        rp.depthAttachment.storeAction = .store
        guard let e = cb.makeRenderCommandEncoder(descriptor: rp) else { return }
        e.label = "feuilles ombres soleil"
        e.setRenderPipelineState(sansContour ? pipelineSansContour : pipeline)
        e.setDepthStencilState(ds)
        e.setCullMode(.none)
        e.setDepthBias(0, slopeScale: reglages.biaisPente, clamp: 0.002)
        var u = feuillesOmbresUniformes(lumiereVP: lumiereVP, camera: camera, temps: temps, opacite: feuilles.config.opacity, nombre: feuilles.capacity)
        var r = SIMD4<Float>(reglages.fonduTrame ? 1 : 0, 0, 0, 0)
        e.setVertexBuffer(feuilles.feuillesPlusParticules, offset: 0, index: 0)
        e.setVertexBytes(&u, length: MemoryLayout<FeuUniforms>.stride, index: 1)
        e.setFragmentBytes(&r, length: 16, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: feuVerticesPerLeaf, instanceCount: feuilles.capacity)
        e.endEncoding()
        passes += 1
    }
}
