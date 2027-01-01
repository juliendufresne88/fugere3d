import CBlocFugeur
import Foundation
import simd

struct UIRect {
    var x: Float
    var y: Float
    var w: Float
    var h: Float

    func contains(_ p: SIMD2<Float>) -> Bool {
        p.x >= x && p.y >= y && p.x < x + w && p.y < y + h
    }

    var empty: Bool { w < 4 || h < 4 }
}

struct HitButton {
    var id: String
    var rect: UIRect
}

enum Sheet {
    case none
    case options
}

enum Mark {
    case fill(UIRect, SIMD3<Float>, Float)
    case bricks(UIRect, Float, SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)
    case text(Float, Float, Float, String, SIMD3<Float>, Float, Bool)
    case mini(UIRect, Int32, SIMD3<Float>)
    case portrait(UIRect, Int, FaceMood)
    case slider(UIRect, Float, SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)
    case titleArt(UIRect, Float) // grand titre graphique du cœur (bf_title_art), temps en s
    case fall(Float, Float)        // figurines / blocs qui tombent depuis spawnY (bf_menu_fall)
    case decor(Float)              // blocs 3D du fond (bf_menu_decor), après la chute, avant la carte
    case heads(UIRect, Float, Int32, Int32, Int32) // grille, temps, hover, focus, choisi
    case speaker(UIRect, FaceMood) // grosse tête de l'orateur à gauche du jeu (bf_speaker_head)
    case glow(UIRect, Bool)        // brillance jaune d'un bouton touché : halo (false) ou contour (true)
    /* Fond d'un bouton / d'une carte à cadre de briques : calé dans le contour intérieur et étiré
       avec les briques repoussées par le curseur, sans jamais dépasser le contour (point 10). */
    case brickFill(UIRect, Float, SIMD3<Float>, Float)
    /* Cadre de briques figé (pas de ressort, pas de tremblement). Menu STYLE : les rangées
       sont trop basses pour la bulle du menu principal, qui les faisait clignoter. */
    case stillBricks(UIRect, Float, SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)
}

struct Snap {
    var phase: Int32 = Int32(BF_PHASE_TITLE)
    var mode: Int32 = 0
    var score: Int32 = 0
    var best: Int32 = 0
    var level: Int32 = 0
    var lines: Int32 = 0
    var startLevel: Int32 = 0
    var speechRate: Float = 0.48
    var speechLife: Float = 0
    var speechFace: Int32 = 0
    var next0: Int32 = 0
    var time: Float = 0
    var flash: Float = 0
    var hue: Float = 0
    var bannerMorph: Float = 0
    var bannerChain: Float = 0
    var bannerPower: Int32 = 0
    var bannerPowerT: Float = 0
    var introWho: Int32 = 0
    var introZoom: Float = 0
    var introSpin: Float = 0
    var pose: Int32 = 0
    var poseT: Float = 0
    var speechWho: Int32 = 0
    var speechText = ""
    var speechName = ""
    var speechRole = ""
    var title = ""
    var tagline = ""
    var modeName = ""
    var modeBlurb = ""
    var ctrl1 = ""
    var ctrl2 = ""
    var skipHint = ""
    var pauseTitle = ""
    var overTitle = ""
    var overSous = ""
    var tempete: Bool = false
    var musicStyle: Int32 = 0
    var musicPlaying: Int32 = 0
    var musicIndex: Int32 = -1
    var volume: Int32 = 8
    var musicOn: Bool = true
    var voiceOn: Bool = true
    var voiceBusy: Bool = false
    var optionsOpen: Bool = false
    var styleDdOpen: Bool = false
    var styleDdSel: Int32 = 0
    var styleDdScroll: Int32 = 0
    var selectedCharacter: Int32 = Int32(BF_CHAR_HUGO)
}

struct InterfaceModel {
    var marks: [Mark] = []
    var buttons: [HitButton] = []
    var nextHole = UIRect(x: 0, y: 0, w: 0, h: 0)
    var playHole = UIRect(x: 0, y: 0, w: 0, h: 0)
    var palette = CyclePalette.cycles[0]

    func button(at p: SIMD2<Float>) -> String? {
        for b in buttons.reversed() where b.rect.contains(p) {
            return b.id
        }
        return nil
    }
}

func cString(_ p: UnsafePointer<CChar>?) -> String {
    guard let p else { return "" }
    return String(cString: p)
}

func tunePretty(_ index: Int32) -> String {
    if index < 0 { return "--" }
    let folder = bf_music_tune_folder(bf_music_loop_tune(index))
    guard let folder else { return "--" }
    let s = String(cString: folder)
    if s == "korobeiniki" { return "Korobeiniki" }
    if s == "fee-dragee" { return "Fée Dragée" }
    return s.isEmpty ? "--" : s
}

func readSnap(_ game: UnsafeMutablePointer<BfGame>) -> Snap {
    var v = BfView()
    bf_view(game, &v)
    var s = Snap()
    s.phase = v.phase
    s.mode = v.mode
    s.score = v.score
    s.best = v.best
    s.level = v.level
    s.lines = v.lines
    s.startLevel = v.start_level
    s.speechRate = v.speech_rate
    s.speechLife = v.speech_life
    s.speechFace = v.speech_face
    s.next0 = v.next0
    s.time = v.time_sec
    s.flash = v.flash
    s.hue = v.hue
    s.bannerMorph = v.banner_morph
    s.bannerChain = v.banner_chain
    s.bannerPower = v.banner_power
    s.bannerPowerT = v.banner_power_t
    s.introWho = v.intro_character
    s.introZoom = v.intro_zoom
    s.introSpin = v.intro_spin
    s.pose = v.pose
    s.poseT = v.pose_t
    s.speechWho = v.speech_who
    s.speechText = cString(v.speech_text)
    s.speechName = cString(bf_character_name(v.speech_who))
    s.speechRole = cString(bf_character_role(v.speech_who))
    s.title = cString(bf_ui(Int32(BF_UI_TITLE)))
    s.tagline = cString(bf_ui(Int32(BF_UI_TAGLINE)))
    s.modeName = cString(bf_mode_name(v.mode))
    s.modeBlurb = cString(bf_mode_blurb(v.mode))
    s.ctrl1 = cString(bf_ui(Int32(BF_UI_CTRL1)))
    s.ctrl2 = cString(bf_ui(Int32(BF_UI_CTRL2)))
    s.skipHint = cString(bf_ui(Int32(BF_UI_SKIP_HINT)))
    s.pauseTitle = cString(bf_ui(Int32(BF_UI_PAUSE)))
    s.overTitle = cString(bf_ui(Int32(BF_UI_OVER)))
    s.tempete = v.mode == BF_MODE_TEMPETE && (v.phase == BF_PHASE_PLAY || v.phase == BF_PHASE_PAUSE)
    s.musicStyle = v.music_style
    s.musicPlaying = v.music_playing
    s.musicIndex = bf_music_file_index(game)
    s.volume = v.volume
    s.musicOn = v.music_on != 0
    s.voiceOn = v.voice_on != 0
    s.voiceBusy = v.voice_busy != 0
    s.optionsOpen = v.options_open != 0
    s.styleDdOpen = v.style_dd_open != 0
    s.styleDdSel = v.style_dd_sel
    s.styleDdScroll = v.style_dd_scroll
    s.selectedCharacter = v.selected_character
    return s
}

private struct Pen {
    var marks: [Mark] = []
    var buttons: [HitButton] = []
    var hover: String?
    var pressed: String?
    var focus: String?
    var px: Float

    func fs(_ points: Float) -> Float { points * px / Float(PixelFont.rows) }

    mutating func fill(_ r: UIRect, _ c: SIMD3<Float>, _ a: Float = 1) {
        marks.append(.fill(r, c, a))
    }

    mutating func frame(_ r: UIRect, _ thick: Float, _ pal: CyclePalette) {
        marks.append(.bricks(r, thick, pal.brick, pal.brickLight, pal.mortar))
    }

    /// Plaque opaque + cadre de briques immobile. Le fond ne suit pas le ressort :
    /// aucune case ne disparaît, et la scène 3D ne transparaît pas.
    mutating func stillPlate(_ r: UIRect, _ thick: Float, _ bg: SIMD3<Float>, _ pal: CyclePalette) {
        fill(r, bg, 1)
        marks.append(.stillBricks(r, thick, pal.brick, pal.brickLight, pal.mortar))
    }

    mutating func label(_ x: Float, _ y: Float, _ points: Float, _ text: String, _ c: SIMD3<Float>, _ maxW: Float = 0, _ center: Bool = false) {
        marks.append(.text(x, y, fs(points), text, c, maxW, center))
    }

    mutating func button(_ id: String, _ r: UIRect, _ text: String, _ pal: CyclePalette, selected: Bool = false, points: Float = 19, stable: Bool = false, disabled: Bool = false) {
        let hot = !disabled && hover == id
        let down = !disabled && pressed == id
        let focused = !disabled && focus == id
        var bg = selected ? pal.accent * 0.45 + pal.well * 0.55 : pal.panel
        /* JOUER, et VOIX (entendu « Voir » à l'appel) quand elle est allumée :
           même vert éclatant que le texte « NIVEAU DE DÉPART ». */
        if !disabled && (id == "play" || id == "voir" || id.hasPrefix("voir") || (id == "voice" && selected)) {
            bg = pal.accent
        }
        if disabled { bg = pal.panel * 0.55 + pal.well * 0.45 }
        if hot { bg = bg * 0.7 + pal.frame * 0.3 }
        if down { bg = bg * 0.82 }
        // Touché = survol, appui, choisi, ou focus Tab.
        let lit = hot || down || focused || (selected && id.hasPrefix("lvl-"))
        /* Le halo pulse en transparence : sur le bouton STYLE il laissait voir
           la scène qui bouge derrière. Le survol reste lisible par la teinte. */
        if lit && !stable { marks.append(.glow(r, false)) }
        let thick = max(7 as Float, px * 5.5)
        if stable {
            stillPlate(r, thick, bg, pal)
        } else {
            marks.append(.brickFill(r, thick, bg, 0.96))
            frame(r, thick, pal)
        }
        if lit && !stable { marks.append(.glow(r, true)) } // contour sous le texte : le libellé reste par-dessus
        if focused {
            /* Focus Tab : liseré jaune, assez épais pour rester net en Retina.
               Le halo de survol ne suffit pas : le liseré reste le marqueur clavier. */
            let k = max(4 as Float, px * 2)
            let ring = SIMD3<Float>(1.0, 0.86, 0.18)
            fill(UIRect(x: r.x - k, y: r.y - k, w: r.w + k * 2, h: k), ring, 1)
            fill(UIRect(x: r.x - k, y: r.y + r.h, w: r.w + k * 2, h: k), ring, 1)
            fill(UIRect(x: r.x - k, y: r.y, w: k, h: r.h), ring, 1)
            fill(UIRect(x: r.x + r.w, y: r.y, w: k, h: r.h), ring, 1)
        }
        // Marge > épaisseur du cadre : aucun glyphe ne touche les briques.
        // Chiffres 0–9 : un peu plus d'air intérieur, le glyphe ne colle pas au cadre.
        let shortDigit = text.count <= 2 && text.allSatisfy { $0.isNumber || $0 == " " }
        let inset = thick + (shortDigit ? 6 : 4) * px
        let innerW = max(0, r.w - inset * 2)
        let innerH = max(0, r.h - inset * 2)
        var pts = points
        // PixelFont.draw : glyphe à y+3*scale, haut 7*scale → bloc visuel ~10 rangs.
        let visualRows: Float = 10
        if innerH > 1 {
            let h1 = visualRows * fs(pts)
            if h1 > innerH { pts = pts * innerH / h1 }
        }
        if shortDigit { pts *= 0.84 }
        /* PixelFont.draw place le haut des majuscules à y + 3 rangs et leur bas à y + 10 rangs :
           le centre visuel du texte est à y + 6,5 rangs. On aligne ce centre sur le milieu de la case
           (marge haut = marge bas), au lieu de centrer le bloc de 10 rangs (texte trop bas). */
        let sPx = fs(pts)
        let ty = r.y + r.h * 0.5 - 6.5 * sPx
        /* Sélection hors JOUER et hors plaque stable : texte clair (contraste ≥ 4,5:1).
           JOUER garde le puits sombre sur l'accent. Un bouton disabled est grisé
           et n'entre pas dans `buttons` (ni clic, ni Tab). */
        let onAccent = id == "play" || id == "voir" || id.hasPrefix("voir") || (id == "voice" && selected)
        let ink: SIMD3<Float>
        if disabled {
            ink = pal.text * 0.38 + pal.panel * 0.62
        } else if selected && !onAccent && !stable {
            /* Fond mélangé, pas l'accent plein : le puits sombre y passe sous 4,5:1. */
            ink = pal.text
        } else {
            ink = selected ? pal.well : pal.text
        }
        label(r.x + inset, ty, pts, text, ink, innerW, true)
        if !disabled {
            buttons.append(HitButton(id: id, rect: r))
        }
    }
}

func buildInterface(
    snap: Snap,
    stats: [Int],
    mood: FaceMood,
    settings: PlaySettings,
    sheet: Sheet,
    width: Float,
    height: Float,
    pointScale: Float,
    hover: String?,
    pressed: String?,
    focus: String? = nil
) -> InterfaceModel {
    let pal = CyclePalette.forLevel(snap.phase == BF_PHASE_TITLE || snap.phase == BF_PHASE_INTRO ? 0 : Int(snap.level))
    let W = width
    let H = height
    /* Même unité que bf_title_chrome : les glyphes suivent la fenêtre, pas seulement le Retina. */
    let layoutU = max(bf_ui_unit(W, H), 0.60)
    _ = pointScale
    var pen = Pen(hover: hover, pressed: pressed, focus: focus, px: layoutU)
    let u = layoutU
    let margin = 12 * u
    let playing = snap.phase == BF_PHASE_PLAY || snap.phase == BF_PHASE_PAUSE || snap.phase == BF_PHASE_OVER

    var hole = UIRect(x: 0, y: 0, w: 0, h: 0)
    var playHole = UIRect(x: 0, y: 0, w: 0, h: 0)
    if playing {
        let holes = playChrome(&pen, snap: snap, stats: stats, mood: mood, pal: pal, W: W, H: H, u: u, margin: margin)
        playHole = holes.play
        hole = holes.next
    } else if snap.phase == BF_PHASE_INTRO {
        introChrome(&pen, snap: snap, mood: mood, pal: pal, W: W, H: H, u: u, margin: margin)
    } else {
        titleChrome(&pen, snap: snap, settings: settings, pal: pal, W: W, H: H, u: u, margin: margin)
    }

    if snap.phase == BF_PHASE_PAUSE && sheet == .none {
        veil(&pen, W, H, pal)
        var zc = BfPauseChrome()
        bf_pause_chrome(W, H, &zc)
        let thick: Float = 8 * u
        let pad = framePad(thick, u)
        let card = uiRect(zc.card)
        pen.marks.append(.brickFill(card, thick, pal.panel, 0.96))
        pen.frame(card, thick, pal)
        // Titre plus petit et carte plus large : le texte tient dans le cadre, avec retour à la ligne si besoin.
        pen.label(card.x + pad, card.y + pad, 16, snap.pauseTitle, pal.frame, card.w - pad * 2, true)
        pen.button("resume", uiRect(zc.resume), "REPRENDRE", pal)
        pen.button("menu", uiRect(zc.menu), "MENU", pal)
        pen.button("music", uiRect(zc.music), snap.musicOn ? "MUSIQUE : OUI" : "MUSIQUE : NON", pal, selected: snap.musicOn)
        pen.button("voice", uiRect(zc.voice), snap.voiceOn ? "VOIX : OUI" : "VOIX : NON", pal, selected: snap.voiceOn)
        pen.button("style-menu", uiRect(zc.style), "STYLE :", pal)
        pen.button("options", uiRect(zc.options), "OPTIONS", pal)
        pen.button("quit", uiRect(zc.quit), "QUITTER", pal)
    }

    if snap.phase == BF_PHASE_OVER && sheet == .none {
        veil(&pen, W, H, pal)
        var oc = BfOverChrome()
        bf_over_chrome(W, H, &oc)
        let thick: Float = 8 * u
        let pad = framePad(thick, u)
        let card = uiRect(oc.card)
        pen.marks.append(.brickFill(card, thick, pal.panel, 0.96))
        pen.frame(card, thick, pal)
        pen.label(card.x + pad, card.y + pad, 26, snap.overTitle, pal.accent, card.w - pad * 2, true)
        if !snap.overSous.isEmpty {
            pen.label(card.x + pad, card.y + pad + 26 * u, 16, snap.overSous, pal.frame, card.w - pad * 2, true)
        }
        pen.label(card.x + pad, card.y + pad + 48 * u, 18, "SCORE  \(snap.score)", pal.text, card.w - pad * 2, true)
        pen.label(card.x + pad, card.y + pad + 78 * u, 16, "RECORD  \(snap.best)", pal.frame, card.w - pad * 2, true)
        /* Passage Hélène, entre RECORD et REJOUER — rien d'autre ne change sur cette carte. */
        let narr = cString(bf_over_narration())
        let hline = cString(bf_over_helene_line())
        let hname = cString(bf_character_name(Int32(BF_CHAR_HELENE)))
        let nr = uiRect(oc.narration)
        if nr.w > 8, nr.h > 8, !narr.isEmpty {
            var npts: Float = 12
            while npts > 8 {
                let sz = PixelFont.measure(narr, scale: pen.fs(npts), maxWidth: nr.w)
                if sz.y <= nr.h { break }
                npts -= 0.5
            }
            pen.label(nr.x, nr.y, npts, narr, pal.frame, nr.w, false)
        }
        let fr = uiRect(oc.face)
        if fr.w > 8, fr.h > 8 {
            var show = mood
            show.who = Int(BF_CHAR_HELENE)
            show.visible = true
            pen.marks.append(.portrait(fr, Int(BF_CHAR_HELENE), show))
        }
        let br = uiRect(oc.badge)
        if br.w > 8, br.h > 8, !hname.isEmpty {
            pen.fill(br, SIMD3<Float>(0.78, 0.07, 0.07), 0.72)
            var bpts: Float = 13
            let bpad = 6 * u
            while bpts > 8 {
                let sz = PixelFont.measure(hname, scale: pen.fs(bpts), maxWidth: max(0, br.w - bpad * 2))
                if sz.y <= br.h - 4 * u, sz.x <= br.w - bpad * 2 { break }
                bpts -= 0.5
            }
            pen.label(br.x + bpad, br.y + 4 * u, bpts, hname, SIMD3<Float>(1, 1, 1), max(0, br.w - bpad * 2), false)
        }
        let lr = uiRect(oc.line)
        if lr.w > 8, lr.h > 8, !hline.isEmpty {
            var lpts: Float = 14
            while lpts > 8 {
                let sz = PixelFont.measure(hline, scale: pen.fs(lpts), maxWidth: lr.w)
                if sz.y <= lr.h { break }
                lpts -= 0.5
            }
            pen.label(lr.x, lr.y, lpts, hline, pal.text, lr.w, false)
        }
        /* Même corps pour MENU et REJOUER : on cale sur le mot le plus long. */
        let overPts: Float = 16
        pen.button("replay", uiRect(oc.replay), "REJOUER", pal, selected: false, points: overPts)
        pen.button("menu", uiRect(oc.menu), "MENU", pal, selected: false, points: overPts)
        pen.button("quit", uiRect(oc.quit), "QUITTER", pal)
    }

    if sheet == .options || snap.optionsOpen {
        pen.buttons.removeAll()
        hole = UIRect(x: 0, y: 0, w: 0, h: 0)
        playHole = UIRect(x: 0, y: 0, w: 0, h: 0)
        optionsCard(&pen, settings: settings, pal: pal, W: W, H: H)
    }
    if snap.styleDdOpen {
        let before = pen.buttons.count
        drawStyleDropdown(&pen, snap: snap, pal: pal, W: W, H: H, hover: hover)
        let added = Array(pen.buttons.dropFirst(before))
        let anchors = pen.buttons.prefix(before).filter { $0.id == "style-menu" }
        pen.buttons = Array(anchors) + added
    }

    return InterfaceModel(marks: pen.marks, buttons: pen.buttons, nextHole: hole, playHole: playHole, palette: pal)
}

/// Mentions légales, petites, en bas à droite, avec marge (pas de contact avec un cadre).
private func drawCopyright(_ pen: inout Pen, W: Float, H: Float, u: Float, pal: CyclePalette) {
    let copy = "© Krackhead Productions"
    let pad = 16 * u
    var pts: Float = 10
    var scale = pen.fs(pts)
    var tw = PixelFont.measure(copy, scale: scale, maxWidth: 0).x
    let maxTw = max(8, W - pad * 2)
    while pts > 7, tw > maxTw {
        pts -= 0.5
        scale = pen.fs(pts)
        tw = PixelFont.measure(copy, scale: scale, maxWidth: 0).x
    }
    tw = min(tw, maxTw)
    let th = 10 * scale
    let x = max(pad, W - pad - tw)
    let y = max(pad, H - pad - th)
    pen.label(x, y, pts, copy, pal.frame, tw + 4 * u, false)
}

private func veil(_ pen: inout Pen, _ W: Float, _ H: Float, _ pal: CyclePalette) {
    pen.fill(UIRect(x: 0, y: 0, w: W, h: H), pal.bg, 0.45)
}

private func playChrome(_ pen: inout Pen, snap: Snap, stats: [Int], mood: FaceMood, pal: CyclePalette, W: Float, H: Float, u: Float, margin: Float) -> (play: UIRect, next: UIRect) {
    var pc = BfPlayChrome()
    bf_play_chrome(W, H, &pc)
    let u = pc.u
    let left = uiRect(pc.left)
    let right = uiRect(pc.right)
    _ = margin
    pen.marks.append(.brickFill(left, 7 * u, pal.panel, 0.9))
    pen.frame(left, 7 * u, pal)
    /* Le panneau droit est peint AUTOUR de la case PROCHAINE (pas par-dessus),
       sinon l'aperçu 3D est voilé à 90 % et paraît vide. */
    do {
        let nh0 = uiRect(pc.next)
        let pad = 10 * u
        let nh = UIRect(x: nh0.x - pad, y: nh0.y - pad, w: nh0.w + pad * 2, h: nh0.h + pad * 2)
        if nh.w > 4, nh.h > 4 {
            pen.fill(UIRect(x: right.x, y: right.y, w: right.w, h: max(0, nh.y - right.y)), pal.panel, 0.9)
            pen.fill(UIRect(x: right.x, y: nh.y + nh.h, w: right.w, h: max(0, right.y + right.h - (nh.y + nh.h))), pal.panel, 0.9)
            pen.fill(UIRect(x: right.x, y: nh.y, w: max(0, nh.x - right.x), h: nh.h), pal.panel, 0.9)
            pen.fill(UIRect(x: nh.x + nh.w, y: nh.y, w: max(0, right.x + right.w - (nh.x + nh.w)), h: nh.h), pal.panel, 0.9)
        } else {
            pen.fill(right, pal.panel, 0.9)
        }
    }
    pen.frame(right, 7 * u, pal)

    let inset = framePad(7 * u, u)
    if snap.phase == BF_PHASE_PLAY || snap.phase == BF_PHASE_PAUSE {
        pen.button("style-menu", uiRect(pc.style), "STYLE :", pal)
        pen.button("pause", uiRect(pc.pause), "PAUSE", pal)
    }

    /* STATISTIQUES sous STYLE : plus d'air, moins condensé. */
    var y = pc.style.y + pc.style.h + 12 * u
    pen.label(left.x + inset, y, 15, "STATISTIQUES", pal.accent, left.w - inset * 2, true)
    y += 28 * u
    let names = ["", "Barre", "Carré", "Té", "Crochet G", "Crochet D", "Esse", "Zède"]
    let keys = uiRect(pc.keys)
    let statsBottom = (keys.h > 4 && keys.y > y + 10 * u) ? keys.y - 10 * u : (left.y + left.h - inset)
    /* Colonne gauche : 7 rangées réparties sur toute la hauteur libre,
       icône / nombre / nom alignés en trois colonnes fixes (plus de décalage). */
    let rowH = min(80 * u, max(22 * u, (statsBottom - y) / 7))
    let iconW = min(30 * u, max(14 * u, rowH * 0.62))
    let iconH = min(iconW * 0.7, rowH - 8 * u)
    let gap = 8 * u
    let countW = PixelFont.measure("000", scale: pen.fs(14), maxWidth: 0).x
    var nameW: Float = 0
    for n in names { nameW = max(nameW, PixelFont.measure(n, scale: pen.fs(14), maxWidth: 0).x) }
    let rowW = left.w - inset * 2
    let groupW = min(rowW, iconW + gap + countW + gap * 1.5 + nameW)
    let gx = left.x + inset + max(0, (rowW - groupW) * 0.5)
    let textH = PixelFont.measure("0", scale: pen.fs(14), maxWidth: 0).y
    for i in 0..<7 {
        let piece = Int32(i + 1)
        let count = i + 1 < stats.count ? stats[i + 1] : 0
        let padded = String(format: "%03d", count)
        let midY = y + rowH * 0.5
        let icon = UIRect(x: gx, y: midY - iconH * 0.5, w: iconW, h: iconH)
        pen.marks.append(.mini(icon, piece, PieceTint.color(Int(piece))))
        let ty = midY - textH * 0.5
        pen.label(gx + iconW + gap, ty, 14, padded, pal.text, 0, false)
        pen.label(gx + iconW + gap + countW + gap * 1.5, ty, 14, names[i + 1], pal.text, max(0, left.x + left.w - inset - (gx + iconW + gap + countW + gap * 1.5)), false)
        y += rowH
    }
    let headRect = uiRect(pc.speaker)
    if headRect.h > 32, snap.phase == BF_PHASE_PLAY || snap.phase == BF_PHASE_PAUSE {
        pen.marks.append(.speaker(headRect, mood))
    }

    /* Boîte TOUCHES : « Action / touche », sans mention WASD, plus grand, aéré. */
    if keys.w > 8, keys.h > 8, snap.phase == BF_PHASE_PLAY || snap.phase == BF_PHASE_PAUSE || snap.phase == BF_PHASE_OVER {
        let kThick: Float = 5 * u
        let textPad = 8 * u
        pen.marks.append(.brickFill(keys, kThick, pal.panel, 0.96))
        pen.frame(keys, kThick, pal)
        let keyTitle = "TOUCHES"
        let keyLines = [
            "Gauche / A",
            "Droite / D",
            "Tourner / W ou X",
            "Sens inverse / Z",
            "Bas / S",
            "Chute / Espace",
            "Pause / P"
        ]
        let kw = max(0, keys.w - textPad * 2)
        let longest = ([keyTitle] + keyLines).map { $0.unicodeScalars.count }.max() ?? 1
        let availH = max(1, keys.h - textPad * 2)
        let rows = 1 + keyLines.count
        var scale = floor(min(
            kw / max(1, Float(longest * PixelFont.advance)),
            availH / max(1, Float(rows * PixelFont.lineRows))
        ))
        scale = max(1, scale)
        let cap = floor(14 * u / Float(PixelFont.rows))
        if cap >= 1 { scale = min(scale, cap) }
        while scale > 1 && Float(longest * PixelFont.advance) * scale > kw {
            scale -= 1
        }
        let pts = scale * Float(PixelFont.rows) / u
        let lineH = Float(PixelFont.lineRows) * scale
        let usedH = Float(rows) * lineH
        var ky = keys.y + textPad + max(0, (availH - usedH) * 0.5)
        func centeredX(_ s: String) -> Float {
            let tw = Float(s.unicodeScalars.count * PixelFont.advance) * scale
            return keys.x + textPad + max(0, (kw - tw) * 0.5)
        }
        pen.label(centeredX(keyTitle), ky, pts, keyTitle, pal.accent, 0, false)
        ky += lineH
        for line in keyLines {
            pen.label(keys.x + textPad, ky, pts, line, pal.text, 0, false)
            ky += lineH
        }
    }

    y = pc.pause.y + pc.pause.h + 8 * u
    func block(_ title: String, _ value: String, big: Bool) {
        pen.label(right.x + inset, y, 12, title, pal.accent, right.w - inset * 2, true)
        y += 16 * u
        pen.label(right.x + inset, y, big ? 26 : 18, value, pal.text, right.w - inset * 2, true)
        y += (big ? 36 : 28) * u
    }
    block("LIGNES", "\(snap.lines)", big: true)
    block("SCORE", "\(snap.score)", big: false)
    block("TOP", "\(snap.best)", big: false)
    pen.label(right.x + inset, y, 12, "PROCHAINE", pal.accent, right.w - inset * 2, true)
    y += 16 * u + 10 * u
    let nextHole = uiRect(pc.next)
    let holePad = 10 * u
    let hole = UIRect(x: nextHole.x - holePad, y: nextHole.y - holePad, w: nextHole.w + holePad * 2, h: nextHole.h + holePad * 2)
    pen.frame(hole, 5 * u, pal)
    y = max(y + 12 * u, hole.y + hole.h + 12 * u)
    block("NIVEAU", "\(snap.level)", big: true)

    if mood.visible {
        let bar = uiRect(pc.speech)
        if bar.w > 80 * u {
            let barThick: Float = 6 * u
            let barPad = framePad(barThick, u)
            pen.marks.append(.brickFill(bar, barThick, pal.panel, 0.94))
            pen.frame(bar, barThick, pal)
            let tx = bar.x + barPad
            let textW = max(0, bar.w - barPad * 2)
            let name = cString(bf_character_name(Int32(mood.who)))
            let role = cString(bf_character_role(Int32(mood.who)))
            pen.label(tx, bar.y + barPad, 16, name, pal.accent, textW, false)
            pen.label(tx, bar.y + barPad + 20 * u, 12, role, pal.frame, textW, false)
            let said = snap.speechWho == mood.who ? snap.speechText : ""
            if !said.isEmpty {
                pen.label(tx, bar.y + barPad + 38 * u, 14, said, pal.text, textW, false)
            }
        }
    }
    let fieldR = uiRect(pc.field)
    return (fieldR, nextHole)
}

private func introChrome(_ pen: inout Pen, snap: Snap, mood: FaceMood, pal: CyclePalette, W: Float, H: Float, u: Float, margin: Float) {
    var ic = BfIntroChrome()
    bf_intro_chrome(W, H, &ic)
    /* STYLE + PAUSE en haut à gauche de l'intro, textes centrés dans leurs boîtes. */
    pen.button("style-menu", uiRect(ic.style), "STYLE :", pal)
    pen.button("pause", uiRect(ic.pause), "PAUSE", pal)
    let skip = uiRect(ic.skip)
    pen.button("skip", skip, "PASSER", pal)
    if ic.quit.w > 8 {
        pen.button("quit", uiRect(ic.quit), "QUITTER", pal)
    }
    // Indice clavier sous la rangée de boutons, plus de chevauchement avec MUSIQUE / VOIX.
    pen.label(margin, margin + ic.skip.h + 10 * u, 13, snap.skipHint, pal.frame, min(W * 0.62, W - margin * 2), false)
    let barH = min(160 * u, H * 0.28)
    let bar = UIRect(x: margin, y: H - margin - barH, w: W - margin * 2, h: barH)
    let barThick: Float = 7 * u
    let pad = framePad(barThick, u)
    pen.marks.append(.brickFill(bar, barThick, pal.panel, 0.94))
    pen.frame(bar, barThick, pal)
    let who = mood.who != 0 ? mood.who : Int(snap.introWho)
    if who != 0 {
        var name = cString(bf_character_name(Int32(who)))
        var namePts: Float = 28
        var titleBand = ""
        if let bio = bf_char_bio(Int32(who)) {
            titleBand = cString(bio.pointee.title)
        }
        let nameMaxW = min(420 * u, max(180 * u, bar.w * 0.55))
        let nameMaxH = min(56 * u, bar.h * 0.42)
        namePts = fitNamePoints(name, start: namePts, minPts: 10, maxWidth: nameMaxW, maxHeight: nameMaxH, pen: pen)
        let nameSz = PixelFont.measure(name, scale: pen.fs(namePts), maxWidth: nameMaxW)
        let nameTw = nameSz.x
        let nameTh = nameSz.y
        let npx = 10 * u
        let npy = 8 * u
        let bandH: Float = titleBand.isEmpty ? 0 : (10 * pen.fs(13) + 10 * u)
        let nameBox = UIRect(x: bar.x + pad, y: bar.y + pad, w: max(nameTw + npx * 2, titleBand.isEmpty ? 0 : 200 * u), h: nameTh + npy * 2 + bandH)
        if nameBox.y + nameBox.h > bar.y + bar.h - pad {
            /* Reste dans la barre. */
        }
        /* Fond rouge translucide, à gauche de l'avatar, pas sur les yeux. */
        pen.fill(nameBox, SIMD3<Float>(0.78, 0.07, 0.07), 0.58)
        pen.label(nameBox.x + npx, nameBox.y + npy, namePts, name, SIMD3<Float>(1, 1, 1), max(0, nameBox.w - npx * 2), false)
        if !titleBand.isEmpty {
            let tb = UIRect(x: nameBox.x + 4 * u, y: nameBox.y + npy + nameTh + 2 * u, w: max(0, nameBox.w - 8 * u), h: 10 * pen.fs(13) + 6 * u)
            pen.fill(tb, SIMD3<Float>(0.78, 0.07, 0.07), 0.92)
            pen.label(tb.x + 6 * u, tb.y + 3 * u, 13, titleBand, SIMD3<Float>(1, 0.95, 0.92), max(0, tb.w - 12 * u), true)
        }
        let faceSide = min(bar.h - pad * 2, max(48 * u, bar.x + bar.w - pad - (nameBox.x + nameBox.w + 12 * u) - 160 * u))
        let face = UIRect(x: nameBox.x + nameBox.w + 12 * u, y: bar.y + pad, w: faceSide, h: bar.h - pad * 2)
        var show = mood
        show.who = who
        show.visible = true
        pen.marks.append(.portrait(face, who, show))
        let tx = face.x + face.w + 12 * u
        let textW = max(0, bar.x + bar.w - pad - tx)
        if let bio = bf_char_bio(Int32(who)), bio.pointee.line_n > 0 {
            let n = max(0, min(Int(bio.pointee.line_n), 4))
            var ly = bar.y + pad
            for i in 0..<n {
                let line = withUnsafePointer(to: bio.pointee.lines) { ptr in
                    ptr.withMemoryRebound(to: Optional<UnsafePointer<CChar>>.self, capacity: 4) { buf in
                        cString(buf[i])
                    }
                }
                if !line.isEmpty {
                    let lp = fitNamePoints(line, start: 12, minPts: 8, maxWidth: textW, maxHeight: 36 * u, pen: pen)
                    let sz = PixelFont.measure(line, scale: pen.fs(lp), maxWidth: textW)
                    pen.label(tx, ly, lp, line, pal.frame, textW, false)
                    ly += sz.y + 4 * u
                }
            }
            pen.label(tx, ly + 4 * u, 16, snap.speechText, pal.text, textW, false)
        } else {
            pen.label(tx, bar.y + pad, 16, cString(bf_character_role(Int32(who))), pal.frame, textW, false)
            pen.label(tx, bar.y + pad + 28 * u, 16, snap.speechText, pal.text, textW, false)
        }
    }
    // Au-dessus de la boîte personnage, bas-droite, sans toucher le cadre.
    let copy = "© Krackhead Productions"
    let cpad = 12 * u
    var copyPts: Float = 10
    var copyW = PixelFont.measure(copy, scale: pen.fs(copyPts), maxWidth: 0).x
    let maxCopyW = max(8, W - cpad * 2)
    while copyPts > 7, copyW > maxCopyW {
        copyPts -= 0.5
        copyW = PixelFont.measure(copy, scale: pen.fs(copyPts), maxWidth: 0).x
    }
    copyW = min(copyW, maxCopyW)
    let copyH = 10 * pen.fs(copyPts)
    pen.label(max(cpad, W - cpad - copyW), max(cpad, bar.y - cpad - copyH), copyPts, copy, pal.frame, copyW + 4 * u, false)
}


/// Fiche bio : grand nom blanc, bandeau rouge, 2–3 lignes. Texte cadré, pas de photo.

private func bioHasCard(_ bio: BfCharBio) -> Bool {
    if bio.line_n > 0 { return true }
    if !cString(bio.title).isEmpty { return true }
    return cString(bio.name_big).contains(",")
}

/// Réduit le corps, puis laisse PixelFont enrouler le même nom (une seule chaîne).
private func fitNamePoints(_ text: String, start: Float, minPts: Float, maxWidth: Float, maxHeight: Float, pen: Pen) -> Float {
    var pts = start
    while pts > minPts {
        let sz = PixelFont.measure(text, scale: pen.fs(pts), maxWidth: maxWidth)
        if sz.x <= maxWidth + 0.5 && (maxHeight <= 0 || sz.y <= maxHeight) { break }
        pts -= 1
    }
    return pts
}

private func drawCharBio(_ pen: inout Pen, who: Int32, pal: CyclePalette, box: UIRect, u: Float) {
    guard who != 0, let raw = bf_char_bio(who) else { return }
    let bio = raw.pointee
    if !bioHasCard(bio) { return }
    let thick: Float = 7 * u
    let pad = framePad(thick, u)
    pen.marks.append(.brickFill(box, thick, pal.panel, 0.94))
    pen.frame(box, thick, pal)
    let name = cString(bio.name_big)
    let title = cString(bio.title)
    let full = cString(bio.full_name)
    var y = box.y + pad
    let inner = max(0, box.w - pad * 2)
    /* Grand nom blanc (une seule chaîne ; on réduit ou on enroule si trop long). */
    let roomName = max(22 * u, min(44 * u, box.h * 0.18))
    let namePts = fitNamePoints(name, start: min(36, max(18, box.h * 0.16)), minPts: 9, maxWidth: inner, maxHeight: roomName, pen: pen)
    let nameSz = PixelFont.measure(name, scale: pen.fs(namePts), maxWidth: inner)
    pen.label(box.x + pad, y, namePts, name, SIMD3<Float>(1, 1, 1), inner, true)
    y += nameSz.y + 4 * u
    /* Sous-titre « Hugo Poudy » sous le grand POUDY ; pas de doublon si le grand nom est déjà le nom complet. */
    if !full.isEmpty, full.caseInsensitiveCompare(name) != .orderedSame {
        pen.label(box.x + pad, y, 11, full, pal.frame, inner, true)
        y += 10 * pen.fs(11) + 4 * u
    }
    /* Bandeau rouge seulement s'il y a un titre. */
    if !title.isEmpty {
        let tPts: Float = 12
        let titlePts = fitNamePoints(title, start: tPts, minPts: 8, maxWidth: max(0, inner - 16 * u), maxHeight: 22 * u, pen: pen)
        let tH = PixelFont.measure(title, scale: pen.fs(titlePts), maxWidth: max(0, inner - 16 * u)).y + 10 * u
        let band = UIRect(x: box.x + pad, y: y, w: inner, h: tH)
        pen.fill(band, SIMD3<Float>(0.78, 0.07, 0.07), 0.88)
        pen.label(band.x + 8 * u, band.y + 5 * u, titlePts, title, SIMD3<Float>(1, 0.95, 0.92), max(0, band.w - 16 * u), true)
        y = band.y + band.h + 8 * u
    }
    let n = max(0, min(Int(bio.line_n), 4))
    for i in 0..<n {
        let line = withUnsafePointer(to: bio.lines) { ptr in
            ptr.withMemoryRebound(to: Optional<UnsafePointer<CChar>>.self, capacity: 4) { buf in
                cString(buf[i])
            }
        }
        if line.isEmpty { continue }
        let remain = box.y + box.h - pad - y
        if remain < 12 * u { break }
        let lp = fitNamePoints(line, start: 11, minPts: 7, maxWidth: inner, maxHeight: max(14 * u, remain * 0.35), pen: pen)
        let sz = PixelFont.measure(line, scale: pen.fs(lp), maxWidth: inner)
        if y + sz.y > box.y + box.h - pad { break }
        pen.label(box.x + pad, y, lp, line, pal.text, inner, false)
        y += sz.y + 6 * u
    }
}

private func uiRect(_ r: BfRect) -> UIRect {
    UIRect(x: r.x, y: r.y, w: r.w, h: r.h)
}

/// Marge intérieure d'un cadre : épaisseur + jeu, pour qu'aucun glyphe ne touche le bord.
private func framePad(_ thick: Float, _ u: Float) -> Float {
    max(thick + 12 * u, 20 * u)
}

private func titleChrome(_ pen: inout Pen, snap: Snap, settings: PlaySettings, pal: CyclePalette, W: Float, H: Float, u: Float, margin: Float) {
    _ = settings
    _ = margin
    var tc = BfTitleChrome()
    bf_title_chrome(W, H, &tc)
    let title = uiRect(tc.title)
    let card = uiRect(tc.card)
    let grid = uiRect(tc.grid)
    let playR = uiRect(tc.play)
    let optR = uiRect(tc.options)
    let styleBtn = uiRect(tc.drop)
    let hintY = tc.hint_y
    let levelLblY = tc.level_lbl_y

    // Ordre (item 13) : fond (scène 3D déjà derrière l'UI), marches/plateformes,
    // figurines et leurs traînées, blocs 3D qui tournent (devant les figurines),
    // puis la carte, les boutons et leurs cadres, les têtes, le titre.
    /* Figurines : apparaissent sous le slogan (haut de la carte), plus sous le titre — sinon elles masquent le texte. */
    pen.marks.append(.fall(snap.time, card.y))
    pen.marks.append(.decor(snap.time))
    let cardThick = 11 * u
    pen.marks.append(.brickFill(card, cardThick, pal.panel, 0.90))
    pen.frame(card, cardThick, pal)
    let cardPad = framePad(cardThick, u)
    /* « Gauche et droite : niveau de départ » : centrage vertical entre
       le cadre de briques du haut et celui du bouton STYLE (même méthode
       que le libellé STYLE plus bas, ex. « Funk », déjà bien cadré). */
    let hintPts: Float = 17
    let hintS = pen.fs(hintPts)
    /* Bande mesurée depuis le bord INTÉRIEUR du cadre (épaisseur des briques), et non plus
       depuis card.y + cardPad (23 u) : le texte remonte et se centre entre le cadre et STYLE (point 7). */
    let hintBandTop = card.y + cardThick
    let hintBandBot = styleBtn.y
    var hintDrawY = (hintBandTop + hintBandBot) * 0.5 - 6.5 * hintS
    if hintDrawY + 3 * hintS < hintBandTop { hintDrawY = hintBandTop - 3 * hintS }
    if hintDrawY + 10 * hintS > hintBandBot { hintDrawY = hintBandBot - 10 * hintS }
    _ = hintY
    pen.label(card.x + cardPad, hintDrawY, hintPts, cString(bf_ui(Int32(BF_UI_MODE_HINT))), pal.text, card.w - cardPad * 2, true)
    var st = snap.musicPlaying
    if st < 0 || st > 23 { st = snap.musicStyle }
    var styleName = cString(bf_music_style_name(st))
    if styleName.isEmpty { styleName = "—" }
    if snap.musicStyle == Int32(BF_MUSIC_STYLE_RANDOM) { styleName = "Aléatoire (\(styleName))" }
    let tuneName = tunePretty(snap.musicIndex)
    pen.button("style-menu", styleBtn, "STYLE :  \(styleName)  \(tuneName)", pal, stable: true)
    pen.label(card.x + cardPad, levelLblY, 17, "NIVEAU DE DÉPART", pal.accent, card.w - cardPad * 2, true)
    withUnsafePointer(to: &tc.level) { ptr in
        ptr.withMemoryRebound(to: BfRect.self, capacity: 10) { buf in
            for i in 0..<10 {
                pen.button("lvl-\(i)", uiRect(buf[i]), "\(i)", pal, selected: Int(snap.startLevel) == i)
            }
        }
    }
    pen.button("play", playR, "JOUER", pal, selected: true)
    pen.button("music", uiRect(tc.music), snap.musicOn ? "MUSIQUE : OUI" : "MUSIQUE : NON", pal, selected: snap.musicOn)
    pen.button("voice", uiRect(tc.voice), snap.voiceOn ? "VOIX : OUI" : "VOIX : NON", pal, selected: snap.voiceOn)
    pen.button("options", optR, "OPTIONS", pal)
    if tc.quit.w > 8, tc.quit.h > 8 {
        pen.button("quit", uiRect(tc.quit), "QUITTER", pal)
    }
    if grid.w > 8, grid.h > 8 {
        var hoverWho: Int32 = 0
        var focusWho: Int32 = 0
        if let h = pen.hover, h.hasPrefix("char-"), let i = Int(h.dropFirst(5)), (0..<6).contains(i) {
            hoverWho = bf_char_slot_who(Int32(i))
        }
        if let f = pen.focus, f.hasPrefix("char-"), let i = Int(f.dropFirst(5)), (0..<6).contains(i) {
            focusWho = bf_char_slot_who(Int32(i))
        }
        pen.marks.append(.heads(grid, snap.time, hoverWho, focusWho, snap.selectedCharacter))
        withUnsafePointer(to: &tc.char_cell) { cptr in
            cptr.withMemoryRebound(to: BfRect.self, capacity: 6) { cells in
                withUnsafePointer(to: &tc.char_name) { nptr in
                    nptr.withMemoryRebound(to: BfRect.self, capacity: 6) { names in
                        for i in 0..<6 {
                            let cell = uiRect(cells[i])
                            let nameR = uiRect(names[i])
                            if cell.w <= 4 || cell.h <= 4 { continue }
                            let who = bf_char_slot_who(Int32(i))
                            let selected = snap.selectedCharacter == who
                            let hit = UIRect(x: cell.x - 4 * u, y: min(cell.y, nameR.y) - 4 * u,
                                                w: cell.w + 8 * u,
                                                h: max(cell.y + cell.h, nameR.y + nameR.h) - min(cell.y, nameR.y) + 8 * u)
                            pen.buttons.append(HitButton(id: "char-\(i)", rect: hit))
                            if selected {
                                let inset = 3 * u
                                let r = UIRect(x: cell.x + inset, y: cell.y + inset, w: max(0, cell.w - inset * 2), h: max(0, cell.h - inset * 2))
                                pen.marks.append(.glow(r, true))
                            }
                            let nm = cString(bf_character_short_name(who))
                            if nameR.w > 8, nameR.h > 4 {
                                var pts: Float = 12
                                pts = fitNamePoints(nm, start: pts, minPts: 7, maxWidth: nameR.w, maxHeight: nameR.h, pen: pen)
                                let th = PixelFont.measure(nm, scale: pen.fs(pts), maxWidth: nameR.w).y
                                let ty = nameR.y + max(0, (nameR.h - th) * 0.5)
                                pen.label(nameR.x, ty, pts, nm, pal.accent, nameR.w, true)
                            }
                        }
                    }
                }
            }
        }
    }
    pen.marks.append(.titleArt(title, snap.time))
    /* Le slogan se cale sur la carte (plus large qu'un titre réduit), sans retour à la ligne. */
    let sloganW = min(W - 16 * u, max(title.w, card.w))
    let sloganX = (W - sloganW) * 0.5
    func sloganPts(_ s: String) -> Float {
        var p: Float = 18
        while p > 10, PixelFont.measure(s, scale: pen.fs(p), maxWidth: 0).x > sloganW - 8 * u { p -= 1 }
        return p
    }
    let l1 = "DES BLOCS TOMBENT,"
    let l2 = "LES ASSURANCES PAIENT PAS."
    let l3 = "MARCOTTE CREUSE..."
    let p1 = sloganPts(l1), p2 = sloganPts(l2), p3 = sloganPts(l3)
    let plateTop = tc.slogan0_y - 4 * u
    let plateBot = tc.slogan2_y + 12 * pen.fs(p3)
    pen.fill(UIRect(x: sloganX, y: plateTop, w: sloganW, h: max(8 * u, plateBot - plateTop)), pal.bg, 0.72)
    /* maxWidth = largeur de bande : centrage dans la carte, sans glyphe hors cadre. */
    pen.label(sloganX, tc.slogan0_y, p1, l1, pal.text, sloganW, true)
    pen.label(sloganX, tc.slogan1_y, p2, l2, pal.text, sloganW, true)
    pen.label(sloganX, tc.slogan2_y, p3, l3, pal.text, sloganW, true)
    /* Fiche bio : personnage survolé, puis le focus, puis le choix sauvé. */
    var bioWho: Int32 = 0
    if let h = pen.hover, h.hasPrefix("char-"), let i = Int(h.dropFirst(5)), (0..<6).contains(i) {
        bioWho = bf_char_slot_who(Int32(i))
    } else if let f = pen.focus, f.hasPrefix("char-"), let i = Int(f.dropFirst(5)), (0..<6).contains(i) {
        bioWho = bf_char_slot_who(Int32(i))
    } else {
        bioWho = snap.selectedCharacter
    }
    if bioWho != 0, let b = bf_char_bio(bioWho), bioHasCard(b.pointee) {
        let bioW = min(360 * u, max(220 * u, W - (card.x + card.w) - 24 * u))
        var bx = card.x + card.w + 12 * u
        if bx + bioW > W - 12 * u {
            bx = max(12 * u, card.x - 12 * u - bioW)
        }
        if bx + bioW <= W - 8 * u, bx >= 8 * u {
            let bioH = min(H - card.y + 20 * u, H - 80 * u)
            let by = max(48 * u, min(card.y, H - bioH - 28 * u))
            drawCharBio(&pen, who: bioWho, pal: pal, box: UIRect(x: bx, y: by, w: bioW, h: bioH), u: u)
        }
    }
    drawCopyright(&pen, W: W, H: H, u: u, pal: pal)
}

private func optionsCard(_ pen: inout Pen, settings: PlaySettings, pal: CyclePalette, W: Float, H: Float) {
    let u = bf_ui_unit(W, H)
    var oc = BfOptionsChrome()
    bf_options_chrome(W, H, &oc)
    pen.fill(UIRect(x: 0, y: 0, w: W, h: H), pal.bg, 0.55)
    let card = uiRect(oc.card)
    let thick: Float = 8 * u
    let pad = framePad(thick, u)
    pen.marks.append(.brickFill(card, thick, pal.panel, 0.98))
    pen.frame(card, thick, pal)
    pen.label(card.x + pad, oc.title_y, 26, "OPTIONS", pal.frame, card.w - pad * 2, true)
    pen.label(card.x + pad, oc.vol_lbl_y, 16, "VOLUME", pal.accent, card.w - pad * 2, false)
    let slider = uiRect(oc.volume)
    pen.marks.append(.slider(slider, settings.volume, pal.well, pal.accent, pal.frame))
    pen.buttons.append(HitButton(id: "volume", rect: slider))
    pen.button("voice", uiRect(oc.voice), settings.voiceOn ? "VOIX : OUI" : "VOIX : NON", pal, selected: settings.voiceOn)
    pen.button("music", uiRect(oc.music), settings.musicOn ? "MUSIQUE : OUI" : "MUSIQUE : NON", pal, selected: settings.musicOn)
    pen.label(card.x + pad, oc.style_lbl_y, 16, "STYLE :", pal.accent, card.w - pad * 2, false)
    let n = Int(oc.style_n)
    withUnsafePointer(to: &oc.style) { ptr in
        ptr.withMemoryRebound(to: BfRect.self, capacity: Int(BF_DD_COUNT)) { buf in
            for i in 0..<n {
                let name = cString(bf_music_style_name(Int32(i)))
                pen.button("style-\(i)", uiRect(buf[i]), name, pal, selected: settings.style.rawValue == i, points: 11)
            }
        }
    }
    pen.button("close", uiRect(oc.close), "FERMER", pal, selected: true)
    pen.button("quit", uiRect(oc.quit), "QUITTER", pal)
}


/* Fade hover 200 ms, comme sur Bob : seule la case survolée (ou le focus)
   tend vers 0.55, les autres vers 1.0. dt borné à 0.05 s. */
nonisolated(unsafe) private var gDdAlpha: [Float] = Array(repeating: 1, count: Int(BF_DD_COUNT))
nonisolated(unsafe) private var gDdT: Float = 0

private func drawStyleDropdown(_ pen: inout Pen, snap: Snap, pal: CyclePalette, W: Float, H: Float, hover: String?) {
    var dt = snap.time - gDdT
    if dt < 0 { dt = 0 }
    if dt > 0.05 { dt = 0.05 }
    gDdT = snap.time
    let fade = dt / 0.20
    var anchor = BfRect()
    bf_dropdown_anchor(snap.phase, W, H, &anchor)
    var dc = BfDropChrome()
    bf_dropdown_chrome(W, H, &anchor, snap.styleDdScroll, &dc)
    let box = UIRect(x: dc.box.x, y: dc.box.y, w: dc.box.w, h: dc.box.h)
    let boxThick: Float = 6 * pen.px
    /* Plaque opaque et immobile. L'ancien brickFill (alpha 0,96, ressort 70 px)
       découpait chaque rangée en cases qui s'inversaient sous le curseur :
       le fond 3D et les boutons d'en dessous clignotaient à travers. */
    let plate = pal.accent * 0.88 + pal.panel * 0.12
    pen.stillPlate(box, boxThick, plate, pal)
    let atTop = snap.styleDdScroll <= 0
    let atBottom = snap.styleDdScroll >= Int32(BF_DD_COUNT - BF_DD_VISIBLE)
    pen.button("drop-up", UIRect(x: dc.up.x, y: dc.up.y, w: dc.up.w, h: dc.up.h), "^", pal, stable: true, disabled: atTop)
    pen.button("drop-down", UIRect(x: dc.down.x, y: dc.down.y, w: dc.down.w, h: dc.down.h), "v", pal, stable: true, disabled: atBottom)
    let vis = Int(dc.visible)
    let first = Int(dc.first)
    withUnsafePointer(to: &dc.items) { ptr in
        ptr.withMemoryRebound(to: BfRect.self, capacity: Int(BF_DD_VISIBLE)) { buf in
            for i in 0..<vis {
                let st = first + i
                let rect = buf[i]
                let name = cString(bf_music_style_name(Int32(st)))
                let id = "style-\(st)"
                let hot = hover == id || snap.styleDdSel == Int32(st)
                let target: Float = hot ? 0.55 : 1
                if gDdAlpha[st] <= 0 { gDdAlpha[st] = 1 }
                if gDdAlpha[st] < target {
                    gDdAlpha[st] = min(target, gDdAlpha[st] + fade)
                } else if gDdAlpha[st] > target {
                    gDdAlpha[st] = max(target, gDdAlpha[st] - fade)
                }
                let a = gDdAlpha[st]
                /* 1 = rangée au repos, 0,55 = survol. Avant, cet alpha multipliait
                   le fond : la scène défilait à travers la ligne. Ici il ne fait
                   qu'assombrir une plaque opaque. */
                let hotness = min(1, max(0, (1 - a) / 0.45))
                let fillC = pal.accent * (1 - 0.40 * hotness) + pal.well * (0.40 * hotness)
                let r = UIRect(x: rect.x, y: rect.y, w: rect.w, h: rect.h)
                let itemThick: Float = max(4 as Float, 3 * pen.px)
                pen.stillPlate(r, itemThick, fillC, pal)
                let ip = itemThick + 4 * pen.px
                let innerW = max(0, r.w - ip * 2)
                let innerH = max(0, r.h - ip * 2)
                var pts: Float = 13
                if innerH > 1 {
                    let h1 = 10 * pen.fs(pts)
                    if h1 > innerH { pts = pts * innerH / h1 }
                }
                let th = 10 * pen.fs(pts)
                let ty = r.y + max(ip, min(r.h - ip - th, (r.h - th) * 0.5))
                pen.label(r.x + ip, ty, pts, name, SIMD3<Float>(0.08, 0.06, 0.04), innerW, true)
                pen.buttons.append(HitButton(id: id, rect: r))
            }
        }
    }
}

