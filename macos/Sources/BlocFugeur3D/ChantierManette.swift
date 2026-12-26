import Foundation

/// Logique Mode Chantier testable sans AppKit : boutons d'overlay, focus, manette.
/// La partie réutilise `MacManetteBlocEtat` : R1 / RT / haut = chute rapide.
enum ChantierManette {
    static let briefGo = "chantier-brief-go"
    static let briefBack = "chantier-brief-back"
    static let next = "chantier-next"
    static let retry = "chantier-retry"
    static let list = "chantier-list"
    static let back = "chantier-back"

    static func boutonsBriefing() -> [String] {
        [briefGo, briefBack]
    }

    static func boutonsResultat(won: Bool) -> [String] {
        won ? [next, retry, list] : [retry, list]
    }

    static func boutonsPlans(_ ouverts: [Int]) -> [String] {
        ouverts.map { "chantier-lv-\($0)" } + [back]
    }

    static func boutonsVisibles(
        briefing: Bool,
        result: Bool,
        won: Bool,
        select: Bool,
        plansOuverts: [Int]
    ) -> [String] {
        if briefing { return boutonsBriefing() }
        if result { return boutonsResultat(won: won) }
        if select { return boutonsPlans(plansOuverts) }
        return []
    }

    static func idsUniques(_ ids: [String]) -> Bool {
        Set(ids).count == ids.count
    }

    /// Overlay consignes : n'importe quelle direction bascule COMMENCER / LES PLANS.
    static func deplacerFocusBriefing(_ focus: String?, dx: Int, dy: Int) -> String {
        if dx != 0 || dy != 0 {
            return focus == briefGo ? briefBack : briefGo
        }
        return focus ?? briefGo
    }

    /// Overlay de fin : cycle uniquement les identifiants visibles, sans doublon.
    static func deplacerFocusResultat(focus: String?, won: Bool, dx: Int, dy: Int) -> String {
        let visibles = boutonsResultat(won: won)
        var i = visibles.firstIndex(of: focus ?? "") ?? 0
        if dx < 0 || dy < 0 { i = (i + visibles.count - 1) % visibles.count }
        if dx > 0 || dy > 0 { i = (i + 1) % visibles.count }
        return visibles[i]
    }

    /// Overlay chantier : A valide, B revient, stick et D-pad naviguent. Pas de rotation.
    static func cadrerOverlay(etat: inout MacManetteBlocEtat, pad: MacManetteBlocPad) -> MacManetteBlocCadre {
        etat.cadrer(pad: pad, phase: MacBlocPhase.titre)
    }

    /// Partie chantier : A/B tournent, haut / R1 / RT déclenchent la chute rapide.
    static func cadrerJeu(etat: inout MacManetteBlocEtat, pad: MacManetteBlocPad, pause: Bool) -> MacManetteBlocCadre {
        etat.cadrer(pad: pad, phase: pause ? MacBlocPhase.pause : MacBlocPhase.partie)
    }

    static func navigation(tenu: UInt32) -> (dx: Int, dy: Int)? {
        if tenu & MacBlocTouche.gauche != 0 { return (-1, 0) }
        if tenu & MacBlocTouche.droite != 0 { return (1, 0) }
        if tenu & MacBlocTouche.haut != 0 { return (0, -1) }
        if tenu & MacBlocTouche.descente != 0 { return (0, 1) }
        return nil
    }
}
