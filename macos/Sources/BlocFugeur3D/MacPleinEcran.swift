import Foundation

/// Plein écran Mac aligné sur Windows (F11 / Alt+Entrée, drapeau `full`).
/// Le lancement Mac en plein écran sans bordure existe déjà : ce module ne le
/// réécrit pas. Il ajoute la bascule, le suivi du drapeau du cœur, et la
/// relecture du choix sauvé après la première passe d'alignement.
enum MacPleinEcran {
    static let f11: UInt16 = 103
    static let retour: UInt16 = 36
    static let pavéEntrée: UInt16 = 76
    static let toucheF: UInt16 = 3
    static let cléAligné = "blocfugeur.pleinEcranAligne"

    /// `true` si l'événement doit basculer le plein écran, comme F11 / Alt+Entrée sous Windows.
    /// Ctrl+Cmd+F est l'équivalent Mac courant ; il n'existait pas encore ici.
    static func estToucheBascule(
        keyCode: UInt16,
        command: Bool,
        control: Bool,
        option: Bool,
        repeatKey: Bool
    ) -> Bool {
        if repeatKey { return false }
        if keyCode == f11 { return true }
        if (keyCode == retour || keyCode == pavéEntrée) && option { return true }
        if keyCode == toucheF && command && control { return true }
        return false
    }

    /// Premier lancement de ce module : on garde le plein écran Mac déjà en place.
    /// Ensuite, le fichier d'options (`full`) décide, comme sous Windows.
    /// Les anciens `options.txt` Mac écrivaient toujours `full 0` : on ne s'en sert
    /// qu'après l'alignement, pour ne pas quitter le plein écran au premier lancement.
    static func veutPleinEcranAuChargement(
        déjàAligné: Bool,
        fichierLu: Bool,
        fullSauvé: Bool,
        lancementDéjàPleinÉcran: Bool
    ) -> Bool {
        if !déjàAligné { return lancementDéjàPleinÉcran }
        if fichierLu { return fullSauvé }
        return lancementDéjàPleinÉcran
    }

    static func basculer(_ actuel: Bool) -> Bool { !actuel }
}
