// EnglFXLayers.swift — couches GPU internes (un émetteur public = 0, 1 ou 2 couches).
// Les structures *GPU doivent rester identiques à celles du shader (EnglFXShaders.swift).
import Foundation
import simd

struct EnglFrameGPU {
    var viewProj = matrix_identity_float4x4
    var invViewProj = matrix_identity_float4x4
    var camPos = SIMD4<Float>(0, 0, 0, 0)
    var camRight = SIMD4<Float>(1, 0, 0, 0)
    var camUp = SIMD4<Float>(0, 1, 0, 0)
    var camFwd = SIMD4<Float>(0, 0, -1, 0)
    var wind = SIMD4<Float>(0, 0, 0, 2)
    var island = SIMD4<Float>(0, 0, 45, 6)
    var volcano = SIMD4<Float>(0, 0, 20, 24)
    var world = SIMD4<Float>(0, 0, 3.5, 0)
    var viewport = SIMD4<Float>(1, 1, 1, 1)
    var shimmer = SIMD4<Float>(0, 0, 0, 0)
    var counts = SIMD4<Float>(0, 14, -40, 0)
}

struct EnglLayerGPU {
    var origin = SIMD4<Float>(0, 0, 0, 0)
    var dirSpread: SIMD4<Float>
    var speed: SIMD4<Float>
    var life: SIMD4<Float>
    var shape: SIMD4<Float>
    var color0: SIMD4<Float>
    var color1: SIMD4<Float>
    var misc: SIMD4<Float>
    var misc2: SIMD4<Float>
    var cells: SIMD4<UInt32>
}

struct EnglPartGPU { var posAge: SIMD4<Float>; var velLife: SIMD4<Float>; var sizeRot: SIMD4<Float>; var info: SIMD4<UInt32> }
struct EnglSpawnGPU { var a: SIMD4<UInt32>; var origin: SIMD4<Float> }
struct EnglCrackGPU { var a: SIMD4<Float>; var b: SIMD4<Float> }
struct EnglSegGPU { var a: SIMD4<Float>; var b: SIMD4<Float> }

/// Où une couche prend son origine par défaut.
enum EnglOriginKind { case islandCore, crater, ashCloud, lightningCloud, waterline, waterfall, landing }

struct EnglLayerDef {
    let emitter: EnglEmitter
    let capacity: Int
    let rateRatio: Float     // part du débit de l'émetteur
    let burstRatio: Float    // part de la rafale de l'émetteur
    let originKind: EnglOriginKind
    let lift: SIMD3<Float>   // décalage ajouté à l'origine
    let radiusScale: Float   // rayon d'émission = params.radius × radiusScale (ou ligne d'eau si 0)
    let gpu: EnglLayerGPU
}

enum EnglLayers {
    // indices de couches
    static let poussiere = 0, debris = 1, fumee = 2, cendres = 3, lueur = 4, braises = 5, gouttes = 6,
               ecume = 7, brume = 8, sable = 9, sablePouf = 10, eclairLueur = 11, embrun = 12
    /// Ordre de dessin (grosses fumées d'abord, additifs à la fin ; pas de tri par particule).
    static let drawOrder = [fumee, cendres, poussiere, brume, embrun, ecume, debris, gouttes, sable, sablePouf, lueur, braises, eclairLueur]

    static func L(_ dir: SIMD4<Float>, _ speed: SIMD4<Float>, _ life: SIMD4<Float>, _ shape: SIMD4<Float>,
                  _ c0: SIMD4<Float>, _ c1: SIMD4<Float>, _ misc: SIMD4<Float>, _ misc2: SIMD4<Float>, _ cells: SIMD4<UInt32>) -> EnglLayerGPU {
        EnglLayerGPU(dirSpread: dir, speed: speed, life: life, shape: shape, color0: c0, color1: c1, misc: misc, misc2: misc2, cells: cells)
    }

    // misc  : additif, émissif, collision (0 aucune, 1 sol+eau, 2 gouttes, 3 à plat sur l'eau), restitution
    // misc2 : gravité (×9.81), mode d'émission (0 disque au sol, 1 volume autour du point, 2 anneau ligne d'eau, 3 volume au-dessus), étirement, fondu d'entrée
    // cells : première case de l'atlas, nb de cases, orientation (0 face caméra, 1 à plat, 2 selon vitesse), id
    static let table: [EnglLayerDef] = [
        EnglLayerDef(emitter: .poussiereSeisme, capacity: 3000, rateRatio: 1, burstRatio: 1, originKind: .islandCore, lift: .zero, radiusScale: 1,
            gpu: L([0, 1, 0, 0.5], [0.8, 2.5, 2.0, 1.0], [2.5, 5.0, 2.0, 4.5], [2.6, 0.4, 0.8, 0.6],
                   [0.55, 0.46, 0.36, 0.42], [0.62, 0.55, 0.47, 0.0], [0, 0, 0, 0], [-0.03, 0, 0, 0.15], [0, 3, 0, 0])),
        EnglLayerDef(emitter: .debrisSeisme, capacity: 2000, rateRatio: 1, burstRatio: 1, originKind: .islandCore, lift: .zero, radiusScale: 1,
            gpu: L([0, 1, 0, 0.6], [5, 11, 3.5, 0.15], [3.5, 5.5, 0.25, 0.7], [1.0, 6.0, 0, 0],
                   [0.50, 0.45, 0.40, 1.0], [0.45, 0.40, 0.36, 1.0], [0, 0, 1, 0.35], [1.0, 0, 0, 0], [11, 1, 0, 1])),
        EnglLayerDef(emitter: .fumeeVolcan, capacity: 3500, rateRatio: 1, burstRatio: 1, originKind: .crater, lift: [0, 1, 0], radiusScale: 1,
            gpu: L([0, 1, 0, 0.25], [6, 10, 0.8, 0.45], [7, 11, 3.5, 6.0], [4.5, 0.25, 1.4, 1.0],
                   [0.20, 0.19, 0.19, 0.62], [0.42, 0.40, 0.39, 0.0], [0, 0, 0, 0], [-0.12, 1, 0, 0.08], [0, 3, 0, 2])),
        EnglLayerDef(emitter: .cendresVolcan, capacity: 8000, rateRatio: 1, burstRatio: 1, originKind: .ashCloud, lift: .zero, radiusScale: 1,
            gpu: L([0, -1, 0, 1.0], [0, 0.5, 0, 1.5], [8, 12, 0.10, 0.22], [1.0, 3.0, 2.2, 1.3],
                   [0.10, 0.09, 0.09, 0.95], [0.14, 0.13, 0.12, 0.9], [0, 0, 1, 0], [0.25, 3, 0, 0.1], [15, 1, 0, 3])),
        EnglLayerDef(emitter: .lueurLave, capacity: 400, rateRatio: 1, burstRatio: 1, originKind: .crater, lift: [0, 1.5, 0], radiusScale: 1,
            gpu: L([0, 1, 0, 0.2], [0, 0.6, 0, 0.5], [0.6, 1.3, 4, 7], [1.4, 0.3, 0, 0],
                   [1.0, 0.42, 0.10, 0.55], [1.0, 0.20, 0.03, 0.0], [1, 2.0, 0, 0], [0, 1, 0, 0.3], [7, 1, 0, 4])),
        EnglLayerDef(emitter: .lueurLave, capacity: 2500, rateRatio: 4, burstRatio: 6, originKind: .crater, lift: [0, 1, 0], radiusScale: 1,
            gpu: L([0, 1, 0, 0.45], [9, 18, 1.5, 0.15], [1.6, 3.2, 0.18, 0.40], [0.6, 0, 0.3, 0.2],
                   [1.0, 0.85, 0.40, 1.0], [0.95, 0.18, 0.02, 0.6], [1, 3.0, 1, 0.2], [1, 1, 0.06, 0], [8, 1, 2, 5])),
        EnglLayerDef(emitter: .eclaboussures, capacity: 8000, rateRatio: 1, burstRatio: 1, originKind: .waterline, lift: .zero, radiusScale: 0,
            gpu: L([0, 1, 0, 0.35], [5, 12, 2.5, 0.25], [1.0, 2.2, 0.25, 0.6], [1.3, 0, 0, 0.1],
                   [0.86, 0.93, 1.0, 0.9], [0.90, 0.95, 1.0, 0.6], [0, 0, 2, 0], [1, 2, 0.05, 0], [12, 1, 2, 6])),
        EnglLayerDef(emitter: .ecume, capacity: 4000, rateRatio: 1, burstRatio: 1, originKind: .waterline, lift: .zero, radiusScale: 0,
            gpu: L([0, 1, 0, 0], [0, 0, 0.9, 0.4], [4, 7.5, 2.0, 4.5], [2.2, 0.3, 0.2, 0.1],
                   [0.95, 0.97, 1.0, 0.75], [0.90, 0.95, 1.0, 0.0], [0, 0, 3, 0], [0, 2, 0, 0.1], [14, 1, 1, 7])),
        EnglLayerDef(emitter: .brumeChute, capacity: 2500, rateRatio: 1, burstRatio: 1, originKind: .waterfall, lift: .zero, radiusScale: 1,
            gpu: L([0, 1, 0, 0.6], [0.4, 1.6, 1.2, 0.9], [3, 5.5, 1.5, 3.0], [2.6, 0.2, 0.6, 0.5],
                   [0.88, 0.93, 0.97, 0.12], [0.92, 0.95, 1.0, 0.0], [0, 0, 0, 0], [-0.02, 1, 0, 0.2], [0, 3, 0, 8])),
        EnglLayerDef(emitter: .sableImpact, capacity: 2500, rateRatio: 1, burstRatio: 1, originKind: .landing, lift: .zero, radiusScale: 1,
            gpu: L([0, 1, 0, 0.7], [1.5, 4.5, 1.0, 0.3], [0.8, 1.6, 0.05, 0.11], [1.0, 8.0, 0, 0],
                   [0.86, 0.76, 0.55, 1.0], [0.86, 0.76, 0.55, 1.0], [0, 0, 1, 0.25], [1, 1, 0, 0], [13, 1, 0, 9])),
        EnglLayerDef(emitter: .sableImpact, capacity: 600, rateRatio: 0.25, burstRatio: 0.25, originKind: .landing, lift: [0, 0.2, 0], radiusScale: 1,
            gpu: L([0, 1, 0, 0.3], [0.2, 0.7, 1.2, 2.0], [0.8, 1.6, 0.25, 0.5], [2.0, 0.5, 0.3, 0.3],
                   [0.82, 0.72, 0.55, 0.35], [0.85, 0.78, 0.62, 0.0], [0, 0, 0, 0], [-0.02, 1, 0, 0.1], [0, 3, 0, 10])),
        EnglLayerDef(emitter: .eclairs, capacity: 64, rateRatio: 0, burstRatio: 0, originKind: .lightningCloud, lift: .zero, radiusScale: 0.15,
            gpu: L([0, 1, 0, 0], [0, 0, 0, 0], [0.25, 0.45, 12, 20], [1.2, 0, 0, 0],
                   [0.75, 0.82, 1.0, 0.22], [0.60, 0.70, 1.0, 0.0], [1, 1.0, 0, 0], [0, 1, 0, 0.05], [7, 1, 0, 11])),
        EnglLayerDef(emitter: .eclaboussures, capacity: 2500, rateRatio: 0.25, burstRatio: 0.3, originKind: .waterline, lift: .zero, radiusScale: 0,
            gpu: L([0, 1, 0, 0.4], [3, 7, 1.5, 1.0], [1.5, 2.8, 1.2, 2.6], [2.6, 0.3, 0.4, 0.4],
                   [0.92, 0.95, 1.0, 0.45], [0.95, 0.97, 1.0, 0.0], [0, 0, 0, 0], [0.25, 2, 0, 0.1], [0, 3, 0, 12])),
    ]
}
