// Tests headless du module camera-gags (aucune fenêtre, aucun son joué).
// Usage : camera-gags-tests [dossier_de_sortie]  → écrit contact-sheet.png dans ce dossier.

import CoreGraphics
import Foundation
import ImageIO
import simd

@MainActor
enum T {
    static var passes = 0
    static var failures = 0

    static func check(_ cond: Bool, _ msg: String) {
        if cond { passes += 1; print("  OK     \(msg)") } else { failures += 1; print("  ÉCHEC  \(msg)") }
    }

    static func run() {
        let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "build"
        let total = GagSchedule.totalDuration

        print("== Horaire")
        check(abs(total - 27.0) < 1e-5, "durée totale = \(total) s (attendu 27.0)")
        check(abs(GilliganIntroController.totalDuration - total) < 1e-6, "controller.totalDuration = horaire")
        check(abs(CameraGagTimeline.gilliganIntro().duration - total) < 1e-5, "timeline caméra couvre 0…\(total) s")
        var contiguous = true
        for i in 1..<GagSchedule.spans.count where GagSchedule.spans[i].start != GagSchedule.spans[i - 1].end { contiguous = false }
        check(contiguous && GagSchedule.spans.first!.start == 0, "phases contiguës sans trou")

        print("== Lecture à 60 i/s")
        let c = GilliganIntroController()
        var phases: [GagPhase] = []
        var events: [(Float, GagAudioEvent)] = []
        var doneCalls = 0
        var doneAt: Float = -1
        c.onPhaseChange = { phases.append($0) }
        c.onAudioEvent = { e in events.append((c.elapsed, e)) }
        c.start { doneCalls += 1; doneAt = c.elapsed }
        var poses: [GagCameraPose] = []
        var frames = 0
        var maxEyeJump: Float = 0
        var allFinite = true
        var orbitAngle: Float = 0
        var lastAngle: Float?
        while c.active, frames < 5000 {
            c.tick(1.0 / 60.0)
            frames += 1
            let p = c.cameraPose()
            if !p.isFinite { allFinite = false }
            if let last = poses.last { maxEyeJump = max(maxEyeJump, simd_length(p.eye - last.eye)) }
            poses.append(p)
            if c.phase == .orbit360 {
                let d = c.timeline.basePose(at: c.elapsed).eye - GagWorld.orbitCenter
                let ang = atan2(d.x, d.z)
                if let la = lastAngle {
                    var da = ang - la
                    if da > .pi { da -= 2 * .pi }
                    if da < -.pi { da += 2 * .pi }
                    orbitAngle += da
                }
                lastAngle = ang
            }
        }
        let expected: [GagPhase] = GagPhase.allCases
        check(phases == expected, "ordre des phases = \(phases.map { $0.description }.joined(separator: " → "))")
        check(doneCalls == 1, "onFinished appelé exactement 1 fois (\(doneCalls))")
        check(abs(doneAt - total) < 1e-4, "onFinished à t = \(doneAt) s")
        check(!c.active && c.phase == .finished, "contrôleur inactif, phase .finished")
        check(frames >= 1619 && frames <= 1622, "≈ 27 s × 60 = \(frames) images")
        check(allFinite, "toutes les poses caméra sont finies")
        check(maxEyeJump < 1.6, String(format: "continuité caméra : saut max de l'œil par image = %.3f (< 1.6)", maxEyeJump))
        check(abs(abs(orbitAngle) - 2 * .pi) < 0.15, String(format: "tour complet : %.1f° parcourus en phase orbit360", orbitAngle * 180 / .pi))
        let atPush = c.timeline.basePose(at: 22.999)
        check(simd_length(atPush.eye - GagWorld.foreheadPoint) < 1.0 && simd_length(atPush.target - GagWorld.foreheadPoint) < 0.01,
              String(format: "fin de poussée : œil à %.2f du front, fov %.0f°", simd_length(atPush.eye - GagWorld.foreheadPoint), atPush.fovDegrees))
        let sandPose = c.timeline.basePose(at: 26.5)
        check(sandPose.eye.y < 0.3 && abs(sandPose.roll) > 0.8, "caméra couchée dans le sable (y=\(sandPose.eye.y), roulis=\(sandPose.roll))")
        let b0 = c.timeline.basePose(at: 15.9999), b1 = c.timeline.basePose(at: 16.0001)
        check(simd_length(b0.eye - b1.eye) < 0.01, "raccord descente → orbite sans saut")

        print("== Événements audio")
        let times = events.map { $0.0 }
        check(times == times.sorted(), "événements émis dans l'ordre chronologique (\(events.count))")
        check(events.count == GagSchedule.audioCues.count, "toutes les cues émises (\(events.count)/\(GagSchedule.audioCues.count))")
        check(events.last.map { $0.1 == .finished } ?? false, "dernier événement = .finished")
        let drums = events.filter { if case .drumHit = $0.1 { return true } else { return false } }
        check(drums.count == GagSchedule.drumHits.count && drums.allSatisfy { $0.0 >= 20 && $0.0 <= 23 }, "\(drums.count) percussions pendant la poussée (20–23 s)")
        let order: [GagAudioEvent] = [.bonk, .glassCrack, .squeegeeSqueak, .wandSparkle, .lensRepaired, .whoosh, .rotorStart, .rotorStop, .drumCrash, .cameraGrab, .sandThud, .finished]
        var idx = 0
        for e in events.map({ $0.1 }) where idx < order.count && e == order[idx] { idx += 1 }
        check(idx == order.count, "séquence gag : bonk → craque → raclette → baguette → réparé → whoosh → rotor → crash → agrippe → sable → fin")
        var lateTicks = 0
        c.onAudioEvent = { _ in lateTicks += 1 }
        c.tick(1)
        check(lateTicks == 0 && doneCalls == 1, "tick après la fin : aucun effet")

        print("== Lentille / gags")
        let a: Float = 16.0 / 10.0
        check(LensOverlay.crackAmount(at: 0.5) == 0, "pas de craque avant le bonk")
        check(LensOverlay.crackAmount(at: 1.5) > 0.99, "craques complètes après le bonk")
        check(LensOverlay.crackAmount(at: 7.6) > 0.05 && LensOverlay.crackAmount(at: 7.6) < 0.95, "craques en cours de réparation à 7.6 s")
        check(LensOverlay.crackAmount(at: 9.0) == 0, "lentille réparée à 9 s")
        check(LensOverlay.dirtAmount(at: 2.0, aspect: a) > 0.05, String(format: "saleté après l'impact (%.3f)", LensOverlay.dirtAmount(at: 2.0, aspect: a)))
        check(LensOverlay.dirtAmount(at: 6.9, aspect: a) < 0.005, String(format: "lentille propre après la raclette (%.4f)", LensOverlay.dirtAmount(at: 6.9, aspect: a)))
        check(LensOverlay.pigeonState(at: 1.5, aspect: a)?.dazed == true && LensOverlay.pigeonState(at: 4.5, aspect: a) == nil, "pigeon sonné collé puis disparu")
        check(LensOverlay.punkState(at: 6.0, aspect: a).visible && !LensOverlay.punkState(at: 9.6, aspect: a).visible, "punk présent au lavage, éjecté ensuite")
        check(LensOverlay.blackAlpha(at: 25.9) == 0 && LensOverlay.blackAlpha(at: 27) == 1, "noir complet à la fin")
        var lensOK = true
        var maxVerts = 0
        var tt: Float = 0
        while tt <= total {
            let v = LensOverlay.build(t: tt, width: 1280, height: 800)
            maxVerts = max(maxVerts, v.count)
            if v.count % 3 != 0 || !v.allSatisfy({ $0.xy.x.isFinite && $0.xy.y.isFinite && $0.rgba.w >= 0 && $0.rgba.w <= 1.0001 }) { lensOK = false }
            tt += 0.05
        }
        check(lensOK, "triangles lentille valides à chaque pas de 50 ms (max \(maxVerts) sommets, budget uiMax 300000)")
        var primOK = true
        var maxPrims = 0
        tt = 0
        while tt <= total {
            let ps = GagWorld.primitives(at: tt)
            maxPrims = max(maxPrims, ps.count)
            if !ps.allSatisfy({ $0.x.isFinite && $0.y.isFinite && $0.z.isFinite && $0.rx.isFinite && $0.sx > 0 }) { primOK = false }
            tt += 0.1
        }
        check(primOK && maxPrims < 4000, "décor 3D valide (max \(maxPrims) boîtes, budget maxInst/2 = 8000)")

        print("== Skip / gros dt")
        let s = GilliganIntroController()
        var sDone = 0
        var sEvents: [GagAudioEvent] = []
        s.onAudioEvent = { sEvents.append($0) }
        s.start { sDone += 1 }
        s.tick(2.0)
        s.skip()
        s.skip()
        s.tick(5)
        check(sDone == 1 && !s.active && s.phase == .finished, "skip : onFinished 1 fois, inactif")
        check(sEvents.contains(.stopAll) && sEvents.last == .finished, "skip : .stopAll puis .finished")
        let j = GilliganIntroController()
        var jDone = 0
        var jCount = 0
        j.onAudioEvent = { _ in jCount += 1 }
        j.start { jDone += 1 }
        j.tick(100)
        check(jDone == 1 && jCount == GagSchedule.audioCues.count, "dt énorme (100 s) : toutes les cues + fin unique")

        print("== Synthé")
        var synthOK = true
        var kinds = 0
        var seen = Set<GagAudioEvent>()
        for cue in GagSchedule.audioCues where !cue.event.isControl && !seen.contains(cue.event) {
            seen.insert(cue.event)
            let buf = GagSynth.samples(for: cue.event)
            kinds += 1
            if buf.isEmpty || !buf.allSatisfy({ $0.isFinite && abs($0) <= 1 }) { synthOK = false; print("     tampon invalide : \(cue.event)") }
        }
        check(synthOK, "\(kinds) sons synthétisés non vides, finis, |x| ≤ 1")

        print("== Planche contact")
        let path = (outDir as NSString).appendingPathComponent("contact-sheet.png")
        let sheetTimes: [Float] = [0.5, 1.6, 2.9, 3.7, 5.4, 7.4, 8.8, 11.2, 13.0, 15.0, 17.5, 21.0, 22.9, 24.2, 25.9, 26.6]
        let ok = ContactSheet.render(times: sheetTimes, path: path)
        check(ok, "planche contact écrite : \(path)")
        for (i, t) in sheetTimes.enumerated() { print(String(format: "     case %2d : t = %5.1f s  %@", i + 1, t, GagSchedule.phase(at: t).description)) }

        print("")
        print("RÉSULTAT : \(passes) OK, \(failures) ÉCHEC")
    }
}

/// Planche contact : 16 vignettes rendues par GagCGRenderer (le même code que l'intégration CoreGraphics).
enum ContactSheet {
    static func render(times: [Float], path: String) -> Bool {
        let tw = 320, th = 200, cols = 4
        let rows = (times.count + cols - 1) / cols
        let W = tw * cols, H = th * rows
        guard let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        // Repère haut-gauche, comme GilliganView (isFlipped = true).
        ctx.translateBy(x: 0, y: CGFloat(H))
        ctx.scaleBy(x: 1, y: -1)
        let tl = CameraGagTimeline.gilliganIntro()
        for (i, t) in times.enumerated() {
            let r = CGRect(x: (i % cols) * tw, y: (i / cols) * th, width: tw, height: th)
            GagCGRenderer.draw(ctx, in: r, t: t, timeline: tl)
            ctx.setStrokeColor(red: 0, green: 0, blue: 0, alpha: 1)
            ctx.stroke(r, width: 2)
        }
        guard let img = ctx.makeImage() else { return false }
        let url = URL(fileURLWithPath: path)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(dest, img, nil)
        return CGImageDestinationFinalize(dest)
    }
}

T.run()
exit(T.failures == 0 ? 0 : 1)
