import AppKit
import CBlocFugeur
import Foundation
import GameController

/// Navigation et jeu du Mode Chantier. Réutilise la cartographie MacManetteBloc
/// d'Odin : un seul état de manette, pas de second poller GameController.
@MainActor
final class ChantierSaisie {
    static let shared = ChantierSaisie()

    weak var host: ChantierHost?
    private var keyMonitor: Any?
    private var lastStamp: CFTimeInterval = 0
    private var wasA = false
    private var wasB = false
    private var wasStart = false
    private var wasUp = false
    private var wasHard = false
    private var lastPadHeld: UInt32 = 0

    func demarrer(host: ChantierHost) {
        self.host = host
        installerClavier()
    }

    /// Appelé depuis `ChantierHost.frozen`, lu par App.swift juste avant le tick.
    /// Recolle la manette déjà lue par le poller existant, sans relire GameController.
    func avantTickSiBesoin() {
        let now = CACurrentMediaTime()
        if now - lastStamp < 0.0005 { return }
        lastStamp = now
        guard let host, let view = Self.gameView() else { return }
        if host.overlayOpen {
            appliquerMenu(host: host, view: view)
            return
        }
        if host.playing {
            appliquerJeu(view: view)
            return
        }
        relacherBords(view)
    }

    /// Chemin complet prévu pour le crochet App.swift : lit la manette via
    /// MacManetteBlocHote et cadre avec MacManetteBlocRuntime, comme la PR #16.
    func appliquerCadreOdin(view: GameView, pad: GCExtendedGamepad) -> Bool {
        guard let host else { return false }
        MacManetteBlocHote.preparerDecouverte()
        let snap = MacManetteBlocHote.lire(pad)
        if host.overlayOpen {
            let cadre = MacManetteBlocRuntime.etat.cadrer(pad: snap, phase: MacBlocPhase.titre)
            view.padHeld = 0
            if cadre.tenu != lastPadHeld {
                naviguer(host: host, tenu: cadre.tenu)
            }
            lastPadHeld = cadre.tenu
            if cadre.activerFocusA { confirmer(host: host, view: view) }
            if cadre.boutonB { reculer(host: host, view: view) }
            view.focusId = host.focusBouton
            return true
        }
        if host.playing {
            let phase = view.lastPhase == BF_PHASE_PAUSE ? MacBlocPhase.pause : MacBlocPhase.partie
            let cadre = MacManetteBlocRuntime.etat.cadrer(pad: snap, phase: phase)
            if phase == MacBlocPhase.partie {
                view.padHeld = cadre.tenu
                if cadre.impulsions != 0 { view.pulse |= cadre.impulsions }
                view.focusId = nil
            } else {
                view.padHeld = cadre.tenu
                if cadre.impulsions != 0 { view.pulse |= cadre.impulsions }
            }
            return true
        }
        return false
    }

    func trouverVue() -> GameView? { Self.gameView() }

    /// Évite qu'un A encore enfoncé, après COMMENCER, tourne la pièce dès la première image.
    func noterEtatManette() {
        guard let view = Self.gameView() else { return }
        wasA = view.padWasA
        wasB = view.padWasB
        wasStart = view.padWasStart
        wasUp = (view.padHeld & UInt32(BF_KEY_UP)) != 0
        wasHard = (view.pulse & UInt32(BF_KEY_HARD)) != 0
        lastPadHeld = view.padHeld
    }

    private func appliquerMenu(host: ChantierHost, view: GameView) {
        if host.focusBouton == nil { host.assurerFocus() }
        view.focusId = host.focusBouton
        let tenu = view.padHeld
        if tenu != 0, tenu != lastPadHeld {
            naviguer(host: host, tenu: tenu)
        }
        lastPadHeld = tenu
        view.padHeld = 0

        /* En phase PLAY, le poller Odin traite A / B / Haut comme des commandes de pièce.
           Les overlays chantier (consignes, fin) doivent quand même les lire comme menu. */
        if view.lastPhase == Int32(BF_PHASE_PLAY) {
            let hard = (view.pulse & UInt32(BF_KEY_HARD)) != 0
            if hard && !wasHard { host.deplacerFocus(dx: 0, dy: -1) }
            wasHard = hard
            if view.padWasA && !wasA { confirmer(host: host, view: view) }
        } else {
            /* Hors partie, A est déjà traité par App.swift : focus chantier + fire(focusId). */
            wasHard = false
        }

        let b = view.padWasB
        let start = view.padWasStart
        if b && !wasB { reculer(host: host, view: view) }
        if start && !wasStart { reculer(host: host, view: view) }
        wasA = view.padWasA
        wasB = b
        wasStart = start
        wasUp = false
        view.pulse &= ~(UInt32(BF_KEY_ROT_CW) | UInt32(BF_KEY_ROT_CCW) | UInt32(BF_KEY_HARD) | UInt32(BF_KEY_OK))
    }

    private func appliquerJeu(view: GameView) {
        /* App.swift applique déjà la cartographie MacManetteBloc en partie.
           On évite seulement qu'un focus HUD vole le A, sans retraduire A / B. */
        view.focusId = nil
        wasA = view.padWasA
        wasB = view.padWasB
        wasStart = view.padWasStart
        wasUp = (view.padHeld & UInt32(BF_KEY_UP)) != 0
        wasHard = (view.pulse & UInt32(BF_KEY_HARD)) != 0
        lastPadHeld = view.padHeld
    }

    private func relacherBords(_ view: GameView) {
        wasA = view.padWasA
        wasB = view.padWasB
        wasStart = view.padWasStart
        wasUp = (view.padHeld & UInt32(BF_KEY_UP)) != 0
        wasHard = (view.pulse & UInt32(BF_KEY_HARD)) != 0
        lastPadHeld = view.padHeld
    }

    private func naviguer(host: ChantierHost, tenu: UInt32) {
        if tenu & UInt32(BF_KEY_LEFT) != 0 { host.deplacerFocus(dx: -1, dy: 0) }
        else if tenu & UInt32(BF_KEY_RIGHT) != 0 { host.deplacerFocus(dx: 1, dy: 0) }
        else if tenu & UInt32(BF_KEY_UP) != 0 { host.deplacerFocus(dx: 0, dy: -1) }
        else if tenu & UInt32(BF_KEY_SOFT) != 0 { host.deplacerFocus(dx: 0, dy: 1) }
    }

    private func confirmer(host: ChantierHost, view: GameView) {
        host.assurerFocus()
        guard let id = host.focusBouton else { return }
        _ = host.handleFire(id, game: view.game)
        view.focusId = host.focusBouton
    }

    private func reculer(host: ChantierHost, view: GameView) {
        if host.briefingOpen {
            host.fermerConsigne()
        } else if host.resultOpen {
            host.openSelect()
            if let game = view.game { bf_game_click(game, Int32(BF_HIT_MENU)) }
        } else if host.selectOpen {
            host.closeSelect()
            host.abandonToTitle()
            if let game = view.game { bf_game_click(game, Int32(BF_HIT_MENU)) }
        }
        view.focusId = host.focusBouton
    }

    private func installerClavier() {
        if keyMonitor != nil { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] ev in
            guard let self, let host = self.host, host.overlayOpen else { return ev }
            if ev.modifierFlags.contains(.command) { return ev }
            if ev.isARepeat, ![123, 124, 125, 126, 0, 1, 2, 13].contains(ev.keyCode) { return nil }
            switch ev.keyCode {
            case 123, 0: host.deplacerFocus(dx: -1, dy: 0)
            case 124, 2: host.deplacerFocus(dx: 1, dy: 0)
            case 126, 13: host.deplacerFocus(dx: 0, dy: -1)
            case 125, 1: host.deplacerFocus(dx: 0, dy: 1)
            case 48:
                host.deplacerFocus(dx: ev.modifierFlags.contains(.shift) ? -1 : 1, dy: 0)
            case 36, 76, 49:
                host.assurerFocus()
                if let id = host.focusBouton, let view = self.trouverVue() {
                    _ = host.handleFire(id, game: view.game)
                    view.focusId = host.focusBouton
                }
            case 53:
                if let view = self.trouverVue() { self.reculer(host: host, view: view) }
            default:
                break
            }
            return nil
        }
    }

    private static func gameView() -> GameView? {
        for window in NSApp.windows {
            if let view = window.contentView as? GameView { return view }
        }
        return (NSApp.delegate as? AppDelegate)?.view
    }
}

extension GameView {
    /// Crochet prévu pour App.swift : si le chantier prend la manette, le poller
    /// existant n'a plus à retraduire A / B / R1 / RT.
    func pollerManetteChantier(_ pad: GCExtendedGamepad) -> Bool {
        ChantierSaisie.shared.appliquerCadreOdin(view: self, pad: pad)
    }
}
