// Lanceur léger : ouvre toujours la dernière version compilée dans staging-complet.
// Mode lu dans Info.plist (BFLanceurMode) : jeu | gilligan | pong.
import AppKit

let home = FileManager.default.homeDirectoryForCurrentUser.path
let jeuPath = home + "/BlocFugeur3D-complet-20261130/macos/staging-complet/Bloc Fugère 3D.app"
let pongPath = jeuPath + "/Contents/Resources/Pong3D/Pong 3D.app"
let jeuID = "ca.krackhead.blocfugere3d"
let mode = (Bundle.main.object(forInfoDictionaryKey: "BFLanceurMode") as? String) ?? "jeu"
let env = ProcessInfo.processInfo.environment

func log(_ s: String) {
    let line = "\(ISO8601DateFormatter().string(from: Date())) [\(mode)] \(s)\n"
    let url = URL(fileURLWithPath: home + "/Library/Logs/BlocFugere-lanceurs.log")
    if let h = try? FileHandle(forWritingTo: url) { _ = try? h.seekToEnd(); try? h.write(contentsOf: Data(line.utf8)); try? h.close() }
    else { try? Data(line.utf8).write(to: url) }
}

func alerte(_ texte: String) {
    NSApp.setActivationPolicy(.accessory)
    NSApp.activate(ignoringOtherApps: true)
    let a = NSAlert()
    a.messageText = "Lancement impossible"
    a.informativeText = texte
    a.runModal()
    exit(1)
}

let app = NSApplication.shared
let cible = mode == "pong" ? pongPath : jeuPath
let exe = mode == "pong" ? "/Contents/MacOS/Pong-3D" : "/Contents/MacOS/Bloc-Fugere-3D"
guard FileManager.default.isExecutableFile(atPath: cible + exe) else {
    log("introuvable : \(cible) (compilation en cours ?)")
    alerte("Le jeu n'est pas trouvé à :\n\(cible)\n\nUne compilation est peut-être en cours. Réessaie dans une minute.")
    fatalError()
}

let cfg = NSWorkspace.OpenConfiguration()
cfg.activates = true
cfg.createsNewApplicationInstance = false

/// Même nom que `HostLaunchRequest.notificationName` dans le jeu.
/// L'ancien nom `ca.blocfugeur.jeu.mode` sert seulement à la transition :
/// un processus déjà lancé sous l'ancien bundle id l'écoute encore.
func signalerJeu(_ modeDemande: String) {
    let info = ["mode": modeDemande]
    let centre = DistributedNotificationCenter.default()
    centre.postNotificationName(
        Notification.Name("ca.krackhead.blocfugere3d.mode"),
        object: nil,
        userInfo: info,
        deliverImmediately: true
    )
    centre.postNotificationName(
        Notification.Name("ca.blocfugeur.jeu.mode"),
        object: nil,
        userInfo: info,
        deliverImmediately: true
    )
}

let jeuDejaOuvert = !NSRunningApplication.runningApplications(withBundleIdentifier: jeuID).isEmpty
    || !NSRunningApplication.runningApplications(withBundleIdentifier: "ca.blocfugeur.jeu").isEmpty
let forcerNouvelle = env["BF_LANCEUR_NOUVELLE_INSTANCE"] == "1"

if mode == "gilligan" {
    if jeuDejaOuvert && !forcerNouvelle {
        // L'instance déjà ouverte bascule dans Tetris Gilligan (l'environnement
        // d'un openApplication n'est pas livré à un processus existant).
        signalerJeu("gilligan")
        log("jeu déjà ouvert : bascule Tetris Gilligan")
    } else {
        // Entrée directe dans Tetris Gilligan (intro comprise), sans simuler 6 appuis M
        // (cette simulation pouvait être cassée par un clic VOIX et ouvrir Pong 3D).
        cfg.environment = ["TG_START": "gilligan"]
        if jeuDejaOuvert { cfg.createsNewApplicationInstance = true }
        log("ouverture du jeu complet avec TG_START=gilligan (entrée Tetris Gilligan + intro)")
    }
} else if mode == "pong" {
    if jeuDejaOuvert && !forcerNouvelle {
        signalerJeu("pong")
        log("jeu déjà ouvert : couper l'audio hôte puis ouvrir Pong 3D")
    }
    log("ouverture de \(cible)")
} else {
    if jeuDejaOuvert && !forcerNouvelle {
        signalerJeu("jeu")
        log("jeu déjà ouvert : retour au jeu principal")
    }
    log("ouverture de \(cible)")
}

NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: cible), configuration: cfg) { running, err in
    if let err { log("erreur : \(err.localizedDescription)") ; DispatchQueue.main.async { alerte(err.localizedDescription) } ; return }
    log("ok pid=\(running?.processIdentifier ?? -1)")
    exit(0)
}
DispatchQueue.main.asyncAfter(deadline: .now() + 20) { log("délai dépassé"); exit(2) }
app.run()
