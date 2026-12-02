// Ref2DShim.swift — façade publique sur le module 2D (copie de contrib/camera-gags/Sources, non modifiée).
// Écrit pour le banc d'essai de camera-gags-3d ; reproduit les gardes de LensOverlay.build pour dire
// « tel gag dessine quelque chose à l'instant t » côté 2D.
import Foundation
import simd

public enum Ref2D {
    public static var constants: [String: Float] {
        let S = GagSchedule.self
        return ["pigeonImpact": S.pigeonImpact, "pigeonSlideStart": S.pigeonSlideStart, "pigeonFallStart": S.pigeonFallStart,
                "pigeonGone": S.pigeonGone, "punkEnter": S.punkEnter, "washStart": S.washStart, "washEnd": S.washEnd,
                "wandStart": S.wandStart, "repairDone": S.repairDone, "ejectStart": S.ejectStart, "drumCrash": S.drumCrash,
                "grabMoment": S.grabMoment, "buttImpact": S.buttImpact, "release": S.release, "sandImpact": S.sandImpact,
                "totalDuration": S.totalDuration, "fadeStart": S.span(.fadeToBlack)!.start]
    }
    public static var washStrokes: Int { GagSchedule.washStrokes }
    /// v2 : déclenchements audio du 2D (GagSchedule.audioCues) : (temps, nom de l'événement sans paramètre).
    public static var audioCues: [(time: Float, event: String)] {
        GagSchedule.audioCues.map { ($0.time, String(String(describing: $0.event).split(separator: "(").first ?? "")) }
    }
    public static var drumHits: [Float] { GagSchedule.drumHits }
    /// Fenêtre des secousses de percussion (premier coup → fin du tremblement de la cymbale), lue dans la timeline 2D.
    public static var drumShakeWindow: (start: Float, end: Float) {
        let S = GagSchedule.self
        let sh = CameraGagTimeline.gilliganIntro().shakes.filter { $0.start >= S.drumHits[0] - 1e-4 && $0.start <= S.drumCrash + 1e-4 }
        return (sh.map { $0.start }.min()!, sh.map { $0.start + $0.duration }.max()!)
    }
    public static func crackAmount(_ t: Float) -> Float { LensOverlay.crackAmount(at: t) }
    public static func blackAlpha(_ t: Float) -> Float { LensOverlay.blackAlpha(at: t) }
    public static func dirtAmount(_ t: Float, aspect: Float) -> Float { LensOverlay.dirtAmount(at: t, aspect: aspect) }
    public static func pigeon(_ t: Float, aspect: Float) -> (center: SIMD2<Float>, size: Float, dazed: Bool)? {
        guard let p = LensOverlay.pigeonState(at: t, aspect: aspect) else { return nil }
        return (p.center, p.size, p.dazed)
    }
    public static func punk(_ t: Float, aspect: Float) -> (head: SIMD2<Float>, size: Float, visible: Bool) {
        let p = LensOverlay.punkState(at: t, aspect: aspect)
        return (p.head, p.size, p.visible)
    }
    public static func lensVertexCount(t: Float, width: Float, height: Float) -> Int {
        LensOverlay.build(t: t, width: width, height: height).count
    }

    /// Le gag `name` (noms de G3DGag) produit-il quelque chose dans la couche 2D à t ?
    public static func present(_ name: String, t: Float, aspect a: Float) -> Bool {
        let S = GagSchedule.self
        let I = LensOverlay.impactPoint(aspect: a)
        let pk = LensOverlay.punkState(at: t, aspect: a)
        switch name {
        case "pigeon": return LensOverlay.pigeonState(at: t, aspect: a) != nil
        case "vitre": return LensOverlay.crackAmount(at: t) > 0.001
        case "plumes":
            return !GagParticles.featherBurst(t: t, t0: S.pigeonImpact, origin: I, count: 14, seed: 101).isEmpty
                || !GagParticles.featherBurst(t: t, t0: S.pigeonFallStart, origin: I, count: 5, seed: 202, life: 2.0).isEmpty
        case "etoiles":
            guard let ps = LensOverlay.pigeonState(at: t, aspect: a), ps.dazed, t < S.pigeonFallStart else { return false }
            return !GagParticles.dizzyStars(t: t, t0: S.pigeonImpact + 0.1, t1: S.pigeonFallStart, center: I, radius: 0.09).isEmpty
        case "salete": return t >= S.pigeonImpact && t < S.washEnd + 0.7
        case "punk": return pk.visible
        case "raclette": return pk.visible && t >= S.washStart && t < S.washEnd
        case "baguette": return pk.visible && !(t >= S.washStart && t < S.washEnd) && t >= S.wandStart && t < S.ejectStart
        case "etincelles":
            guard pk.visible, !(t >= S.washStart && t < S.washEnd), t >= S.wandStart, t < S.ejectStart else { return false }
            return !GagParticles.sparkles(t: t, t0: S.wandStart, t1: S.repairDone + 0.2, points: [I], count: 26, seed: 303).isEmpty
        case "reflet": let g = gagRange(t, S.repairDone, S.repairDone + 0.6); return g > 0 && g < 1
        case "vitesse": let w = gagRange(t, S.ejectStart, S.ejectStart + 0.6); return w > 0 && w < 1
        case "tambours": let w = drumShakeWindow; return t >= w.start && t < w.end
        case "ailes": return t >= S.drumCrash + 0.05 && t < S.release + 0.25
        case "sable": return t >= S.sandImpact || !GagParticles.sandBurst(t: t, t0: S.sandImpact, origin: I, count: 40, seed: 505).isEmpty
        case "flash": return t >= S.pigeonImpact && t < S.pigeonImpact + 0.15
        case "noir": return LensOverlay.blackAlpha(at: t) > 0
        default: return false
        }
    }
}
