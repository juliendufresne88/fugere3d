// TgSfxDSP.swift — Tetris Gilligan · module audio (contrib/audio)
// Briques de synthèse déterministes : bruit, filtres, enveloppes, limiteur doux,
// rendu circulaire (boucles sans clic). Préfixe Tg* / tgSfx* : aucune collision avec GagAudio.

import Foundation

let tgSfxSampleRate: Float = 44_100

/// Générateur pseudo-aléatoire déterministe (xorshift64*). Mêmes sons à chaque rendu.
struct TgSfxRng {
    private var s: UInt64
    init(_ seed: UInt64) { s = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed }
    mutating func nextBits() -> UInt64 {
        s ^= s >> 12
        s ^= s << 25
        s ^= s >> 27
        return s &* 0x2545_F491_4F6C_DD1D
    }
    /// Uniforme dans [0, 1).
    mutating func unit() -> Float { Float(nextBits() >> 40) / Float(1 << 24) }
    /// Uniforme dans [-1, 1).
    mutating func bipolar() -> Float { unit() * 2 - 1 }
    mutating func range(_ a: Float, _ b: Float) -> Float { a + (b - a) * unit() }
}

/// Coefficient d'un passe-bas à un pôle pour une fréquence de coupure donnée.
@inline(__always) func tgSfxPoleCoef(_ fc: Float) -> Float {
    1 - exp(-2 * Float.pi * max(1, fc) / tgSfxSampleRate)
}

/// Passe-bas / passe-haut à un pôle.
struct TgSfxOnePole {
    var z: Float = 0
    @inline(__always) mutating func lowpass(_ x: Float, _ a: Float) -> Float { z += a * (x - z); return z }
    @inline(__always) mutating func highpass(_ x: Float, _ a: Float) -> Float { z += a * (x - z); return x - z }
}

/// Biquad (forme directe II transposée), coefficients RBJ.
struct TgSfxBiquad {
    var b0: Float = 1, b1: Float = 0, b2: Float = 0, a1: Float = 0, a2: Float = 0
    var z1: Float = 0, z2: Float = 0

    enum Kind { case lowpass, highpass, bandpass }

    mutating func set(_ kind: Kind, _ f: Float, _ q: Float) {
        let w = 2 * Float.pi * min(max(f, 10), tgSfxSampleRate * 0.45) / tgSfxSampleRate
        let cw = cos(w)
        let alpha = sin(w) / (2 * max(q, 0.05))
        let a0 = 1 + alpha
        var nb0: Float, nb1: Float, nb2: Float
        switch kind {
        case .lowpass:
            nb0 = (1 - cw) / 2; nb1 = 1 - cw; nb2 = (1 - cw) / 2
        case .highpass:
            nb0 = (1 + cw) / 2; nb1 = -(1 + cw); nb2 = (1 + cw) / 2
        case .bandpass:
            nb0 = alpha; nb1 = 0; nb2 = -alpha
        }
        b0 = nb0 / a0; b1 = nb1 / a0; b2 = nb2 / a0
        a1 = (-2 * cw) / a0
        a2 = (1 - alpha) / a0
    }

    init() {}
    init(_ kind: Kind, _ f: Float, _ q: Float) { set(kind, f, q) }

    @inline(__always) mutating func process(_ x: Float) -> Float {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y
    }
}

// MARK: - Enveloppes et utilitaires

/// Montée linéaire `a` puis décroissance exponentielle de constante `d` (secondes).
@inline(__always) func tgSfxAD(_ t: Float, _ a: Float, _ d: Float) -> Float {
    if t < 0 { return 0 }
    if t < a { return t / max(a, 1e-5) }
    return exp(-(t - a) / max(d, 1e-5))
}

/// Fenêtre en cloche (sin) sur [t0, t1].
@inline(__always) func tgSfxBell(_ t: Float, _ t0: Float, _ t1: Float) -> Float {
    if t <= t0 || t >= t1 { return 0 }
    return sin(Float.pi * (t - t0) / (t1 - t0))
}

@inline(__always) func tgSfxClamp01(_ x: Float) -> Float { min(1, max(0, x)) }

@inline(__always) func tgSfxMidi(_ m: Float) -> Float { 440 * pow(2, (m - 69) / 12) }

/// Limiteur doux point par point (sans mémoire → ne casse pas la continuité d'une boucle).
@inline(__always) func tgSfxSoftLimit(_ x: Float, threshold t: Float = 0.7, ceiling c: Float = 0.95) -> Float {
    let ax = abs(x)
    if ax <= t { return x }
    let y = t + (c - t) * tanh((ax - t) / (c - t))
    return x < 0 ? -y : y
}

func tgSfxRMS(_ x: [Float]) -> Float {
    guard !x.isEmpty else { return 0 }
    var s: Double = 0
    for v in x { s += Double(v) * Double(v) }
    return Float((s / Double(x.count)).squareRoot())
}

func tgSfxPeak(_ x: [Float]) -> Float {
    var p: Float = 0
    for v in x { p = max(p, abs(v)) }
    return p
}

/// Normalise au RMS cible (dBFS) puis limite en douceur sous `ceiling`. Deux passes pour compenser le limiteur.
func tgSfxMaster(_ x: inout [Float], targetDB: Float, ceiling: Float = 0.95) {
    let target = pow(10, targetDB / 20)
    for _ in 0..<2 {
        let r = tgSfxRMS(x)
        guard r > 1e-9 else { return }
        let g = target / r
        for i in x.indices { x[i] = tgSfxSoftLimit(x[i] * g, threshold: ceiling * 0.74, ceiling: ceiling) }
    }
}

/// Fondus d'entrée / sortie (en secondes) pour un son ponctuel : début et fin sans clic.
func tgSfxEdgeFades(_ x: inout [Float], fadeIn: Float = 0.002, fadeOut: Float = 0.04) {
    let n = x.count
    let fi = min(n, Int(fadeIn * tgSfxSampleRate)), fo = min(n, Int(fadeOut * tgSfxSampleRate))
    if fi > 0 { for i in 0..<fi { x[i] *= Float(i) / Float(fi) } }
    if fo > 0 { for i in 0..<fo { x[n - 1 - i] *= Float(i) / Float(fo) } }
}

/// Retire la composante continue (moyenne).
func tgSfxRemoveDC(_ x: inout [Float]) {
    guard !x.isEmpty else { return }
    var m: Double = 0
    for v in x { m += Double(v) }
    let mf = Float(m / Double(x.count))
    for i in x.indices { x[i] -= mf }
}

/// Rendu circulaire d'une boucle de n échantillons : `body(i)` est appelé pour i = 0…n-1, `passes` fois de suite,
/// avec les MÊMES objets d'état (filtres) — seule la dernière passe est gardée. Les filtres arrivent donc au début
/// de la boucle avec l'état de sa fin : la jointure fin→début est continue. Les sources (bruit, LFO) doivent
/// être périodiques en n (tables indexées par i, LFO à nombre entier de cycles).
func tgSfxCircular(_ n: Int, passes: Int = 3, _ body: (Int) -> Float) -> [Float] {
    var out = [Float](repeating: 0, count: n)
    for p in 0..<passes {
        let keep = (p == passes - 1)
        for i in 0..<n {
            let v = body(i)
            if keep { out[i] = v }
        }
    }
    return out
}

/// Ajoute `src` dans `buf` à partir de `start`, en bouclant (mod n) — pour les événements d'une boucle.
func tgSfxAddCircular(_ buf: inout [Float], at start: Int, _ src: [Float], gain: Float = 1) {
    let n = buf.count
    guard n > 0 else { return }
    var j = ((start % n) + n) % n
    for v in src {
        buf[j] += v * gain
        j += 1
        if j == n { j = 0 }
    }
}

/// Ajoute `src` dans `buf` à partir de `start` (sans boucler), pour les sons ponctuels.
func tgSfxAdd(_ buf: inout [Float], at start: Int, _ src: [Float], gain: Float = 1) {
    var j = max(0, start)
    var k = max(0, -start)
    while j < buf.count, k < src.count {
        buf[j] += src[k] * gain
        j += 1
        k += 1
    }
}

/// Table de bruit blanc de n échantillons.
func tgSfxNoiseTable(_ n: Int, seed: UInt64) -> [Float] {
    var r = TgSfxRng(seed)
    return (0..<n).map { _ in r.bipolar() }
}

/// Génère un petit son : body(t) avec t en secondes.
func tgSfxRender(_ seconds: Float, _ body: (Float) -> Float) -> [Float] {
    let n = max(1, Int(seconds * tgSfxSampleRate))
    var out = [Float](repeating: 0, count: n)
    for i in 0..<n { out[i] = body(Float(i) / tgSfxSampleRate) }
    return out
}

/// Oscillateur à phase accumulée (pour les glissandos).
struct TgSfxOsc {
    var phase: Float = 0
    @inline(__always) mutating func sine(_ f: Float) -> Float {
        phase += f / tgSfxSampleRate
        phase -= floor(phase)
        return sin(2 * Float.pi * phase)
    }
    /// Dent de scie adoucie (4 harmoniques) — évite le repliement.
    @inline(__always) mutating func softSaw(_ f: Float) -> Float {
        phase += f / tgSfxSampleRate
        phase -= floor(phase)
        let w = 2 * Float.pi * phase
        return sin(w) + 0.5 * sin(2 * w) + 0.333 * sin(3 * w) + 0.25 * sin(4 * w)
    }
}
