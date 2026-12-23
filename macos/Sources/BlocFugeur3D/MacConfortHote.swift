import CBlocFugeur
import Cocoa
import Foundation

/// Accroches minimales du confort Mac. N'intervient pas pendant Gilligan,
/// le staging, ni les intros. Manette, silence de pause et textes créatifs restent ailleurs.
extension GameView {
    func brancherConfortMac() {
        MacConfortRuntime.préparer(hôte: self)
    }

    /// `true` si la touche a été consommée (bascule plein écran).
    func confortMacTouche(_ event: NSEvent) -> Bool {
        MacConfortRuntime.touche(event, hôte: self)
    }

    func appliquerConfortMac() {
        MacConfortRuntime.appliquer(hôte: self)
    }

    func pauseLisibleDecor(_ ui: inout InterfaceModel, snap: Snap) {
        MacConfortRuntime.pauseLisible(&ui, hôte: self, snap: snap)
    }

    func restaurerPleinEcranDansJeu() {
        MacConfortRuntime.restaurerDrapeau(hôte: self)
    }
}

@MainActor
enum MacConfortRuntime {
    private static var vouluPlein = true
    private static var appliquéPlein = true
    private static var sauvé = MacOptionsSnapshot.vide
    private static var branché = false

    static func préparer(hôte: GameView) {
        if staging { return }
        guard let game = hôte.game else { return }
        let app = NSApp.delegate as? AppDelegate
        let déjàPlein = app?.isTrueFullscreen == true
        var o = BfOptions()
        bf_options_default(&o)
        let lu = bf_options_load(hôte.bfOptionsPath(), &o) != 0
        let aligné = UserDefaults.standard.bool(forKey: MacPleinEcran.cléAligné)
        vouluPlein = MacPleinEcran.veutPleinEcranAuChargement(
            déjàAligné: aligné,
            fichierLu: lu,
            fullSauvé: o.fullscreen != 0,
            lancementDéjàPleinÉcran: déjàPlein
        )
        appliquerFenêtre(vouluPlein)
        écrireDrapeau(game, vouluPlein)
        UserDefaults.standard.set(true, forKey: MacPleinEcran.cléAligné)
        sauvé = lire(game)
        /* Première passe : le fichier Mac historique a `full 0` alors que la
           fenêtre est en plein écran. On aligne le fichier tout de suite. */
        hôte.saveBfOptions()
        sauvé = lire(game)
        appliquéPlein = vouluPlein
        branché = true
    }

    static func touche(_ event: NSEvent, hôte: GameView) -> Bool {
        if staging { return false }
        if hôte.gilligan != nil { return false }
        let flags = event.modifierFlags
        guard MacPleinEcran.estToucheBascule(
            keyCode: event.keyCode,
            command: flags.contains(.command),
            control: flags.contains(.control),
            option: flags.contains(.option),
            repeatKey: event.isARepeat
        ) else { return false }
        basculer(hôte: hôte)
        return true
    }

    static func appliquer(hôte: GameView) {
        if staging { return }
        guard branché, hôte.gilligan == nil, let game = hôte.game else { return }
        if hôte.iceIntro?.active == true || hôte.introHold {
            restaurerDrapeau(hôte: hôte)
            sauverSiChangé(hôte)
            return
        }
        /* `MusicBus.apply` remet `fullscreen` à 0 : on rétablit le drapeau avant toute lecture. */
        restaurerDrapeau(hôte: hôte)
        let app = NSApp.delegate as? AppDelegate
        /* Échap hors partie quitte déjà le plein écran Mac : on suit la fenêtre. */
        if let app, app.isTrueFullscreen != appliquéPlein {
            vouluPlein = app.isTrueFullscreen
            appliquéPlein = app.isTrueFullscreen
        }
        if vouluPlein != appliquéPlein {
            appliquerFenêtre(vouluPlein)
            appliquéPlein = vouluPlein
        }
        écrireDrapeau(game, vouluPlein)
        sauverSiChangé(hôte)
    }

    static func pauseLisible(_ ui: inout InterfaceModel, hôte: GameView, snap: Snap) {
        if hôte.gilligan != nil { return }
        if hôte.iceIntro?.active == true || hôte.introHold { return }
        let options = hôte.sheet == .options || snap.optionsOpen
        guard MacPauseLisible.doitRenforcer(
            phase: snap.phase,
            optionsOuvert: options,
            styleOuvert: snap.styleDdOpen
        ) else { return }
        MacPauseLisible.renforcer(
            &ui,
            largeur: Float(hôte.drawableSize.width),
            hauteur: Float(hôte.drawableSize.height),
            titre: snap.pauseTitle,
            pointScale: hôte.pointScale()
        )
    }

    static func restaurerDrapeau(hôte: GameView) {
        guard let game = hôte.game else { return }
        écrireDrapeau(game, vouluPlein)
    }

    private static var staging: Bool {
        let dir = ProcessInfo.processInfo.environment["BF_STAGING_CAPTURE"]
        return dir != nil && !(dir!.isEmpty)
    }

    private static func basculer(hôte: GameView) {
        vouluPlein = MacPleinEcran.basculer(vouluPlein)
        appliquerFenêtre(vouluPlein)
        appliquéPlein = vouluPlein
        restaurerDrapeau(hôte: hôte)
        sauverSiChangé(hôte)
    }

    private static func appliquerFenêtre(_ plein: Bool) {
        guard let app = NSApp.delegate as? AppDelegate else { return }
        if plein {
            if !app.isTrueFullscreen { app.enterTrueFullscreen(show: true) }
        } else if app.isTrueFullscreen {
            app.leaveTrueFullscreen()
        }
    }

    private static func écrireDrapeau(_ game: UnsafeMutablePointer<BfGame>, _ plein: Bool) {
        var o = BfOptions()
        bf_game_read_options(game, &o)
        let bit: Int32 = plein ? 1 : 0
        if o.fullscreen == bit { return }
        o.fullscreen = bit
        bf_game_apply_options(game, &o)
    }

    private static func lire(_ game: UnsafeMutablePointer<BfGame>) -> MacOptionsSnapshot {
        var o = BfOptions()
        bf_game_read_options(game, &o)
        return MacOptionsSnapshot(
            musicOn: o.music_on,
            style: o.style,
            voiceOn: o.voice_on,
            volume: o.volume,
            fullscreen: o.fullscreen,
            character: o.selected_character
        )
    }

    private static func sauverSiChangé(_ hôte: GameView) {
        guard let game = hôte.game else { return }
        restaurerDrapeau(hôte: hôte)
        let actuel = lire(game)
        guard MacOptionsSauve.aChangé(actuel, depuis: sauvé) else { return }
        hôte.saveBfOptions()
        sauvé = actuel
    }
}
