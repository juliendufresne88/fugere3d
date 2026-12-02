// SableRafalesIle.swift — branchement sur le relief de l'app (GlobeIslandModel). Compilé avec l'app seulement.
import Metal

extension SableRafales {
    convenience init(device: MTLDevice, ile: GlobeIslandModel, couleur: MTLPixelFormat, profondeur: MTLPixelFormat) throws {
        try self.init(device: device, hauteurs: ile.heights, n: GlobeIslandModel.n, taille: GlobeIslandModel.size, couleur: couleur, profondeur: profondeur)
    }
}
