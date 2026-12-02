// FeuillesPoseesIle.swift — branchement sur le relief de l'app (GlobeIslandModel). Compilé avec l'app seulement.
import Metal

extension FeuillesPosees {
    /// Relief réel de l'île (mêmes hauteurs que le maillage dessiné par GlobeRenderer).
    convenience init(device: MTLDevice, ile: GlobeIslandModel, reglages: FeuillesPoseesReglages = FeuillesPoseesReglages()) throws {
        try self.init(device: device, hauteurs: ile.heights, n: GlobeIslandModel.n, taille: GlobeIslandModel.size, reglages: reglages)
    }
}
