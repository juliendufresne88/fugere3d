import CBlocFugeur
import Cocoa
import Foundation

/// Pont Mac pour le chantier créatif de la PR #11.
/// Les textes viennent uniquement du cœur (`bf_char_bio`, `bf_com_*`, `bf_slogan`,
/// `bf_ambiance`, `bf_over_titre`, `bf_over_sous_titre`). Aucune phrase n'est inventée ici.
/// `Hud.swift` n'est pas modifié : les fiches bio à 4 lignes s'y affichent déjà.
final class CreatifPont {
    private var commentateur = BfCommentateur()
    private var succes = BfSucces()
    private var secret = BfJoualSecret()
    private var toast = ""
    private var toastVie: Float = 0
    private var chemin = ""
    private var phaseVue: Int32 = -1
    private var recordDepart: Int32 = 0

    init() {
        bf_com_reset(&commentateur)
        bf_succes_clear(&succes)
        bf_joual_reset(&secret)
    }

    func brancher(dossierScores: String) {
        let dir = URL(fileURLWithPath: dossierScores).deletingLastPathComponent()
        chemin = dir.appendingPathComponent("succes.txt").path
        _ = bf_succes_load(chemin, &succes)
    }

    func sauver() {
        guard !chemin.isEmpty else { return }
        if bf_succes_save(chemin, &succes) != 0 {
            bf_succes_clear_dirty(&succes)
        }
    }

    func nourrirTouche(_ event: NSEvent) {
        guard !event.isARepeat else { return }
        guard let brut = event.charactersIgnoringModifiers, let ch = brut.unicodeScalars.first else { return }
        let v = ch.value
        guard (v >= 65 && v <= 90) || (v >= 97 && v <= 122) else { return }
        let maintenant = CACurrentMediaTime() * 1000.0
        let hit = bf_joual_feed(&secret, Int32(v), maintenant)
        if hit == 1 {
            let actif = bf_joual_actif(&secret)
            bf_com_set_joual(&commentateur, actif)
            _ = bf_com_annonce_joual(&commentateur)
            if actif != 0 {
                _ = bf_succes_unlock(&succes, Int32(BF_SUC_JOUAL))
            }
            prendreToast()
            sauverSiBesoin()
        } else if hit == 2 {
            let surprise = String(cString: bf_joual_surprise(&secret))
            if !surprise.isEmpty {
                toast = surprise
                toastVie = 3.2
            }
        }
    }

    func noterEvenement(game: UnsafeMutablePointer<BfGame>, type: Int32) {
        var vue = BfView()
        bf_view(game, &vue)
        _ = bf_com_event(&commentateur, type, bf_event_a(game), vue.score, vue.best, vue.level, vue.lines)
        _ = bf_succes_event(&succes, type, bf_event_a(game), vue.score, vue.best, vue.level, vue.lines)
        prendreToast()
        sauverSiBesoin()
    }

    func tic(game: UnsafeMutablePointer<BfGame>, dt: Float, phase: Int32) {
        var vue = BfView()
        bf_view(game, &vue)
        if phase == BF_PHASE_PLAY, phaseVue != BF_PHASE_PLAY {
            recordDepart = vue.best
            bf_com_session(&commentateur, vue.best)
            bf_succes_session(&succes, vue.best, vue.start_level)
        }
        phaseVue = phase
        bf_com_tick(&commentateur, dt)
        if toastVie > 0 {
            toastVie -= dt
            if toastVie < 0 { toastVie = 0; toast = "" }
        }
        let joue = phase == BF_PHASE_PLAY ? 1 : 0
        _ = bf_com_pulse(&commentateur, bf_stack_high(game), vue.score, vue.best, Int32(joue))
        _ = bf_succes_pulse(&succes, bf_stack_high(game), vue.score, vue.best, vue.level, vue.lines, Int32(joue))
        prendreToast()
        sauverSiBesoin()
    }

    /// Superpose bios, slogans, répliques et fins de partie sur l'UI déjà construite.
    func decorer(_ ui: inout InterfaceModel, largeur: Float, hauteur: Float, phase: Int32,
                 score: Int32, niveau: Int32, lignes: Int32, record: Int32,
                 pointScale: Float, hover: String?, focus: String?,
                 selectedCharacter: Int32, introWho: Int32, speechWho: Int32,
                 optionsOuvert: Bool) {
        let u = max(bf_ui_unit(largeur, hauteur), 0.7)
        let px = max(pointScale, 1)
        if optionsOuvert { return }

        if phase == BF_PHASE_TITLE {
            dessinerSlogans(&ui, largeur: largeur, hauteur: hauteur, u: u, px: px)
            dessinerBioTitre(&ui, largeur: largeur, hauteur: hauteur, px: px,
                             hover: hover, focus: focus, selected: selectedCharacter)
        }
        if phase == BF_PHASE_INTRO {
            let who = introWho != 0 ? introWho : (speechWho != 0 ? speechWho : selectedCharacter)
            dessinerBioIntro(&ui, who: who, largeur: largeur, hauteur: hauteur, u: u, px: px)
        }
        if phase == BF_PHASE_PLAY || phase == BF_PHASE_PAUSE {
            dessinerAmbiance(&ui, largeur: largeur, hauteur: hauteur, u: u, px: px)
        }
        dessinerCommentateur(&ui, largeur: largeur, u: u, px: px)
        dessinerToast(&ui, largeur: largeur, hauteur: hauteur, u: u, px: px)
        if bf_joual_actif(&secret) != 0 {
            let badge = "JOUAL EN FEU"
            ui.marks.append(.text(16 * u, hauteur - 22 * u, fs(10, px), badge,
                                  SIMD3<Float>(1.0, 0.45, 0.18), 180 * u, false))
        }
        if phase == BF_PHASE_OVER {
            dessinerFin(&ui, largeur: largeur, hauteur: hauteur, u: u, px: px,
                        score: score, niveau: niveau, lignes: lignes, record: record)
        }
        let n = bf_succes_nb(&succes)
        if n > 0, phase == BF_PHASE_TITLE || phase == BF_PHASE_OVER {
            let ligne = "Succes \(n)/\(bf_succes_count())"
            ui.marks.append(.text(largeur - 16 * u, hauteur - 22 * u, fs(10, px), ligne,
                                  SIMD3<Float>(0.85, 0.82, 0.7), 160 * u, false))
        }
    }

    private func dessinerSlogans(_ ui: inout InterfaceModel, largeur: Float, hauteur: Float, u: Float, px: Float) {
        let nSlogan = max(1, Int(bf_slogan_count()))
        let nAmb = max(1, Int(bf_ambiance_count()))
        let t = CACurrentMediaTime()
        let slogan = String(cString: bf_slogan(Int32(Int(t / 5.0) % nSlogan)))
        let ambiance = String(cString: bf_ambiance(Int32(Int(t / 7.0) % nAmb)))
        guard !slogan.isEmpty else { return }
        let bandeH = 44 * u
        let bande = UIRect(x: 16 * u, y: hauteur - bandeH - 10 * u, w: largeur - 32 * u, h: bandeH)
        ui.marks.append(.fill(bande, SIMD3<Float>(0.07, 0.06, 0.04), 0.78))
        ui.marks.append(.text(largeur * 0.5, bande.y + 6 * u, fs(12, px), slogan,
                              SIMD3<Float>(0.96, 0.90, 0.62), bande.w - 20 * u, true))
        if !ambiance.isEmpty {
            ui.marks.append(.text(largeur * 0.5, bande.y + 24 * u, fs(10, px), ambiance,
                                  SIMD3<Float>(0.82, 0.78, 0.68), bande.w - 20 * u, true))
        }
    }

    private func dessinerAmbiance(_ ui: inout InterfaceModel, largeur: Float, hauteur: Float, u: Float, px: Float) {
        let nAmb = Int(bf_ambiance_count())
        guard nAmb > 0 else { return }
        let i = Int(CACurrentMediaTime() / 8.0) % nAmb
        let texte = String(cString: bf_ambiance(Int32(i)))
        guard !texte.isEmpty else { return }
        ui.marks.append(.text(largeur * 0.5, hauteur - 26 * u, fs(10, px), texte,
                              SIMD3<Float>(0.78, 0.74, 0.62), largeur - 40 * u, true))
    }

    private func dessinerCommentateur(_ ui: inout InterfaceModel, largeur: Float, u: Float, px: Float) {
        guard bf_com_vie(&commentateur) > 0 else { return }
        let texte = String(cString: bf_com_texte(&commentateur))
        guard !texte.isEmpty else { return }
        let bande = UIRect(x: 16 * u, y: 18 * u, w: largeur - 32 * u, h: 32 * u)
        ui.marks.append(.fill(bande, SIMD3<Float>(0.08, 0.07, 0.05), 0.82))
        ui.marks.append(.text(bande.x + 10 * u, bande.y + 8 * u, fs(13, px), texte,
                              SIMD3<Float>(1.0, 0.92, 0.55), bande.w - 20 * u, false))
    }

    private func dessinerToast(_ ui: inout InterfaceModel, largeur: Float, hauteur: Float, u: Float, px: Float) {
        guard toastVie > 0, !toast.isEmpty else { return }
        let bande = UIRect(x: largeur * 0.18, y: hauteur - 64 * u, w: largeur * 0.64, h: 26 * u)
        ui.marks.append(.fill(bande, SIMD3<Float>(0.42, 0.12, 0.08), 0.82))
        ui.marks.append(.text(bande.x + 8 * u, bande.y + 6 * u, fs(12, px), toast,
                              SIMD3<Float>(1, 0.95, 0.88), bande.w - 16 * u, true))
    }

    private func dessinerFin(_ ui: inout InterfaceModel, largeur: Float, hauteur: Float, u: Float, px: Float,
                             score: Int32, niveau: Int32, lignes: Int32, record: Int32) {
        let bat = (recordDepart > 0 && score > recordDepart) ? 1 : 0
        let titre = String(cString: bf_over_titre(score, niveau, lignes, record, Int32(bat)))
        let sous = String(cString: bf_over_sous_titre(score, niveau, lignes, Int32(bat)))
        var oc = BfOverChrome()
        bf_over_chrome(largeur, hauteur, &oc)
        let pad = bf_frame_pad(8 * u, u)
        let bande = UIRect(x: oc.card.x + pad, y: oc.card.y + pad, w: max(8, oc.card.w - pad * 2), h: 52 * u)
        ui.marks.append(.fill(bande, SIMD3<Float>(0.10, 0.08, 0.06), 0.92))
        if !titre.isEmpty {
            ui.marks.append(.text(largeur * 0.5, bande.y + 4 * u, fs(14, px), titre,
                                  SIMD3<Float>(1.0, 0.9, 0.55), bande.w - 8 * u, true))
        }
        if !sous.isEmpty {
            ui.marks.append(.text(largeur * 0.5, bande.y + 26 * u, fs(11, px), sous,
                                  SIMD3<Float>(0.92, 0.88, 0.78), bande.w - 8 * u, true))
        }
        if bf_com_vie(&commentateur) > 0 {
            let replique = String(cString: bf_com_texte(&commentateur))
            if !replique.isEmpty {
                ui.marks.append(.text(largeur * 0.5, oc.card.y + oc.card.h + 8 * u, fs(12, px), replique,
                                      SIMD3<Float>(1.0, 0.92, 0.55), largeur - 40 * u, true))
            }
        }
    }

    /// Hud pose déjà la fiche à droite de la carte titre quand la place suffit.
    /// Ici on ne redessine que si cette fiche ne rentre pas, pour que les 4 lignes restent visibles.
    private func dessinerBioTitre(_ ui: inout InterfaceModel, largeur: Float, hauteur: Float, px: Float,
                                  hover: String?, focus: String?, selected: Int32) {
        let uHud = px
        var tc = BfTitleChrome()
        bf_title_chrome(largeur, hauteur, &tc)
        let card = tc.card
        let bioW = min(360 * uHud, max(220 * uHud, largeur - (card.x + card.w) - 24 * uHud))
        var bx = card.x + card.w + 12 * uHud
        if bx + bioW > largeur - 12 * uHud {
            bx = max(12 * uHud, card.x - 12 * uHud - bioW)
        }
        let hudMontre = bx + bioW <= largeur - 8 * uHud && bx >= 8 * uHud
        if hudMontre { return }

        var who = selected
        if let h = hover, h.hasPrefix("char-"), let i = Int(h.dropFirst(5)), (0..<6).contains(i) {
            who = bf_char_slot_who(Int32(i))
        } else if let f = focus, f.hasPrefix("char-"), let i = Int(f.dropFirst(5)), (0..<6).contains(i) {
            who = bf_char_slot_who(Int32(i))
        }
        dessinerFicheBio(&ui, who: who, box: UIRect(x: 12 * uHud, y: max(48 * uHud, card.y),
                                                    w: min(largeur - 24 * uHud, 420 * uHud),
                                                    h: min(hauteur * 0.42, 220 * uHud)),
                         px: px)
    }

    private func dessinerBioIntro(_ ui: inout InterfaceModel, who: Int32, largeur: Float, hauteur: Float, u: Float, px: Float) {
        guard who != 0 else { return }
        let barH = min(160 * u, hauteur * 0.28)
        /* La barre d'intro de Hud tient déjà 4 lignes dès que la hauteur suffit. */
        if barH >= 120 * u { return }
        dessinerFicheBio(&ui, who: who,
                         box: UIRect(x: 16 * u, y: 16 * u, w: min(largeur - 32 * u, 520 * u), h: min(hauteur * 0.36, 200 * u)),
                         px: px)
    }

    private func dessinerFicheBio(_ ui: inout InterfaceModel, who: Int32, box: UIRect, px: Float) {
        guard who != 0, let raw = bf_char_bio(who) else { return }
        let bio = raw.pointee
        let lignes = lignesBio(bio)
        guard bio.line_n > 0 || !cString(bio.title).isEmpty else { return }
        ui.marks.append(.fill(box, SIMD3<Float>(0.09, 0.08, 0.06), 0.90))
        var y = box.y + 8 * px
        let inner = max(8, box.w - 16 * px)
        let nom = cString(bio.name_big)
        if !nom.isEmpty {
            ui.marks.append(.text(box.x + 8 * px, y, fs(16, px), nom, SIMD3<Float>(1, 1, 1), inner, false))
            y += 22 * px
        }
        let titre = cString(bio.title)
        if !titre.isEmpty {
            ui.marks.append(.text(box.x + 8 * px, y, fs(11, px), titre, SIMD3<Float>(1, 0.92, 0.88), inner, false))
            y += 16 * px
        }
        for ligne in lignes {
            ui.marks.append(.text(box.x + 8 * px, y, fs(11, px), ligne, SIMD3<Float>(0.92, 0.88, 0.78), inner, false))
            y += 16 * px
            if y > box.y + box.h - 12 * px { break }
        }
    }

    private func lignesBio(_ bio: BfCharBio) -> [String] {
        let n = max(0, min(Int(bio.line_n), 4))
        return withUnsafePointer(to: bio.lines) { ptr in
            ptr.withMemoryRebound(to: Optional<UnsafePointer<CChar>>.self, capacity: 4) { buf in
                (0..<n).compactMap { i in
                    let s = cString(buf[i])
                    return s.isEmpty ? nil : s
                }
            }
        }
    }

    private func fs(_ points: Float, _ px: Float) -> Float {
        points * px / Float(PixelFont.rows)
    }

    private func prendreToast() {
        let id = bf_succes_take_toast(&succes)
        if id > 0 {
            toast = "Succes: \(String(cString: bf_succes_nom(id)))"
            toastVie = 3.2
        }
    }

    private func sauverSiBesoin() {
        if bf_succes_dirty(&succes) != 0 { sauver() }
    }
}
