// PlageScene.swift — scène de plage OPTIONNELLE haute densité (sable, eau, palmiers, noix de coco, rochers).
// Le jeu n'en dépend pas : l'intégrateur l'active explicitement (voir README, « Activer la scène de plage »).
// Repère : Y haut, aire de jeu au voisinage de l'origine, mer vers −Z, niveau de l'eau y = −0,25.
// Textures (une par matériau, RÉPÉTÉES : échantillonneur en mode repeat) : index = bits 8…15 des drapeaux de pièce
//   0 plage_sable.png · 1 plage_eau.png · 2 plage_tronc.png · 3 plage_palme.png

import Foundation

public struct PlageScene: Sendable {
    public static let niveauEau: Float = -0.25
    public let modele: TGModele
    public let pieceEau: Int

    public init(modele: TGModele) throws {
        guard let e = modele.indexPiece("eau") else { throw TGErreur.incoherent("plage : pièce « eau » absente") }
        self.modele = modele; pieceEau = e
    }

    /// Vagues (somme de 3 sinusoïdes, normales analytiques) écrites dans la plage de sommets de l'eau.
    /// Optionnel : sans appel, l'eau reste plane. `sortie` = copie de `modele.sommets`.
    public func vagues(temps t: Float, amplitude A: Float = 1, dans sortie: inout [Float]) {
        let p = modele.pieces[pieceEau]
        let ondes: [(PVec3, Float)] = [(PVec3(0.35, 0.9, 0.06), 1.1), (PVec3(-0.6, 0.55, 0.035), 1.7), (PVec3(0.15, 1.6, 0.02), 2.3)]  // (kx, kz, amplitude), pulsation
        for s in p.sommetDebut..<(p.sommetDebut + p.sommetNombre) {
            let b = s * 8, x = modele.sommets[b], z = modele.sommets[b + 2]
            var y = PlageScene.niveauEau, dx: Float = 0, dz: Float = 0
            let rive = pClamp01((-z - 2) / 4)                       // calme près du rivage
            for (k, w) in ondes {
                let ph = k.x * x + k.y * z - w * t
                y += A * rive * k.z * sin(ph); dx += A * rive * k.z * k.x * cos(ph); dz += A * rive * k.z * k.y * cos(ph)
            }
            let n = pNormalize(PVec3(-dx, 1, -dz))
            sortie[b + 1] = y; sortie[b + 3] = n.x; sortie[b + 4] = n.y; sortie[b + 5] = n.z
        }
    }

    /// Matrices de pièces : léger balancement des palmiers (tronc autour de sa base, couronne en plus).
    public func matrices(temps t: Float, vent: Float = 1) -> [PMat4] {
        var art: [String: PersoArticulation] = [:]
        for (i, p) in modele.pieces.enumerated() where p.nom.hasPrefix("palmier") {
            let k = Float(i) * 0.37
            if p.nom.hasSuffix("_tronc") {
                art[p.nom] = PersoArticulation(rotation: PVec3(0.012 * sin(t * 0.7 + k), 0, 0.015 * sin(t * 0.9 + k)) * vent)
            } else {
                art[p.nom] = PersoArticulation(rotation: PVec3(0.03 * sin(t * 1.3 + k), 0.02 * sin(t * 0.8 + k), 0.03 * sin(t * 1.1 + k)) * vent)
            }
        }
        return PersoPose.matrices(modele, art)
    }
}
