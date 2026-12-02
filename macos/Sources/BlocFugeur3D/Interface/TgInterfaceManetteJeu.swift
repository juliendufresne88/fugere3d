// Tetris Gilligan 3D — commandes de pièce à la manette (étape 6).
// Aucun import GameController : les tests n'ont pas besoin de matériel.
// Les masques reprennent exactement TG_K_* (gilligan.h) pour alimenter keysMask() → tg_tick.

import Foundation

/// Masques identiques à `TG_K_*` (core/include/gilligan.h) : même point d'entrée que le clavier.
public enum TgManetteJeuMasque {
    public static let gauche: UInt32 = 1       // TG_K_LEFT
    public static let droite: UInt32 = 2       // TG_K_RIGHT
    public static let descente: UInt32 = 4     // TG_K_SOFT
    public static let horaire: UInt32 = 8      // TG_K_CW
    public static let antiHoraire: UInt32 = 16 // TG_K_CCW
    public static let chuteRapide: UInt32 = 32 // TG_K_FAST
}

public enum TgManetteJeuCommande: String, Equatable, Sendable, CaseIterable {
    case gauche, droite, descente, rotationHoraire, rotationAnti, chuteRapide, pause
}

/// Profils DAS/ARR (délai d'auto-déplacement / Auto-Repeat Rate) pour gauche-droite.
/// Le cœur NES fixe 16 puis 6 images ; ici on pulse le masque pour rester configurable
/// sans dupliquer `try_move` et sans empiler un second DAS tenu.
public enum TgDasProfil: String, Equatable, Sendable, CaseIterable {
    case lent, normal, rapide

    /// Équivalent NES : 16 images à 60 Hz.
    public static let delaiNormal: TimeInterval = 16.0 / 60.0
    /// Équivalent NES : 6 images à 60 Hz.
    public static let intervalleNormal: TimeInterval = 6.0 / 60.0

    public var delai: TimeInterval {
        switch self {
        case .lent: return 0.40
        case .normal: return Self.delaiNormal
        case .rapide: return 0.12
        }
    }

    public var intervalle: TimeInterval {
        switch self {
        case .lent: return 0.16
        case .normal: return Self.intervalleNormal
        case .rapide: return 0.05
        }
    }
}

public enum TgManetteJeuCartographie {
    /// En partie seulement : Cross/A = rotation horaire, Circle/B = anti-horaire.
    /// Dans les menus, l'étape 5 conserve valider / retour.
    public static func commandePartie(_ bouton: TgManetteBouton) -> TgManetteJeuCommande? {
        switch bouton {
        case .valider: return .rotationHoraire
        case .retour: return .rotationAnti
        case .pause: return .pause
        case .haut: return .chuteRapide
        case .bas: return .descente
        case .gauche: return .gauche
        case .droite: return .droite
        case .triangleOuY: return nil
        }
    }

    public static func masque(_ cmd: TgManetteJeuCommande) -> UInt32 {
        switch cmd {
        case .gauche: return TgManetteJeuMasque.gauche
        case .droite: return TgManetteJeuMasque.droite
        case .descente: return TgManetteJeuMasque.descente
        case .rotationHoraire: return TgManetteJeuMasque.horaire
        case .rotationAnti: return TgManetteJeuMasque.antiHoraire
        case .chuteRapide: return TgManetteJeuMasque.chuteRapide
        case .pause: return 0
        }
    }
}

public struct TgManetteDas: Equatable, Sendable {
    public var profil: TgDasProfil
    public var zoneMorte: Float
    public var direction: Int
    public var depuis: TimeInterval
    public var dejaRepete: Bool

    public init(
        profil: TgDasProfil = .normal,
        zoneMorte: Float = TgManetteRepetition.zoneMorteDefaut,
        direction: Int = 0,
        depuis: TimeInterval = 0,
        dejaRepete: Bool = false
    ) {
        self.profil = profil
        self.zoneMorte = zoneMorte
        self.direction = direction
        self.depuis = depuis
        self.dejaRepete = dejaRepete
    }

    /// D-pad prioritaire sur le stick.  -1 gauche, +1 droite, 0 neutre.
    public func axeHorizontal(axeX: Float, dpadGauche: Bool, dpadDroite: Bool) -> Int {
        if dpadGauche && !dpadDroite { return -1 }
        if dpadDroite && !dpadGauche { return 1 }
        if dpadGauche && dpadDroite { return 0 }
        if axeX >= zoneMorte { return 1 }
        if axeX <= -zoneMorte { return -1 }
        return 0
    }

    /// Premier coup immédiat, puis `profil.delai` (DAS), puis `profil.intervalle` (ARR).
    /// Horloge fournie par l'appelant (vraie ou fictive pour les tests).
    public mutating func suivre(
        axeX: Float,
        dpadGauche: Bool,
        dpadDroite: Bool,
        maintenant: TimeInterval
    ) -> UInt32 {
        let dir = axeHorizontal(axeX: axeX, dpadGauche: dpadGauche, dpadDroite: dpadDroite)
        if dir == 0 {
            direction = 0
            dejaRepete = false
            return 0
        }
        let bit: UInt32 = dir < 0 ? TgManetteJeuMasque.gauche : TgManetteJeuMasque.droite
        if dir != direction {
            direction = dir
            depuis = maintenant
            dejaRepete = false
            return bit
        }
        let dt = maintenant - depuis
        if !dejaRepete {
            if dt + 0.000_001 >= profil.delai {
                depuis = maintenant
                dejaRepete = true
                return bit
            }
            return 0
        }
        if dt + 0.000_001 >= profil.intervalle {
            depuis = maintenant
            return bit
        }
        return 0
    }
}

public struct TgManetteJeuCadre: Equatable, Sendable {
    public var masqueMaintenu: UInt32
    public var impulsion: UInt32
    public var pause: Bool

    public init(masqueMaintenu: UInt32 = 0, impulsion: UInt32 = 0, pause: Bool = false) {
        self.masqueMaintenu = masqueMaintenu
        self.impulsion = impulsion
        self.pause = pause
    }
}

/// Traduit l'état pad en masques TG_K_* (partie) sans logique de pièce.
public struct TgManetteJeuSaisie: Equatable, Sendable {
    public var das: TgManetteDas
    public var precedents: Set<TgManetteJeuCommande>

    public init(das: TgManetteDas = TgManetteDas(), precedents: Set<TgManetteJeuCommande> = []) {
        self.das = das
        self.precedents = precedents
    }

    public mutating func cadrer(
        maintenus: Set<TgManetteBouton>,
        axeX: Float = 0,
        axeY: Float = 0,
        epauleDroite: Bool = false,
        maintenant: TimeInterval
    ) -> TgManetteJeuCadre {
        let zm = das.zoneMorte
        let dpadHaut = maintenus.contains(.haut)
        let dpadBas = maintenus.contains(.bas)
        let stickHaut = axeY >= zm && abs(axeY) >= abs(axeX)
        let stickBas = axeY <= -zm && abs(axeY) >= abs(axeX)

        var masqueMaintenu: UInt32 = 0
        if dpadBas || (!dpadHaut && stickBas) {
            masqueMaintenu |= TgManetteJeuMasque.descente
        }

        var impulsion = das.suivre(
            axeX: axeX,
            dpadGauche: maintenus.contains(.gauche),
            dpadDroite: maintenus.contains(.droite),
            maintenant: maintenant
        )

        var courants = Set<TgManetteJeuCommande>()
        if maintenus.contains(.valider) { courants.insert(.rotationHoraire) }
        if maintenus.contains(.retour) { courants.insert(.rotationAnti) }
        if maintenus.contains(.pause) { courants.insert(.pause) }
        if dpadHaut || epauleDroite || (!dpadBas && stickHaut) {
            courants.insert(.chuteRapide)
        }
        let fronts = courants.subtracting(precedents)
        precedents = courants
        if fronts.contains(.rotationHoraire) { impulsion |= TgManetteJeuMasque.horaire }
        if fronts.contains(.rotationAnti) { impulsion |= TgManetteJeuMasque.antiHoraire }
        if fronts.contains(.chuteRapide) { impulsion |= TgManetteJeuMasque.chuteRapide }

        return TgManetteJeuCadre(
            masqueMaintenu: masqueMaintenu,
            impulsion: impulsion,
            pause: fronts.contains(.pause)
        )
    }
}

public enum TgManetteHaptiqueEvenement: String, Equatable, Sendable {
    case aucun, leger, fort

    public static func pour(lignes: Int) -> TgManetteHaptiqueEvenement {
        if lignes >= 4 { return .fort }
        if lignes >= 1 { return .leger }
        return .aucun
    }
}

/// Plan haptique pur (pas de GameController) : le no-op est le comportement par défaut.
public struct TgManetteHaptiquePlan: Equatable, Sendable {
    public var evenement: TgManetteHaptiqueEvenement
    public var intensite: Float
    public var nettete: Float
    public var supporte: Bool
    public var vibrationActive: Bool

    public static func pour(lignes: Int, supporte: Bool = false, vibrationActive: Bool = true) -> TgManetteHaptiquePlan {
        let ev = TgManetteHaptiqueEvenement.pour(lignes: lignes)
        switch ev {
        case .aucun:
            return TgManetteHaptiquePlan(evenement: .aucun, intensite: 0, nettete: 0, supporte: false, vibrationActive: false)
        case .leger:
            return TgManetteHaptiquePlan(evenement: .leger, intensite: 0.35, nettete: 0.35, supporte: supporte, vibrationActive: vibrationActive)
        case .fort:
            return TgManetteHaptiquePlan(evenement: .fort, intensite: 0.90, nettete: 0.70, supporte: supporte, vibrationActive: vibrationActive)
        }
    }

    /// Sans moteur, sans manette, ou vibration coupée : no-op gracieux.
    public var doitJouer: Bool { evenement != .aucun && supporte && vibrationActive }
}


/// Source matérielle, y compris les boutons maintenant branchés (musique, intro, sortie).
public enum TgManetteSource: String, Equatable, Sendable, CaseIterable {
    case valider          // Cross / A
    case retour           // Circle / B
    case pause            // Options / Menu
    case haut, bas, gauche, droite
    case epauleDroite     // R1 / RB — lu en partie (chute rapide)
    case triangleOuY      // △ / Y — musique / secret 6×MUSIQUE
}

/// Politique △/Y : en mode Gilligan, même chose que M (`toggleMusicOnly`, pas de secret).
/// Sur le jeu principal, △/Y suit `musicPressed` (bascule + compteur 6×MUSIQUE).
public enum TgManetteMusiquePolitique {
    public static func compteLeSecret(enModeGilligan: Bool) -> Bool { !enModeGilligan }
}

/// Crochets manette maintenant exécutés : musique + secret, saut d'intro, sortie maintenue.
public enum TgManetteCrochet: String, Equatable, Sendable, CaseIterable {
    case musique              // △ / Y
    case secretMusique        // 6 appuis MUSIQUE
    case sauterIntro          // ✕ / A pendant l'intro
    case sortieMaintenue      // ○ / B tenu 1 s
}

/// Table unique, configurable, où les comportements réservés pourront être branchés.
public struct TgManetteTable: Equatable, Sendable {
    public var correspondance: [TgManetteCrochet: TgManetteSource]

    public static let partagee = TgManetteTable()

    public init(correspondance: [TgManetteCrochet: TgManetteSource] = [
        .musique: .triangleOuY,
        .secretMusique: .triangleOuY,
        .sauterIntro: .valider,
        .sortieMaintenue: .retour,
    ]) {
        self.correspondance = correspondance
    }

    public func source(de crochet: TgManetteCrochet) -> TgManetteSource? {
        correspondance[crochet]
    }

    /// Identifie le crochet associé à une source. N'exécute rien.
    public func crochet(source: TgManetteSource) -> TgManetteCrochet? {
        if correspondance[.musique] == source { return .musique }
        if correspondance[.sauterIntro] == source { return .sauterIntro }
        if correspondance[.sortieMaintenue] == source { return .sortieMaintenue }
        if correspondance[.secretMusique] == source { return .secretMusique }
        return nil
    }

    /// Point d'extension unique. Sans cible, indique seulement que le crochet est branché.
    /// Avec une cible, déclenche le même chemin que le clavier (musique + secret, `skipTransition`, sortie du mode).
    @MainActor
    @discardableResult
    public func executer(_ crochet: TgManetteCrochet, cible: TgManetteCrochetsCible? = nil) -> Bool {
        switch crochet {
        case .musique, .secretMusique:
            cible?.manetteMusique()
            return true
        case .sauterIntro:
            cible?.manetteSauterIntro()
            return true
        case .sortieMaintenue:
            cible?.manetteSortie()
            return true
        }
    }
}

/// Cible des crochets (GilliganView, GameView, ou une sonde de test).
@MainActor
public protocol TgManetteCrochetsCible: AnyObject {
    func manetteMusique()
    func manetteSauterIntro()
    func manetteSortie()
}

/// Résultat d'une image : crochets à exécuter, et boutons déjà consommés (ne pas les renvoyer à `ui.handle`).
public struct TgManetteCrochetsCadre: Equatable, Sendable {
    public var effets: [TgManetteCrochet]
    public var ignorerValider: Bool
    public var ignorerRetour: Bool

    public init(effets: [TgManetteCrochet] = [], ignorerValider: Bool = false, ignorerRetour: Bool = false) {
        self.effets = effets
        self.ignorerValider = ignorerValider
        self.ignorerRetour = ignorerRetour
    }
}

/// Suivi des fronts et du maintien ○/B 1 s sur le titre. Testable avec une horloge injectée, sans matériel.
public struct TgManetteCrochetsSaisie: Equatable, Sendable {
    public static let dureeSortie: TimeInterval = 1.0

    public var precedents: Set<TgManetteBouton>
    public var debutRetourTitre: TimeInterval?
    public var sortieDejaEmise: Bool

    public init(precedents: Set<TgManetteBouton> = [], debutRetourTitre: TimeInterval? = nil, sortieDejaEmise: Bool = false) {
        self.precedents = precedents
        self.debutRetourTitre = debutRetourTitre
        self.sortieDejaEmise = sortieDejaEmise
    }

    public func bouton(pour crochet: TgManetteCrochet, table: TgManetteTable) -> TgManetteBouton? {
        guard let source = table.source(de: crochet) else { return nil }
        switch source {
        case .valider: return .valider
        case .retour: return .retour
        case .pause: return .pause
        case .haut: return .haut
        case .bas: return .bas
        case .gauche: return .gauche
        case .droite: return .droite
        case .epauleDroite: return nil
        case .triangleOuY: return .triangleOuY
        }
    }

    public mutating func cadrer(
        maintenus: Set<TgManetteBouton>,
        ecran: TgUiScreen,
        enIntro: Bool,
        maintenant: TimeInterval,
        table: TgManetteTable = .partagee
    ) -> TgManetteCrochetsCadre {
        var effets: [TgManetteCrochet] = []
        let nouveaux = maintenus.subtracting(precedents)
        if let b = bouton(pour: .musique, table: table), nouveaux.contains(b) {
            effets.append(.musique)
        }
        let bValider = bouton(pour: .sauterIntro, table: table)
        var ignorerValider = false
        if enIntro, let bValider {
            ignorerValider = maintenus.contains(bValider)
            if nouveaux.contains(bValider) {
                effets.append(.sauterIntro)
            }
        }
        var ignorerRetour = false
        let bRetour = bouton(pour: .sortieMaintenue, table: table)
        if ecran == .title, let bRetour {
            ignorerRetour = true
            if maintenus.contains(bRetour) {
                if debutRetourTitre == nil { debutRetourTitre = maintenant }
                let dt = maintenant - (debutRetourTitre ?? maintenant)
                if !sortieDejaEmise, dt + 0.000_001 >= Self.dureeSortie {
                    effets.append(.sortieMaintenue)
                    sortieDejaEmise = true
                }
            } else {
                debutRetourTitre = nil
                sortieDejaEmise = false
            }
        } else {
            debutRetourTitre = nil
            sortieDejaEmise = false
        }
        precedents = maintenus
        return TgManetteCrochetsCadre(effets: effets, ignorerValider: ignorerValider, ignorerRetour: ignorerRetour)
    }
}
