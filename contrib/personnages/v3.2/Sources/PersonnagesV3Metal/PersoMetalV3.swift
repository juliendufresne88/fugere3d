// PersoMetalV3.swift — adaptateur Metal TEXTURÉ pour les maillages v3 (personnages + scène de plage).
// N'utilise PAS le pipeline cubeVS/cubePS de Renderer.swift et ne le modifie pas : il a ses propres
// pipelines (shader PersonnagesV3.metal compilé à l'exécution), qu'on intercale dans la passe du jeu.
// NON COMPILÉ sur la box (Linux, pas de Metal) : à valider au premier build sur le Mac.
//
//   let v3 = try PersoMetalV3(device: device, config: .init(couleur: view.colorPixelFormat, profondeur: view.depthStencilPixelFormat,
//                                                          echantillons: view.sampleCount))
//   let ginger = try v3.charger(try catalogue.modele(.ginger), cle: "ginger#0", textures: catalogue.dossier.appendingPathComponent("personnages"))
//   … dans la passe, APRÈS les dessins du jeu :
//   v3.dessiner(dessins, frame: frame, encoder: enc)   puis   enc.setRenderPipelineState(pipelineDuJeu) …

#if canImport(Metal)
import Foundation
import Metal
import MetalKit
import simd
#if canImport(PersonnagesV3)
import PersonnagesV3   // seulement quand compilé comme module séparé (Package.swift de contrib/personnages/v3)
#endif

public extension PMat4 {
    var simdValue: simd_float4x4 { simd_float4x4(columns: (c0, c1, c2, c3)) }
    /// Inverse transposée (bloc 3×3) dans une float4x4 — pour PersoV3Piece.normalMat.
    var normalSimd: simd_float4x4 {
        let (a, b, c) = normalMatrix3
        return simd_float4x4(columns: (SIMD4(a, 0), SIMD4(b, 0), SIMD4(c, 0), SIMD4(0, 0, 0, 1)))
    }
}

/// Même disposition mémoire que `PersoV3Frame` (MSL) : 224 octets.
public struct PersoV3Frame {
    public var viewProj: simd_float4x4
    public var lightViewProj: simd_float4x4
    public var lightDir: SIMD4<Float>
    public var lightColor: SIMD4<Float>
    public var ambient: SIMD4<Float>
    public var cameraPos: SIMD4<Float>
    public var fogColor: SIMD4<Float>
    public var fogParams: SIMD4<Float>
    public init(viewProj: simd_float4x4, camera: SIMD3<Float>, lightViewProj: simd_float4x4 = matrix_identity_float4x4,
                lightDir: SIMD3<Float> = SIMD3(-0.4, -1, -0.3), lightColor: SIMD3<Float> = SIMD3(1, 0.96, 0.9),
                ambient: SIMD3<Float> = SIMD3(0.36, 0.40, 0.48), fogColor: SIMD3<Float> = SIMD3(0.78, 0.88, 1), fog: SIMD3<Float> = SIMD3(40, 120, 0)) {
        self.viewProj = viewProj; self.lightViewProj = lightViewProj
        self.lightDir = SIMD4(lightDir, 0); self.lightColor = SIMD4(lightColor, 1); self.ambient = SIMD4(ambient, 1)
        self.cameraPos = SIMD4(camera, 1); self.fogColor = SIMD4(fogColor, 1); self.fogParams = SIMD4(fog, 0)
    }
}

/// Même disposition mémoire que `PersoV3Piece` (MSL) : 160 octets.
public struct PersoV3Piece {
    public var model: simd_float4x4
    public var normalMat: simd_float4x4
    public var tint: SIMD4<Float>
    public var params: SIMD4<Float>
}

/// Modèle chargé sur le GPU. Si `dynamique`, 3 tampons de sommets en anneau (Sam, eau animée).
public final class PersoGPUModele {
    public let cle: String
    public let modele: TGModele
    public let indices: MTLBuffer
    public let textures: [MTLTexture]
    public let repete: Bool                    // scène de plage : UV répétées
    fileprivate var tampons: [MTLBuffer]
    fileprivate var courant = 0
    public var sommets: MTLBuffer { tampons[courant] }
    init(cle: String, modele: TGModele, indices: MTLBuffer, textures: [MTLTexture], tampons: [MTLBuffer], repete: Bool) {
        self.cle = cle; self.modele = modele; self.indices = indices; self.textures = textures; self.tampons = tampons; self.repete = repete
    }
}

public enum PersoMetalErreur: Error { case tampon, fonction(String), texture(String) }

public final class PersoMetalV3 {
    public struct Config {
        public var couleur: MTLPixelFormat
        public var profondeur: MTLPixelFormat
        public var stencil: MTLPixelFormat = .invalid
        public var echantillons: Int = 1
        /// Autres attachements couleur de la passe du jeu (MRT) : écriture désactivée, formats à recopier.
        public var autresCouleurs: [MTLPixelFormat] = []
        /// Format de la carte d'ombre du jeu (nil = pas de pipeline d'ombre).
        public var ombre: MTLPixelFormat? = .depth32Float
        public var cull: MTLCullMode = .back
        /// Triangles livrés en sens trigonométrique vu de l'extérieur. Passer à .clockwise si la projection du jeu inverse l'axe.
        public var faceAvant: MTLWinding = .counterClockwise
        public var texturesSRGB: Bool = false
        public init(couleur: MTLPixelFormat, profondeur: MTLPixelFormat, echantillons: Int = 1) {
            self.couleur = couleur; self.profondeur = profondeur; self.echantillons = echantillons
            if profondeur == .depth32Float_stencil8 { stencil = .depth32Float_stencil8 }
        }
    }

    public let device: MTLDevice
    public let config: Config
    public let pipelineOpaque: MTLRenderPipelineState
    public let pipelineTranslucide: MTLRenderPipelineState
    public let pipelineOmbre: MTLRenderPipelineState?
    public let profondeurOpaque: MTLDepthStencilState
    public let profondeurTranslucide: MTLDepthStencilState
    public let echAtlas: MTLSamplerState
    public let echRepete: MTLSamplerState
    private let chargeur: MTKTextureLoader
    public private(set) var modeles: [String: PersoGPUModele] = [:]
    /// Spéculaire, brillance, bord (PersoV3Piece.params) par défaut ; translucides : plus brillant.
    public var params = SIMD4<Float>(0.08, 24, 0.12, 0)
    public var paramsTranslucide = SIMD4<Float>(0.6, 80, 0.3, 0)

    public static var descripteurSommets: MTLVertexDescriptor {
        let d = MTLVertexDescriptor()
        d.attributes[0].format = .float3; d.attributes[0].offset = 0; d.attributes[0].bufferIndex = 0
        d.attributes[1].format = .float3; d.attributes[1].offset = 12; d.attributes[1].bufferIndex = 0
        d.attributes[2].format = .float2; d.attributes[2].offset = 24; d.attributes[2].bufferIndex = 0
        d.layouts[0].stride = 32; d.layouts[0].stepFunction = .perVertex
        return d
    }

    public init(device: MTLDevice, config: Config) throws {
        self.device = device; self.config = config
        let lib = try device.makeLibrary(source: PersoShaderSource.metal, options: nil)
        guard let vs = lib.makeFunction(name: PersoShaderSource.fonctionsSommet) else { throw PersoMetalErreur.fonction("persoV3VS") }
        guard let ps = lib.makeFunction(name: PersoShaderSource.fonctionFragment) else { throw PersoMetalErreur.fonction("persoV3PS") }

        func desc(_ translucide: Bool) -> MTLRenderPipelineDescriptor {
            let d = MTLRenderPipelineDescriptor()
            d.label = translucide ? "perso2.translucide" : "perso2.opaque"
            d.vertexFunction = vs; d.fragmentFunction = ps
            d.vertexDescriptor = PersoMetalV3.descripteurSommets
            d.colorAttachments[0].pixelFormat = config.couleur
            if translucide {
                let c = d.colorAttachments[0]!
                c.isBlendingEnabled = true
                c.rgbBlendOperation = .add; c.alphaBlendOperation = .add
                c.sourceRGBBlendFactor = .sourceAlpha; c.destinationRGBBlendFactor = .oneMinusSourceAlpha
                c.sourceAlphaBlendFactor = .one; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            for (k, f) in config.autresCouleurs.enumerated() {
                d.colorAttachments[k + 1].pixelFormat = f; d.colorAttachments[k + 1].writeMask = []
            }
            d.depthAttachmentPixelFormat = config.profondeur
            d.stencilAttachmentPixelFormat = config.stencil
            d.rasterSampleCount = config.echantillons
            return d
        }
        pipelineOpaque = try device.makeRenderPipelineState(descriptor: desc(false))
        pipelineTranslucide = try device.makeRenderPipelineState(descriptor: desc(true))
        if let of = config.ombre, let svs = lib.makeFunction(name: PersoShaderSource.fonctionOmbre) {
            let d = MTLRenderPipelineDescriptor()
            d.label = "perso2.ombre"; d.vertexFunction = svs; d.fragmentFunction = nil
            d.vertexDescriptor = PersoMetalV3.descripteurSommets; d.depthAttachmentPixelFormat = of
            pipelineOmbre = try device.makeRenderPipelineState(descriptor: d)
        } else { pipelineOmbre = nil }

        let dz = MTLDepthStencilDescriptor(); dz.depthCompareFunction = .lessEqual; dz.isDepthWriteEnabled = true
        let dt = MTLDepthStencilDescriptor(); dt.depthCompareFunction = .lessEqual; dt.isDepthWriteEnabled = false
        guard let a = device.makeDepthStencilState(descriptor: dz), let b = device.makeDepthStencilState(descriptor: dt) else { throw PersoMetalErreur.tampon }
        profondeurOpaque = a; profondeurTranslucide = b

        func ech(_ mode: MTLSamplerAddressMode) throws -> MTLSamplerState {
            let s = MTLSamplerDescriptor()
            s.minFilter = .linear; s.magFilter = .linear; s.mipFilter = .linear; s.maxAnisotropy = 8
            s.sAddressMode = mode; s.tAddressMode = mode
            guard let e = device.makeSamplerState(descriptor: s) else { throw PersoMetalErreur.tampon }
            return e
        }
        echAtlas = try ech(.clampToEdge); echRepete = try ech(.repeat)
        chargeur = MTKTextureLoader(device: device)
    }

    // MARK: chargement
    /// Charge un modèle et ses textures (cherchées dans `textures`). `dynamique` : sommets réécrits chaque image.
    @discardableResult
    public func charger(_ m: TGModele, cle: String, textures dossier: URL, dynamique: Bool = false) throws -> PersoGPUModele {
        if let g = modeles[cle] { return g }
        let n = dynamique ? 3 : 1
        var tampons: [MTLBuffer] = []
        for _ in 0..<n {
            guard let b = m.sommets.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) })
            else { throw PersoMetalErreur.tampon }
            b.label = "perso2.v.\(cle)"; tampons.append(b)
        }
        guard let ib = m.indices.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) })
        else { throw PersoMetalErreur.tampon }
        ib.label = "perso2.i.\(cle)"
        let opts: [MTKTextureLoader.Option: Any] = [
            .SRGB: config.texturesSRGB, .generateMipmaps: true, .origin: MTKTextureLoader.Origin.topLeft,
            .textureUsage: MTLTextureUsage.shaderRead.rawValue, .textureStorageMode: MTLStorageMode.private.rawValue,
        ]
        var tex: [MTLTexture] = []
        for nom in m.textures {
            let url = dossier.appendingPathComponent(nom)
            do { tex.append(try chargeur.newTexture(URL: url, options: opts)) } catch { throw PersoMetalErreur.texture(url.path) }
        }
        let g = PersoGPUModele(cle: cle, modele: m, indices: ib, textures: tex, tampons: tampons, repete: m.textures.count > 1)
        modeles[cle] = g
        return g
    }

    /// Recopie des sommets déformés (Sam : SamRadeau.deformer ; eau : PlageScene.vagues) dans le tampon suivant de l'anneau.
    public func mettreAJourSommets(_ g: PersoGPUModele, _ v: [Float]) {
        guard g.tampons.count > 1 else { return }
        precondition(v.count == g.modele.sommets.count)
        g.courant = (g.courant + 1) % g.tampons.count
        v.withUnsafeBytes { src in g.tampons[g.courant].contents().copyMemory(from: src.baseAddress!, byteCount: src.count) }
    }

    // MARK: dessin
    /// Dessine : toutes les pièces opaques, puis les translucides (Jell-O, eau) d'arrière en avant.
    /// L'appelant restaure ensuite SON pipeline / état de profondeur (setRenderPipelineState, setDepthStencilState…).
    public func dessiner(_ dessins: [PersoDessin], frame: PersoV3Frame, encoder e: MTLRenderCommandEncoder) {
        var f = frame
        e.pushDebugGroup("PersonnagesV3")
        e.setCullMode(config.cull); e.setFrontFacing(config.faceAvant)
        e.setVertexBytes(&f, length: MemoryLayout<PersoV3Frame>.stride, index: 1)
        e.setFragmentBytes(&f, length: MemoryLayout<PersoV3Frame>.stride, index: 1)
        e.setRenderPipelineState(pipelineOpaque); e.setDepthStencilState(profondeurOpaque)
        for d in dessins { encode(d, e, translucide: false) }
        let cam = PVec3(frame.cameraPos.x, frame.cameraPos.y, frame.cameraPos.z)
        let ordre = PersoDessin.arriereVersAvant(dessins, camera: cam)
        e.setRenderPipelineState(pipelineTranslucide); e.setDepthStencilState(profondeurTranslucide)
        for i in ordre { encode(dessins[i], e, translucide: true) }
        e.popDebugGroup()
    }

    /// Passe d'ombre (encodeur de la carte d'ombre du jeu) : pièces opaques uniquement.
    /// Conseil : passer des dessins en LOD bas (PersoLOD.bas) pour cette passe.
    public func dessinerOmbres(_ dessins: [PersoDessin], frame: PersoV3Frame, encoder e: MTLRenderCommandEncoder) {
        guard let p = pipelineOmbre else { return }
        var f = frame
        e.setRenderPipelineState(p); e.setDepthStencilState(profondeurOpaque); e.setCullMode(.none)
        e.setVertexBytes(&f, length: MemoryLayout<PersoV3Frame>.stride, index: 1)
        for d in dessins { encode(d, e, translucide: false, ombre: true) }
    }

    private func encode(_ d: PersoDessin, _ e: MTLRenderCommandEncoder, translucide: Bool, ombre: Bool = false) {
        guard let g = modeles[d.cle] else { return }
        let m = g.modele
        e.setVertexBuffer(g.sommets, offset: 0, index: 0)
        if !ombre { e.setFragmentSamplerState(g.repete ? echRepete : echAtlas, index: 0) }
        for (i, p) in m.pieces.enumerated() where p.translucide == translucide && p.indexNombre > 0 {
            let M = d.monde * (i < d.pieces.count ? d.pieces[i] : .identity)
            var u = PersoV3Piece(model: M.simdValue, normalMat: M.normalSimd, tint: SIMD4(1, 1, 1, 1),
                                 params: translucide ? paramsTranslucide : params)
            e.setVertexBytes(&u, length: MemoryLayout<PersoV3Piece>.stride, index: 2)
            if !ombre {
                e.setFragmentBytes(&u, length: MemoryLayout<PersoV3Piece>.stride, index: 2)
                if !g.textures.isEmpty { e.setFragmentTexture(g.textures[min(p.texture, g.textures.count - 1)], index: 0) }
            }
            e.drawIndexedPrimitives(type: .triangle, indexCount: p.indexNombre, indexType: .uint32,
                                    indexBuffer: g.indices, indexBufferOffset: p.indexDebut * 4)
        }
    }
}
#endif
