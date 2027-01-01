import Foundation

var echecs = 0
var verifs = 0
/* Swift 6 isole les globales de main.swift sur le MainActor.
   La fonction de vérification doit l'être aussi, sinon verifs ne peut pas être muté. */
@MainActor
func verifie(_ ok: Bool, _ msg: String) {
    verifs += 1
    if !ok { echecs += 1; print("ÉCHEC : \(msg)") }
}

func proche(_ a: Float, _ b: Float) -> Bool { abs(a - b) < 0.0001 }

verifie(VolumeCursor.heard(0) == 0, "volume 0 reste muet")
verifie(VolumeCursor.coreSteps(0) == 0, "le cran 0 est conservé pour le fichier d'options")
verifie(proche(VolumeCursor.heard(0.04), 0.04), "sous 5 % le son suit le curseur (entendu \(VolumeCursor.heard(0.04)))")
verifie(VolumeCursor.coreSteps(0.04) == 1, "sous 5 % on n'écrit pas un cran muet")
verifie(proche(VolumeCursor.heard(0.5), 0.5), "50 % reste 50 %")
verifie(proche(VolumeCursor.heard(0.54), 0.54), "54 % n'est plus collé sur le dixième 50 %")
verifie(abs(VolumeCursor.heard(0.54) - VolumeCursor.heard(0.50)) > 0.03, "un petit pas entre deux dixièmes change le gain")
verifie(proche(VolumeCursor.heard(0.85), 0.85), "0,85 n'est pas arrondi à 0,9")
verifie(proche(VolumeCursor.heard(1), 1), "plein volume")
verifie(proche(VolumeCursor.heard(-0.2), 0), "négatif clampé à 0")
verifie(proche(VolumeCursor.heard(1.4), 1), "au-dessus de 1 clampé à 1")

var precedent = VolumeCursor.heard(0)
var monotone = true
var pasMort = false
var v: Float = 0.01
while v <= 1 {
    let h = VolumeCursor.heard(v)
    if h + 0.00001 < precedent { monotone = false }
    if h > precedent + 0.005 { pasMort = true }
    precedent = h
    v += 0.01
}
verifie(monotone, "le gain entendu ne redescend pas quand le curseur monte")
verifie(pasMort, "les pas de 1 % ne sont pas tous avalés")

verifie(GilliganEntry.volume(from: 0) == 0, "entrée Gilligan : volume 0 autorisé")
verifie(proche(GilliganEntry.volume(from: 0.2), 0.2), "entrée Gilligan : pas de plancher à 40 %")
verifie(GilliganEntry.volume(from: 2) == 1, "entrée Gilligan : clamp haut")

verifie(HostLaunchRequest(mode: "gilligan") == .gilligan, "lanceur gilligan")
verifie(HostLaunchRequest(mode: " guiliam ") == nil, "alias guiliam refusé")
verifie(HostLaunchRequest(mode: "pong") == .pong, "lanceur pong")
verifie(HostLaunchRequest(mode: "jeu") == .jeu, "lanceur jeu")
verifie(HostLaunchRequest(mode: "musique") == nil, "mode inconnu ignoré")
verifie(HostLaunchRequest.notificationName == "ca.krackhead.blocfugere3d.mode", "nom de notification stable")
verifie(HostLaunchRequest.legacyNotificationName == "ca.blocfugeur.jeu.mode", "ancien nom de notification conservé pour la transition")

var deduper = HostLaunchDeduper()
verifie(deduper.shouldAccept(mode: "gilligan", origin: .current, at: 10.0), "premier mode accepté")
deduper.noteApplied(mode: "gilligan", origin: .current, at: 10.0)
verifie(!deduper.shouldAccept(mode: "gilligan", origin: .legacy, at: 10.2), "doublon de l'autre nom ignoré dans la fenêtre")
verifie(deduper.shouldAccept(mode: " Gilligan ", origin: .legacy, at: 10.4), "après consommation du doublon, l'ancien nom repasse")
verifie(deduper.shouldAccept(mode: "gilligan", origin: .current, at: 10.3), "redemande du même mode sous le même nom acceptée")
deduper.noteApplied(mode: "gilligan", origin: .current, at: 10.3)
verifie(deduper.shouldAccept(mode: "pong", origin: .legacy, at: 10.5), "mode différent accepté dans la fenêtre")
deduper.noteApplied(mode: "pong", origin: .legacy, at: 10.5)
verifie(deduper.shouldAccept(mode: "gilligan", origin: .current, at: 10.6), "après un autre mode, le même nom repasse")
verifie(deduper.shouldAccept(mode: "pong", origin: .legacy, at: 11.6), "même mode accepté après la fenêtre")
verifie(!deduper.shouldAccept(mode: "musique", origin: .current, at: 12.0), "mode invalide refusé")
deduper.noteApplied(mode: "musique", origin: .current, at: 12.0)
verifie(deduper.shouldAccept(mode: "gilligan", origin: .legacy, at: 12.1), "mode invalide non mémorisé")

var sansApplication = HostLaunchDeduper()
verifie(sansApplication.shouldAccept(mode: "jeu", origin: .current, at: 20.0), "premier essai accepté avant application")
verifie(sansApplication.shouldAccept(mode: "jeu", origin: .legacy, at: 20.1), "sans application du premier, l'autre nom passe")
verifie(HostLaunchRequest.notificationName != HostLaunchRequest.legacyNotificationName, "les deux noms restent distincts")

if echecs == 0 {
    print("OK \(verifs) vérifications")
} else {
    print("\(echecs) échec(s) sur \(verifs)")
}
exit(echecs == 0 ? 0 : 1)
