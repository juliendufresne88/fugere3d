import Foundation

var echecs = 0
var verifs = 0
@MainActor func verifie(_ ok: Bool, _ msg: String) { verifs += 1; if !ok { echecs += 1; print("ÉCHEC : \(msg)") } }

// 1. Cinq clics rapides : les 4 premiers basculent, le 5e lance et demande la restauration de l'état initial.
do {
    var s = PongVoiceSecret(); var voix = true; let t0 = 100.0
    for i in 0..<4 {
        let r = s.clic(maintenant: t0 + Double(i) * 0.2, voixActuelle: voix)
        verifie(r == .basculer, "clic \(i + 1) doit basculer")
        voix.toggle()
    }
    let r = s.clic(maintenant: t0 + 0.8, voixActuelle: voix)
    verifie(r == .lancer(restaurerVoix: true), "5e clic doit lancer et restaurer voix=oui (reçu \(r))")
    verifie(s.compte == 0, "compteur remis à zéro après le lancement")
}
// 2. État initial voix = non : restauré à non.
do {
    var s = PongVoiceSecret(); var voix = false
    var dernier = PongVoiceSecret.Issue.basculer
    for i in 0..<5 { dernier = s.clic(maintenant: 50 + Double(i) * 0.1, voixActuelle: voix); voix.toggle() }
    verifie(dernier == .lancer(restaurerVoix: false), "restaure voix=non")
}
// 3. Fenêtre dépassée : la série repart de zéro (pause de 0,9 s au milieu).
do {
    var s = PongVoiceSecret(); var voix = true
    for i in 0..<3 { _ = s.clic(maintenant: 10 + Double(i) * 0.3, voixActuelle: voix); voix.toggle() }
    let r4 = s.clic(maintenant: 10 + 0.6 + 0.9, voixActuelle: voix); voix.toggle()   // > 0,8 s depuis le dernier
    verifie(r4 == .basculer && s.compte == 1, "après pause > 0,8 s, le compte repart à 1 (compte = \(s.compte))")
    var dernier = r4
    for i in 0..<4 { dernier = s.clic(maintenant: 12 + Double(i) * 0.2, voixActuelle: voix); voix.toggle() }
    verifie(dernier == .lancer(restaurerVoix: false), "5 clics après la pause lancent bien (restaure l'état du début de la nouvelle série)")
}
// 4. 0,79 s entre clics : accepté ; 0,81 s : cassé.
do {
    var s = PongVoiceSecret(); var voix = true
    var r = PongVoiceSecret.Issue.basculer
    for i in 0..<5 { r = s.clic(maintenant: 1 + Double(i) * 0.79, voixActuelle: voix); voix.toggle() }
    verifie(r == .lancer(restaurerVoix: true), "intervalle de 0,79 s toléré")
    var s2 = PongVoiceSecret()
    var r2 = PongVoiceSecret.Issue.basculer
    for i in 0..<5 { r2 = s2.clic(maintenant: 1 + Double(i) * 0.81, voixActuelle: true) }
    verifie(r2 == .basculer, "intervalle de 0,81 s casse la série")
}
// 5. Un autre clic (casser) interrompt la série.
do {
    var s = PongVoiceSecret(); var voix = true
    for i in 0..<4 { _ = s.clic(maintenant: 5 + Double(i) * 0.1, voixActuelle: voix); voix.toggle() }
    s.casser()
    let r = s.clic(maintenant: 5.5, voixActuelle: voix)
    verifie(r == .basculer && s.compte == 1, "série cassée par un autre clic")
}
// 6. Quatre clics seulement : jamais de lancement.
do {
    var s = PongVoiceSecret(); var voix = true; var lance = false
    for i in 0..<4 { if case .lancer = s.clic(maintenant: 3 + Double(i) * 0.1, voixActuelle: voix) { lance = true }; voix.toggle() }
    verifie(!lance, "4 clics ne lancent pas")
}
// 7. Deux séries de 5 d'affilée : lance deux fois.
do {
    var s = PongVoiceSecret(); var voix = true; var lancements = 0; var t = 0.0
    for _ in 0..<10 { t += 0.15; if case .lancer = s.clic(maintenant: t, voixActuelle: voix) { lancements += 1 }; voix.toggle() }
    verifie(lancements == 2, "10 clics rapides = 2 lancements (reçu \(lancements))")
}
// 8. Chemin de l'app embarquée.
do {
    let base = URL(fileURLWithPath: "/tmp/x/Bloc Fugère 3D.app/Contents/Resources")
    verifie(PongEmbarque.url(resources: base)?.path == "/tmp/x/Bloc Fugère 3D.app/Contents/Resources/Pong3D/Pong 3D.app", "chemin Pong embarqué")
    verifie(PongEmbarque.url(resources: nil) == nil, "pas de Resources → nil")
    verifie(!PongEmbarque.existe(resources: base), "app absente détectée")
    if CommandLine.arguments.count > 1 {   // bundle réel passé en argument (vérification post-build)
        let res = URL(fileURLWithPath: CommandLine.arguments[1])
        verifie(PongEmbarque.existe(resources: res), "Pong 3D.app présent dans le bundle réel : \(res.path)")
    }
}
if echecs == 0 { print("tests PongVoiceSecret : tout est vert (\(verifs) vérifications)") }
exit(echecs == 0 ? 0 : 1)
