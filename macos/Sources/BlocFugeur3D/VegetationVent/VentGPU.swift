// VentGPU.swift — côté GPU du vent : uniformes (tampon de sommets 6), poids des cocotiers (tampon 5),
// herbes et buissons instanciés (pipeline vent_vegetationVS / vent_vegetationFS).
import Metal
import simd

enum VentErreur: Error, CustomStringConvertible {
    case metal(String)
    var description: String { if case .metal(let s) = self { return "vent : " + s }; return "vent" }
}

final class VentGPU {
    /// Index des tampons de sommets utilisés (libres dans l'app au 26/11/2026 : 0-2 = sommets, GU, DU ; 3 = instances).
    static let indexPoids = 5, indexUniformes = 6, indexInstances = 3

    let device: MTLDevice
    var reglages: VentReglages
    private(set) var etat = VentEtat()
    private(set) var uniformes = VentGPUUniforms()
    private let pVegetation: MTLRenderPipelineState
    private let herbeVB: MTLBuffer, herbeCount: Int
    private let buissonVB: MTLBuffer, buissonCount: Int
    private let instances: MTLBuffer?
    let nombreHerbes: Int, nombreBuissons: Int
    private var dejaPrepare = false

    /// `plantes` : sortie de VentModele.semer (repère de l'île). Formats = ceux de la passe scène de l'app.
    init(device: MTLDevice, library: MTLLibrary, plantes: [VentPlante], reglages: VentReglages = VentReglages(),
         formatCouleur: MTLPixelFormat = .rgba16Float, formatProfondeur: MTLPixelFormat = .depth32Float) throws {
        self.device = device
        self.reglages = reglages
        guard let vs = library.makeFunction(name: "vent_vegetationVS"), let fs = library.makeFunction(name: "vent_vegetationFS") else {
            throw VentErreur.metal("vent_vegetationVS / vent_vegetationFS absentes de la bibliothèque (patch des shaders non appliqué ?)")
        }
        let d = MTLRenderPipelineDescriptor()
        d.label = "VentVegetation"
        d.vertexFunction = vs; d.fragmentFunction = fs
        d.colorAttachments[0].pixelFormat = formatCouleur
        d.depthAttachmentPixelFormat = formatProfondeur
        do { pVegetation = try device.makeRenderPipelineState(descriptor: d) }
        catch { throw VentErreur.metal("pipeline végétation : \(error)") }
        func tampon(_ f: [Float]) throws -> MTLBuffer {
            guard let b = device.makeBuffer(bytes: f, length: f.count * 4, options: .storageModeShared) else { throw VentErreur.metal("tampon") }
            return b
        }
        let mh = VentModele.maillageHerbe(), mb = VentModele.maillageBuisson()
        herbeVB = try tampon(mh); herbeCount = mh.count / 8
        buissonVB = try tampon(mb); buissonCount = mb.count / 8
        // instances triées : herbes d'abord, puis buissons (deux appels instanciés)
        let h = plantes.filter { $0.genre == .herbe }, b = plantes.filter { $0.genre == .buisson }
        nombreHerbes = h.count; nombreBuissons = b.count
        var g: [SIMD4<Float>] = []
        g.reserveCapacity(plantes.count * 2)
        for p in h + b { let x = p.gpu; g.append(x.0); g.append(x.1) }
        instances = g.isEmpty ? nil : device.makeBuffer(bytes: g, length: g.count * 16, options: .storageModeShared)
        uniformes = VentModele.uniformes(etat, reglages)
    }

    /// À appeler une fois par image, avant la passe d'ombre.
    @discardableResult
    func preparer(_ e: VentEntrees) -> VentEtat {
        etat = VentModele.calculer(e, reglages, precedent: dejaPrepare ? etat : nil)
        dejaPrepare = true
        uniformes = VentModele.uniformes(etat, reglages)
        return etat
    }

    /// Lie les uniformes du vent (tampon de sommets 6) : à faire dans la passe scène ET dans la passe d'ombre.
    func lier(_ e: MTLRenderCommandEncoder) {
        var u = uniformes
        e.setVertexBytes(&u, length: MemoryLayout<VentGPUUniforms>.stride, index: VentGPU.indexUniformes)
    }

    /// Tampon de poids (float4 par sommet) pour un tampon de sommets StMeshBuilder (12 floats / sommet).
    func tamponPoids(sommets: [Float], arbres: [VentArbre]) -> MTLBuffer? {
        var w = VentModele.poids(sommets: sommets, arbres: arbres)
        if w.isEmpty { w = [.zero] }
        return device.makeBuffer(bytes: w, length: w.count * 16, options: .storageModeShared)
    }

    /// Dessine herbes + buissons dans la passe scène. Prérequis (déjà vrais dans GlobeRenderer) :
    /// GU en tampon de sommets 1 et de fragments 0, textures d'albédo en fragment 0, ecl.lier(e).
    func dessiner(_ e: MTLRenderCommandEncoder) {
        guard let instances else { return }
        e.setRenderPipelineState(pVegetation)
        lier(e)
        e.setVertexBuffer(instances, offset: 0, index: VentGPU.indexInstances)
        if nombreHerbes > 0 {
            e.setVertexBuffer(herbeVB, offset: 0, index: 0)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: herbeCount, instanceCount: nombreHerbes, baseInstance: 0)
        }
        if nombreBuissons > 0 {
            e.setVertexBuffer(buissonVB, offset: 0, index: 0)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: buissonCount, instanceCount: nombreBuissons, baseInstance: nombreHerbes)
        }
    }

    /// Passe d'ombre : buissons seulement (l'herbe est trop fine pour la carte d'ombre).
    /// `pipeline` = passe.pipeline("vent_vegetationVS") fourni par EclairageGPU ; GU (matrice lumière) déjà lié en 1.
    func dessinerOmbres(_ e: MTLRenderCommandEncoder, pipeline: MTLRenderPipelineState?) {
        guard reglages.ombreBuissons, nombreBuissons > 0, let pipeline, let instances else { return }
        e.setRenderPipelineState(pipeline)
        lier(e)
        e.setVertexBuffer(instances, offset: 0, index: VentGPU.indexInstances)
        e.setVertexBuffer(buissonVB, offset: 0, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: buissonCount, instanceCount: nombreBuissons, baseInstance: nombreHerbes)
    }
}
