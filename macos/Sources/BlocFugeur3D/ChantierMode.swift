import CBlocFugeur
import Foundation
import simd

/// Session Mac du Mode Chantier. Le cœur garde les plans, les objectifs et la sauvegarde.
@MainActor
final class ChantierHost {
    var state = BfChantier()
    var selectOpen = false
    var briefingOpen = false
    var briefingLevel = 0
    var resultOpen = false
    var focusBouton: String?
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
        ChantierSaisie.shared.demarrer(host: self)
    }

    func save() {
        guard !path.isEmpty else { return }
        _ = bf_chantier_save(path, &state)
    }

    var theme: Int32 { state.theme }
    var playing: Bool { state.active != 0 && state.status == BF_CHANTIER_PLAY && !briefingOpen && !resultOpen }
    var overlayOpen: Bool { selectOpen || briefingOpen || resultOpen }
    /// Lu par App.swift avant le tick. Le getter recoud la manette du poller existant.
    var frozen: Bool {
        ChantierSaisie.shared.avantTickSiBesoin()
        return resultOpen || briefingOpen
    }

    func openSelect() {
        selectOpen = true
        briefingOpen = false
        resultOpen = false
        bf_chantier_abandon(&state)
        assurerFocus()
        poserFocusVue()
    }

    func closeSelect() {
        selectOpen = false
        briefingOpen = false
        focusBouton = nil
    }

    func ouvrirConsigne(level: Int) {
        guard bf_chantier_unlocked(&state, Int32(level)) != 0 else { return }
        briefingLevel = level
        briefingOpen = true
        selectOpen = false
        resultOpen = false
        bf_chantier_abandon(&state)
        focusBouton = "chantier-brief-go"
        poserFocusVue()
    }

    func fermerConsigne() {
        briefingOpen = false
        openSelect()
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
        briefingOpen = false
        resultOpen = false
        focusBouton = nil
        lastDebris = Int(state.debris_left)
        winFlash = 0
        poserFocusVue()
        ChantierSaisie.shared.noterEtatManette()
        return true
    }

    func abandonToTitle() {
        bf_chantier_abandon(&state)
        selectOpen = false
        briefingOpen = false
        resultOpen = false
        focusBouton = nil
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
            briefingOpen = false
            selectOpen = false
            assurerFocus()
            poserFocusVue()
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

    func boutonsVisibles() -> [String] {
        if briefingOpen {
            return ["chantier-brief-go", "chantier-brief-back"]
        }
        if resultOpen {
            if state.status == BF_CHANTIER_WON {
                return ["chantier-next", "chantier-retry", "chantier-list"]
            }
            return ["chantier-retry", "chantier-list"]
        }
        if selectOpen {
            var ids: [String] = []
            for i in 0..<Int(BF_CHANTIER_LEVELS) where bf_chantier_unlocked(&state, Int32(i)) != 0 {
                ids.append("chantier-lv-\(i)")
            }
            ids.append("chantier-back")
            return ids
        }
        return []
    }

    func assurerFocus() {
        let ids = boutonsVisibles()
        if let focusBouton, ids.contains(focusBouton) { return }
        focusBouton = ids.first
    }

    func deplacerFocus(dx: Int, dy: Int) {
        assurerFocus()
        if briefingOpen {
            if dx != 0 || dy != 0 {
                focusBouton = focusBouton == "chantier-brief-go" ? "chantier-brief-back" : "chantier-brief-go"
            }
            poserFocusVue()
            return
        }
        if resultOpen {
            let ids = ["chantier-next", "chantier-retry", "chantier-list"]
            let visibles = state.status == BF_CHANTIER_WON ? ids : ["chantier-retry", "chantier-list"]
            var i = visibles.firstIndex(of: focusBouton ?? "") ?? 0
            if dx < 0 || dy < 0 { i = (i + visibles.count - 1) % visibles.count }
            if dx > 0 || dy > 0 { i = (i + 1) % visibles.count }
            focusBouton = visibles[i]
            poserFocusVue()
            return
        }
        if selectOpen {
            deplacerFocusPlans(dx: dx, dy: dy)
            poserFocusVue()
        }
    }

    private func deplacerFocusPlans(dx: Int, dy: Int) {
        if focusBouton == "chantier-back" {
            if dy < 0 {
                focusBouton = dernierPlanOuvert() ?? "chantier-back"
            }
            return
        }
        guard let focusBouton, focusBouton.hasPrefix("chantier-lv-"),
              let cur = Int(focusBouton.dropFirst("chantier-lv-".count)) else {
            self.focusBouton = premierPlanOuvert() ?? "chantier-back"
            return
        }
        var next = cur
        if dx != 0 {
            next = cur + dx
        } else if dy != 0 {
            next = cur + dy * 2
        }
        if next < 0 || next >= Int(BF_CHANTIER_LEVELS) || bf_chantier_unlocked(&state, Int32(next)) == 0 {
            if dy > 0 { self.focusBouton = "chantier-back" }
            return
        }
        self.focusBouton = "chantier-lv-\(next)"
    }

    private func premierPlanOuvert() -> String? {
        for i in 0..<Int(BF_CHANTIER_LEVELS) where bf_chantier_unlocked(&state, Int32(i)) != 0 {
            return "chantier-lv-\(i)"
        }
        return nil
    }

    private func dernierPlanOuvert() -> String? {
        var last: String?
        for i in 0..<Int(BF_CHANTIER_LEVELS) where bf_chantier_unlocked(&state, Int32(i)) != 0 {
            last = "chantier-lv-\(i)"
        }
        return last
    }

    private func poserFocusVue() {
        ChantierSaisie.shared.trouverVue()?.focusId = focusBouton
        ChantierSaisie.shared.noterEtatManette()
    }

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
            ouvrirConsigne(level: n)
            return true
        }
        if id == "chantier-brief-go" {
            _ = start(level: briefingLevel, game: game)
            return true
        }
        if id == "chantier-brief-back" {
            fermerConsigne()
            return true
        }
        if id == "chantier-next" {
            let n = Int(state.level) + 1
            if n < Int(BF_CHANTIER_LEVELS), bf_chantier_unlocked(&state, Int32(n)) != 0 {
                ouvrirConsigne(level: n)
            } else {
                openSelect()
                if let game { bf_game_click(game, Int32(BF_HIT_MENU)) }
            }
            return true
        }
        if id == "chantier-retry" {
            ouvrirConsigne(level: Int(state.level))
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

@MainActor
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
        let hoverFocus = hover ?? host.focusBouton

        if snap.phase == BF_PHASE_TITLE, !host.selectOpen, !host.briefingOpen, !snap.optionsOpen {
            let w = min(280 * u, width * 0.42)
            let h = 44 * u
            let r = UIRect(x: width - w - 18 * u, y: height - h - 18 * u, w: w, h: h)
            button(&ui, id: "chantier-open", rect: r, text: "MODE CHANTIER", pal: pal, hover: hoverFocus, pressed: pressed, u: u)
        }

        if snap.optionsOpen || snap.phase == BF_PHASE_TITLE {
            /* Le thème se choisit depuis l'accueil et les options, sans réécrire ces cartes. */
        }
        if snap.optionsOpen {
            let w = min(340 * u, width * 0.5)
            let h = 42 * u
            let r = UIRect(x: (width - w) * 0.5, y: height - h - 16 * u, w: w, h: h)
            let label = host.theme == BF_THEME_PORTE_CRAYONS ? "THÈME : PORTE-CRAYONS" : "THÈME : CLASSIQUE"
            button(&ui, id: "chantier-theme", rect: r, text: label, pal: pal, hover: hoverFocus, pressed: pressed, u: u)
        } else if snap.phase == BF_PHASE_TITLE, !host.selectOpen, !host.briefingOpen {
            let w = min(300 * u, width * 0.4)
            let h = 40 * u
            let r = UIRect(x: 18 * u, y: height - h - 18 * u, w: w, h: h)
            let label = host.theme == BF_THEME_PORTE_CRAYONS ? "THÈME : PORTE-CRAYONS" : "THÈME : CLASSIQUE"
            button(&ui, id: "chantier-theme", rect: r, text: label, pal: pal, hover: hoverFocus, pressed: pressed, u: u)
        }

        if host.selectOpen {
            drawSelect(&ui, host: host, width: width, height: height, pal: pal, hover: hoverFocus, pressed: pressed, u: u)
        }

        if host.briefingOpen {
            drawBriefing(&ui, host: host, width: width, height: height, pal: pal, hover: hoverFocus, pressed: pressed, u: u)
        }

        if host.playing || host.resultOpen {
            drawObjective(&ui, host: host, width: width, pal: pal, u: u)
        }

        if host.resultOpen {
            drawResult(&ui, host: host, width: width, height: height, pal: pal, hover: hoverFocus, pressed: pressed, u: u)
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
        label(&ui, x: card.x + 220 * u, y: card.y + card.h - 48 * u, pts: 12, text: "Flèches / D-pad, A ou Entrée, B ou Échap.", color: pal.frame, maxW: card.w - 250 * u, center: false, u: u)
    }

    private static func drawBriefing(
        _ ui: inout InterfaceModel,
        host: ChantierHost,
        width: Float,
        height: Float,
        pal: CyclePalette,
        hover: String?,
        pressed: String?,
        u: Float
    ) {
        ui.marks.append(.fill(UIRect(x: 0, y: 0, w: width, h: height), pal.bg, 0.74))
        let cardW = min(680 * u, width - 36 * u)
        let cardH = min(460 * u, height - 36 * u)
        let card = UIRect(x: (width - cardW) * 0.5, y: (height - cardH) * 0.5, w: cardW, h: cardH)
        ui.marks.append(.brickFill(card, 8 * u, pal.panel, 0.97))
        ui.marks.append(.bricks(card, 8 * u, pal.brick, pal.brickLight, pal.mortar))
        let lv = host.briefingLevel
        let name = String(cString: bf_chantier_level_name(Int32(lv)))
        let blurb = String(cString: bf_chantier_level_blurb(Int32(lv)))
        let consigne = String(cString: bf_chantier_level_consigne(Int32(lv)))
        let titre = "PLAN \(lv + 1)  ·  \(name.uppercased())"
        label(&ui, x: card.x, y: card.y + 18 * u, pts: 20, text: "CONSIGNES DE CHANTIER", color: pal.accent, maxW: card.w, center: true, u: u)
        label(&ui, x: card.x + 20 * u, y: card.y + 54 * u, pts: 16, text: titre, color: pal.text, maxW: card.w - 40 * u, center: true, u: u)
        label(&ui, x: card.x + 24 * u, y: card.y + 88 * u, pts: 13, text: blurb, color: pal.frame, maxW: card.w - 48 * u, center: true, u: u)
        let consigneColor = MacVisualTheme.porteCrayons ? PorteCrayonsTheme.consigne : pal.accent
        label(&ui, x: card.x + 24 * u, y: card.y + 122 * u, pts: 14, text: consigne, color: consigneColor, maxW: card.w - 48 * u, center: true, u: u)
        label(&ui, x: card.x + 28 * u, y: card.y + 162 * u, pts: 13, text: String(cString: bf_chantier_regles()), color: pal.text, maxW: card.w - 56 * u, center: false, u: u)
        label(&ui, x: card.x + 28 * u, y: card.y + 214 * u, pts: 12, text: String(cString: bf_chantier_commandes_clavier()), color: pal.text, maxW: card.w - 56 * u, center: false, u: u)
        label(&ui, x: card.x + 28 * u, y: card.y + 248 * u, pts: 12, text: String(cString: bf_chantier_commandes_manette()), color: pal.text, maxW: card.w - 56 * u, center: false, u: u)
        label(&ui, x: card.x + 28 * u, y: card.y + 286 * u, pts: 12, text: "A ou Entrée : commencer.  B ou Échap : revenir aux plans.", color: pal.frame, maxW: card.w - 56 * u, center: false, u: u)
        let bw = (card.w - 56 * u) / 2
        let y = card.y + card.h - 64 * u
        button(&ui, id: "chantier-brief-go", rect: UIRect(x: card.x + 20 * u, y: y, w: bw, h: 42 * u), text: "COMMENCER", pal: pal, hover: hover, pressed: pressed, u: u)
        button(&ui, id: "chantier-brief-back", rect: UIRect(x: card.x + 36 * u + bw, y: y, w: bw, h: 42 * u), text: "LES PLANS", pal: pal, hover: hover, pressed: pressed, u: u)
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
        let y = card.y + card.h - 64 * u
        if won {
            let bw = (card.w - 56 * u) / 3
            button(&ui, id: "chantier-next", rect: UIRect(x: card.x + 16 * u, y: y, w: bw, h: 42 * u), text: "SUIVANT", pal: pal, hover: hover, pressed: pressed, u: u)
            button(&ui, id: "chantier-retry", rect: UIRect(x: card.x + 28 * u + bw, y: y, w: bw, h: 42 * u), text: "REFAIRE", pal: pal, hover: hover, pressed: pressed, u: u)
            button(&ui, id: "chantier-list", rect: UIRect(x: card.x + 40 * u + bw * 2, y: y, w: bw, h: 42 * u), text: "LES PLANS", pal: pal, hover: hover, pressed: pressed, u: u)
        } else {
            let bw = (card.w - 44 * u) / 2
            button(&ui, id: "chantier-retry", rect: UIRect(x: card.x + 16 * u, y: y, w: bw, h: 42 * u), text: "REPRENDRE", pal: pal, hover: hover, pressed: pressed, u: u)
            button(&ui, id: "chantier-list", rect: UIRect(x: card.x + 28 * u + bw, y: y, w: bw, h: 42 * u), text: "LES PLANS", pal: pal, hover: hover, pressed: pressed, u: u)
        }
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
