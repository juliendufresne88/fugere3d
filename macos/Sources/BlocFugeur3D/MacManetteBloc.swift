import Foundation

/// Masques `BF_KEY_*` (core/include/blocfugeur.h), recopiés pour rester testable sans le cœur.
enum MacBlocTouche {
    static let gauche: UInt32 = 1 << 0
    static let droite: UInt32 = 1 << 1
    static let descente: UInt32 = 1 << 2
    static let horaire: UInt32 = 1 << 3
    static let antiHoraire: UInt32 = 1 << 4
    static let chute: UInt32 = 1 << 5
    static let pause: UInt32 = 1 << 7
    static let retour: UInt32 = 1 << 8
    static let ok: UInt32 = 1 << 9
    static let haut: UInt32 = 1 << 11
}

/// Phases `BF_PHASE_*`.
enum MacBlocPhase {
    static let titre: Int32 = 0
    static let intro: Int32 = 1
    static let partie: Int32 = 2
    static let pause: Int32 = 3
    static let fin: Int32 = 4
}

/// Instantané d'une manette, sans GameController.
struct MacManetteBlocPad: Equatable {
    var a = false
    var b = false
    var y = false
    var menu = false
    var haut = false
    var bas = false
    var gauche = false
    var droite = false
    var epauleDroite = false
    var gachetteDroite = false
    var stickX: Float = 0
    var stickY: Float = 0
}

/// Commandes d'une image pour le jeu principal Bloc-Fugeur 3D.
struct MacManetteBlocCadre: Equatable {
    /// Bits tenus (DAS gauche/droite, descente lente, directions de menu).
    var tenu: UInt32 = 0
    /// Fronts : rotation, chute, pause, et validation / retour hors partie.
    var impulsions: UInt32 = 0
    /// Hors partie : A active le bouton focalisé, comme Entrée.
    var activerFocusA = false
    /// Hors partie : B ferme liste STYLE, options, ou envoie Retour.
    var boutonB = false
}

/// Cartographie du jeu principal. En partie : A/B tournent, haut / R1 / RT chutent.
/// Dans les menus : A valide, B revient, le stick et le D-pad naviguent.
struct MacManetteBlocEtat: Equatable {
    var stickX = 0
    var stickY = 0
    var wasA = false
    var wasB = false
    var wasMenu = false
    var wasHard = false

    mutating func relacher() {
        stickX = 0
        stickY = 0
        wasA = false
        wasB = false
        wasMenu = false
        wasHard = false
    }

    /// Zone morte 0,5 et hystérésis 0,35, comme le poller Mac déjà en place.
    static func latchStick(_ v: Float, _ slot: inout Int) -> Int {
        let on: Float = 0.5
        let off: Float = 0.35
        if slot == 0 {
            if v >= on { slot = 1 }
            else if v <= -on { slot = -1 }
        } else if slot > 0 {
            if v <= -on { slot = -1 }
            else if v < off { slot = 0 }
        } else {
            if v >= on { slot = 1 }
            else if v > -off { slot = 0 }
        }
        return slot
    }

    mutating func cadrer(pad: MacManetteBlocPad, phase: Int32) -> MacManetteBlocCadre {
        let edgeA = pad.a && !wasA
        let edgeB = pad.b && !wasB
        let edgeMenu = pad.menu && !wasMenu
        wasA = pad.a
        wasB = pad.b
        wasMenu = pad.menu

        let dpx = (pad.droite ? 1 : 0) - (pad.gauche ? 1 : 0)
        let dpy = (pad.haut ? 1 : 0) - (pad.bas ? 1 : 0)
        let sx = Self.latchStick(pad.stickX, &stickX)
        let sy = Self.latchStick(pad.stickY, &stickY)
        var hx = dpx != 0 ? dpx : sx
        var hy = dpy != 0 ? dpy : sy
        if dpx == 0, dpy == 0, hx != 0, hy != 0 {
            if abs(pad.stickX) >= abs(pad.stickY) { hy = 0 } else { hx = 0 }
        }

        var cadre = MacManetteBlocCadre()
        if edgeMenu { cadre.impulsions |= MacBlocTouche.pause }

        if phase == MacBlocPhase.partie {
            if hx < 0 { cadre.tenu |= MacBlocTouche.gauche }
            if hx > 0 { cadre.tenu |= MacBlocTouche.droite }
            if hy < 0 { cadre.tenu |= MacBlocTouche.descente }
            let hard = pad.haut || pad.epauleDroite || pad.gachetteDroite || hy > 0
            let edgeHard = hard && !wasHard
            wasHard = hard
            if edgeA { cadre.impulsions |= MacBlocTouche.horaire }
            if edgeB { cadre.impulsions |= MacBlocTouche.antiHoraire }
            if edgeHard { cadre.impulsions |= MacBlocTouche.chute }
            return cadre
        }

        wasHard = pad.haut || pad.epauleDroite || pad.gachetteDroite || hy > 0
        if hx < 0 { cadre.tenu |= MacBlocTouche.gauche }
        if hx > 0 { cadre.tenu |= MacBlocTouche.droite }
        if hy > 0 { cadre.tenu |= MacBlocTouche.haut }
        if hy < 0 { cadre.tenu |= MacBlocTouche.descente }
        if edgeA {
            cadre.activerFocusA = true
            cadre.impulsions |= MacBlocTouche.ok
        }
        if edgeB { cadre.boutonB = true }
        return cadre
    }
}

/// État du poller du jeu principal. Un seul `GameView` à la fois.
@MainActor
enum MacManetteBlocRuntime {
    static var etat = MacManetteBlocEtat()
}
