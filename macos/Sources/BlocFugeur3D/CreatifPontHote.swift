import CBlocFugeur
import Cocoa
import Foundation

extension GameView {
    /// Accroche minimale : charge les succès à côté des scores.
    func brancherCreatif() {
        creatif.brancher(dossierScores: bfScoresPath())
    }

    func creatifTouche(_ event: NSEvent) {
        guard gilligan == nil else { return }
        creatif.nourrirTouche(event)
    }

    func creatifEvenement(game: UnsafeMutablePointer<BfGame>, type: Int32) {
        creatif.noterEvenement(game: game, type: type)
    }

    /// Tic + overlay. N'intervient pas pendant Gilligan, l'intro glace ou l'intro vidéo.
    func creatifDecor(ui: inout InterfaceModel, game: UnsafeMutablePointer<BfGame>, snap: Snap, dt: Float) {
        if gilligan != nil { return }
        if iceIntro?.active == true || introHold { return }
        creatif.tic(game: game, dt: dt, phase: snap.phase)
        creatif.decorer(&ui, largeur: Float(drawableSize.width), hauteur: Float(drawableSize.height),
                        phase: snap.phase, score: snap.score, niveau: snap.level,
                        lignes: snap.lines, record: snap.best, pointScale: pointScale(),
                        hover: hover, focus: focusId, selectedCharacter: snap.selectedCharacter,
                        introWho: snap.introWho, speechWho: snap.speechWho,
                        optionsOuvert: sheet == .options || snap.optionsOpen)
    }

    func creatifSauverFin() {
        creatif.sauver()
    }
}
