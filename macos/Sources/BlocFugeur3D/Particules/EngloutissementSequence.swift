// EngloutissementSequence.swift — chronologie SUGGÉRÉE de la scène (≈ 31 s), entièrement modifiable.
// Elle ne fait que programmer des start/stop/trigger sur EngloutissementFX et piloter
// l'enfoncement de l'île (islandSink). L'hôte peut l'ignorer et piloter `fx` lui-même.
import Foundation
import simd

public struct EnglCue: Sendable, Equatable {
    public let time: Double
    public let label: String
    public init(time: Double, label: String) { self.time = time; self.label = label }
}

@MainActor
public final class EngloutissementSequence {
    public let fx: EngloutissementFX
    public static let duration: Double = 31
    /// Moments clés (secondes depuis `start`), pour caler sons, dialogues et caméra de l'hôte.
    public static let cues: [EnglCue] = [
        EnglCue(time: 0.0, label: "débarquement : sable + brume de la chute"),
        EnglCue(time: 3.0, label: "séisme : fissures, débris, poussière"),
        EnglCue(time: 5.0, label: "volcan : fumée"),
        EnglCue(time: 6.5, label: "lave : lueur, braises, miroitement"),
        EnglCue(time: 7.5, label: "cendres"),
        EnglCue(time: 10.0, label: "éclairs dans le nuage"),
        EnglCue(time: 14.0, label: "l'île s'enfonce : éclaboussures + écume"),
        EnglCue(time: 27.0, label: "dernière gerbe au cratère"),
        EnglCue(time: 28.0, label: "arrêt des émetteurs (les particules finissent leur vie)"),
        EnglCue(time: duration, label: "fin"),
    ]
    public static let sinkStart: Double = 14, sinkEnd: Double = 28
    public var onCue: ((EnglCue) -> Void)?
    public var onFinished: (() -> Void)?
    public private(set) var startTime: Double?
    private var nextCue = 0
    private var finished = false

    public init(fx: EngloutissementFX) { self.fx = fx }

    /// Profondeur totale d'enfoncement (île + volcan + 3 m).
    public var totalSink: Float { fx.config.islandHeight + fx.config.volcanoHeight + 3 }

    /// Programme toute la séquence à partir de `t0`.
    public func start(at t0: Double) {
        startTime = t0; nextCue = 0; finished = false
        let f = fx
        // débarquement (sable) + brume de la chute
        f.start(.brumeChute, at: t0)
        f.trigger(.sableImpact, at: t0 + 0.4)                          // saut sur la plage
        for (i, s) in [1.0, 1.5, 2.0, 2.5].enumerated() {             // pas
            let lp = f.landingPoint
            let step = SIMD3<Float>(-1.1 * Float(i + 1), 0, -0.8 * Float(i + 1))
            f.trigger(.sableImpact, at: t0 + s, origin: SIMD3(lp.x + step.x, f.surfaceHeight(x: lp.x + step.x, z: lp.z + step.z) + 0.05, lp.z + step.z), count: 40)
        }
        // séisme
        f.trigger(.fissures, at: t0 + 3.0)
        f.trigger(.fissures, at: t0 + 4.6, count: 2)
        for s in [3.0, 4.2, 5.5, 7.0] { f.trigger(.debrisSeisme, at: t0 + s) }
        f.trigger(.poussiereSeisme, at: t0 + 3.0)
        f.start(.poussiereSeisme, at: t0 + 3.0)
        f.stop(.poussiereSeisme, at: t0 + 9.0)
        // volcan
        f.start(.fumeeVolcan, at: t0 + 5.0)
        f.start(.lueurLave, at: t0 + 6.5)
        f.trigger(.lueurLave, at: t0 + 6.6)
        f.start(.cendresVolcan, at: t0 + 7.5)
        // éclairs
        f.start(.eclairs, at: t0 + 10.0)
        f.trigger(.eclairs, at: t0 + 10.2)
        f.trigger(.eclairs, at: t0 + 12.4)
        f.stop(.eclairs, at: t0 + 25.0)
        // engloutissement
        f.start(.eclaboussures, at: t0 + Self.sinkStart)
        f.start(.ecume, at: t0 + Self.sinkStart)
        var s = Self.sinkStart
        while s < Self.sinkEnd { f.trigger(.eclaboussures, at: t0 + s, count: 350); s += 2 }
        f.stop(.brumeChute, at: t0 + 18.0)
        f.trigger(.eclaboussures, at: t0 + 27.0, count: 900)
        f.stop(.lueurLave, at: t0 + 26.0)
        f.stop(.ecume, at: t0 + 26.5); f.stop(.eclaboussures, at: t0 + 26.5)
        for e in [EnglEmitter.fumeeVolcan, .cendresVolcan] { f.stop(e, at: t0 + 28.0) }
    }

    /// À appeler à chaque image AVANT `fx.encode` : pilote l'enfoncement et les callbacks.
    public func update(time: Double) {
        guard let t0 = startTime else { return }
        let t = time - t0
        let k = Float(min(max((t - Self.sinkStart) / (Self.sinkEnd - Self.sinkStart), 0), 1))
        fx.islandSink = totalSink * (k * k * (3 - 2 * k))
        while nextCue < Self.cues.count && t >= Self.cues[nextCue].time { onCue?(Self.cues[nextCue]); nextCue += 1 }
        if !finished && t >= Self.duration { finished = true; onFinished?() }
    }

    /// Caméra suggérée (orbite lente autour de l'île ; plus près au débarquement).
    public func suggestedCamera(at time: Double, aspect: Float) -> EnglFXCamera {
        let t = Float(time - (startTime ?? time))
        let a = 0.9 + t * 0.022
        let close = englSmooth(3.5, 0.0, t)
        let lp = fx.landingPoint
        let farEye = SIMD3<Float>(cos(a) * 120, 38, sin(a) * 120)
        let farCtr = SIMD3<Float>(0, 9, 0)
        let nearEye = lp + SIMD3(12, 6, 14)
        let eye = farEye + (nearEye - farEye) * close
        let ctr = farCtr + (lp - farCtr) * close
        return .lookAt(eye: eye, center: ctr, fovYDegrees: 50, aspect: aspect)
    }
}
