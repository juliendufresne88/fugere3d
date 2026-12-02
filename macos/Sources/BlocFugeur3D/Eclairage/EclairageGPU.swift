// EclairageGPU.swift — la shadow map du soleil (UNE seule lumière à ombres) et les liaisons Metal.
// Le module ne dessine rien lui-même : l'app rejoue ses propres appels de dessin dans la passe d'ombre
// avec SES vertex shaders (globe_terrainVS, globe_palmVS, globe_meshVS, globe_persoVS) et la matrice
// du soleil à la place de viewProj. Aucun nouveau format de sommets, aucune copie de géométrie.
import Foundation
import Metal
import simd

enum EclErreur: Error, CustomStringConvertible {
    case metal(String)
    var description: String {
        switch self { case .metal(let s): return "Eclairage : Metal \(s)" }
    }
}

/// Ce que la fermeture de dessin reçoit pendant la passe d'ombre.
struct EclPasseOmbre {
    /// À mettre à la place de `viewProj` dans la copie des uniformes de l'app.
    let lumiereVP: simd_float4x4
    let centre: SIMD3<Float>
    let rayon: Float
    fileprivate let pipelines: [String: MTLRenderPipelineState]
    /// Pipeline « profondeur seule » bâti sur le vertex shader `nom` de l'app (nil si inconnu).
    func pipeline(_ nom: String) -> MTLRenderPipelineState? { pipelines[nom] }
}

@MainActor
final class EclairageGPU {
    /// Index des liaisons dans les fragment shaders de l'île (libres dans GlobeRenderer).
    static let indexTampon = 7
    static let indexTexture = 7

    let device: MTLDevice
    var reglages: EclReglages
    private(set) var etat = EclEtat()
    private(set) var uniformes = EclGPUUniforms()
    private(set) var carte: MTLTexture
    private let neutre: MTLTexture
    private var pipelines: [String: MTLRenderPipelineState] = [:]
    private let dsOmbre: MTLDepthStencilState
    private var carteValide = false
    /// Désactive les ombres (la carte neutre est liée ; lave, éclairs et ciel restent actifs).
    var ombresActives = true

    /// `library` : la bibliothèque de l'app (qui contient le prélude ECL et les vertex shaders nommés).
    init(device: MTLDevice, library: MTLLibrary, fonctionsSommet: [String], reglages: EclReglages = EclReglages()) throws {
        self.device = device
        self.reglages = reglages
        carte = try EclairageGPU.nouvelleCarte(device, reglages.qualite.tailleCarte)
        // Carte neutre 1×1 à profondeur 1 : « aucune ombre » (utilisée si les ombres sont coupées).
        let nd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: 1, height: 1, mipmapped: false)
        nd.usage = [.renderTarget, .shaderRead]; nd.storageMode = .private
        guard let n = device.makeTexture(descriptor: nd) else { throw EclErreur.metal("carte neutre") }
        neutre = n
        let d = MTLDepthStencilDescriptor()
        d.depthCompareFunction = .lessEqual
        d.isDepthWriteEnabled = true
        guard let ds = device.makeDepthStencilState(descriptor: d) else { throw EclErreur.metal("état de profondeur") }
        dsOmbre = ds
        for nom in fonctionsSommet {
            guard let f = library.makeFunction(name: nom) else { throw EclErreur.metal("vertex shader \(nom) absent") }
            let pd = MTLRenderPipelineDescriptor()
            pd.label = "ECL ombre \(nom)"
            pd.vertexFunction = f
            pd.fragmentFunction = nil                       // profondeur seule
            pd.depthAttachmentPixelFormat = .depth32Float
            do { pipelines[nom] = try device.makeRenderPipelineState(descriptor: pd) }
            catch { throw EclErreur.metal("pipeline d'ombre \(nom) : \(error)") }
        }
        effacerNeutre()
    }

    private static func nouvelleCarte(_ device: MTLDevice, _ taille: Int) throws -> MTLTexture {
        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: taille, height: taille, mipmapped: false)
        td.usage = [.renderTarget, .shaderRead]
        td.storageMode = .private
        guard let t = device.makeTexture(descriptor: td) else { throw EclErreur.metal("shadow map \(taille)²") }
        t.label = "ECL shadow map \(taille)²"
        return t
    }

    private func effacerNeutre() {
        guard let q = device.makeCommandQueue(), let cb = q.makeCommandBuffer() else { return }
        let rp = MTLRenderPassDescriptor()
        rp.depthAttachment.texture = neutre
        rp.depthAttachment.loadAction = .clear
        rp.depthAttachment.clearDepth = 1
        rp.depthAttachment.storeAction = .store
        cb.makeRenderCommandEncoder(descriptor: rp)?.endEncoding()
        cb.commit(); cb.waitUntilCompleted()
    }

    /// 1) À chaque image de l'île : calcule l'état (CPU, ~1 µs).
    @discardableResult
    func preparer(_ e: EclEntrees) -> EclEtat {
        if carte.width != reglages.qualite.tailleCarte, let c = try? EclairageGPU.nouvelleCarte(device, reglages.qualite.tailleCarte) {
            carte = c; carteValide = false
        }
        etat = EclModele.calculer(e, reglages)
        uniformes = EclModele.uniformes(etat, reglages)
        if !ombresActives { uniformes.soleil.w = 0 }
        return etat
    }

    /// 2) Passe d'ombre, AVANT la passe de scène, dans le même command buffer.
    /// `dessin` rejoue les appels de dessin des objets qui projettent une ombre.
    func encoderOmbres(_ cb: MTLCommandBuffer, dessin: (MTLRenderCommandEncoder, EclPasseOmbre) -> Void) {
        guard ombresActives else { return }
        let rp = MTLRenderPassDescriptor()
        rp.depthAttachment.texture = carte
        rp.depthAttachment.loadAction = .clear
        rp.depthAttachment.clearDepth = 1
        rp.depthAttachment.storeAction = .store
        guard let e = cb.makeRenderCommandEncoder(descriptor: rp) else { return }
        e.label = "ECL ombres soleil"
        e.setCullMode(.none)                       // feuilles et vêtements fins : deux faces
        e.setDepthStencilState(dsOmbre)
        e.setDepthBias(0, slopeScale: reglages.biaisPente, clamp: 0.002)
        dessin(e, EclPasseOmbre(lumiereVP: etat.lumiereVP, centre: etat.centreOmbre, rayon: etat.rayonOmbre, pipelines: pipelines))
        e.endEncoding()
        carteValide = true
    }

    /// 3) Dans l'encodeur de la passe de scène (île), une fois : lie EclU et la shadow map (index 7).
    func lier(_ e: MTLRenderCommandEncoder) {
        var u = uniformes
        if !(ombresActives && carteValide) { u.soleil.w = 0 }
        e.setFragmentBytes(&u, length: MemoryLayout<EclGPUUniforms>.stride, index: EclairageGPU.indexTampon)
        e.setFragmentTexture(ombresActives && carteValide ? carte : neutre, index: EclairageGPU.indexTexture)
    }

    /// Mémoire GPU de la shadow map (octets).
    var memoireOctets: Int { carte.width * carte.height * 4 }
}
