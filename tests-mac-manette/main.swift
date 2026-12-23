import Foundation

var echecs = 0
var verifs = 0
func verifie(_ ok: Bool, _ msg: String) {
    verifs += 1
    if !ok { echecs += 1; print("ÉCHEC : \(msg)") }
}

func pad(_ body: (inout MacManetteBlocPad) -> Void) -> MacManetteBlocPad {
    var p = MacManetteBlocPad()
    body(&p)
    return p
}

// Constantes alignées sur core/include/blocfugeur.h
verifie(MacBlocTouche.gauche == 1, "BF_KEY_LEFT")
verifie(MacBlocTouche.horaire == 8, "BF_KEY_ROT_CW")
verifie(MacBlocTouche.antiHoraire == 16, "BF_KEY_ROT_CCW")
verifie(MacBlocTouche.chute == 32, "BF_KEY_HARD")
verifie(MacBlocTouche.pause == 128, "BF_KEY_PAUSE")
verifie(MacBlocPhase.partie == 2 && MacBlocPhase.pause == 3, "phases partie / pause")

// Partie : A tourne horaire, B antihoraire, une seule fois tant que le bouton reste enfoncé.
do {
    var e = MacManetteBlocEtat()
    let a = e.cadrer(pad: pad { $0.a = true }, phase: MacBlocPhase.partie)
    verifie(a.impulsions & MacBlocTouche.horaire != 0, "A en partie = rotation horaire")
    verifie(a.impulsions & MacBlocTouche.ok == 0, "A en partie n'envoie pas OK")
    verifie(!a.activerFocusA, "A en partie n'active pas le focus HUD")
    let tenu = e.cadrer(pad: pad { $0.a = true }, phase: MacBlocPhase.partie)
    verifie(tenu.impulsions & MacBlocTouche.horaire == 0, "A tenu ne répète pas la rotation")
    _ = e.cadrer(pad: MacManetteBlocPad(), phase: MacBlocPhase.partie)
    let b = e.cadrer(pad: pad { $0.b = true }, phase: MacBlocPhase.partie)
    verifie(b.impulsions & MacBlocTouche.antiHoraire != 0, "B en partie = rotation antihoraire")
    verifie(!b.boutonB, "B en partie n'envoie pas Retour")
}

// Déplacements et descente tenus ; chute sur front haut / R1 / RT.
do {
    var e = MacManetteBlocEtat()
    let g = e.cadrer(pad: pad { $0.gauche = true; $0.bas = true }, phase: MacBlocPhase.partie)
    verifie(g.tenu & MacBlocTouche.gauche != 0, "D-pad gauche tenu")
    verifie(g.tenu & MacBlocTouche.descente != 0, "D-pad bas = descente lente")
    verifie(g.tenu & MacBlocTouche.haut == 0, "en partie le haut n'est pas une direction de menu")
    let chute = e.cadrer(pad: pad { $0.haut = true }, phase: MacBlocPhase.partie)
    verifie(chute.impulsions & MacBlocTouche.chute != 0, "haut = chute rapide")
    let encore = e.cadrer(pad: pad { $0.haut = true }, phase: MacBlocPhase.partie)
    verifie(encore.impulsions & MacBlocTouche.chute == 0, "haut tenu ne relance pas la chute")
    _ = e.cadrer(pad: MacManetteBlocPad(), phase: MacBlocPhase.partie)
    let r1 = e.cadrer(pad: pad { $0.epauleDroite = true }, phase: MacBlocPhase.partie)
    verifie(r1.impulsions & MacBlocTouche.chute != 0, "R1 = chute rapide")
    _ = e.cadrer(pad: MacManetteBlocPad(), phase: MacBlocPhase.partie)
    let rt = e.cadrer(pad: pad { $0.gachetteDroite = true }, phase: MacBlocPhase.partie)
    verifie(rt.impulsions & MacBlocTouche.chute != 0, "RT = chute rapide")
}

// Stick gauche : zone morte, puis déplacement.
do {
    var e = MacManetteBlocEtat()
    let mort = e.cadrer(pad: pad { $0.stickX = 0.2 }, phase: MacBlocPhase.partie)
    verifie(mort.tenu == 0, "stick dans la zone morte")
    let droite = e.cadrer(pad: pad { $0.stickX = 0.8 }, phase: MacBlocPhase.partie)
    verifie(droite.tenu & MacBlocTouche.droite != 0, "stick droit = droite")
}

// Pause / menus : Start bascule, A valide, B revient, directions de menu.
do {
    var e = MacManetteBlocEtat()
    let start = e.cadrer(pad: pad { $0.menu = true }, phase: MacBlocPhase.partie)
    verifie(start.impulsions & MacBlocTouche.pause != 0, "Menu = pause")
    _ = e.cadrer(pad: MacManetteBlocPad(), phase: MacBlocPhase.pause)
    let menu = e.cadrer(pad: pad { $0.a = true; $0.haut = true }, phase: MacBlocPhase.pause)
    verifie(menu.activerFocusA, "A en pause active le focus")
    verifie(menu.impulsions & MacBlocTouche.ok != 0, "A en pause envoie OK")
    verifie(menu.impulsions & MacBlocTouche.horaire == 0, "A en pause ne tourne pas")
    verifie(menu.tenu & MacBlocTouche.haut != 0, "haut en pause = navigation")
    _ = e.cadrer(pad: MacManetteBlocPad(), phase: MacBlocPhase.titre)
    let titre = e.cadrer(pad: pad { $0.b = true; $0.droite = true }, phase: MacBlocPhase.titre)
    verifie(titre.boutonB, "B au titre = retour")
    verifie(titre.tenu & MacBlocTouche.droite != 0, "droite au titre")
    let intro = e.cadrer(pad: pad { $0.a = true }, phase: MacBlocPhase.intro)
    verifie(intro.impulsions & MacBlocTouche.ok != 0, "A pendant l'intro personnages = passer")
}

// Pause = silence, sauf si un autre mode tient déjà l'audio.
verifie(
    MacPauseSilence.doitCouper(phase: MacBlocPhase.pause, hostOccupe: false, introGlace: false, introVideo: false),
    "pause du jeu principal = silence"
)
verifie(
    !MacPauseSilence.doitCouper(phase: MacBlocPhase.partie, hostOccupe: false, introGlace: false, introVideo: false),
    "en partie le son continue"
)
verifie(
    !MacPauseSilence.doitCouper(phase: MacBlocPhase.pause, hostOccupe: true, introGlace: false, introVideo: false),
    "Gilligan / Pong gardent leur propre silence"
)
verifie(
    !MacPauseSilence.doitCouper(phase: MacBlocPhase.titre, hostOccupe: false, introGlace: false, introVideo: false),
    "le titre n'est pas une pause"
)
verifie(
    !MacPauseSilence.doitCouper(phase: MacBlocPhase.pause, hostOccupe: false, introGlace: true, introVideo: false),
    "l'intro glace garde son silence"
)

if echecs == 0 {
    print("\(verifs) vérifications manette / pause Mac OK")
    exit(0)
}
print("\(echecs) échec(s) sur \(verifs)")
exit(1)
