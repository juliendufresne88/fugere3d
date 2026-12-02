import CoreGraphics
import Foundation

/// Machine d'états de l'interface Gilligan, sans AppKit ni moteur de jeu : entièrement testable.
public struct TgUiState: Equatable, Sendable {
    public var screen: TgUiScreen
    public var focus: Int
    public var musicOn: Bool
    public var cameFrom: TgUiScreen
    /// True une fois que JOUER / REJOUER a lancé une partie (le tick du cœur peut tourner).
    public var partieActive: Bool
    /// Indices dans les listes de Monsieur Bonheur (pause, naufrage, record, astuce).
    public var indexPause: Int
    public var indexNaufrage: Int
    public var indexRecord: Int
    public var indexAstuce: Int
    /// Réglages de l'écran Options (pas d'écriture fichier ici).
    public var options: TgOptions
    public var choixSons: TgChoixSons
    /// Ligne courante de l'écran Options (0..<lignes, dernière = bouton Retour).
    public var indexOption: Int
    /// Première ligne visible de l'écran Comment jouer.
    public var indexGuide: Int
    /// True si le guide a été ouvert depuis l'écran Options (Retour doit y ramener).
    public var guideDepuisOptions: Bool
    /// Manette branchée (glyphes d'aide). Déconnectée par défaut.
    public var manette: TgManetteEtat
    /// Défilement des crédits (en lignes, fractionnaire ; bouclé au dessin).
    public var defilementCredits: CGFloat = 0
    /// Première ligne visible de l'écran Succès.
    public var indexSucces: Int = 0
    /// Saisie du nom (3 lettres ou chiffres) au tableau des meilleurs scores, au naufrage.
    public var saisieNomActive: Bool = false
    public var saisieNom: String = ""

    public init(screen: TgUiScreen = .title, focus: Int = 0, musicOn: Bool = true, cameFrom: TgUiScreen = .title, partieActive: Bool = false, indexPause: Int = 0, indexNaufrage: Int = 0, indexRecord: Int = 0, indexAstuce: Int = 0, options: TgOptions = TgOptions(), choixSons: TgChoixSons = TgChoixSons(), indexGuide: Int = 0, guideDepuisOptions: Bool = false, manette: TgManetteEtat = .deconnectee) {
        self.screen = screen
        self.focus = 0
        self.musicOn = musicOn
        self.cameFrom = cameFrom
        self.partieActive = partieActive
        self.indexPause = indexPause
        self.indexNaufrage = indexNaufrage
        self.indexRecord = indexRecord
        self.indexAstuce = indexAstuce
        self.options = options
        self.choixSons = choixSons
        self.indexOption = 0
        self.indexGuide = max(0, indexGuide)
        self.guideDepuisOptions = guideDepuisOptions
        self.manette = manette
        clampFocus()
        self.focus = min(max(0, focus), max(0, buttons.count - 1))
    }

    public var buttons: [TgUiButton] { TgUiLayout.buttons(for: screen) }
    public var peutJouer: Bool { screen == .play && partieActive }

    public mutating func ouvrirTitre() {
        screen = .title
        partieActive = false
        cameFrom = .title
        focus = 0
    }

    public mutating func entrerPartie() {
        screen = .play
        partieActive = true
        cameFrom = .play
        focus = 0
    }

    public mutating func entrerPause() {
        guard screen == .play, partieActive else { return }
        screen = .pause
        cameFrom = .play
        focus = 0
    }

    /// Ajoute un caractère (A–Z, 0–9) au nom en cours ; 3 au maximum.
    public mutating func saisirCaractere(_ c: Character) {
        guard saisieNomActive, saisieNom.count < 3 else { return }
        let up = Character(String(c).uppercased())
        guard up.isASCII, up.isLetter || up.isNumber else { return }
        saisieNom.append(up)
    }

    public mutating func effacerCaractere() {
        guard saisieNomActive, !saisieNom.isEmpty else { return }
        saisieNom.removeLast()
    }

    public mutating func entrerNaufrage() {
        screen = .over
        partieActive = false
        cameFrom = .over
        focus = 0
    }

    @discardableResult
    public mutating func handle(_ cmd: TgUiCommand, layout: TgUiLayout? = nil) -> TgUiAction {
        switch cmd {
        case .up:
            if screen == .credits { defilementCredits = max(0, defilementCredits - 2); return .none }
            if screen == .succes { indexSucces = max(0, indexSucces - 1); return .none }
            if screen == .commentJouer { return scrollerGuide(-1) }
            if screen == .options { return bougerOptions(-1) }
            guard !buttons.isEmpty else { return .none }
            focus = (focus - 1 + buttons.count) % buttons.count
            return .none
        case .down:
            if screen == .credits { defilementCredits += 2; return .none }
            if screen == .succes { indexSucces = min(200, indexSucces + 1); return .none }
            if screen == .commentJouer { return scrollerGuide(1) }
            if screen == .options { return bougerOptions(1) }
            guard !buttons.isEmpty else { return .none }
            focus = (focus + 1) % buttons.count
            return .none
        case .left:
            return reglerOptions(-1)
        case .right:
            return reglerOptions(1)
        case .confirm:
            if screen == .options {
                if ligneOptionCourante == .commentJouer {
                    return ouvrirGuide(depuis: .options)
                }
                if let ligne = ligneOptionCourante {
                    options.regler(ligne, delta: 1)
                    return .none
                }
                return activate(.retour)
            }
            guard buttons.indices.contains(focus) else { return .none }
            return activate(buttons[focus])
        case .cancel:
            return cancel()
        case .pauseToggle:
            if screen == .play, partieActive {
                entrerPause()
                return .none
            }
            if screen == .pause {
                screen = .play
                focus = 0
                return .resume
            }
            return .none
        case .click(let p):
            if let layout, let id = layout.button(at: p) {
                if let i = buttons.firstIndex(of: id) { focus = i }
                return activate(id)
            }
            return .none
        }
    }

    public mutating func activate(_ id: TgUiButton) -> TgUiAction {
        switch id {
        case .jouer, .rejouer:
            entrerPartie()
            return .startGame
        case .credits:
            cameFrom = screen
            screen = .credits
            focus = 0
            return .none
        case .succes:
            cameFrom = screen
            screen = .succes
            indexSucces = 0
            focus = 0
            return .none
        case .options:
            cameFrom = screen
            screen = .options
            focus = 0
            indexOption = 0
            return .none
        case .commentJouer:
            return ouvrirGuide(depuis: screen)
        case .retour:
            if screen == .credits || screen == .succes || screen == .options || screen == .commentJouer {
                return fermerOverlay()
            }
            return .exitMode
        case .reprendre:
            screen = .play
            focus = 0
            return .resume
        case .titre:
            ouvrirTitre()
            return .none
        case .musique:
            musicOn.toggle()
            return .none
        }
    }

    private mutating func cancel() -> TgUiAction {
        if screen == .credits || screen == .succes || screen == .options || screen == .commentJouer { return fermerOverlay() }
        if screen == .pause {
            screen = .play
            focus = 0
            return .resume
        }
        /* Titre, partie, naufrage : Échap quitte le mode (comportement actuel de GilliganMode). */
        return .exitMode
    }

    private mutating func fermerOverlay() -> TgUiAction {
        if screen == .commentJouer, guideDepuisOptions {
            guideDepuisOptions = false
            screen = .options
            focus = 0
            indexOption = TgOptionLigne.commentJouer.rawValue
            return .none
        }
        /* Depuis la partie, on revient à la pause (pas de reprise silencieuse). */
        switch cameFrom {
        case .play, .pause: screen = .pause
        case .over: screen = .over
        case .options: screen = .options
        case .title, .credits, .succes, .commentJouer: screen = .title
        }
        focus = 0
        return .none
    }


    public var nombreLignesOptions: Int { TgOptionLigne.allCases.count + 1 /* Retour */ }

    public var ligneOptionCourante: TgOptionLigne? {
        let lignes = TgOptionLigne.allCases
        guard screen == .options, lignes.indices.contains(indexOption) else { return nil }
        return lignes[indexOption]
    }

    public var focusSurRetourOptions: Bool {
        screen == .options && indexOption >= TgOptionLigne.allCases.count
    }

    @discardableResult
    private mutating func bougerOptions(_ dir: Int) -> TgUiAction {
        let n = nombreLignesOptions
        indexOption = (indexOption + dir + n) % n
        if focusSurRetourOptions, let i = buttons.firstIndex(of: .retour) { focus = i }
        else { focus = 0 }
        return .none
    }

    @discardableResult
    private mutating func reglerOptions(_ delta: Int) -> TgUiAction {
        guard screen == .options, let ligne = ligneOptionCourante else { return .none }
        options.regler(ligne, delta: delta)
        return .none
    }

    @discardableResult
    private mutating func ouvrirGuide(depuis origine: TgUiScreen) -> TgUiAction {
        guideDepuisOptions = (origine == .options)
        if origine != .options && origine != .commentJouer {
            cameFrom = origine
        }
        screen = .commentJouer
        indexGuide = 0
        focus = 0
        return .none
    }

    @discardableResult
    private mutating func scrollerGuide(_ dir: Int) -> TgUiAction {
        indexGuide = min(400, max(0, indexGuide + dir))
        return .none
    }

    private mutating func clampFocus() {
        if buttons.isEmpty { focus = 0; return }
        if focus < 0 { focus = 0 }
        if focus >= buttons.count { focus = buttons.count - 1 }
    }
}
