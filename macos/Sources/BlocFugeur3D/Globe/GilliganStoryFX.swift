// Tetris Gilligan · jalon D : branche le module de particules de Mousse de nombril
// (contrib/particules, copié dans Particules/) sur la scène d'engloutissement du globe.
// L'île de l'app est ~10× plus grande que l'île de prévisualisation du module : on règle
// la configuration analytique sur la vraie île et on agrandit les émetteurs du volcan.
import Foundation
import Metal
import simd

@MainActor
final class GilliganStoryFX {
    static var lastError: String?
    static var status = "pas encore créé"
    let fx: EngloutissementFX
    let layout: StLayout
    private var scheduledFrom: Float = -1
    private var lastS: Float = -1

    /// Événements (temps d'histoire, s). Purs et testables : voir tests-story.
    enum Ev { case start(EnglEmitter), stop(EnglEmitter), burst(EnglEmitter, SIMD3<Float>?, Int?) }
    static func schedule(_ L: StLayout) -> [(t: Float, ev: Ev)] {
        let quakeZone = L.beach - L.f * 14
        var e: [(Float, Ev)] = [
            (0.5, .start(.brumeChute)),
            (23.0, .burst(.fissures, quakeZone, 3)), (23.0, .burst(.debrisSeisme, nil, nil)), (23.0, .start(.poussiereSeisme)),
            (23.3, .start(.fumeeVolcan)), (23.5, .start(.lueurLave)), (23.8, .burst(.fissures, quakeZone - L.r * 10, 2)),
            (24.2, .burst(.debrisSeisme, nil, nil)), (25.0, .start(.cendresVolcan)), (25.5, .burst(.debrisSeisme, nil, nil)),
            (26.4, .start(.eclaboussures)), (26.4, .start(.ecume)), (27.0, .start(.eclairs)),
            (27.0, .burst(.debrisSeisme, nil, nil)), (28.4, .burst(.eclaboussures, nil, nil)),
            (30.0, .burst(.eclaboussures, nil, nil)), (32.0, .burst(.eclaboussures, nil, nil)), (33.0, .stop(.poussiereSeisme)),
            (34.0, .burst(.eclaboussures, nil, nil)), (35.0, .stop(.brumeChute)), (36.5, .burst(.eclaboussures, nil, 900)),
            (37.5, .stop(.eclaboussures)), (38.0, .stop(.ecume)), (38.0, .stop(.fumeeVolcan)), (38.0, .stop(.cendresVolcan)),
            (38.0, .stop(.lueurLave)), (40.0, .stop(.eclairs)),
        ]
        for (i, p) in GilliganStory.patchSpots(L).enumerated() {   // débarquement : un pouf de sable par naufragé
            e.append((StoryTimeline.hop2Start + Float(i) * StoryTimeline.hop2Gap + 0.35, .burst(.sableImpact, p - SIMD3(0, 0.3, 0), nil)))
        }
        e.append((StoryTimeline.unstretchEnd, .burst(.sableImpact, L.samSpot, 160)))
        e.append((StoryTimeline.sandHit, .burst(.sableImpact, L.samSpot + L.f * 1.9 + L.r * 0.7, 200)))
        return e.sorted { $0.0 < $1.0 }
    }

    init?(device: MTLDevice, layout L: StLayout, island: GlobeIslandModel) {
        var c = EnglFXConfig()
        c.islandCenter = SIMD3(0, 0, 0)
        c.islandRadius = 430
        c.islandHeight = 38
        let vc = GlobeIslandModel.volcanoCenter
        c.volcanoOffset = SIMD2(vc.x, vc.y)
        c.volcanoRadius = 330
        c.volcanoHeight = 250
        c.craterRadius = 44
        c.waterfallBase = island.wfBottom
        c.landingPoint = L.patch
        c.wind = SIMD3(6, 0, 2)
        c.softDistance = 3
        c.capacityScale = 2
        do { fx = try EngloutissementFX(device: device, config: c) } catch {
            GilliganStoryFX.lastError = "\(error)"; GilliganStoryFX.status = "indisponible : \(error)"; return nil
        }
        layout = L
        try? fx.preparePipelines(colorPixelFormat: .rgba16Float)
        GilliganStoryFX.status = "ok (\(fx.totalCapacity) particules max, atlas \(fx.usingFallbackAtlas ? "DE SECOURS" : "Kenney CC0"))"
        func tune(_ e: EnglEmitter, _ f: (inout EnglEmitterParams) -> Void) { var p = fx.params(for: e); f(&p); fx.setParams(p, for: e) }
        let crater = L.crater
        tune(.fumeeVolcan) { $0.origin = crater + SIMD3(0, 6, 0); $0.radius = 22; $0.sizeScale = 3.6; $0.speedScale = 7; $0.lifeScale = 2.2; $0.rate = 220; $0.opacity = 0.85 }
        tune(.cendresVolcan) { $0.origin = crater + SIMD3(0, 90, 0); $0.radius = 170; $0.sizeScale = 3; $0.rate = 700 }
        tune(.lueurLave) { $0.origin = crater; $0.radius = 22; $0.sizeScale = 2.4; $0.speedScale = 3.2; $0.rate = 24; $0.opacity = 0.55 }
        tune(.eclairs) { $0.origin = crater + SIMD3(30, 150, 10); $0.radius = 140; $0.sizeScale = 5; $0.rate = 0.8 }
        tune(.brumeChute) { $0.sizeScale = 4; $0.radius = 10 }
        tune(.eclaboussures) { $0.sizeScale = 3; $0.speedScale = 2; $0.rate = 500 }
        tune(.ecume) { $0.sizeScale = 2.6; $0.rate = 150; $0.opacity = 0.6 }
        tune(.poussiereSeisme) { $0.origin = L.beach - L.f * 45; $0.radius = 30; $0.sizeScale = 1.8; $0.opacity = 0.45 }
        tune(.debrisSeisme) { $0.origin = L.beach - L.f * 32; $0.radius = 16; $0.burst = 70; $0.sizeScale = 0.45 }
    }

    /// À chaque image d'histoire, avant l'encodage.
    func update(story st: StoryFrame) {
        let s = st.time
        if scheduledFrom < 0 || s < lastS - 0.5 {          // premier passage (ou retour en arrière) : programmer
            fx.reset()
            scheduledFrom = s
            for (t, ev) in GilliganStoryFX.schedule(layout) where t >= s - 0.05 {
                let at = Double(t)
                switch ev {
                case .start(let e): fx.start(e, at: at)
                case .stop(let e): fx.stop(e, at: at)
                case .burst(let e, let o, let n): fx.trigger(e, at: at, origin: o, count: n)
                }
            }
        }
        lastS = s
        fx.islandSink = st.sink
    }

    func encode(hdr: MTLTexture, depth: MTLTexture, cb: MTLCommandBuffer, time s: Float, view: simd_float4x4, proj: simd_float4x4) {
        fx.encode(to: hdr, depth: depth, commandBuffer: cb, time: Double(s), camera: EnglFXCamera(view: view, projection: proj))
    }
}
