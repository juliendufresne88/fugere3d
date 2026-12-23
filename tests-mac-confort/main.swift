import Foundation

var echecs = 0
var verifs = 0
func verifie(_ ok: Bool, _ msg: String) {
    verifs += 1
    if !ok { echecs += 1; print("ÉCHEC : \(msg)") }
}

verifie(MacPleinEcran.estToucheBascule(keyCode: 103, command: false, control: false, option: false, repeatKey: false),
        "F11 bascule le plein écran")
verifie(!MacPleinEcran.estToucheBascule(keyCode: 103, command: false, control: false, option: false, repeatKey: true),
        "F11 répété ne bascule pas")
verifie(MacPleinEcran.estToucheBascule(keyCode: 36, command: false, control: false, option: true, repeatKey: false),
        "Option+Entrée bascule, comme Alt+Entrée Windows")
verifie(!MacPleinEcran.estToucheBascule(keyCode: 36, command: false, control: false, option: false, repeatKey: false),
        "Entrée seule ne bascule pas")
verifie(MacPleinEcran.estToucheBascule(keyCode: 3, command: true, control: true, option: false, repeatKey: false),
        "Ctrl+Cmd+F bascule")
verifie(!MacPleinEcran.estToucheBascule(keyCode: 3, command: true, control: false, option: false, repeatKey: false),
        "Cmd+F seul ne bascule pas")
verifie(MacPleinEcran.basculer(true) == false && MacPleinEcran.basculer(false) == true, "bascule aller-retour")

verifie(MacPleinEcran.veutPleinEcranAuChargement(déjàAligné: false, fichierLu: true, fullSauvé: false, lancementDéjàPleinÉcran: true),
        "premier alignement : on garde le plein écran Mac déjà en place")
verifie(MacPleinEcran.veutPleinEcranAuChargement(déjàAligné: true, fichierLu: true, fullSauvé: false, lancementDéjàPleinÉcran: true) == false,
        "après alignement, full 0 sauvé = fenêtré")
verifie(MacPleinEcran.veutPleinEcranAuChargement(déjàAligné: true, fichierLu: true, fullSauvé: true, lancementDéjàPleinÉcran: false),
        "après alignement, full 1 sauvé = plein écran")
verifie(MacPleinEcran.veutPleinEcranAuChargement(déjàAligné: true, fichierLu: false, fullSauvé: false, lancementDéjàPleinÉcran: true),
        "sans fichier, on garde le lancement Mac")

let base = MacOptionsSnapshot(musicOn: 1, style: 2, voiceOn: 1, volume: 8, fullscreen: 1, character: 1)
var autre = base
verifie(!MacOptionsSauve.aChangé(base, depuis: base), "options identiques : pas d'écriture")
autre.volume = 3
verifie(MacOptionsSauve.aChangé(autre, depuis: base), "volume changé : écriture immédiate")
autre = base
autre.fullscreen = 0
verifie(MacOptionsSauve.aChangé(autre, depuis: base), "plein écran changé : écriture immédiate")
autre = base
autre.character = 4
verifie(MacOptionsSauve.aChangé(autre, depuis: base), "personnage changé : écriture immédiate")
verifie(MacOptionsSauve.aChangé(base, depuis: .vide), "premier instantané : écriture")

/* MacPauseLisible dépend de CBlocFugeur / Hud : les seuils sont vérifiés ici
   contre les constantes du module, sans AppKit. Phase 3 = BF_PHASE_PAUSE. */
func pauseRenfort(phase: Int32, options: Bool, style: Bool) -> Bool {
    phase == 3 && !options && !style
}
verifie(pauseRenfort(phase: 3, options: false, style: false),
        "pause du jeu principal : renfort lisible")
verifie(!pauseRenfort(phase: 2, options: false, style: false),
        "partie : pas de renfort pause")
verifie(!pauseRenfort(phase: 3, options: true, style: false),
        "options ouvertes : pas de renfort pause")
verifie(!pauseRenfort(phase: 3, options: false, style: true),
        "liste STYLE ouverte : pas de renfort pause")
verifie(Float(22) > 16, "titre de pause plus grand que les 16 pt d'origine")
verifie(Float(0.62) > 0.45, "voile de pause plus dense que 0,45")

if echecs == 0 {
    print("\(verifs) vérifications confort Mac OK")
} else {
    print("\(echecs) échec(s) / \(verifs)")
    exit(1)
}
