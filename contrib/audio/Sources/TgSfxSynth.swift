// TgSfxSynth.swift — synthèse en code de chaque événement (mono, 44,1 kHz, Float).
// Aucun fichier audio, aucun échantillon externe : tout est calculé (bruit filtré, oscillateurs, enveloppes).
// Fonctions pures et déterministes, non isolées : on peut les appeler hors du fil principal.

import Foundation

enum TgSfxSynth {
    /// Rendu final (masterisé : RMS visé, limiteur doux, fondus pour les sons ponctuels).
    static func render(_ e: TgSfxEvent) -> [Float] {
        let n = e.sampleCount
        var x: [Float]
        switch e {
        case .earthquakeRumble: x = earthquake(n)
        case .tectonicCrack: x = tectonic(n)
        case .islandSinking: x = sinking(n)
        case .volcanoRumble: x = volcanoRumble(n)
        case .volcanoEruption: x = eruption(n)
        case .waterfall: x = waterfall(n)
        case .oceanWaves: x = ocean(n)
        case .atmosphereWind: x = wind(n)
        case .samRaftStretch: x = raftStretch(n)
        case .landing: x = landing(n)
        case .samToToucan: x = toToucan(n)
        case .cameraButtKick: x = buttKick(n)
        case .tropicalLoop: x = TgTropicalLoop.render(n)
        }
        if x.count != n { x = Array(x.prefix(n)) + [Float](repeating: 0, count: max(0, n - x.count)) }
        for i in x.indices where !x[i].isFinite { x[i] = 0 }
        if e.isLoop {
            // Pas de retrait de DC par moyenne ici : sans mémoire, il ne casserait rien, mais les boucles sont déjà centrées.
            tgSfxRemoveDC(&x)
            tgSfxMaster(&x, targetDB: e.spec.targetRMSdB)
        } else {
            tgSfxRemoveDC(&x)
            tgSfxEdgeFades(&x)
            tgSfxMaster(&x, targetDB: e.spec.targetRMSdB)
            tgSfxEdgeFades(&x)
        }
        return x
    }

    // MARK: Aides

    private static let sr = tgSfxSampleRate

    private static func secs(_ i: Int) -> Float { Float(i) / sr }

    /// Fréquence périodique en n : arrondie à un nombre entier de cycles par boucle.
    private static func loopFreq(_ f: Float, _ n: Int) -> Float {
        let period = Float(n) / sr
        return max(1, (f * period).rounded()) / period
    }

    private static func lfo(_ i: Int, _ n: Int, cycles: Float, phase: Float = 0) -> Float {
        sin(2 * Float.pi * cycles * Float(i) / Float(n) + phase)
    }

    /// Choc grave : sinus qui descend + bruit sourd.
    private static func thump(_ seconds: Float, f0: Float, f1: Float, decay: Float, seed: UInt64) -> [Float] {
        var osc = TgSfxOsc()
        var rng = TgSfxRng(seed)
        var lp = TgSfxOnePole()
        let a = tgSfxPoleCoef(300)
        return tgSfxRender(seconds) { t in
            let f = f1 + (f0 - f1) * exp(-t * 18)
            let body = osc.sine(f) * exp(-t / decay)
            let dust = lp.lowpass(rng.bipolar(), a) * exp(-t / (decay * 0.5)) * 1.5
            return body + dust
        }
    }

    /// Craquement sec : clic + bruit aigu très court + petit coup grave.
    private static func crack(_ seconds: Float, sharp: Float, seed: UInt64) -> [Float] {
        var rng = TgSfxRng(seed)
        var hp = TgSfxBiquad(.highpass, 1800, 0.7)
        var osc = TgSfxOsc()
        return tgSfxRender(seconds) { t in
            let click: Float = t < 0.0015 ? (1 - t / 0.0015) : 0
            let hiss = hp.process(rng.bipolar()) * exp(-t / (0.012 + 0.03 * sharp))
            let knock = osc.sine(90 + 60 * sharp) * exp(-t / 0.07) * 0.6
            return click * 0.8 + hiss * 1.4 + knock
        }
    }

    /// Bulle : sinus montant bref (« bloup »).
    private static func bubble(_ seconds: Float, f0: Float) -> [Float] {
        var osc = TgSfxOsc()
        return tgSfxRender(seconds) { t in
            let k = t / seconds
            return osc.sine(f0 * (1 + 1.8 * k)) * sin(Float.pi * k)
        }
    }

    // MARK: Tremblement de terre (boucle 8 s)

    private static func earthquake(_ n: Int) -> [Float] {
        let noise = tgSfxNoiseTable(n, seed: 0xEA27)
        let grit = tgSfxNoiseTable(n, seed: 0xEA28)
        let fSub1 = loopFreq(31, n), fSub2 = loopFreq(37.5, n)
        var lp1 = TgSfxOnePole(), lp2 = TgSfxOnePole(), lp3 = TgSfxOnePole()
        var rattle = TgSfxBiquad(.bandpass, 260, 1.2)
        var gate = TgSfxOnePole()
        let a40 = tgSfxPoleCoef(40), a120 = tgSfxPoleCoef(120), aGate = tgSfxPoleCoef(6)
        var x = tgSfxCircular(n) { i in
            let t = Float(i) / sr
            let brown = lp2.lowpass(lp1.lowpass(noise[i], a40), a40) * 14
            let mid = lp3.lowpass(noise[i], a120) * 2.5
            let sub = sin(2 * .pi * fSub1 * t) * 0.35 + sin(2 * .pi * fSub2 * t) * 0.22
            let surge = 0.55 + 0.25 * (lfo(i, n, cycles: 2) + 1) * 0.5 + 0.2 * (lfo(i, n, cycles: 5, phase: 1) + 1) * 0.5
            let body = tanh((brown + mid + sub) * surge * 1.8)          // harmoniques : audible sur petits haut-parleurs
            let g = gate.lowpass(abs(grit[i]) > 0.93 ? 1 : 0, aGate)    // cliquetis de débris intermittents
            let deb = rattle.process(grit[i]) * g * 2.2
            return body + deb
        }
        var rng = TgSfxRng(0xEA29)
        for _ in 0..<5 {
            let at = Int(rng.unit() * Float(n))
            tgSfxAddCircular(&x, at: at, thump(0.6, f0: 70, f1: 38, decay: 0.25, seed: rng.nextBits()), gain: 0.7)
        }
        return x
    }

    // MARK: Plaques tectoniques (2,8 s)

    private static func tectonic(_ n: Int) -> [Float] {
        var rng = TgSfxRng(0x7EC7)
        var groanBP = TgSfxBiquad()
        var grind = TgSfxBiquad(.bandpass, 600, 2)
        var amLP = TgSfxOnePole()
        var osc = TgSfxOsc()
        let aAM = tgSfxPoleCoef(25)
        var x = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = secs(i)
            if i % 32 == 0 { groanBP.set(.bandpass, 140 - 60 * tgSfxClamp01(t / 2.4), 7) }
            let env = tgSfxClamp01(t / 0.3) * exp(-max(0, t - 1.9) / 0.5)
            let groan = (groanBP.process(rng.bipolar()) * 6 + osc.softSaw(55 - 15 * tgSfxClamp01(t / 2.4)) * 0.25) * env
            let am = amLP.lowpass(rng.unit(), aAM)
            let grit = grind.process(rng.bipolar()) * am * 2 * tgSfxBell(t, 0.15, 2.3)
            x[i] = tanh(groan * 1.5) * 0.8 + grit
        }
        let times: [Float] = [0.05, 0.3, 0.55, 0.7, 0.95, 1.2, 1.35, 1.6]
        for (k, tc) in times.enumerated() {
            tgSfxAdd(&x, at: Int(tc * sr), crack(0.25, sharp: Float(k % 3) / 2, seed: 0x7EC8 &+ UInt64(k)), gain: 0.6 + 0.05 * Float(k))
        }
        // Grand craquement final + grondement.
        tgSfxAdd(&x, at: Int(1.9 * sr), crack(0.4, sharp: 1, seed: 0x7ECF), gain: 1.4)
        tgSfxAdd(&x, at: Int(1.9 * sr), thump(0.85, f0: 80, f1: 35, decay: 0.3, seed: 0x7ED0), gain: 1.0)
        return x
    }

    // MARK: L'île s'enlise (6 s)

    private static func sinking(_ n: Int) -> [Float] {
        var rng = TgSfxRng(0x5141)
        var osc = TgSfxOsc()
        var mud = TgSfxOnePole(), mudAM = TgSfxOnePole()
        var rush = TgSfxBiquad()
        let aMud = tgSfxPoleCoef(300), aAM = tgSfxPoleCoef(3)
        var x = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = secs(i)
            if i % 32 == 0 { rush.set(.bandpass, 500 + 900 * tgSfxClamp01(t / 5.5), 1.2) }
            let groanF = 70 - 35 * tgSfxClamp01(t / 5.5)
            let groan = tanh(osc.softSaw(groanF) * 0.9) * tgSfxClamp01(t / 0.8) * 0.5
            let am = 0.4 + 1.2 * mudAM.lowpass(rng.unit(), aAM)
            let sludge = mud.lowpass(rng.bipolar(), aMud) * 4 * am
            let water = rush.process(rng.bipolar()) * 0.9 * tgSfxClamp01((t - 1.5) / 3.5)
            x[i] = (groan + sludge + water) * (1 - tgSfxClamp01((t - 5.4) / 0.6))
        }
        // Bulles, de plus en plus nombreuses.
        for k in 0..<46 {
            let u = rng.unit()
            let tc = 0.3 + 5.0 * (1 - u * u)
            let b = bubble(rng.range(0.04, 0.12), f0: rng.range(180, 650))
            tgSfxAdd(&x, at: Int(tc * sr), b, gain: 0.35 + 0.25 * rng.unit() + (k > 30 ? 0.1 : 0))
        }
        // « Gloup » d'aspiration final.
        var g = TgSfxOsc()
        var glp = TgSfxOnePole()
        let suck = tgSfxRender(0.4) { t in
            let k = t / 0.4
            return g.sine(400 * pow(0.22, k)) * sin(Float.pi * k) + glp.lowpass(rng.bipolar(), 0.05) * 2 * (1 - k)
        }
        tgSfxAdd(&x, at: Int(5.0 * sr), suck, gain: 0.9)
        return x
    }

    // MARK: Volcan — grondement (boucle 10 s)

    private static func volcanoRumble(_ n: Int) -> [Float] {
        let noise = tgSfxNoiseTable(n, seed: 0x7010)
        let boil = tgSfxNoiseTable(n, seed: 0x7011)
        var lp1 = TgSfxOnePole(), lp2 = TgSfxOnePole(), bl = TgSfxOnePole(), bam = TgSfxOnePole()
        let a50 = tgSfxPoleCoef(50), a400 = tgSfxPoleCoef(400), aAM = tgSfxPoleCoef(12)
        let fSub = loopFreq(28, n)
        var x = tgSfxCircular(n) { i in
            let t = Float(i) / sr
            let deep = lp2.lowpass(lp1.lowpass(noise[i], a50), a50) * 16
            let surge = 0.7 + 0.3 * (lfo(i, n, cycles: 3) + 1) * 0.5
            let rumble = tanh((deep + sin(2 * .pi * fSub * t) * 0.3) * surge * 1.6)
            let bubbling = bl.lowpass(boil[i], a400) * (0.3 + 2.5 * max(0, bam.lowpass(boil[(i * 7) % n], aAM))) * 1.2
            return rumble + bubbling
        }
        var rng = TgSfxRng(0x7012)
        for _ in 0..<26 {
            let at = Int(rng.unit() * Float(n))
            var o = TgSfxOsc()
            let f = rng.range(140, 420)
            let pop = tgSfxRender(0.09) { t in o.sine(f * (1 - 2 * t)) * exp(-t / 0.025) + (t < 0.001 ? 0.6 : 0) }
            tgSfxAddCircular(&x, at: at, pop, gain: rng.range(0.15, 0.45))
        }
        return x
    }

    // MARK: Volcan — éruption (5,5 s)

    private static func eruption(_ n: Int) -> [Float] {
        var rng = TgSfxRng(0xE207)
        var jet = TgSfxBiquad()
        var lowJet = TgSfxOnePole()
        let aLow = tgSfxPoleCoef(180)
        var x = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = secs(i)
            if i % 32 == 0 {
                let c: Float = t < 1.2 ? 250 + 350 * (t / 1.2) : 600 - 250 * tgSfxClamp01((t - 1.2) / 4)
                jet.set(.bandpass, c, 0.8)
            }
            let env = tgSfxClamp01((t - 0.1) / 0.5) * exp(-max(0, t - 1.5) / 1.6)
            let roar = (jet.process(rng.bipolar()) * 2.2 + lowJet.lowpass(rng.bipolar(), aLow) * 5) * env
            x[i] = tanh(roar * 1.3)
        }
        // Explosion initiale.
        var bo = TgSfxOsc()
        var blp = TgSfxOnePole()
        let boom = tgSfxRender(1.6) { t in
            let body = bo.sine(30 + 30 * exp(-t * 4)) * exp(-t / 0.55)
            let blast = blp.lowpass(rng.bipolar(), 0.12) * exp(-t / 0.3) * 3
            return tanh((body + blast) * 2.2)
        }
        tgSfxAdd(&x, at: 0, boom, gain: 1.3)
        // Débris et roches.
        for k in 0..<60 {
            let tc = 0.5 + 4.0 * pow(rng.unit(), 1.6)
            tgSfxAdd(&x, at: Int(tc * sr), crack(0.08, sharp: rng.unit(), seed: 0xE300 &+ UInt64(k)), gain: rng.range(0.1, 0.3))
        }
        for k in 0..<6 {
            let tc = 1.5 + Float(k) * 0.55 + rng.range(0, 0.3)
            tgSfxAdd(&x, at: Int(tc * sr), thump(0.4, f0: 110, f1: 55, decay: 0.12, seed: 0xE400 &+ UInt64(k)), gain: 0.35)
        }
        return x
    }

    // MARK: Chute d'eau (boucle 8 s)

    private static func waterfall(_ n: Int) -> [Float] {
        let noise = tgSfxNoiseTable(n, seed: 0xFA11)
        let slow = tgSfxNoiseTable(n, seed: 0xFA12)
        var hp = TgSfxBiquad(.highpass, 250, 0.7)
        var lp = TgSfxBiquad(.lowpass, 5000, 0.7)
        var rum = TgSfxOnePole(), am = TgSfxOnePole()
        let a150 = tgSfxPoleCoef(150), aAM = tgSfxPoleCoef(3)
        var x = tgSfxCircular(n) { i in
            let sheet = lp.process(hp.process(noise[i]))
            let low = rum.lowpass(noise[(i * 3) % n], a150) * 3
            let m = 0.85 + 0.6 * am.lowpass(slow[i], aAM)
            return (sheet + low) * m
        }
        var rng = TgSfxRng(0xFA13)
        for _ in 0..<160 {
            let at = Int(rng.unit() * Float(n))
            tgSfxAddCircular(&x, at: at, bubble(rng.range(0.01, 0.03), f0: rng.range(900, 2400)), gain: rng.range(0.03, 0.09))
        }
        return x
    }

    // MARK: Vagues et océan (boucle 12 s : 3 vagues)

    private static func ocean(_ n: Int) -> [Float] {
        let noise = tgSfxNoiseTable(n, seed: 0x0CEA)
        let foamN = tgSfxNoiseTable(n, seed: 0x0CEB)
        let starts: [Float] = [0.2, 4.4, 8.3]
        let total = Float(n) / sr
        func waveEnv(_ t: Float) -> Float {
            var e: Float = 0
            for s in starts {
                var tau = t - s
                if tau < 0 { tau += total }
                if tau < 1.4 { e += (tau / 1.4) * (tau / 1.4) } else if tau < 4.2 { e += exp(-(tau - 1.4) * 1.3) }
            }
            return e
        }
        var f1 = TgSfxOnePole(), f2 = TgSfxOnePole(), bg = TgSfxOnePole()
        var foam = TgSfxBiquad(.highpass, 2500, 0.7)
        let aBg = tgSfxPoleCoef(500)
        return tgSfxCircular(n) { i in
            let t = Float(i) / sr
            let e = waveEnv(t)
            let a = tgSfxPoleCoef(250 + 3200 * e)
            let wash = f2.lowpass(f1.lowpass(noise[i], a), a) * (0.25 + 2.2 * e)
            let hiss = foam.process(foamN[i]) * e * e * 0.35
            let surf = bg.lowpass(foamN[(i * 5) % n], aBg) * 0.6
            return wash + hiss + surf
        }
    }

    // MARK: Vent dans l'atmosphère (boucle 10 s)

    private static func wind(_ n: Int) -> [Float] {
        let noise = tgSfxNoiseTable(n, seed: 0x3170)
        let slow = tgSfxNoiseTable(n, seed: 0x3171)
        var whistle = TgSfxBiquad(), whistle2 = TgSfxBiquad()
        var base = TgSfxOnePole(), gust = TgSfxOnePole()
        let aBase = tgSfxPoleCoef(220), aGust = tgSfxPoleCoef(0.6)
        return tgSfxCircular(n) { i in
            if i % 32 == 0 {
                let c = 420 + 260 * lfo(i, n, cycles: 1) + 140 * lfo(i, n, cycles: 3, phase: 0.7)
                whistle.set(.bandpass, c, 5)
                whistle2.set(.bandpass, c * 2.1, 7)
            }
            let g = 0.45 + 6 * max(0, gust.lowpass(slow[i], aGust) + 0.05)
            let w = whistle.process(noise[i]) * 3 + whistle2.process(noise[i]) * 1.2
            let b = base.lowpass(noise[(i * 11) % n], aBase) * 2.5
            return (w + b) * g
        }
    }

    // MARK: Sam s'étire en radeau (1,7 s)

    private static func raftStretch(_ n: Int) -> [Float] {
        var saw = TgSfxOsc()
        var form = TgSfxBiquad()
        var boing = TgSfxOsc(), boing2 = TgSfxOsc()
        var x = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = secs(i)
            var v: Float = 0
            if t < 1.12 {
                let k = t / 1.1
                if i % 32 == 0 { form.set(.bandpass, 600 + 1400 * k, 4) }
                let f = 140 * pow(3, k) * (1 + 0.015 * sin(2 * .pi * 7 * t))
                let creak = 0.7 + 0.3 * sin(2 * .pi * 31 * t)
                v += form.process(saw.softSaw(f)) * creak * (0.2 + 0.8 * k) * 2.2 * (1 - tgSfxClamp01((t - 1.08) / 0.04))
            }
            if t >= 1.1 {
                let tau = t - 1.1
                let f = 210 * (1 + 0.4 * sin(2 * .pi * 13 * tau) * exp(-tau * 3.5)) * (1 + 0.15 * tau)
                v += (boing.sine(f) + 0.3 * boing2.sine(f * 2.01)) * exp(-tau / 0.22)
            }
            x[i] = v
        }
        return x
    }

    // MARK: Débarquement (1,8 s)

    private static func landing(_ n: Int) -> [Float] {
        var rng = TgSfxRng(0x1A4D)
        var splashBP = TgSfxBiquad(.bandpass, 1800, 0.7)
        var x = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = secs(i)
            x[i] = splashBP.process(rng.bipolar()) * tgSfxAD(t, 0.005, 0.18) * 1.6
        }
        for _ in 0..<20 {
            tgSfxAdd(&x, at: Int(rng.range(0.02, 0.6) * sr), bubble(rng.range(0.015, 0.04), f0: rng.range(800, 2200)), gain: rng.range(0.1, 0.25))
        }
        tgSfxAdd(&x, at: Int(0.25 * sr), thump(0.5, f0: 90, f1: 50, decay: 0.09, seed: 0x1A4E), gain: 1.1)
        var poufLP = TgSfxOnePole()
        let pouf = tgSfxRender(0.4) { t in poufLP.lowpass(rng.bipolar(), 0.12) * tgSfxAD(t, 0.01, 0.12) * 2.5 }
        tgSfxAdd(&x, at: Int(0.3 * sr), pouf, gain: 0.8)
        var creakO = TgSfxOsc()
        var creakBP = TgSfxBiquad(.bandpass, 700, 6)
        let creak = tgSfxRender(0.7) { t in
            creakBP.process(creakO.softSaw(85 + 10 * sin(2 * .pi * 3 * t))) * (0.5 + 0.5 * sin(2 * .pi * 17 * t)) * tgSfxBell(t, 0, 0.7) * 1.4
        }
        tgSfxAdd(&x, at: Int(0.5 * sr), creak, gain: 0.5)
        for (k, tc) in [Float(0.95), 1.18, 1.4, 1.6].enumerated() {
            var bp = TgSfxBiquad(.bandpass, 2500, 1)
            var r2 = TgSfxRng(0x1A50 &+ UInt64(k))
            let step = tgSfxRender(0.14) { t in bp.process(r2.bipolar()) * tgSfxAD(t, 0.008, 0.04) * (0.6 + 0.4 * r2.unit()) * 1.4 }
            tgSfxAdd(&x, at: Int(tc * sr), step, gain: 0.45)
        }
        return x
    }

    // MARK: Sam redevient toucan (2,6 s)

    private static func toToucan(_ n: Int) -> [Float] {
        var x = [Float](repeating: 0, count: n)
        // Arpège scintillant (pentatonique montante, cloches).
        let notes: [Float] = [84, 86, 88, 91, 93, 96]
        for (k, m) in notes.enumerated() {
            let f = tgSfxMidi(m)
            let bell = tgSfxRender(0.9) { t in
                (sin(2 * .pi * f * t) + 0.4 * sin(2 * .pi * f * 2.76 * t) * exp(-t * 9)) * tgSfxAD(t, 0.003, 0.25)
            }
            tgSfxAdd(&x, at: Int(Float(k) * 0.1 * sr), bell, gain: 0.35)
        }
        // Whoosh de transformation.
        var rng = TgSfxRng(0x70CA)
        var wbp = TgSfxBiquad()
        var wi = 0
        let whoosh = tgSfxRender(0.7) { t in
            if wi % 32 == 0 { wbp.set(.bandpass, 400 * pow(7.5, t / 0.7), 1.5) }
            wi += 1
            return wbp.process(rng.bipolar()) * tgSfxBell(t, 0, 0.7) * 1.8
        }
        tgSfxAdd(&x, at: Int(0.5 * sr), whoosh, gain: 0.8)
        // Pop.
        var po = TgSfxOsc()
        let pop = tgSfxRender(0.12) { t in po.sine(600 - 3000 * t) * exp(-t / 0.03) + (t < 0.001 ? 0.7 : 0) }
        tgSfxAdd(&x, at: Int(1.2 * sr), pop, gain: 0.9)
        // Deux cris de toucan cartoon (râpeux, nasal).
        for (k, (t0, d)) in [(Float(1.35), Float(0.26)), (1.66, 0.3)].enumerated() {
            var so = TgSfxOsc()
            var sbp = TgSfxBiquad(.bandpass, 1500, 3)
            let base: Float = k == 0 ? 700 : 760
            let squawk = tgSfxRender(d) { t in
                let u = t / d
                let f = base + 400 * sin(Float.pi * u) - 150 * u
                let rasp = 0.55 + 0.45 * sin(2 * .pi * 27 * t)
                return sbp.process(so.softSaw(f)) * rasp * tgSfxBell(t, 0, d) * 2.4
            }
            tgSfxAdd(&x, at: Int(t0 * sr), squawk, gain: 0.9)
        }
        // Paillettes finales.
        for _ in 0..<14 {
            let f = rng.range(3000, 6000)
            let ping = tgSfxRender(0.12) { t in sin(2 * .pi * f * t) * exp(-t / 0.03) }
            tgSfxAdd(&x, at: Int(rng.range(1.95, 2.45) * sr), ping, gain: rng.range(0.08, 0.18))
        }
        return x
    }

    // MARK: Coup de caméra dans le derrière (1,2 s)

    private static func buttKick(_ n: Int) -> [Float] {
        var x = [Float](repeating: 0, count: n)
        var rng = TgSfxRng(0xB077)
        var hp = TgSfxBiquad(.highpass, 2000, 0.7)
        var slap = TgSfxBiquad(.bandpass, 900, 1.2)
        var body = TgSfxOsc()
        let hit = tgSfxRender(0.25) { t in
            let crackle = hp.process(rng.bipolar()) * exp(-t / 0.006) * 1.2
            let s = slap.process(rng.bipolar()) * exp(-t / 0.03) * 2.5
            let b = body.sine(70 + 70 * exp(-t * 25)) * exp(-t / 0.09)
            return tanh((crackle + s + b) * 1.5)
        }
        tgSfxAdd(&x, at: 0, hit, gain: 1.2)
        var bo = TgSfxOsc()
        let boink = tgSfxRender(0.4) { t in
            let f = 250 * pow(4, t / 0.4) * (1 + 0.03 * sin(2 * .pi * 18 * t))
            return bo.sine(f) * tgSfxBell(t, 0, 0.4)
        }
        tgSfxAdd(&x, at: Int(0.05 * sr), boink, gain: 0.55)
        var wo = TgSfxOsc()
        let slide = tgSfxRender(0.65) { t in
            let f = 600 * pow(3, t / 0.65)
            return wo.sine(f * (1 + 0.02 * sin(2 * .pi * 6 * t))) * tgSfxBell(t, 0, 0.65)
        }
        tgSfxAdd(&x, at: Int(0.45 * sr), slide, gain: 0.3)
        return x
    }
}
