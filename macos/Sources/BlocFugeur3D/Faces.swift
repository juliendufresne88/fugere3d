import CBlocFugeur
import simd

enum FaceExpr {
    case idle, talk, cheer, wince, howl, proud, gasp, wink
}

struct FaceMood {
    var who: Int = 0
    var expr: FaceExpr = .idle
    var time: Float = 0
    var eyeL: Float = 1
    var eyeR: Float = 1
    var mouth: Float = 0.12
    var brow: Float = 0
    var visible: Bool = false
}

struct Span {
    var x, y, w, h: Int
    var color: SIMD3<Float>
}

struct FaceBit {
    var x, y, z, sx, sy, sz: Float
    var color: SIMD3<Float>
}

/// Quatre animations au minimum par personnage, pilotées par les événements du cœur.
final class FaceDirector {
    private var forcedWho = 0
    private var forced = FaceExpr.idle
    private var until: Float = -1

    func reset() {
        forcedWho = 0
        until = -1
    }

    func note(type: Int32, a: Int32, now: Float) {
        switch type {
        case Int32(BF_EVT_CLEAR):
            let n = Int(a)
            if n <= 1 { force(Int(BF_CHAR_HUGO), .cheer, now, 2.5) }
            else if n == 2 { force(Int(BF_CHAR_MAXIME), .cheer, now, 2.5) }
            else if n == 3 { force(Int(BF_CHAR_SAM), .gasp, now, 2.6) }
            else { force(Int(BF_CHAR_FILOU), .howl, now, 2.8) }
        case Int32(BF_EVT_LEVEL):
            force(Int(BF_CHAR_OWEN), .proud, now, 3.0)
        case Int32(BF_EVT_GAMEOVER):
            force(Int(BF_CHAR_HELENE), .wince, now, 8)
        case Int32(BF_EVT_CASCADE):
            force(Int(BF_CHAR_HUGO), .cheer, now, 1.5)
        case Int32(BF_EVT_MORPH):
            force(Int(BF_CHAR_MAXIME), .gasp, now, 1.5)
        case Int32(BF_EVT_POWER):
            force(Int(BF_CHAR_SAM), .wink, now, 1.3)
        case Int32(BF_EVT_HARDDROP):
            force(Int(BF_CHAR_OWEN), .wink, now, 0.7)
        case Int32(BF_EVT_HOLD):
            force(Int(BF_CHAR_HELENE), .talk, now, 0.8)
        default:
            break
        }
    }

    private func force(_ who: Int, _ expr: FaceExpr, _ now: Float, _ dur: Float) {
        forcedWho = who
        forced = expr
        until = now + dur
    }

    /// Cycles bouche (ouverture-fermeture) par seconde pendant une réplique.
    /// Plafond 6 Hz (consigne : 6–8 Hz max). À speech_rate 0,48 : 3,5 * (0,48/0,50) = 3,36 Hz.
    /// Ancien : abs(sin(t * 13)) ≈ 4,14 Hz, découplé de la diction.
    static let kTalkMouthHzAtRate50: Float = 3.5
    static let kTalkMouthDefaultRate: Float = 0.50
    static let kTalkMouthHzMin: Float = 2.5
    static let kTalkMouthHzMax: Float = 6.0
    /// Filou, haleine au repos. Ancien : abs(sin(t * 7)) ≈ 2,23 Hz.
    static let kIdlePantHz: Float = 1.4
    /// Howl / cheer (ornement, pas la diction). Ancien : sin(t * 16) et sin(t * 8).
    static let kHowlHz: Float = 2.5
    static let kCheerHz: Float = 1.2

    static func talkMouthHz(speechRate: Float) -> Float {
        let rate = speechRate > 0.05 ? speechRate : kTalkMouthDefaultRate
        let hz = kTalkMouthHzAtRate50 * (rate / kTalkMouthDefaultRate)
        return min(kTalkMouthHzMax, max(kTalkMouthHzMin, hz))
    }

    func mood(speechWho: Int, introWho: Int, now: Float, speechRate: Float = 0.48, speechLife: Float = 0) -> FaceMood {
        var who = 0
        var expr = FaceExpr.idle
        let speaking = (speechWho != 0 && speechLife > 0.02) || introWho != 0
        // Une expression tenue pendant toute la réplique : pas de bascule forcée
        // au milieu d'une ligne, sauf si l'événement court encore et qu'aucune
        // dictée n'est en cours.
        if speaking {
            who = speechWho != 0 ? speechWho : introWho
            expr = .talk
        } else if now < until, forcedWho != 0 {
            who = forcedWho
            expr = forced
        }
        let d = drivers(who: who, expr: expr, t: now, speechRate: speechRate)
        return FaceMood(who: who, expr: expr, time: now, eyeL: d.0, eyeR: d.1, mouth: d.2, brow: d.3, visible: who != 0)
    }

    private func drivers(who: Int, expr: FaceExpr, t: Float, speechRate: Float) -> (Float, Float, Float, Float) {
        let frac = t * 0.33 - floor(t * 0.33)
        let blink: Float = frac < 0.07 ? 0.08 : 1
        if who == Int(BF_CHAR_FILOU), expr == .idle {
            let pant = 0.35 + 0.25 * abs(sin(.pi * FaceDirector.kIdlePantHz * t))
            return (blink, blink, pant, 0.1)
        }
        switch expr {
        case .idle:
            return (blink, blink, 0.12, 0)
        case .talk:
            // abs(sin(π f t)) a une période 1/f : une ouverture-fermeture par cycle.
            let hz = FaceDirector.talkMouthHz(speechRate: speechRate)
            return (blink, blink, 0.22 + 0.58 * abs(sin(.pi * hz * t)), 0.12)
        case .cheer:
            return (0.32, 0.32, 0.82 + 0.12 * sin(2 * Float.pi * FaceDirector.kCheerHz * t), 0.5)
        case .wince:
            return (0.22, 0.22, 0.06, -0.75)
        case .howl:
            return (0.06, 0.06, 1, 0.25 + 0.12 * sin(2 * Float.pi * FaceDirector.kHowlHz * t))
        case .proud:
            return (blink, blink, 0.48, 0.6)
        case .gasp:
            if who == Int(BF_CHAR_SAM) {
                return (0.1, 1, 0.55, 0.35)
            }
            return (1, 1, 0.72, 0.85)
        case .wink:
            return (0.08, blink, 0.38, 0.25)
        }
    }
}

enum FaceArt {
    /// Humeur Swift -> humeur du cœur (même ordre d'expressions que BF_FACE_*).
    static func coreMood(_ mood: FaceMood) -> BfFaceMood {
        let e: Int32
        switch mood.expr {
        case .idle: e = Int32(BF_FACE_IDLE)
        case .talk: e = Int32(BF_FACE_TALK)
        case .cheer: e = Int32(BF_FACE_CHEER)
        case .wince: e = Int32(BF_FACE_WINCE)
        case .howl: e = Int32(BF_FACE_HOWL)
        case .proud: e = Int32(BF_FACE_PROUD)
        case .gasp: e = Int32(BF_FACE_GASP)
        case .wink: e = Int32(BF_FACE_WINK)
        }
        return BfFaceMood(who: Int32(mood.who), expr: e, time: mood.time, eye_l: mood.eyeL, eye_r: mood.eyeR, mouth: mood.mouth, brow: mood.brow)
    }

    /// Portraits 24 x 24 : dessinés par le cœur (bf_portrait_pixels), partagés avec Windows.
    /// Les jumeaux Hugo (blond doré, casque) et Sam (blond pâle, toucan) y ont les mêmes traits.
    static func spans(who: Int, mood: FaceMood) -> [Span] {
        var m = coreMood(mood)
        m.who = Int32(who)
        let W = Int(BF_PORTRAIT_W), H = Int(BF_PORTRAIT_H)
        var px = [UInt32](repeating: 0, count: W * H)
        let got = px.withUnsafeMutableBufferPointer { bf_portrait_pixels(&m, 0, $0.baseAddress, Int32(H)) }
        if got <= 0 { return [] }
        var out: [Span] = []
        for y in 0..<H {
            var x = 0
            while x < W {
                let c = px[y * W + x]
                if c == 0 { x += 1; continue }
                var e = x + 1
                while e < W && px[y * W + e] == c { e += 1 }
                let col = SIMD3<Float>(Float((c >> 16) & 255) / 255, Float((c >> 8) & 255) / 255, Float(c & 255) / 255)
                out.append(Span(x: x, y: y, w: e - x, h: 1, color: col))
                x = e
            }
        }
        return out
    }

    static func bits(who: Int, mood: FaceMood) -> [FaceBit] {
        guard mood.visible else { return [] }
        let bob = sin(mood.time * (who == Int(BF_CHAR_FILOU) ? 6 : 2.4)) * 0.04
        let dog = who == Int(BF_CHAR_FILOU)
        let hx: Float = dog ? 0.78 : 0
        let hy: Float = (dog ? 0.82 : 1.52) + bob
        let hz: Float = 0.24
        let dx: Float = dog ? 0.09 : 0.1
        var out: [FaceBit] = []
        func add(_ x: Float, _ y: Float, _ z: Float, _ sx: Float, _ sy: Float, _ c: SIMD3<Float>) {
            out.append(FaceBit(x: x, y: y, z: z, sx: sx, sy: max(sy, 0.02), sz: 0.05, color: c))
        }
        let white = rgbHex(0xF7F4EE)
        let pupil = rgbHex(0x1A1C24)
        add(hx - dx, hy + 0.05, hz, 0.075, 0.07 * mood.eyeL, white)
        add(hx + dx, hy + 0.05, hz, 0.075, 0.07 * mood.eyeR, white)
        add(hx - dx, hy + 0.05, hz + 0.03, 0.032, 0.032 * mood.eyeL, pupil)
        add(hx + dx, hy + 0.05, hz + 0.03, 0.032, 0.032 * mood.eyeR, pupil)
        let mouthC = who == Int(BF_CHAR_HELENE) ? rgbHex(0xC43B55) : rgbHex(0x7A3040)
        add(hx, hy - 0.12, hz, dog ? 0.16 : 0.12, 0.03 + 0.1 * mood.mouth, mouthC)
        if who == Int(BF_CHAR_HUGO) || who == Int(BF_CHAR_SAM) {
            let glow = 0.50 + 0.50 * sin(mood.time * 8)
            let g2 = glow * glow * (3 - 2 * glow)
            add(hx + 0.18, hy - 0.08, hz + 0.05, 0.11, 0.025, rgbHex(0xF4F0E4))
            add(hx + 0.28, hy - 0.08, hz + 0.06, 0.035, 0.035, SIMD3(1.0, 0.22 + 0.55 * g2, 0.06 + 0.20 * g2))
            for i in 0..<5 {
                let life = mood.time * 0.42 + Float(i) * 0.17
                let k = life - floor(life)
                let px = hx + 0.30 + sin(mood.time * 1.7 + Float(i)) * 0.10 * k
                let py = hy - 0.06 + k * 0.38
                let pz = hz + 0.07 + cos(mood.time * 1.35 + Float(i)) * 0.08 * k
                let s = 0.035 + 0.055 * k
                add(px, py, pz, s, s, SIMD3(0.82, 0.88, 0.90))
            }
        }
        let by = hy + 0.12 + mood.brow * 0.045
        add(hx - dx, by, hz, 0.09, 0.028, rgbHex(0x3A2E2A))
        add(hx + dx, by, hz, 0.09, 0.028, rgbHex(0x3A2E2A))
        if who == Int(BF_CHAR_SAM), mood.expr == .gasp {
            let drip = 0.06 * (0.5 + 0.5 * sin(mood.time * 3))
            add(hx - dx, hy - 0.02 - drip, hz, 0.04, 0.07, rgbHex(0x3DDC6E))
        }
        if who == Int(BF_CHAR_MAXIME), mood.expr == .cheer || mood.expr == .talk {
            let puff = 0.06 + 0.08 * abs(sin(mood.time * 3.5))
            add(hx + 0.32, hy, hz - 0.02, puff, puff, rgbHex(0xE4E8EE))
        }
        if dog, mood.expr == .howl || mood.expr == .cheer {
            add(hx, hy - 0.2, hz + 0.02, 0.06, 0.1, rgbHex(0xE07A8C))
        }
        return out
    }
}

private struct Ink {
    var s: [Span] = []
    mutating func r(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: SIMD3<Float>) {
        if w > 0, h > 0 { s.append(Span(x: x, y: y, w: w, h: h, color: c)) }
    }
}

private func eyes(_ ink: inout Ink, _ x0: Int, _ x1: Int, _ y: Int, _ mood: FaceMood, _ cheek: SIMD3<Float>) {
    eyes(&ink, x0, x1, y, mood, cheek, iris: rgbHex(0x1A1C24))
}

private func eyes(_ ink: inout Ink, _ x0: Int, _ x1: Int, _ y: Int, _ mood: FaceMood, _ cheek: SIMD3<Float>, iris: SIMD3<Float>) {
    func one(_ x: Int, _ open: Float) {
        if open < 0.18 {
            ink.r(x, y + 1, 4, 1, rgbHex(0x1A1C24))
            return
        }
        let h = max(2, Int(3 * open))
        ink.r(x, y, 4, h, rgbHex(0xF7F4EE))
        ink.r(x + 1, y + max(0, h / 2 - 0), 2, max(1, h / 2), iris)
        if iris != rgbHex(0x1A1C24) {
            ink.r(x + 1, y + max(0, h / 2 - 0), 1, 1, rgbHex(0x1A1C24))
        }
    }
    one(x0, mood.eyeL)
    one(x1, mood.eyeR)
    _ = cheek
}

private func mouth(_ ink: inout Ink, _ x: Int, _ y: Int, _ mood: FaceMood, _ lip: SIMD3<Float>) {
    let h = max(1, min(6, Int(1 + mood.mouth * 5)))
    let w = 6 + (mood.expr == .howl || mood.expr == .cheer ? 2 : 0)
    ink.r(x, y, w, h, lip)
    if h >= 3 {
        ink.r(x + 1, y + 1, w - 2, h - 2, rgbHex(0x4A2030))
    }
}

private func hugo(_ ink: inout Ink, _ m: FaceMood) {
    let hood = rgbHex(0xE6C84A)
    let skin = rgbHex(0xF0C2A0)
    let beard = rgbHex(0xC4A07A)
    ink.r(3, 1, 18, 5, hood)
    ink.r(5, 5, 14, 3, hood)
    ink.r(6, 7, 12, 11, skin)
    ink.r(6, 16, 12, 7, beard)
    ink.r(10, 2, 4, 2, rgbHex(0xF4E7C8))
    let browY = 8 + (m.brow < 0 ? 1 : 0)
    ink.r(7, browY, 4, 1, rgbHex(0x6A5344))
    ink.r(13, browY, 4, 1, rgbHex(0x6A5344))
    eyes(&ink, 7, 13, 10, m, skin)
    mouth(&ink, 9, 15, m, rgbHex(0x7A3040))
    if m.expr == .cheer {
        ink.r(2, 14, 3, 2, rgbHex(0x7EC8C8))
        ink.r(1, 13, 2, 2, rgbHex(0x5AA0A8))
    }
    if m.expr == .wince {
        ink.r(7, 11, 4, 1, skin)
        ink.r(13, 11, 4, 1, skin)
    }
}

private func maxime(_ ink: inout Ink, _ m: FaceMood) {
    let skin = rgbHex(0xF2C6A4)
    let shine = rgbHex(0xF8D8C0)
    let brow = rgbHex(0x8A6A58)
    ink.r(6, 2, 12, 4, skin)
    ink.r(5, 4, 14, 4, skin)
    ink.r(8, 1, 8, 2, shine)
    ink.r(6, 6, 12, 14, skin)
    ink.r(7, 8, 4, 1, brow)
    ink.r(13, 8 + (m.brow > 0 ? -1 : 0), 4, 1, brow)
    eyes(&ink, 7, 13, 10, m, skin, iris: rgbHex(0x2E6CC8))
    mouth(&ink, 9, 16, m, rgbHex(0x8C3D48))
    ink.r(18, 14, 2, 4, rgbHex(0xC8CED6))
    if m.expr == .cheer || m.expr == .talk {
        let puff = 2 + Int(abs(sin(m.time * 3.5)) * 3)
        ink.r(20, 12, puff, puff, rgbHex(0xE4E8EE))
    }
    if m.expr == .wink {
        ink.r(7, 11, 4, 1, rgbHex(0x1A1C24))
    }
}

private func sam(_ ink: inout Ink, _ m: FaceMood) {
    let skin = rgbHex(0xF0C2A0)
    let cap = rgbHex(0xE23B3B)
    ink.r(3, 1, 18, 4, cap)
    ink.r(2, 4, 20, 2, cap)
    ink.r(6, 6, 12, 15, skin)
    ink.r(8, 2, 3, 2, rgbHex(0xF4E7C8))
    eyes(&ink, 7, 13, 10, m, skin)
    mouth(&ink, 9, 16, m, rgbHex(0x7A3040))
    if m.expr == .gasp || m.eyeL < 0.2 {
        ink.r(7, 12, 2, 4, rgbHex(0x3DDC6E))
        ink.r(6, 15, 2, 2, rgbHex(0x2EBE5C))
    }
    let flap = Int(sin(m.time * 4) * 2)
    ink.r(18, 4 + flap, 5, 3, rgbHex(0xFF7A3C))
    ink.r(22, 5 + flap, 2, 2, rgbHex(0xF0C43A))
    ink.r(17, 3 + flap, 3, 2, rgbHex(0x1A1C24))
}

private func filou(_ ink: inout Ink, _ m: FaceMood) {
    let white = rgbHex(0xF4F1EA)
    let tan = rgbHex(0xC4843C)
    let black = rgbHex(0x1A1A1E)
    ink.r(2, 4, 6, 8, black)
    ink.r(16, 4, 6, 8, black)
    ink.r(3, 2, 4, 4, tan)
    ink.r(17, 2, 4, 4, tan)
    ink.r(5, 8, 14, 14, white)
    ink.r(8, 10, 8, 6, tan)
    ink.r(10, 14, 4, 3, black)
    let ear = m.expr == .howl ? -1 : 0
    ink.r(2, 4 + ear, 6, 2, white)
    ink.r(16, 4 + ear, 6, 2, white)
    eyes(&ink, 7, 13, 11, m, white)
    mouth(&ink, 8, 17, m, black)
    if m.expr == .howl || m.expr == .cheer || m.mouth > 0.6 {
        ink.r(10, 18, 4, 3, rgbHex(0xE07A8C))
    }
    if m.expr == .idle {
        ink.r(10, 18, 4, 1 + Int(abs(sin(m.time * 7)) * 2), black)
    }
    for i in 0..<4 {
        ink.r(6 + i * 3, 7, 1, 3, white)
    }
    ink.r(15, 17, 6, 2, rgbHex(0xE8D8B0))
    ink.r(14, 16, 2, 4, rgbHex(0xE8D8B0))
    ink.r(20, 16, 2, 4, rgbHex(0xF0E2C0))
    ink.r(14, 16, 1, 1, rgbHex(0xD0C090))
    ink.r(21, 19, 1, 1, rgbHex(0xD0C090))
}

private func owen(_ ink: inout Ink, _ m: FaceMood) {
    let skin = rgbHex(0xE8C0A4)
    let hair = rgbHex(0xB7B7C0)
    ink.r(5, 1, 14, 4, hair)
    ink.r(4, 4, 3, 4, hair)
    ink.r(17, 4, 3, 4, hair)
    ink.r(6, 5, 12, 15, skin)
    ink.r(6, 9, 12, 1, hair)
    let glass = rgbHex(0x9FD4E0)
    ink.r(6, 10, 5, 4, glass)
    ink.r(13, 10, 5, 4, glass)
    ink.r(11, 11, 2, 1, rgbHex(0x5A6A72))
    eyes(&ink, 7, 14, 11, m, skin)
    let brow = m.brow > 0.3 ? 8 : (m.brow < 0 ? 10 : 9)
    ink.r(7, brow, 4, 1, hair)
    ink.r(14, brow, 4, 1, hair)
    mouth(&ink, 9, 17, m, rgbHex(0x8C4A52))
    if m.expr == .proud {
        ink.r(8, 18, 8, 1, rgbHex(0x6E3038))
    }
}

private func helene(_ ink: inout Ink, _ m: FaceMood) {
    let skin = rgbHex(0xF3C8AE)
    let hair = rgbHex(0x3A2A33)
    let dress = rgbHex(0x8C1E3A)
    ink.r(7, 0, 10, 5, hair)
    ink.r(4, 4, 16, 4, hair)
    ink.r(6, 7, 12, 12, skin)
    ink.r(5, 18, 14, 6, dress)
    ink.r(18, 12, 2, 2, rgbHex(0xF4E7C8))
    ink.r(7, 8 + (m.brow < 0 ? 1 : 0), 4, 1, hair)
    ink.r(13, 8 + (m.brow < 0 ? 1 : 0), 4, 1, hair)
    eyes(&ink, 7, 13, 10, m, skin)
    mouth(&ink, 9, 16, m, rgbHex(0xC43B55))
    if m.expr == .cheer || m.expr == .proud {
        ink.r(6, 15, 2, 1, rgbHex(0xE8A0A8))
        ink.r(16, 15, 2, 1, rgbHex(0xE8A0A8))
    }
    if m.expr == .wince {
        ink.r(8, 4, 8, 2, hair)
    }
}
