import CBlocFugeur
import Foundation
import simd

/// Session Mac du Mode Chantier. Le cœur garde les plans, les objectifs et la sauvegarde.
final class ChantierHost {
    var state = BfChantier()
    var selectOpen = false
    var resultOpen = false
    private var path: String = ""
    private var lastDebris = 0
    private var winFlash: Float = 0

    init() {
        bf_chantier_reset(&state)
    }

    func bind(optionsPath: String) {
        let dir = URL(fileURLWithPath: optionsPath).deletingLastPathComponent()
        path = dir.appendingPathComponent("chantier.txt").path
        _ = bf_chantier_load(path, &state)
        MacVisualTheme.apply(state.theme)
    }

    func save() {
        guard !path.isEmpty else { return }
        _ = bf_chantier_save(path, &state)
    }

    var theme: Int32 { state.theme }
    var playing: Bool { state.active != 0 && state.status == BF_CHANTIER_PLAY }
    var frozen: Bool { resultOpen }

    func openSelect() {
        selectOpen = true
        resultOpen = false
        bf_chantier_abandon(&state)
    }

    func closeSelect() {
        selectOpen = false
    }

    func toggleTheme() {
        let next: Int32 = state.theme == Int32(BF_THEME_PORTE_CRAYONS) ? Int32(BF_THEME_CLASSIQUE) : Int32(BF_THEME_PORTE_CRAYONS)
        bf_chantier_set_theme(&state, next)
        MacVisualTheme.apply(state.theme)
        save()
    }

    @discardableResult
    func start(level: Int, game: UnsafeMutablePointer<BfGame>?) -> Bool {
        guard let game else { return false }
        guard bf_chantier_begin(&state, game, Int32(level)) != 0 else { return false }
        selectOpen = false
        resultOpen = false
        lastDebris = Int(state.debris_left)
        winFlash = 0
        return true
    }

    func abandonToTitle() {
        bf_chantier_abandon(&state)
        selectOpen = false
        resultOpen = false
    }

    /// Après le tick du cœur : objectifs, débris nettoyés, victoire ou puits plein.
    func sync(game: UnsafeMutablePointer<BfGame>?) -> Int {
        guard let game, state.active != 0 else { return 0 }
        let before = lastDebris
        bf_chantier_sync(&state, game)
        lastDebris = Int(state.debris_left)
        let cleared = max(0, before - lastDebris)
        if state.status == BF_CHANTIER_WON || state.status == BF_CHANTIER_LOST {
            if !resultOpen { save() }
            resultOpen = true
        }
        return cleared
    }

    func noteWinFlash(_ dt: Float) {
        if resultOpen && state.status == BF_CHANTIER_WON {
            winFlash = min(1, winFlash + dt * 2.4)
        } else {
            winFlash = 0
        }
    }

    var flash: Float { winFlash }

    /// 1 si le clic est pris en charge par le chantier.
    func handleFire(_ id: String, game: UnsafeMutablePointer<BfGame>?) -> Bool {
        if id == "chantier-open" {
            openSelect()
            return true
        }
        if id == "chantier-theme" {
            toggleTheme()
            return true
        }
        if id == "chantier-back" {
            closeSelect()
            abandonToTitle()
            if let game { bf_game_click(game, Int32(BF_HIT_MENU)) }
            return true
        }
        if id.hasPrefix("chantier-lv-"), let n = Int(id.dropFirst("chantier-lv-".count)) {
            _ = start(level: n, game: game)
            return true
        }
        if id == "chantier-next" {
            let n = Int(state.level) + 1
            if n < Int(BF_CHANTIER_LEVELS), bf_chantier_unlocked(&state, Int32(n)) != 0 {
                _ = start(level: n, game: game)
            } else {
                openSelect()
                if let game { bf_game_click(game, Int32(BF_HIT_MENU)) }
            }
            return true
        }
        if id == "chantier-retry" {
            _ = start(level: Int(state.level), game: game)
            return true
        }
        if id == "chantier-list" {
            openSelect()
            if let game { bf_game_click(game, Int32(BF_HIT_MENU)) }
            return true
        }
        if state.active != 0, id == "menu" || id == "replay" {
            openSelect()
            if let game { bf_game_click(game, Int32(BF_HIT_MENU)) }
            return true
        }
        return false
    }
}

enum ChantierOverlay {
    static func decorate(
        _ ui: inout InterfaceModel,
        host: ChantierHost,
        snap: Snap,
        width: Float,
        height: Float,
        hover: String?,
        pressed: String?
    ) {
        let pal = ui.palette
        let u = max(bf_ui_unit(width, height), 0.60)

        if snap.phase == BF_PHASE_TITLE, !host.selectOpen, !snap.optionsOpen {
            let w = min(280 * u, width * 0.42)
            let h = 44 * u
            let r = UIRect(x: width - w - 18 * u, y: height - h - 18 * u, w: w, h: h)
            button(&ui, id: "chantier-open", rect: r, text: "MODE CHANTIER", pal: pal, hover: hover, pressed: pressed, u: u)
        }

        if snap.optionsOpen || snap.phase == BF_PHASE_TITLE {
            /* Le thème se choisit depuis l'accueil et les options, sans réécrire ces cartes. */
        }
        if snap.optionsOpen {
            let w = min(340 * u, width * 0.5)
            let h = 42 * u
            let r = UIRect(x: (width - w) * 0.5, y: height - h - 16 * u, w: w, h: h)
            let label = host.theme == BF_THEME_PORTE_CRAYONS ? "THÈME : PORTE-CRAYONS" : "THÈME : CLASSIQUE"
            button(&ui, id: "chantier-theme", rect: r, text: label, pal: pal, hover: hover, pressed: pressed, u: u)
        } else if snap.phase == BF_PHASE_TITLE, !host.selectOpen {
            let w = min(300 * u, width * 0.4)
            let h = 40 * u
            let r = UIRect(x: 18 * u, y: height - h - 18 * u, w: w, h: h)
            let label = host.theme == BF_THEME_PORTE_CRAYONS ? "THÈME : PORTE-CRAYONS" : "THÈME : CLASSIQUE"
            button(&ui, id: "chantier-theme", rect: r, text: label, pal: pal, hover: hover, pressed: pressed, u: u)
        }

        if host.selectOpen {
            drawSelect(&ui, host: host, width: width, height: height, pal: pal, hover: hover, pressed: pressed, u: u)
        }

        if host.playing || host.resultOpen {
            drawObjective(&ui, host: host, width: width, pal: pal, u: u)
        }

        if host.resultOpen {
            drawResult(&ui, host: host, width: width, height: height, pal: pal, hover: hover, pressed: pressed, u: u)
        }
    }

    private static func drawSelect(
        _ ui: inout InterfaceModel,
        host: ChantierHost,
        width: Float,
        height: Float,
        pal: CyclePalette,
        hover: String?,
        pressed: String?,
        u: Float
    ) {
        ui.marks.append(.fill(UIRect(x: 0, y: 0, w: width, h: height), pal.bg, 0.72))
        let cardW = min(720 * u, width - 36 * u)
        let cardH = min(560 * u, height - 36 * u)
        let card = UIRect(x: (width - cardW) * 0.5, y: (height - cardH) * 0.5, w: cardW, h: cardH)
        ui.marks.append(.brickFill(card, 8 * u, pal.panel, 0.96))
        ui.marks.append(.bricks(card, 8 * u, pal.brick, pal.brickLight, pal.mortar))
        label(&ui, x: card.x, y: card.y + 18 * u, pts: 22, text: "MODE CHANTIER", color: pal.accent, maxW: card.w, center: true, u: u)
        label(&ui, x: card.x + 20 * u, y: card.y + 52 * u, pts: 13, text: "Huit plans, du tas de gravats au dernier étage.", color: pal.text, maxW: card.w - 40 * u, center: true, u: u)

        let cols = 2
        let gap = 12 * u
        let btnW = (card.w - 48 * u - gap) / Float(cols)
        let btnH = 52 * u
        let top = card.y + 88 * u
        for i in 0..<Int(BF_CHANTIER_LEVELS) {
            let col = i % cols
            let row = i / cols
            let r = UIRect(
                x: card.x + 24 * u + Float(col) * (btnW + gap),
                y: top + Float(row) * (btnH + gap),
                w: btnW,
                h: btnH
            )
            let open = bf_chantier_unlocked(&host.state, Int32(i)) != 0
            let done = bf_chantier_completed(&host.state, Int32(i)) != 0
            let name = String(cString: bf_chantier_level_name(Int32(i)))
            let tag = done ? "FAIT" : (open ? "OUVERT" : "BARRÉ")
            let text = "\(i + 1). \(name)  ·  \(tag)"
            if open {
                button(&ui, id: "chantier-lv-\(i)", rect: r, text: text, pal: pal, hover: hover, pressed: pressed, u: u)
            } else {
                ui.marks.append(.fill(r, pal.well, 0.8))
                label(&ui, x: r.x, y: r.y + 16 * u, pts: 12, text: text, color: pal.frame, maxW: r.w, center: true, u: u)
            }
        }
        let back = UIRect(x: card.x + 24 * u, y: card.y + card.h - 58 * u, w: 180 * u, h: 40 * u)
        button(&ui, id: "chantier-back", rect: back, text: "RETOUR", pal: pal, hover: hover, pressed: pressed, u: u)
    }

    private static func drawObjective(_ ui: inout InterfaceModel, host: ChantierHost, width: Float, pal: CyclePalette, u: Float) {
        let name = String(cString: bf_chantier_level_name(host.state.level))
        let obj = String(cString: bf_chantier_objective_text(&host.state))
        let line = "CHANTIER  \(Int(host.state.level) + 1)/8  ·  \(name)"
        let w = min(520 * u, width - 24 * u)
        let box = UIRect(x: (width - w) * 0.5, y: 10 * u, w: w, h: 52 * u)
        ui.marks.append(.fill(box, pal.panel, 0.88))
        label(&ui, x: box.x, y: box.y + 6 * u, pts: 13, text: line, color: pal.accent, maxW: box.w, center: true, u: u)
        label(&ui, x: box.x, y: box.y + 28 * u, pts: 14, text: obj, color: pal.text, maxW: box.w, center: true, u: u)
    }

    private static func drawResult(
        _ ui: inout InterfaceModel,
        host: ChantierHost,
        width: Float,
        height: Float,
        pal: CyclePalette,
        hover: String?,
        pressed: String?,
        u: Float
    ) {
        ui.marks.append(.fill(UIRect(x: 0, y: 0, w: width, h: height), pal.bg, 0.55 + 0.2 * host.flash))
        let cardW = min(520 * u, width - 40 * u)
        let cardH = 240 * u
        let card = UIRect(x: (width - cardW) * 0.5, y: (height - cardH) * 0.5, w: cardW, h: cardH)
        ui.marks.append(.brickFill(card, 8 * u, pal.panel, 0.97))
        ui.marks.append(.bricks(card, 8 * u, pal.brick, pal.brickLight, pal.mortar))
        let won = host.state.status == BF_CHANTIER_WON
        let title = won ? "CHANTIER TERMINÉ" : "LE PUITS A DÉBORDÉ"
        let blurb = won ? "Les blocs sont rangés. On peut monter d'un étage." : "Trop de stock dans le puits. On reprend le plan."
        label(&ui, x: card.x, y: card.y + 22 * u, pts: 22, text: title, color: won ? pal.accent : pal.brickLight, maxW: card.w, center: true, u: u)
        label(&ui, x: card.x + 16 * u, y: card.y + 64 * u, pts: 13, text: blurb, color: pal.text, maxW: card.w - 32 * u, center: true, u: u)
        let bw = (card.w - 56 * u) / 3
        let y = card.y + card.h - 64 * u
        if won {
            button(&ui, id: "chantier-next", rect: UIRect(x: card.x + 16 * u, y: y, w: bw, h: 42 * u), text: "SUIVANT", pal: pal, hover: hover, pressed: pressed, u: u)
        } else {
            button(&ui, id: "chantier-retry", rect: UIRect(x: card.x + 16 * u, y: y, w: bw, h: 42 * u), text: "REPRENDRE", pal: pal, hover: hover, pressed: pressed, u: u)
        }
        button(&ui, id: "chantier-retry", rect: UIRect(x: card.x + 28 * u + bw, y: y, w: bw, h: 42 * u), text: "REFAIRE", pal: pal, hover: hover, pressed: pressed, u: u)
        button(&ui, id: "chantier-list", rect: UIRect(x: card.x + 40 * u + bw * 2, y: y, w: bw, h: 42 * u), text: "LES PLANS", pal: pal, hover: hover, pressed: pressed, u: u)
    }

    private static func button(
        _ ui: inout InterfaceModel,
        id: String,
        rect: UIRect,
        text: String,
        pal: CyclePalette,
        hover: String?,
        pressed: String?,
        u: Float
    ) {
        var bg = pal.panel
        if hover == id { bg = pal.accent * 0.45 + pal.panel * 0.55 }
        if pressed == id { bg = bg * 0.82 }
        ui.marks.append(.fill(rect, bg, 0.95))
        ui.marks.append(.bricks(rect, max(5, 5 * u), pal.brick, pal.brickLight, pal.mortar))
        label(&ui, x: rect.x, y: rect.y + rect.h * 0.28, pts: 13, text: text, color: pal.text, maxW: rect.w, center: true, u: u)
        ui.buttons.append(HitButton(id: id, rect: rect))
    }

    private static func label(
        _ ui: inout InterfaceModel,
        x: Float,
        y: Float,
        pts: Float,
        text: String,
        color: SIMD3<Float>,
        maxW: Float,
        center: Bool,
        u: Float
    ) {
        ui.marks.append(.text(x, y, max(1.2, pts * u / Float(PixelFont.rows)), text, color, maxW, center))
    }
}
