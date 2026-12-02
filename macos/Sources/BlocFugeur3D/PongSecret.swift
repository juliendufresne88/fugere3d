import Foundation

/// Secret caché : 5 clics souris consécutifs sur le bouton VOIX lancent Pong 3D (app embarquée).
/// Logique pure (sans AppKit) pour être testable en ligne de commande : voir tests-pong-secret/main.swift.
struct PongVoiceSecret {
    static let clicsRequis = 5
    static let fenetre: Double = 0.8          // secondes max entre deux clics consécutifs

    enum Issue: Equatable {
        case basculer                          // clic normal : le bouton VOIX bascule comme avant
        case lancer(restaurerVoix: Bool)       // 5e clic : lancer Pong, remettre la voix dans son état d'avant la série
    }

    private(set) var compte = 0
    private var dernier: Double = -1000
    private var voixAvant = true

    /// Un clic souris sur VOIX. `voixActuelle` = état AVANT ce clic.
    mutating func clic(maintenant: Double, voixActuelle: Bool) -> Issue {
        if maintenant - dernier > Self.fenetre { compte = 0 }
        if compte == 0 { voixAvant = voixActuelle }
        compte += 1
        dernier = maintenant
        if compte >= Self.clicsRequis {
            compte = 0
            return .lancer(restaurerVoix: voixAvant)
        }
        return .basculer
    }

    /// Tout autre clic, touche, changement d'écran ou VOIX au clavier : la série est cassée.
    mutating func casser() { compte = 0 }
}

enum PongEmbarque {
    /// Emplacement de l'app Pong 3D embarquée : Contents/Resources/Pong3D/Pong 3D.app.
    static func url(resources: URL?) -> URL? {
        resources?.appendingPathComponent("Pong3D").appendingPathComponent("Pong 3D.app")
    }
    static func existe(resources: URL?) -> Bool {
        guard let u = url(resources: resources) else { return false }
        var dir: ObjCBool = false
        return FileManager.default.fileExists(atPath: u.appendingPathComponent("Contents/MacOS/Pong-3D").path, isDirectory: &dir) && !dir.boolValue
    }
}
