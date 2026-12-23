import CBlocFugeur
import Cocoa
import Foundation

/// Pont Mac minimal pour le commentateur, les succès et l'easter egg joual.
/// N'altère ni Hud.swift ni les règles du cœur.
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
        if bf_joual_feed(&secret, Int32(v), maintenant) != 0 {
            let actif = bf_joual_actif(&secret)
            bf_com_set_joual(&commentateur, actif)
            _ = bf_com_annonce_joual(&commentateur)
            if actif != 0 {
                _ = bf_succes_unlock(&succes, Int32(BF_SUC_JOUAL))
            }
            prendreToast()
            sauverSiBesoin()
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

    func decorer(_ ui: inout InterfaceModel, largeur: Float, hauteur: Float, phase: Int32,
                 score: Int32, niveau: Int32, lignes: Int32, record: Int32) {
        let u = max(bf_ui_unit(largeur, hauteur), 0.7)
        if phase == BF_PHASE_TITLE {
            let i = Int(CACurrentMediaTime() / 5.0) % max(1, Int(bf_slogan_count()))
            let slogan = String(cString: bf_slogan(Int32(i)))
            ui.marks.append(.text(largeur * 0.5, hauteur - 28 * u, 11 * u, slogan,
                                  SIMD3<Float>(0.92, 0.86, 0.62), largeur - 24 * u, true))
        }
        if bf_com_vie(&commentateur) > 0 {
            let texte = String(cString: bf_com_texte(&commentateur))
            if !texte.isEmpty {
                let bande = UIRect(x: 16 * u, y: 18 * u, w: largeur - 32 * u, h: 28 * u)
                ui.marks.append(.fill(bande, SIMD3<Float>(0.08, 0.07, 0.05), 0.72))
                ui.marks.append(.text(bande.x + 8 * u, bande.y + 7 * u, 12 * u, texte,
                                      SIMD3<Float>(1.0, 0.92, 0.55), bande.w - 16 * u, false))
            }
        }
        if toastVie > 0, !toast.isEmpty {
            let bande = UIRect(x: largeur * 0.18, y: hauteur - 64 * u, w: largeur * 0.64, h: 26 * u)
            ui.marks.append(.fill(bande, SIMD3<Float>(0.42, 0.12, 0.08), 0.82))
            ui.marks.append(.text(bande.x + 8 * u, bande.y + 6 * u, 12 * u, toast,
                                  SIMD3<Float>(1, 0.95, 0.88), bande.w - 16 * u, true))
        }
        if bf_joual_actif(&secret) != 0 {
            ui.marks.append(.text(16 * u, hauteur - 22 * u, 10 * u, "JOUAL EN FEU",
                                  SIMD3<Float>(1.0, 0.45, 0.18), 180 * u, false))
        }
        if phase == BF_PHASE_OVER {
            let bat = (recordDepart > 0 && score > recordDepart) ? 1 : 0
            let titre = String(cString: bf_over_titre(score, niveau, lignes, record, Int32(bat)))
            let sous = String(cString: bf_over_sous_titre(score, niveau, lignes, Int32(bat)))
            ui.marks.append(.text(largeur * 0.5, 52 * u, 13 * u, titre,
                                  SIMD3<Float>(1.0, 0.9, 0.55), largeur - 40 * u, true))
            ui.marks.append(.text(largeur * 0.5, 70 * u, 11 * u, sous,
                                  SIMD3<Float>(0.9, 0.86, 0.78), largeur - 40 * u, true))
        }
        let n = bf_succes_nb(&succes)
        if n > 0, phase == BF_PHASE_TITLE || phase == BF_PHASE_OVER {
            let ligne = "Succes \(n)/\(bf_succes_count())"
            ui.marks.append(.text(largeur - 16 * u, hauteur - 22 * u, 10 * u, ligne,
                                  SIMD3<Float>(0.85, 0.82, 0.7), 160 * u, false))
        }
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
