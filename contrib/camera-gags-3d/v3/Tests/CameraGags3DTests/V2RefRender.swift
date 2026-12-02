// v3 : rendu de RÉFÉRENCE par le module v2 (copie intégrale des sources v2 dans Sources/CameraGags3DV2Ref).
// Ce fichier n'importe QUE la v2 : aucun nom n'y désigne la v3.
import Foundation
import Metal
import CameraGags3DV2Ref

final class V2Rig {
    let r: CameraGags3DV2Ref.CameraGags3DRenderer
    let off: CameraGags3DV2Ref.G3DOffscreen
    init(device: MTLDevice, assets: URL, width: Int, height: Int) throws {
        r = try CameraGags3DV2Ref.CameraGags3DRenderer(device: device, assetsDirectory: assets)
        off = try CameraGags3DV2Ref.G3DOffscreen(renderer: r, width: width, height: height)
    }
    /// mode : "off" | "cracks" | "full" (mêmes valeurs brutes que la v3).
    func render(t: Float, mode: String) throws -> [UInt8] {
        r.refractionMode = CameraGags3DV2Ref.G3DRefractionMode(rawValue: mode)!
        return try off.render(t: t)
    }
    var gpuError: Error? { off.lastGPUError }
}
