import AppKit
import CoreGraphics
import Foundation

/// Profil visuel d'une manette (glyphes d'aide). Aucun matériel requis pour les tests.
public enum TgManetteProfil: String, Equatable, Sendable, CaseIterable {
    case playstation
    case xbox
    case generique
}

/// Boutons logiques de navigation (menus). Cross/A = valider, Circle/B = retour, Options/Menu = pause.
public enum TgManetteBouton: String, Equatable, Sendable, CaseIterable {
    case valider
    case retour
    case pause
    case haut
    case bas
    case gauche
    case droite
    case triangleOuY      // △ / Y — musique et secret 6×MUSIQUE
}

/// État de connexion exposé à l'interface (dessin des aides).
public struct TgManetteEtat: Equatable, Sendable {
    public var connectee: Bool
    public var profil: TgManetteProfil
    public var nom: String

    public static let deconnectee = TgManetteEtat(connectee: false, profil: .generique, nom: "")

    public init(connectee: Bool = false, profil: TgManetteProfil = .generique, nom: String = "") {
        self.connectee = connectee
        self.profil = profil
        self.nom = nom
    }

    /// Premier contrôleur de la liste ; liste vide = déconnecté. Testable sans matériel.
    public static func depuis(controleurs noms: [String]) -> TgManetteEtat {
        guard let premier = noms.first else { return .deconnectee }
        return TgManetteEtat(connectee: true, profil: TgManetteCartographie.profil(nom: premier), nom: premier)
    }
}

/// Correspondance boutons → commandes déjà gérées par `ui.handle` / `appliquerAction`.
public enum TgManetteCartographie {
    public static func commande(_ bouton: TgManetteBouton) -> TgUiCommand {
        switch bouton {
        case .valider: return .confirm
        case .retour: return .cancel
        case .pause: return .pauseToggle
        case .haut: return .up
        case .bas: return .down
        case .gauche: return .left
        case .droite: return .right
        case .triangleOuY: return .confirm /* non utilisé : le crochet musique passe par TgManetteTable */
        }
    }

    public static func profil(nom: String, vendor: String = "", produit: String = "") -> TgManetteProfil {
        let s = (nom + " " + vendor + " " + produit).lowercased()
        if s.contains("dualsense") || s.contains("dualshock") || s.contains("playstation")
            || s.contains("sony") || s.contains("ps5") || s.contains("ps4") {
            return .playstation
        }
        if s.contains("xbox") || s.contains("microsoft") || s.contains("gamepad-xinput") {
            return .xbox
        }
        return .generique
    }
}

/// Répétition d-pad / stick gauche, avec zone morte. Testable avec un horloge injectée.
public struct TgManetteRepetition: Equatable, Sendable {
    public static let zoneMorteDefaut: Float = 0.30
    public static let delaiInitialDefaut: TimeInterval = 0.35
    public static let intervalleDefaut: TimeInterval = 0.12

    public var zoneMorte: Float
    public var delaiInitial: TimeInterval
    public var intervalle: TimeInterval
    public var direction: TgUiCommand?
    public var depuis: TimeInterval
    public var dejaRepete: Bool

    public init(
        zoneMorte: Float = zoneMorteDefaut,
        delaiInitial: TimeInterval = delaiInitialDefaut,
        intervalle: TimeInterval = intervalleDefaut
    ) {
        self.zoneMorte = zoneMorte
        self.delaiInitial = delaiInitial
        self.intervalle = intervalle
        self.direction = nil
        self.depuis = 0
        self.dejaRepete = false
    }

    /// Convertit un stick (x droite, y haut, comme GameController) en direction, ou nil dans la zone morte.
    public func direction(axeX: Float, axeY: Float) -> TgUiCommand? {
        let x = axeX, y = axeY
        let ax = abs(x), ay = abs(y)
        if ax < zoneMorte, ay < zoneMorte { return nil }
        if ax >= ay {
            return x > 0 ? .right : .left
        }
        return y > 0 ? .up : .down
    }

    /// Premier coup immédiat, puis attente `delaiInitial`, puis répétition à `intervalle`.
    public mutating func suivre(_ nouvelle: TgUiCommand?, maintenant: TimeInterval) -> TgUiCommand? {
        guard let nouvelle else {
            direction = nil
            dejaRepete = false
            return nil
        }
        if direction != nouvelle {
            direction = nouvelle
            depuis = maintenant
            dejaRepete = false
            return nouvelle
        }
        let dt = maintenant - depuis
        if !dejaRepete {
            if dt + 0.000_001 >= delaiInitial {
                depuis = maintenant
                dejaRepete = true
                return nouvelle
            }
            return nil
        }
        if dt + 0.000_001 >= intervalle {
            depuis = maintenant
            return nouvelle
        }
        return nil
    }

    public mutating func suivre(axeX: Float, axeY: Float, maintenant: TimeInterval) -> TgUiCommand? {
        suivre(direction(axeX: axeX, axeY: axeY), maintenant: maintenant)
    }
}

/// Lecture d'une image de boutons + axes, avec fronts montants et répétition. Sans matériel.
public struct TgManetteSaisie: Equatable, Sendable {
    public var precedents: Set<TgManetteBouton>
    public var repetition: TgManetteRepetition

    public init(precedents: Set<TgManetteBouton> = [], repetition: TgManetteRepetition = TgManetteRepetition()) {
        self.precedents = precedents
        self.repetition = repetition
    }

    public mutating func cadrer(
        maintenus: Set<TgManetteBouton>,
        axeX: Float = 0,
        axeY: Float = 0,
        maintenant: TimeInterval
    ) -> [TgUiCommand] {
        var cmds: [TgUiCommand] = []
        let nouveaux = maintenus.subtracting(precedents)
        for b: TgManetteBouton in [.valider, .retour, .pause] where nouveaux.contains(b) {
            cmds.append(TgManetteCartographie.commande(b))
        }
        let dpad: [TgManetteBouton] = [.haut, .bas, .gauche, .droite]
        let tenues = dpad.filter { maintenus.contains($0) }
        let dir: TgUiCommand?
        if let premier = tenues.first {
            dir = TgManetteCartographie.commande(premier)
        } else {
            dir = repetition.direction(axeX: axeX, axeY: axeY)
        }
        if let c = repetition.suivre(dir, maintenant: maintenant) {
            cmds.append(c)
        }
        precedents = maintenus
        return cmds
    }
}

/// Libellés d'aide manette (≤ 32 caractères).
public struct TgManetteTextes: Equatable, Sendable {
    public var aideOptionsPS, aideOptionsXbox, aideOptionsGen: String
    public var aideGuidePS, aideGuideXbox, aideGuideGen: String
    public var aideOverPS, aideOverXbox, aideOverGen: String
    public var aidePausePS, aidePauseXbox, aidePauseGen: String
    public var connectee, deconnectee: String
    public var das, dasLent, dasNormal, dasRapide: String
    public var aideJeuPS, aideJeuXbox, aideJeuGen: String
    public var sectionTitre, deplacer, descendre: String
    public var tournerHorairePS, tournerHoraireXbox: String
    public var tournerAntiPS, tournerAntiXbox: String
    public var chutePS, chuteXbox, pausePS, pauseXbox: String
    public var vibration, optionVibration: String
    public var aideCourtePS, aideCourteXbox: String
    public var aideMusiquePS, aideMusiqueXbox, aideMusiqueGen: String
    public var aideIntroPS, aideIntroXbox, aideIntroGen: String
    public var aideTitrePS, aideTitreXbox, aideTitreGen: String
    public var sourceURL: URL?

    public static let nomFichier = "manette-libelles.json"
    public static let secours = TgManetteTextes(
        aideOptionsPS: "← → : ajuster  ○ : retour",
        aideOptionsXbox: "← → : ajuster  B : retour",
        aideOptionsGen: "← → : ajuster  B : retour",
        aideGuidePS: "↑ ↓ : défiler  ○ : retour",
        aideGuideXbox: "↑ ↓ : défiler  B : retour",
        aideGuideGen: "↑ ↓ : défiler  B : retour",
        aideOverPS: "✕ : rejouer  ○ : sortir",
        aideOverXbox: "A : rejouer  B : sortir",
        aideOverGen: "A : rejouer  B : sortir",
        aidePausePS: "✕ : choisir  OPTIONS : reprendre",
        aidePauseXbox: "A : choisir  MENU : reprendre",
        aidePauseGen: "A : choisir  MENU : reprendre",
        connectee: "Manette branchée",
        deconnectee: "Manette débranchée",
        das: "Glisse quand on tient ← →",
        dasLent: "lent",
        dasNormal: "normal",
        dasRapide: "rapide",
        aideJeuPS: "✕ ○ : tourner  R1 : chute",
        aideJeuXbox: "A B : tourner  RB : chute",
        aideJeuGen: "A B : tourner  R1 : chute",
        sectionTitre: "La manette",
        deplacer: "Flèches ← → ou stick : déplacer",
        descendre: "Flèche ↓ ou stick ↓ : descendre",
        tournerHorairePS: "✕ : tourner (horaire)",
        tournerHoraireXbox: "A : tourner (horaire)",
        tournerAntiPS: "○ : tourner (antihoraire)",
        tournerAntiXbox: "B : tourner (antihoraire)",
        chutePS: "Flèche ↑ ou R1 : chute rapide",
        chuteXbox: "Flèche ↑ ou RB : chute rapide",
        pausePS: "OPTIONS : pause et reprise",
        pauseXbox: "MENU : pause et reprise",
        vibration: "Vibre aux lignes, fort au TETRIS",
        optionVibration: "Vibration de la manette",
        aideCourtePS: "✕ ○ tourner  OPTIONS pause",
        aideCourteXbox: "A B tourner  MENU pause",
        aideMusiquePS: "△ : musique",
        aideMusiqueXbox: "Y : musique",
        aideMusiqueGen: "Y : musique",
        aideIntroPS: "✕ : sauter l'intro",
        aideIntroXbox: "A : sauter l'intro",
        aideIntroGen: "A : sauter l'intro",
        aideTitrePS: "○ tenu 1 s : sortir",
        aideTitreXbox: "B tenu 1 s : sortir",
        aideTitreGen: "B tenu 1 s : sortir"
    )

    public var chainesAffichees: [String] {
        [aideOptionsPS, aideOptionsXbox, aideOptionsGen, aideGuidePS, aideGuideXbox, aideGuideGen,
         aideOverPS, aideOverXbox, aideOverGen, aidePausePS, aidePauseXbox, aidePauseGen,
         connectee, deconnectee, das, dasLent, dasNormal, dasRapide,
         aideJeuPS, aideJeuXbox, aideJeuGen,
         sectionTitre, deplacer, descendre,
         tournerHorairePS, tournerHoraireXbox, tournerAntiPS, tournerAntiXbox,
         chutePS, chuteXbox, pausePS, pauseXbox,
         vibration, optionVibration, aideCourtePS, aideCourteXbox,
         aideMusiquePS, aideMusiqueXbox, aideMusiqueGen,
         aideIntroPS, aideIntroXbox, aideIntroGen,
         aideTitrePS, aideTitreXbox, aideTitreGen]
    }

    public var depassentLaLimite: [String] {
        chainesAffichees.filter { $0.count > TgInterfaceTextes.maxCaracteresAttendu }
    }

    public func aide(contexte: TgManetteContexteAide, profil: TgManetteProfil) -> String {
        switch (contexte, profil) {
        case (.options, .playstation): return aideOptionsPS
        case (.options, .xbox): return aideOptionsXbox
        case (.options, .generique): return aideOptionsGen
        case (.guide, .playstation): return aideGuidePS
        case (.guide, .xbox): return aideGuideXbox
        case (.guide, .generique): return aideGuideGen
        case (.over, .playstation): return aideOverPS
        case (.over, .xbox): return aideOverXbox
        case (.over, .generique): return aideOverGen
        case (.pause, .playstation): return aidePausePS
        case (.pause, .xbox): return aidePauseXbox
        case (.pause, .generique): return aidePauseGen
        case (.jeu, .playstation): return aideJeuPS
        case (.jeu, .xbox): return aideJeuXbox
        case (.jeu, .generique): return aideJeuGen
        case (.musique, .playstation): return aideMusiquePS
        case (.musique, .xbox): return aideMusiqueXbox
        case (.musique, .generique): return aideMusiqueGen
        case (.intro, .playstation): return aideIntroPS
        case (.intro, .xbox): return aideIntroXbox
        case (.intro, .generique): return aideIntroGen
        case (.titre, .playstation): return aideTitrePS
        case (.titre, .xbox): return aideTitreXbox
        case (.titre, .generique): return aideTitreGen
        }
    }

    public func libelleDas(_ profil: TgDasProfil) -> String {
        switch profil {
        case .lent: return dasLent
        case .normal: return dasNormal
        case .rapide: return dasRapide
        }
    }

    public static func load(from url: URL) throws -> TgManetteTextes {
        let data = try Data(contentsOf: url)
        guard let d = try JSONSerialization.jsonObject(with: data) as? [String: String] else {
            throw NSError(domain: "TgManetteTextes", code: 1, userInfo: [NSLocalizedDescriptionKey: "JSON manette invalide"])
        }
        func val(_ k: String, _ def: String) -> String { d[k] ?? def }
        var t = TgManetteTextes(
            aideOptionsPS: val("aide_options_ps", secours.aideOptionsPS),
            aideOptionsXbox: val("aide_options_xbox", secours.aideOptionsXbox),
            aideOptionsGen: val("aide_options_gen", secours.aideOptionsGen),
            aideGuidePS: val("aide_guide_ps", secours.aideGuidePS),
            aideGuideXbox: val("aide_guide_xbox", secours.aideGuideXbox),
            aideGuideGen: val("aide_guide_gen", secours.aideGuideGen),
            aideOverPS: val("aide_over_ps", secours.aideOverPS),
            aideOverXbox: val("aide_over_xbox", secours.aideOverXbox),
            aideOverGen: val("aide_over_gen", secours.aideOverGen),
            aidePausePS: val("aide_pause_ps", secours.aidePausePS),
            aidePauseXbox: val("aide_pause_xbox", secours.aidePauseXbox),
            aidePauseGen: val("aide_pause_gen", secours.aidePauseGen),
            connectee: val("connectee", secours.connectee),
            deconnectee: val("deconnectee", secours.deconnectee),
            das: val("das", secours.das),
            dasLent: val("das_lent", secours.dasLent),
            dasNormal: val("das_normal", secours.dasNormal),
            dasRapide: val("das_rapide", secours.dasRapide),
            aideJeuPS: val("aide_jeu_ps", secours.aideJeuPS),
            aideJeuXbox: val("aide_jeu_xbox", secours.aideJeuXbox),
            aideJeuGen: val("aide_jeu_gen", secours.aideJeuGen),
            sectionTitre: val("section_titre", secours.sectionTitre),
            deplacer: val("deplacer", secours.deplacer),
            descendre: val("descendre", secours.descendre),
            tournerHorairePS: val("tourner_horaire_ps", secours.tournerHorairePS),
            tournerHoraireXbox: val("tourner_horaire_xbox", secours.tournerHoraireXbox),
            tournerAntiPS: val("tourner_anti_ps", secours.tournerAntiPS),
            tournerAntiXbox: val("tourner_anti_xbox", secours.tournerAntiXbox),
            chutePS: val("chute_ps", secours.chutePS),
            chuteXbox: val("chute_xbox", secours.chuteXbox),
            pausePS: val("pause_ps", secours.pausePS),
            pauseXbox: val("pause_xbox", secours.pauseXbox),
            vibration: val("vibration", secours.vibration),
            optionVibration: val("option_vibration", secours.optionVibration),
            aideCourtePS: val("aide_courte_ps", secours.aideCourtePS),
            aideCourteXbox: val("aide_courte_xbox", secours.aideCourteXbox),
            aideMusiquePS: val("aide_musique_ps", secours.aideMusiquePS),
            aideMusiqueXbox: val("aide_musique_xbox", secours.aideMusiqueXbox),
            aideMusiqueGen: val("aide_musique_gen", secours.aideMusiqueGen),
            aideIntroPS: val("aide_intro_ps", secours.aideIntroPS),
            aideIntroXbox: val("aide_intro_xbox", secours.aideIntroXbox),
            aideIntroGen: val("aide_intro_gen", secours.aideIntroGen),
            aideTitrePS: val("aide_titre_ps", secours.aideTitrePS),
            aideTitreXbox: val("aide_titre_xbox", secours.aideTitreXbox),
            aideTitreGen: val("aide_titre_gen", secours.aideTitreGen)
        )
        t.sourceURL = url
        return t
    }

    public static func locate(extra roots: [URL] = []) -> URL? {
        var candidats = roots
        let fm = FileManager.default
        if let u = Bundle.main.url(forResource: "manette-libelles", withExtension: "json", subdirectory: "gilligan") {
            candidats.insert(u, at: 0)
        }
        if let u = Bundle.main.url(forResource: "manette-libelles", withExtension: "json") {
            candidats.insert(u, at: min(1, candidats.count))
        }
        var dir = URL(fileURLWithPath: fm.currentDirectoryPath, isDirectory: true)
        for _ in 0..<8 {
            candidats.append(dir.appendingPathComponent(nomFichier))
            candidats.append(dir.appendingPathComponent("fixtures/\(nomFichier)"))
            let parent = dir.deletingLastPathComponent()
            if parent.path == dir.path { break }
            dir = parent
        }
        for u in candidats {
            if fm.isReadableFile(atPath: u.standardizedFileURL.path) { return u.standardizedFileURL }
        }
        return nil
    }

    public static func load(extra roots: [URL] = []) -> TgManetteTextes {
        if let u = locate(extra: roots), let t = try? load(from: u) { return t }
        return .secours
    }
}

public enum TgManetteContexteAide: Equatable, Sendable {
    case options, guide, over, pause, jeu, musique, intro, titre
}

/// Noms SF Symbols (s'ils existent) et dessin de repli.
public enum TgManetteGlyphe {
    case valider, retour, pause, dpad

    public func symboleSF(profil: TgManetteProfil) -> String {
        switch (self, profil) {
        case (.valider, .playstation): return "playstation.cross"
        case (.retour, .playstation): return "playstation.circle"
        case (.pause, .playstation): return "playstation.options"
        case (.dpad, _): return "dpad"
        case (.valider, .xbox), (.valider, .generique): return "xbox.a"
        case (.retour, .xbox), (.retour, .generique): return "xbox.b"
        case (.pause, .xbox), (.pause, .generique): return "ellipsis.rectangle"
        }
    }

    /// Dessine un glyphe (SF Symbol si disponible, sinon un pictogramme simple).
    public func dessiner(_ ctx: CGContext, dans r: CGRect, profil: TgManetteProfil, color: NSColor = .white) {
        let nom = symboleSF(profil: profil)
        if let img = NSImage(systemSymbolName: nom, accessibilityDescription: nil) {
            let conf = NSImage.SymbolConfiguration(pointSize: min(r.width, r.height) * 0.9, weight: .medium)
            let configured = img.withSymbolConfiguration(conf) ?? img
            configured.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1)
            return
        }
        dessinerRepli(ctx, dans: r, profil: profil, color: color)
    }

    public func dessinerRepli(_ ctx: CGContext, dans r: CGRect, profil: TgManetteProfil, color: NSColor) {
        ctx.saveGState()
        let c = color.usingColorSpace(.sRGB) ?? color
        var rr: CGFloat = 1, gg: CGFloat = 1, bb: CGFloat = 1, aa: CGFloat = 1
        c.getRed(&rr, green: &gg, blue: &bb, alpha: &aa)
        ctx.setStrokeColor(CGColor(srgbRed: rr, green: gg, blue: bb, alpha: aa))
        ctx.setFillColor(CGColor(srgbRed: rr, green: gg, blue: bb, alpha: aa * 0.15))
        ctx.setLineWidth(max(1.2, r.width * 0.10))
        ctx.setLineCap(.round)
        let inset = r.insetBy(dx: r.width * 0.12, dy: r.height * 0.12)
        switch (self, profil) {
        case (.valider, .playstation):
            ctx.strokeEllipse(in: inset)
            ctx.move(to: CGPoint(x: inset.minX + inset.width * 0.28, y: inset.minY + inset.height * 0.28))
            ctx.addLine(to: CGPoint(x: inset.maxX - inset.width * 0.28, y: inset.maxY - inset.height * 0.28))
            ctx.move(to: CGPoint(x: inset.maxX - inset.width * 0.28, y: inset.minY + inset.height * 0.28))
            ctx.addLine(to: CGPoint(x: inset.minX + inset.width * 0.28, y: inset.maxY - inset.height * 0.28))
            ctx.strokePath()
        case (.retour, .playstation):
            ctx.strokeEllipse(in: inset)
        case (.valider, .xbox), (.valider, .generique), (.retour, .xbox), (.retour, .generique):
            ctx.addEllipse(in: inset)
            ctx.drawPath(using: .fillStroke)
            let lettre: String = (self == .valider) ? "A" : "B"
            let font = NSFont.boldSystemFont(ofSize: inset.height * 0.55)
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
            let sz = lettre.size(withAttributes: attrs)
            lettre.draw(at: CGPoint(x: inset.midX - sz.width / 2, y: inset.midY - sz.height / 2), withAttributes: attrs)
        case (.pause, _):
            /* Trois barres horizontales (menu / options). */
            let w = inset.width * 0.7
            let x = inset.midX - w / 2
            for i in 0..<3 {
                let y = inset.minY + inset.height * (0.28 + CGFloat(i) * 0.22)
                ctx.move(to: CGPoint(x: x, y: y))
                ctx.addLine(to: CGPoint(x: x + w, y: y))
            }
            ctx.strokePath()
        case (.dpad, _):
            let cx = inset.midX, cy = inset.midY, a = inset.width * 0.18, b = inset.width * 0.42
            ctx.move(to: CGPoint(x: cx - a, y: cy - a))
            ctx.addLine(to: CGPoint(x: cx - a, y: cy - b))
            ctx.addLine(to: CGPoint(x: cx + a, y: cy - b))
            ctx.addLine(to: CGPoint(x: cx + a, y: cy - a))
            ctx.addLine(to: CGPoint(x: cx + b, y: cy - a))
            ctx.addLine(to: CGPoint(x: cx + b, y: cy + a))
            ctx.addLine(to: CGPoint(x: cx + a, y: cy + a))
            ctx.addLine(to: CGPoint(x: cx + a, y: cy + b))
            ctx.addLine(to: CGPoint(x: cx - a, y: cy + b))
            ctx.addLine(to: CGPoint(x: cx - a, y: cy + a))
            ctx.addLine(to: CGPoint(x: cx - b, y: cy + a))
            ctx.addLine(to: CGPoint(x: cx - b, y: cy - a))
            ctx.closePath()
            ctx.drawPath(using: .stroke)
        }
        ctx.restoreGState()
    }
}

public enum TgManetteAide {
    /// Texte clavier si aucune manette ; sinon libellé manette (≤ 32).
    public static func texte(clavier: String, manette: TgManetteEtat, contexte: TgManetteContexteAide, libelles: TgManetteTextes = .secours) -> String {
        if manette.connectee { return libelles.aide(contexte: contexte, profil: manette.profil) }
        return clavier
    }
}
