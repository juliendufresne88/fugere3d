// GlobeDirector.swift — chronologie et caméra : étoiles -> zoom -> orbite -> descente -> île -> fin.
// Pur calcul (pas de Metal) : déterministe pour un temps donné.
import Foundation
import simd

@MainActor
final class GlobeDirector {
    let config: GlobeConfig
    let island: GlobeIslandModel
    private(set) var phase: GlobePhase = .idle
    var onPhaseChange: ((GlobePhase) -> Void)?
    var onFinished: (() -> Void)?

    // Soleil fixe dans le repère monde.
    let sunDir = simd_normalize(SIMD3<Float>(-0.94, 0.17, -0.30))
    private var azSun: Float { atan2(sunDir.x, sunDir.z) }

    private var phaseStart: Double = 0
    private var lastTime: Double = 0
    private var earthRot: Float = 2.2
    private var cloudRot: Float = 0
    // Caméra orbitale (globe)
    private var camAz: Float = 0
    private var camEl: Float = 0.10
    private var camDist: Float = 40
    // Animation de zoom
    private var zFromD: Float = 40, zToD: Float = 3.2, zFromAz: Float = 0, zToAz: Float = 0
    private var zFromEl: Float = 0.1, zToEl: Float = 0.22, zDur: Double = 7
    // Descente
    private var dStartDir = SIMD3<Float>(0, 0, 1), dStartDist: Float = 3.2
    private var dRotFrom: Float = 0, dRotTo: Float = 0
    private var finishedFired = false
    // Jalon D
    let layout: StLayout
    private var storyStart: Double = -1
    private var nextCue = 0
    var onCue: ((StoryCue) -> Void)?
    private(set) var lastStory: StoryFrame?

    init(config: GlobeConfig) {
        self.config = config
        self.island = GlobeIslandModel.make()
        self.layout = StLayout.make(island: island)
        camAz = azSun + .pi + 0.40
        camDist = config.startDistance
    }

    private func setPhase(_ p: GlobePhase, _ t: Double) {
        phase = p
        phaseStart = t
        onPhaseChange?(p)
    }

    func start(at t: Double) {
        lastTime = t
        finishedFired = false
        storyStart = -1
        nextCue = 0
        camAz = azSun + .pi + 0.40
        camEl = 0.10
        camDist = config.startDistance
        setPhase(.stars, t)
    }

    func zoom(to distance: Float, duration: Double, at t: Double) {
        zFromD = camDist; zToD = max(distance, 1.05)
        zFromAz = camAz
        // Finir côté jour : ~0,9 rad du soleil, en tournant dans le sens le plus court.
        var target = azSun - 0.9
        while target - zFromAz > .pi { target -= 2 * .pi }
        while target - zFromAz < -.pi { target += 2 * .pi }
        zToAz = target
        zFromEl = camEl; zToEl = 0.22
        zDur = max(duration, 0.01)
        setPhase(.zoom, t)
    }

    func beginDescent(at t: Double) {
        dStartDir = camDirection()
        dStartDist = camDist
        dRotFrom = earthRot
        // Amener l'île un peu du côté du soleil par rapport à la caméra.
        let camAzNow = atan2(dStartDir.x, dStartDir.z)
        var dAz = azSun - camAzNow
        while dAz > .pi { dAz -= 2 * .pi }
        while dAz < -.pi { dAz += 2 * .pi }
        let targetAz = camAzNow + max(min(dAz, 0.35), -0.35)
        let lonI = Float(config.islandLongitude * .pi / 180)
        var rot = targetAz - .pi / 2 - lonI
        while rot - dRotFrom > .pi { rot -= 2 * .pi }
        while rot - dRotFrom < -.pi { rot += 2 * .pi }
        dRotTo = rot
        setPhase(.descent, t)
    }

    func skipToIsland(at t: Double) { setPhase(.island, t) }
    /// Tests / captures : saute directement à un instant de l'histoire (secondes depuis l'arrivée).
    func seekStory(_ s: Double, now t: Double) {
        setPhase(.island, t)
        storyStart = t - s
        nextCue = StoryTimeline.cues.firstIndex { Double($0.time) > s } ?? StoryTimeline.cues.count
    }

    private func camDirection() -> SIMD3<Float> {
        // az mesuré comme atan2(x, z)
        SIMD3<Float>(sin(camAz) * cos(camEl), sin(camEl), cos(camAz) * cos(camEl))
    }

    func update(time t: Double) -> GlobeFrame {
        let dt = Float(max(0, min(t - lastTime, 0.25)))
        lastTime = t
        let e = t - phaseStart
        var f = GlobeFrame()
        f.time = Float(t.truncatingRemainder(dividingBy: 3600))
        f.phase = phase
        f.sunDir = sunDir
        cloudRot += config.cloudDriftSpeed * dt

        switch phase {
        case .idle, .stars:
            earthRot += config.earthSpinSpeed * dt
            if phase == .stars && config.autoPlay && e >= config.starsDuration {
                zoom(to: config.orbitDistance, duration: config.zoomDuration, at: t)
            }
            f.fade = phase == .stars ? max(0, 1 - Float(e) / 1.2) : 1
        case .zoom:
            earthRot += config.earthSpinSpeed * dt
            let s = gEase(Float(min(e / zDur, 1)))
            camDist = exp(gMix(log(zFromD), log(zToD), s))
            camAz = gMix(zFromAz, zToAz, s)
            camEl = gMix(zFromEl, zToEl, s)
            if e >= zDur {
                setPhase(.orbit, t)
            }
        case .orbit:
            earthRot += config.earthSpinSpeed * dt
            camAz += 0.015 * dt
            if config.autoPlay && e >= config.orbitDuration { beginDescent(at: t) }
        default:
            break
        }

        if phase == .descent {
            let s = Float(min(e / max(config.descentDuration, 0.01), 1))
            earthRot = gMix(dRotFrom, dRotTo, gEase(min(s / 0.55, 1)))
            let lonI = Float(config.islandLongitude * .pi / 180), latI = Float(config.islandLatitude * .pi / 180)
            let pDir = gSph(lon: lonI + dRotTo, lat: latI)
            var back = dStartDir - pDir * simd_dot(dStartDir, pDir)
            if simd_length(back) < 1e-4 { back = SIMD3<Float>(0, 1, 0) - pDir * pDir.y }
            back = simd_normalize(back)
            let endDir = simd_normalize(pDir + back * 0.006)
            let sd = gEase(s)
            let dir = gSlerp(dStartDir, endDir, sd)
            let alt = exp(gMix(log(dStartDist - 1), log(Float(0.0025)), gSmooth(0, 1, s)))
            f.eye = dir * (1 + alt)
            let pNow = gSph(lon: lonI + earthRot, lat: latI)
            f.target = pNow * gSmooth(0.0, 0.6, s)
            f.up = simd_normalize(SIMD3<Float>(0, 1, 0) * (1 - gSmooth(0.3, 0.9, s)) + pDir * gSmooth(0.3, 0.9, s) + SIMD3<Float>(0, 0.001, 0))
            f.fovY = gMix(45, 55, gSmooth(0.5, 1, s)) * .pi / 180
            f.fade = gSmooth(0.82, 1.0, s)
            f.fadeWhite = true
            f.mode = .globe
            if s >= 1 { setPhase(.island, t) }
        }

        if phase.rawValue >= GlobePhase.island.rawValue {
            // Jalon D : toute la suite (arrivée, gags, séisme, sauvetage, banc de sable, coup de fesses)
            // se joue dans la même scène, caméra continue (GilliganStory).
            if storyStart < 0 { storyStart = phaseStart }
            let s = GilliganStory.freeze ?? min(Float(t - storyStart), StoryTimeline.total)
            var sf = GilliganStory.frame(s: s, layout: layout)
            if let who = GilliganStory.portrait, who < PersoID.allCases.count,
               let pp = sf.persos.first(where: { $0.id == PersoID.allCases[who] }) {
                // vérification seulement (TG_PORTRAIT=0…5) : gros plan de face sur un personnage, pour la comparaison
                // côte à côte avec sa figurine du jeu
                var d = SIMD3<Float>(pp.world.columns.2.x, 0, pp.world.columns.2.z)
                d = simd_length(d) > 1e-4 ? simd_normalize(d) : SIMD3(0, 0, 1)
                d = simd_normalize(d * GilliganStory.portraitSide + SIMD3(d.z, 0, -d.x) * 0.15)
                let h: Float = 1.5
                sf.target = pp.pos + SIMD3(0, h * 0.5, 0)
                sf.eye = sf.target + d * 3.6 + SIMD3(0, 0.35, 0)
                sf.up = SIMD3(0, 1, 0); sf.fovDeg = 36
            }
            lastStory = sf
            while nextCue < StoryTimeline.cues.count, StoryTimeline.cues[nextCue].time <= s {
                onCue?(StoryTimeline.cues[nextCue])
                nextCue += 1
            }
            let mapped = GlobePhase(rawValue: GlobePhase.island.rawValue + min(sf.phase.rawValue, StoryPhase.fadeOut.rawValue)) ?? .island
            if phase != .finished && mapped != phase { phase = mapped; onPhaseChange?(mapped) }
            f.eye = sf.eye
            f.target = sf.target
            f.up = sf.up
            f.fovY = sf.fovDeg * .pi / 180
            f.mode = .island
            f.islandTime = s
            f.fade = sf.fade
            f.fadeWhite = sf.fadeWhite
            let dT = simd_length(sf.target - sf.eye)
            f.near = min(max(dT * 0.004, 0.03), 1.5)
            f.far = 40000
            let d3 = SIMD3<Float>(island.outward.x, 0, island.outward.y)
            let p3 = SIMD3<Float>(-island.outward.y, 0, island.outward.x)
            f.sunDir = simd_normalize(d3 * 0.55 + p3 * 0.45 + SIMD3<Float>(0, 0.70, 0))
            f.story = sf
            if s >= StoryTimeline.total && phase != .finished {
                phase = .finished
                onPhaseChange?(.finished)
                f.phase = .finished
                if !finishedFired { finishedFired = true; onFinished?() }
            }
        } else if phase != .descent {
            let dir = camDirection()
            f.eye = dir * camDist
            f.target = .zero
            f.up = SIMD3<Float>(0, 1, 0)
            f.fovY = 45 * .pi / 180
            f.mode = .globe
        }
        if f.mode == .globe {
            let d = simd_length(f.eye)
            f.near = max(min((d - 1.04) * 0.4, 1.0), 0.0004)
            f.far = d + 4
            if phase == .descent { f.near = max(min((d - 1.0) * 0.3, 1.0), 0.0002) }
        }
        f.earthRot = earthRot
        f.cloudRot = cloudRot
        f.phase = phase
        return f
    }
}
