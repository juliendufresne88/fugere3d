// Lanceur léger : ouvre toujours la dernière version compilée dans staging-complet.
// Mode lu dans Info.plist (BFLanceurMode) : jeu | gilligan | pong.
import AppKit

let home = FileManager.default.homeDirectoryForCurrentUser.path
let jeuPath = home + "/BlocFugeur3D-complet-20261130/macos/staging-complet/Bloc Fugeur 3D.app"
let pongPath = jeuPath + "/Contents/Resources/Pong3D/Pong 3D.app"
let jeuID = "ca.blocfugeur.jeu"
let mode = (Bundle.main.object(forInfoDictionaryKey: "BFLanceurMode") as? String) ?? "jeu"
let env = ProcessInfo.processInfo.environment

func log(_ s: String) {
    let line = "\(ISO8601DateFormatter().string(from: Date())) [\(mode)] \(s)\n"
    let url = URL(fileURLWithPath: home + "/Library/Logs/BlocFugeur-lanceurs.log")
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
let exe = mode == "pong" ? "/Contents/MacOS/Pong-3D" : "/Contents/MacOS/Bloc-Fugeur-3D"
guard FileManager.default.isExecutableFile(atPath: cible + exe) else {
    log("introuvable : \(cible) (compilation en cours ?)")
    alerte("Le jeu n'est pas trouvé à :\n\(cible)\n\nUne compilation est peut-être en cours. Réessaie dans une minute.")
    fatalError()
}

let cfg = NSWorkspace.OpenConfiguration()
cfg.activates = true
cfg.createsNewApplicationInstance = false

if mode == "gilligan" {
    let dejaOuvert = !NSRunningApplication.runningApplications(withBundleIdentifier: jeuID).isEmpty
    if dejaOuvert && env["BF_LANCEUR_NOUVELLE_INSTANCE"] != "1" {
        // Jeu déjà ouvert : on le ramène devant (pas de 2e copie).
        log("jeu déjà ouvert : mise au premier plan seulement")
    } else {
        // Entrée directe dans Tetris Guiliam (intro comprise), sans simuler 6 appuis M
        // (cette simulation pouvait être cassée par un clic VOIX et ouvrir Pong 3D).
        cfg.environment = ["TG_START": "guiliam"]
        if dejaOuvert { cfg.createsNewApplicationInstance = true }
        log("ouverture du jeu complet avec TG_START=guiliam (entrée Tetris Guiliam + intro)")
    }
} else {
    log("ouverture de \(cible)")
}

NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: cible), configuration: cfg) { running, err in
    if let err { log("erreur : \(err.localizedDescription)") ; DispatchQueue.main.async { alerte(err.localizedDescription) } ; return }
    log("ok pid=\(running?.processIdentifier ?? -1)")
    exit(0)
}
DispatchQueue.main.asyncAfter(deadline: .now() + 20) { log("délai dépassé"); exit(2) }
app.run()
