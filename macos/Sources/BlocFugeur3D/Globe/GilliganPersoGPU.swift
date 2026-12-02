// Tetris Gilligan · jalon E : les 6 personnages v2 de Mardàmanger (contrib/personnages/v2, copiés dans PersonnagesV2/)
// dessinés dans la passe HDR du globe : sommets TGM1 de 32 octets (pos, normale, UV), atlas 1024² par personnage,
// matrices par pièce (PersoAnimation), LOD par distance, morph continu toucan ⇄ radeau de Sam (SamRadeau) calculé
// sur le CPU dans des tampons tournants, pièces translucides (Jell-O) dans une seconde passe.
import Foundation
import Metal
import MetalKit
import simd

@MainActor
final class GilliganPersoGPU {
    static var status = "pas encore chargé"
    struct Mesh { let model: TGModele; let vb: MTLBuffer; let ib: MTLBuffer }
    private var meshes: [PersoID: [Mesh]] = [:]            // index = LOD (0 haut, 1 moyen, 2 bas)
    private var atlas: [PersoID: MTLTexture] = [:]
    private var sam: [Int: SamRadeau] = [:]                 // par LOD
    private var samRing: [Int: [MTLBuffer]] = [:]
    private var samScratch: [Int: [Float]] = [:]
    private var samLastMorph: [Int: Float] = [:]
    private var samCurrent: [Int: MTLBuffer] = [:]
    private var ringIndex = 0
    /// Seuils de LOD en mètres (monde). Réglables par TG_LOD="haut|moyen|bas" pour forcer.
    var lodNear: Float = 9, lodFar: Float = 22
    var forced: Int? = nil
    private(set) var trianglesLastFrame = 0
    let anchors: [PersoID: float4x4]
    // Bob blanc de Sam (comme la figurine du jeu) : petit maillage au format TGM1, posé sur le sommet du crâne
    // (sommet suivi même pendant le morph radeau), texturé avec la tuile blanche (bavette) de l'atlas de Sam.
    private var hatVB: MTLBuffer?, hatIB: MTLBuffer?, hatCount = 0
    /// v3 : Sam a sa propre pièce « bob » dans le maillage ; le bob procédural (fait pour la v2) n'est plus dessiné.
    static let bobProcedural = false
    private var samHead: [Int: (piece: Int, vertex: Int, radius: Float)] = [:]

    init?(device: MTLDevice, dir: URL) {
        let t0 = CFAbsoluteTimeGetCurrent()
        let cat = PersoCatalogue(dossier: dir)
        let loader = MTKTextureLoader(device: device)
        var anchorsOut: [PersoID: float4x4] = [:]
        do {
            for id in PersoID.allCases {
                var list: [Mesh] = []
                for lod in PersoLOD.allCases {
                    let m = try cat.modele(id, lod: lod)
                    guard let vb = m.sommets.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) }),
                          let ib = m.indices.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) })
                    else { throw TGErreur.incoherent("tampon Metal \(id)") }
                    list.append(Mesh(model: m, vb: vb, ib: ib))
                    if id == .sam {
                        let r = try SamRadeau(modele: m)
                        sam[lod.rawValue] = r
                        let len = m.sommets.count * 4
                        samRing[lod.rawValue] = (0..<3).compactMap { _ in device.makeBuffer(length: len, options: .storageModeShared) }
                        samScratch[lod.rawValue] = m.sommets
                        if let tete = m.pieces.firstIndex(where: { $0.nom == "tete" }) {
                            let pc = m.pieces[tete]
                            var top = -1, topY: Float = -.infinity, minX: Float = .infinity, maxX: Float = -.infinity
                            for k in pc.indexDebut..<(pc.indexDebut + pc.indexNombre) {
                                let vi = Int(m.indices[k]); let x = m.sommets[vi * 8], y = m.sommets[vi * 8 + 1]
                                minX = min(minX, x); maxX = max(maxX, x)
                                if y > topY { topY = y; top = vi }
                            }
                            if top >= 0 { samHead[lod.rawValue] = (tete, top, (maxX - minX) * 0.5) }
                        }
                        if lod == .haut {
                            for a in r.ancres(progression: 1) { anchorsOut[a.passager] = GilliganPersoGPU.f4(a.repere) }
                        }
                    }
                }
                meshes[id] = list
                guard let tname = list[0].model.textures.first else { throw TGErreur.incoherent("atlas \(id)") }
                atlas[id] = try loader.newTexture(URL: cat.urlTexture(tname), options: [.SRGB: true, .generateMipmaps: true,
                    .textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue), .textureStorageMode: NSNumber(value: MTLStorageMode.private.rawValue)])
            }
        } catch {
            GilliganPersoGPU.status = "indisponible : \(error)"
            return nil
        }
        anchors = anchorsOut
        buildHat(device)
        if let f = ProcessInfo.processInfo.environment["TG_LOD"] { forced = ["haut": 0, "moyen": 1, "bas": 2][f] }
        let tris = PersoID.allCases.map { meshes[$0]![0].model.nombreTriangles }.reduce(0, +)
        GilliganPersoGPU.status = String(format: "ok (6 personnages × 3 LOD, %d triangles en LOD haut, ancres %d, chargé en %.2f s)",
                                         tris, anchors.count, CFAbsoluteTimeGetCurrent() - t0)
    }

    private func buildHat(_ device: MTLDevice) {
        // profil (rayon, hauteur) d'un bob : bord tombant, calotte arrondie ; rayon 1 = demi-largeur de la tête
        let prof: [(Float, Float)] = [(1.42, -0.16), (1.30, -0.04), (1.02, 0.04), (0.98, 0.10), (0.94, 0.38), (0.80, 0.58), (0.52, 0.72), (0.0, 0.76)]
        let seg = 28
        var v: [Float] = [], idx: [UInt32] = []
        for i in 0...seg {
            let a = Float(i) / Float(seg) * 2 * .pi
            for (j, p) in prof.enumerated() {
                let q = prof[min(j + 1, prof.count - 1)], o = prof[max(j - 1, 0)]
                let dr = q.0 - o.0, dy = q.1 - o.1
                var n = SIMD2<Float>(dy, -dr); n = simd_length(n) > 0 ? simd_normalize(n) : SIMD2(0, 1)
                v += [p.0 * cos(a), p.1, p.0 * sin(a), n.x * cos(a), n.y, n.x * sin(a), 0.375, 0.125]
            }
        }
        let P = prof.count
        for i in 0..<seg { for j in 0..<(P - 1) {
            let a = UInt32(i * P + j), b = UInt32((i + 1) * P + j)
            idx += [a, b, a + 1, b, b + 1, a + 1]
        } }
        hatVB = v.withUnsafeBytes { device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) }
        hatIB = idx.withUnsafeBytes { device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) }
        hatCount = idx.count
    }

    static func f4(_ m: PMat4) -> float4x4 { float4x4(columns: (m.c0, m.c1, m.c2, m.c3)) }

    func lod(for p: StPerso, cam: SIMD3<Float>) -> Int {
        if let f = forced { return f }
        let d = simd_length(cam - p.pos)
        return d < lodNear ? 0 : (d < lodFar ? 1 : 2)
    }

    /// À appeler une fois par image avant `draw` : déforme Sam si nécessaire.
    func prepare(_ persos: [StPerso], cam: SIMD3<Float>) {
        ringIndex = (ringIndex + 1) % 3
        samCurrent.removeAll(keepingCapacity: true)
        for p in persos where p.id == .sam {
            let l = lod(for: p, cam: cam)
            guard let r = sam[l], var v = samScratch[l], let ring = samRing[l] else { continue }
            if p.morph <= 0 { continue }                                   // toucan exact : tampon statique
            let buf = ring[ringIndex]
            if samLastMorph[l] != p.morph {
                r.deformer(progression: min(p.morph, 1), dans: &v)
                samScratch[l] = v
                samLastMorph[l] = p.morph
            }
            v.withUnsafeBytes { buf.contents().copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
            samCurrent[l] = buf
        }
    }

    /// Dessine les pièces opaques (translucent = false) ou translucides (true). Pipeline et état de profondeur déjà posés.
    func draw(_ e: MTLRenderCommandEncoder, persos: [StPerso], cam: SIMD3<Float>, translucent: Bool) {
        if !translucent { trianglesLastFrame = 0 }
        for p in persos {
            let l = lod(for: p, cam: cam)
            guard let mesh = meshes[p.id]?[l], let tex = atlas[p.id] else { continue }
            let m = mesh.model
            let mats = PersoAnimation.matrices(m, p.id, temps: p.time, poids: p.id == .sam ? 1 - min(max(p.morph, 0), 1) : 1)
            let vb = (p.id == .sam ? samCurrent[l] : nil) ?? mesh.vb
            e.setVertexBuffer(vb, offset: 0, index: 0)
            e.setFragmentTexture(tex, index: 0)
            // proportions de la figurine du jeu : le capitaine y est 1,25× plus large
            var world = p.world
            // v3 : carrure du capitaine déjà reprise de la figurine dans le maillage (l'élargissement v2 ×1,14/×1,08 est retiré)
            for (i, pc) in m.pieces.enumerated() where pc.translucide == translucent && pc.indexNombre > 0 {
                let model = world * (i < mats.count ? GilliganPersoGPU.f4(mats[i]) : matrix_identity_float4x4)
                var du = GlobeRenderer.drawUniforms(model, SIMD3(1, 1, 1), translucent ? 0.55 : 1, 0)
                e.setVertexBytes(&du, length: MemoryLayout<StDrawGPU>.stride, index: 2)
                e.drawIndexedPrimitives(type: .triangle, indexCount: pc.indexNombre, indexType: .uint32, indexBuffer: mesh.ib, indexBufferOffset: pc.indexDebut * 4)
                trianglesLastFrame += pc.indexNombre / 3
            }
            if GilliganPersoGPU.bobProcedural, p.id == .sam, !translucent, let h = samHead[l], let hv = hatVB, let hi = hatIB {
                let src: [Float] = (p.morph > 0 ? samScratch[l] : nil) ?? m.sommets
                let k = h.vertex * 8
                let pos = SIMD3<Float>(src[k], src[k + 1], src[k + 2])
                var up = simd_normalize(SIMD3<Float>(src[k + 3], src[k + 4], src[k + 5]))
                if p.morph <= 0.02 { up = SIMD3(0, 1, 0) }
                let side = simd_normalize(simd_cross(abs(up.z) < 0.9 ? SIMD3<Float>(0, 0, 1) : SIMD3(1, 0, 0), up))
                let fwd = simd_cross(side, up)
                let r = h.radius * 0.95
                let frame = float4x4(columns: (SIMD4(side * r, 0), SIMD4(up * r, 0), SIMD4(fwd * r, 0), SIMD4(pos - up * r * 0.58, 1)))
                let pm = h.piece < mats.count ? GilliganPersoGPU.f4(mats[h.piece]) : matrix_identity_float4x4
                var du = GlobeRenderer.drawUniforms(world * pm * frame, SIMD3(1, 1, 1), 1, 0)
                e.setVertexBuffer(hv, offset: 0, index: 0)
                e.setVertexBytes(&du, length: MemoryLayout<StDrawGPU>.stride, index: 2)
                e.drawIndexedPrimitives(type: .triangle, indexCount: hatCount, indexType: .uint32, indexBuffer: hi, indexBufferOffset: 0)
                trianglesLastFrame += hatCount / 3
            }
        }
    }
}
