// Tests headless du module audio Tetris Gilligan : rendu en mémoire de chaque événement,
// aucun son joué, aucun moteur audio créé. Usage : tg-audio-tests [dossier_de_sortie]

import Foundation

@MainActor
enum T {
    static var passes = 0
    static var failures = 0
    static func check(_ c: Bool, _ m: String) {
        if c { passes += 1; print("  OK     \(m)") } else { failures += 1; print("  ÉCHEC  \(m)") }
    }

    static func db(_ x: Float) -> Float { 20 * log10(max(x, 1e-9)) }

    static func percentile(_ v: [Float], _ p: Double) -> Float {
        guard !v.isEmpty else { return 0 }
        let s = v.sorted()
        return s[min(s.count - 1, Int(Double(s.count - 1) * p))]
    }

    static func zcr(_ x: [Float]) -> Float {
        var c = 0
        for i in 1..<x.count where (x[i] >= 0) != (x[i - 1] >= 0) { c += 1 }
        return Float(c) / (Float(x.count) / tgSfxSampleRate)
    }

    static func run() {
        let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "build"
        let preview = (outDir as NSString).appendingPathComponent("preview")
        try? FileManager.default.createDirectory(atPath: preview, withIntermediateDirectories: true)
        var rendered: [TgSfxEvent: [Float]] = [:]

        print("== Rendu de chaque événement (mono 44,1 kHz)")
        for e in TgSfxEvent.allCases {
            let t0 = Date()
            let x = TgSfxSynth.render(e)
            let ms = Date().timeIntervalSince(t0) * 1000
            rendered[e] = x
            let s = e.spec
            let peak = tgSfxPeak(x)
            let rms = tgSfxRMS(x)
            let clipped = x.filter { abs($0) >= 0.99 }.count
            var mean: Double = 0
            for v in x { mean += Double(v) }
            mean /= Double(max(1, x.count))
            print(String(format: "  -- %@ (%@) : %.2f s, crête %.3f (%.1f dBFS), RMS %.1f dBFS, rendu %.0f ms",
                         e.rawValue, s.isLoop ? "boucle" : "ponctuel", Float(x.count) / tgSfxSampleRate, peak, db(peak), db(rms), ms))
            check(x.count == e.sampleCount && abs(Float(x.count) / tgSfxSampleRate - s.duration) < 1e-4, "\(e.rawValue) : durée \(s.duration) s exacte (\(x.count) échantillons)")
            check(x.allSatisfy { $0.isFinite }, "\(e.rawValue) : aucun NaN / infini")
            check(peak <= 0.95 && clipped == 0, String(format: "\(e.rawValue) : pas de saturation (crête %.3f ≤ 0,95, %d échantillon ≥ 0,99)", peak, clipped))
            check(abs(db(rms) - s.targetRMSdB) <= 3, String(format: "\(e.rawValue) : niveau %.1f dBFS (visé %.0f ± 3)", db(rms), s.targetRMSdB))
            check(abs(mean) < 0.005, String(format: "\(e.rawValue) : composante continue %.5f", mean))
            if s.isLoop {
                var d1: [Float] = []
                var d2: [Float] = []
                d1.reserveCapacity(x.count)
                for i in 1..<x.count { d1.append(abs(x[i] - x[i - 1])) }
                for i in 1..<(x.count - 1) { d2.append(abs(x[i + 1] - 2 * x[i] + x[i - 1])) }
                let n = x.count
                let seam1 = abs(x[0] - x[n - 1])
                let seam2 = abs(x[1] - 2 * x[0] + x[n - 1])
                let p1 = percentile(d1, 0.999), p2 = percentile(d2, 0.999)
                check(seam1 <= max(p1, 1e-4) && seam2 <= max(p2, 1e-4),
                      String(format: "\(e.rawValue) : jointure fin→début continue (saut %.5f ≤ P99,9 %.5f ; courbure %.5f ≤ %.5f)", seam1, p1, seam2, p2))
                let w = Int(0.05 * tgSfxSampleRate)
                let ratio = tgSfxRMS(Array(x[(n - w)...])) / max(1e-6, tgSfxRMS(Array(x[0..<w])))
                check(ratio > 0.33 && ratio < 3, String(format: "\(e.rawValue) : niveau continu à la jointure (RMS fin/début = %.2f)", ratio))
                writeWAV(x + x, path: (preview as NSString).appendingPathComponent("\(e.rawValue)-x2.wav"))
            } else {
                let tail = Array(x.suffix(Int(0.02 * tgSfxSampleRate)))
                check(abs(x[0]) < 0.01 && abs(x[x.count - 1]) < 0.001 && tgSfxRMS(tail) < 0.02, "\(e.rawValue) : début et fin sans clic")
                writeWAV(x, path: (preview as NSString).appendingPathComponent("\(e.rawValue).wav"))
            }
        }

        print("== Caractère des sons")
        let quake = zcr(rendered[.earthquakeRumble]!), fall = zcr(rendered[.waterfall]!), vol = zcr(rendered[.volcanoRumble]!)
        check(quake < fall && vol < fall, String(format: "grondements graves vs chute d'eau aiguë (passages par zéro/s : séisme %.0f, volcan %.0f, cascade %.0f)", quake, vol, fall))
        check(TgSfxSynth.render(.tropicalLoop) == rendered[.tropicalLoop]!, "rendu déterministe (boucle tropicale identique au 2e rendu)")
        let beat = Int((60 / TgTropicalLoop.bpm * tgSfxSampleRate).rounded())
        check(beat == 22_050 && TgSfxEvent.tropicalLoop.sampleCount == beat * TgTropicalLoop.bars * TgTropicalLoop.beatsPerBar,
              "boucle tropicale : 120 BPM, 8 mesures × 4 temps = 32 temps entiers (\(TgSfxEvent.tropicalLoop.sampleCount) échantillons)")
        // La boucle tropicale répétée 3 fois doit rester continue aux deux jointures.
        let trop = rendered[.tropicalLoop]!
        let tri = trop + trop + trop
        let j1 = abs(tri[trop.count] - tri[trop.count - 1]), j2 = abs(tri[2 * trop.count] - tri[2 * trop.count - 1])
        check(j1 == j2 && j1 < 0.05, String(format: "boucle tropicale ×3 : jointures identiques et douces (%.5f)", j1))
        writeWAV(tri, path: (preview as NSString).appendingPathComponent("tropicalLoop-x3.wav"))

        print("== Timeline de cues")
        var tl = TgSfxTimeline.exampleSequence
        var count = 0
        var t = 0.0
        while t <= 30 { count += tl.advance(to: t).count; t += 1.0 / 60 }
        check(count == tl.cues.count, "toutes les cues jouées une fois (\(count)/\(tl.cues.count))")
        check(tl.cues.map { $0.time } == tl.cues.map { $0.time }.sorted(), "cues triées par temps")
        tl.reset(to: 10)
        check(tl.advance(to: 10).isEmpty && !tl.advance(to: 12.0).isEmpty, "reset(to:) : pas de rejeu des cues passées")
        var big = TgSfxTimeline.exampleSequence
        check(big.advance(to: 1000).count == big.cues.count, "gros saut de temps : toutes les cues d'un coup, dans l'ordre")

        print("== Mixage hors ligne de l'exemple de séquence (prévisualisation)")
        let mix = offlineMix(TgSfxTimeline.exampleSequence, seconds: 30, rendered: rendered)
        check(mix.allSatisfy { $0.isFinite } && tgSfxPeak(mix) <= 0.95, String(format: "mix 30 s fini, crête %.3f", tgSfxPeak(mix)))
        writeWAV(mix, path: (preview as NSString).appendingPathComponent("sequence-exemple-30s.wav"))
        let files = (try? FileManager.default.contentsOfDirectory(atPath: preview))?.filter { $0.hasSuffix(".wav") }.count ?? 0
        check(files == TgSfxEvent.allCases.count + 2, "\(files) WAV de prévisualisation écrits dans \(preview)")

        print("")
        print("RÉSULTAT : \(passes) OK, \(failures) ÉCHEC")
    }

    /// Simulation du lecteur (sans AVAudioEngine) : ponctuels, boucles avec fondus linéaires, volumes.
    static func offlineMix(_ tl: TgSfxTimeline, seconds: Double, rendered: [TgSfxEvent: [Float]]) -> [Float] {
        let n = Int(seconds * Double(tgSfxSampleRate))
        var out = [Float](repeating: 0, count: n)
        struct Span { var e: TgSfxEvent; var start: Int; var fadeIn: Int; var vol: Float; var stop: Int = Int.max; var fadeOut: Int = 1 }
        var spans: [Span] = []
        func idx(_ t: Double) -> Int { Int(t * Double(tgSfxSampleRate)) }
        for c in tl.cues {
            switch c.action {
            case let .trigger(e, v):
                if let x = rendered[e] { tgSfxAdd(&out, at: idx(c.time), x, gain: v * e.spec.defaultGain) }
            case let .start(e, v, f):
                spans.append(Span(e: e, start: idx(c.time), fadeIn: max(1, idx(Double(f))), vol: v))
            case let .stop(e, f):
                if let k = spans.lastIndex(where: { $0.e == e && $0.stop == Int.max }) { spans[k].stop = idx(c.time); spans[k].fadeOut = max(1, idx(Double(f))) }
            case let .stopAll(f):
                for k in spans.indices where spans[k].stop == Int.max { spans[k].stop = idx(c.time); spans[k].fadeOut = max(1, idx(Double(f))) }
            case .setVolume:
                break
            }
        }
        for s in spans {
            guard let x = rendered[s.e] else { continue }
            let end = min(n, s.stop == Int.max ? n : s.stop + s.fadeOut)
            var i = s.start
            while i < end {
                let k = i - s.start
                var g = min(1, Float(k) / Float(s.fadeIn))
                if s.stop != Int.max, i >= s.stop { g *= max(0, 1 - Float(i - s.stop) / Float(s.fadeOut)) }
                out[i] += x[k % x.count] * g * s.vol * s.e.spec.defaultGain
                i += 1
            }
        }
        for i in out.indices { out[i] = tgSfxSoftLimit(out[i] * 0.8, threshold: 0.7, ceiling: 0.95) }
        return out
    }

    static func writeWAV(_ x: [Float], path: String) {
        var d = Data()
        func u32(_ v: UInt32) { var le = v.littleEndian; d.append(Data(bytes: &le, count: 4)) }
        func u16(_ v: UInt16) { var le = v.littleEndian; d.append(Data(bytes: &le, count: 2)) }
        let sr = UInt32(tgSfxSampleRate)
        d.append(contentsOf: Array("RIFF".utf8)); u32(UInt32(36 + x.count * 2))
        d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8)); u32(16); u16(1); u16(1); u32(sr); u32(sr * 2); u16(2); u16(16)
        d.append(contentsOf: Array("data".utf8)); u32(UInt32(x.count * 2))
        var pcm = [Int16](repeating: 0, count: x.count)
        for i in x.indices { pcm[i] = Int16(max(-1, min(1, x[i])) * 32767) }
        pcm.withUnsafeBytes { d.append(contentsOf: $0) }
        try? d.write(to: URL(fileURLWithPath: path))
    }
}

T.run()
exit(T.failures == 0 ? 0 : 1)
