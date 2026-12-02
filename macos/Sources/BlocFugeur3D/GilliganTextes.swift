// GilliganTextes.swift — GÉNÉRÉ par contrib/textes/patches/gen_gilligan_textes.py (Monsieur Bonheur).
// Source : contrib/textes/{repliques-courtes, repliques-niveaux, textes-interface, sous-titres-histoire}.json
// Ne pas modifier à la main : corriger les JSON puis régénérer. Toutes les chaînes affichées ≤ 32 caractères.
import Foundation

struct GilliganReplique: Sendable { let texte: String; let secs: Double }

enum GilliganTextes {
    /// Répliques par déclencheur, puis par index de personnage (ordre de GilliganView.names).
    static let repliques: [String: [[GilliganReplique]]] = [
        "deux_lignes": [
            [GilliganReplique(texte: "Deux lignes ! Pas pire, matelot", secs: 2.5), GilliganReplique(texte: "Deux de moins, on garde le cap !", secs: 3.2), GilliganReplique(texte: "Du beau travail de pont, p'tit !", secs: 2.8)],
            [GilliganReplique(texte: "Deux lignes : très encourageant.", secs: 2.1), GilliganReplique(texte: "Fascinant ! Le double marche.", secs: 2.1), GilliganReplique(texte: "Deux rangées : théorie prouvée.", secs: 2.1)],
            [GilliganReplique(texte: "Deux lignes, chéri ? Je rougis.", secs: 2.5), GilliganReplique(texte: "Mon public applaudit deux fois !", secs: 2.5), GilliganReplique(texte: "Double ligne, double rappel !", secs: 2.1)],
            [GilliganReplique(texte: "Deux lignes ! Belle récolte !", secs: 2.1), GilliganReplique(texte: "Bravo ! Je te garde de la tarte.", secs: 3.2), GilliganReplique(texte: "Mautadine, deux d'un coup !", secs: 2.1)],
            [GilliganReplique(texte: "Deux lignes. Le maître est fier.", secs: 2.8), GilliganReplique(texte: "Respire. Deux lignes. Hai !", secs: 2.1), GilliganReplique(texte: "Un coup, deux lignes. Parfait.", secs: 2.5)],
            [GilliganReplique(texte: "Cui-cui ! Deux lignes ! Cui !", secs: 2.1), GilliganReplique(texte: "Rrraaak ! Deux ! Deux ! Bravo !", secs: 2.1), GilliganReplique(texte: "Sam est content ! Sam danse !", secs: 2.5)],
        ],
        "game_over": [
            [GilliganReplique(texte: "Le bateau a coulé… pas nous !", secs: 2.8), GilliganReplique(texte: "Pas grave. On repart demain.", secs: 2.5), GilliganReplique(texte: "Naufrage ! On rebâtit le radeau.", secs: 2.5)],
            [GilliganReplique(texte: "Expérience ratée. On reprend !", secs: 2.1), GilliganReplique(texte: "Fin. Mais quelles données !", secs: 2.1), GilliganReplique(texte: "Hum. Je vais revoir mes calculs.", secs: 2.8)],
            [GilliganReplique(texte: "Rideau ! Quelle performance !", secs: 2.0), GilliganReplique(texte: "Fin de scène… je pleure, là.", secs: 2.8), GilliganReplique(texte: "Le public en redemande, tu sais.", secs: 2.8)],
            [GilliganReplique(texte: "Correct, tu feras mieux tantôt.", secs: 2.5), GilliganReplique(texte: "Viens manger de la tarte, va.", secs: 2.8), GilliganReplique(texte: "T'as été super pareil, juré !", secs: 2.5)],
            [GilliganReplique(texte: "Tombe sept fois, relève-toi huit", secs: 2.5), GilliganReplique(texte: "La défaite est un professeur.", secs: 2.5), GilliganReplique(texte: "Salue le tapis. On recommence.", secs: 2.5)],
            [GilliganReplique(texte: "Rrraaak… Sam est triste… cui.", secs: 2.5), GilliganReplique(texte: "Cui… Encore ? Encore une ?", secs: 2.1), GilliganReplique(texte: "Sam te fait un câlin de plumes !", secs: 3.2), GilliganReplique(texte: "Oups... encore pris sur l'île !", secs: 2.5)],
        ],
        "pause": [
            [GilliganReplique(texte: "Pause ! Jette l'ancre, matelot.", secs: 2.1), GilliganReplique(texte: "On accoste. Va boire de l'eau !", secs: 2.8), GilliganReplique(texte: "Repos sur le pont, l'équipage !", secs: 2.5)],
            [GilliganReplique(texte: "Pause. Le cerveau veut de l'eau.", secs: 2.8), GilliganReplique(texte: "Intermission. À mes éprouvettes.", secs: 2.1), GilliganReplique(texte: "Pause. Bonne occasion de penser.", secs: 2.5)],
            [GilliganReplique(texte: "Pause beauté ! Je me repoudre.", secs: 2.5), GilliganReplique(texte: "Coupez ! On reprend tantôt.", secs: 2.1), GilliganReplique(texte: "Petite pause, chéri ? Moi aussi.", secs: 2.5)],
            [GilliganReplique(texte: "Pause ! Va te chercher de l'eau.", secs: 2.8), GilliganReplique(texte: "La tarte cuit en attendant.", secs: 2.5), GilliganReplique(texte: "Prends ton temps, l'île attend.", secs: 2.5)],
            [GilliganReplique(texte: "Pause. Médite un instant.", secs: 2.1), GilliganReplique(texte: "Le guerrier se repose aussi.", secs: 2.5), GilliganReplique(texte: "Inspire. Expire. Bois de l'eau.", secs: 2.5)],
            [GilliganReplique(texte: "Cui ? Dodo ? Sam fait dodo.", secs: 2.5), GilliganReplique(texte: "Rrraaak ! Pause ! Sam mange !", secs: 2.1), GilliganReplique(texte: "Sam attend sur sa branche. Cui.", secs: 2.8)],
        ],
        "retour_au_jeu": [
            [GilliganReplique(texte: "Levez l'ancre ! On repart !", secs: 2.1), GilliganReplique(texte: "Tout le monde à son poste !", secs: 2.8), GilliganReplique(texte: "Cap sur les lignes, en avant !", secs: 2.8)],
            [GilliganReplique(texte: "Reprise ! Concentration totale.", secs: 2.0), GilliganReplique(texte: "Instruments prêts. Continuons.", secs: 2.0), GilliganReplique(texte: "Retour au labo des blocs !", secs: 2.5)],
            [GilliganReplique(texte: "Moteur, ça tourne… action !", secs: 2.1), GilliganReplique(texte: "Me revoilà, chéri ! Ennuyé ?", secs: 2.1), GilliganReplique(texte: "La vedette revient sur scène !", secs: 2.5)],
            [GilliganReplique(texte: "On s'y remet ! T'es capable !", secs: 2.5), GilliganReplique(texte: "La tarte cuit, on peut jouer !", secs: 2.8), GilliganReplique(texte: "Let's go, on lâche pas !", secs: 2.5)],
            [GilliganReplique(texte: "Salue. En garde. On reprend.", secs: 2.5), GilliganReplique(texte: "Esprit clair. Reprends le combat", secs: 2.5), GilliganReplique(texte: "Pose le pied, et frappe juste.", secs: 2.8)],
            [GilliganReplique(texte: "Cui-cui ! Sam est réveillé ! Go", secs: 2.5), GilliganReplique(texte: "Rrraaak ! On joue ! On joue !", secs: 2.5), GilliganReplique(texte: "Sam revient ! Sam vole ! Cuiii !", secs: 2.5)],
        ],
    ]
    /// Montées de niveau spéciales (TG_EV_LEVEL avec game.level == clé) : (index personnage, réplique).
    static let niveaux: [Int: [(Int, GilliganReplique)]] = [
        5: [(0, GilliganReplique(texte: "Niveau 5 ! Promu second !", secs: 2.1)), (1, GilliganReplique(texte: "Niveau 5 : hypothèse confirmée !", secs: 2.1)), (2, GilliganReplique(texte: "Niveau 5 ! Mon public t'adore !", secs: 2.5)), (3, GilliganReplique(texte: "Niveau 5 ! Une tarte pour toi !", secs: 2.8)), (4, GilliganReplique(texte: "Niveau 5. Ceinture jaune.", secs: 2.1)), (5, GilliganReplique(texte: "Cinq ! Cinq ! Cui-cui !", secs: 2.0))],
        10: [(0, GilliganReplique(texte: "Dix ! T'es un vrai loup de mer !", secs: 3.2)), (1, GilliganReplique(texte: "Dix : vitesse inquiétante !", secs: 2.0)), (2, GilliganReplique(texte: "Dix ! T'es une vraie vedette !", secs: 2.5)), (3, GilliganReplique(texte: "Dix ! Mautadine, t'es bon !", secs: 2.1)), (4, GilliganReplique(texte: "Niveau 10. Ceinture noire.", secs: 2.1)), (5, GilliganReplique(texte: "Rrraaak ! Dix ! Sam est fier !", secs: 2.5))],
        15: [(0, GilliganReplique(texte: "Quinze ! Tiens bien la barre !", secs: 2.5)), (1, GilliganReplique(texte: "Quinze ! Ça défie la physique !", secs: 2.5)), (2, GilliganReplique(texte: "Quinze, chéri ? J'en tremble !", secs: 2.1)), (3, GilliganReplique(texte: "Quinze ! Je sors le gâteau !", secs: 2.5)), (4, GilliganReplique(texte: "Quinze. Le maître s'incline.", secs: 2.1)), (5, GilliganReplique(texte: "Quinze ! Sam perd ses plumes !", secs: 2.5))],
        20: [(0, GilliganReplique(texte: "VINGT ! T'es amiral de l'île !", secs: 2.5)), (1, GilliganReplique(texte: "Vingt ! Nobel du Tetris !", secs: 2.1)), (2, GilliganReplique(texte: "Vingt ! Oscar du naufrage !", secs: 2.1)), (3, GilliganReplique(texte: "Vingt ! On fête toute la nuit !", secs: 2.8)), (4, GilliganReplique(texte: "Vingt. L'élève devient maître.", secs: 2.1)), (5, GilliganReplique(texte: "Cuiii ! Vingt ! Sam s'évanouit !", secs: 2.1))],
    ]
    static let hudScore = "SCORE"
    static let hudRecord = "RECORD"
    static let hudNiveau = "NIVEAU"
    static let hudLignes = "LIGNES"
    static let hudJello = "JELL-O"
    static let hudSuivant = "SUIVANT"
    static let hudSuivantJello = "SUIVANT : JELL-O !"
    static let pause: [String] = ["Pause ! On jette l'ancre.", "Un verre d'eau, matelot ?", "Le radeau t'attend sur la plage.", "Le Jell-O refroidit au frigo.", "Sam fait une sieste. Chut !", "Mary Ann sort une tarte du four.", "Le Professeur prend des notes.", "Ginger se repoudre le nez.", "Daniel San médite sur le sable.", "P pour repartir, à ton goût."]
    static let gameOver: [String] = ["NAUFRAGE ! Le radeau a coulé.", "Encore pris sur l'île… cui !", "La pile a touché le ciel.", "Pas grave, on rebâtit demain.", "Le Capitaine ôte sa casquette.", "Même le Jell-O a rien pu faire.", "Tombe sept fois, relève-toi huit", "Mary Ann te garde de la tarte.", "Entrée pour rejouer, matelot !", "L'île te dit : à la prochaine !"]
    static let record: [String] = ["NOUVEAU RECORD ! Bravo !", "Record ! Hissez le pavillon !", "Le meilleur score de l'île !", "Ginger veut ton autographe !", "Sam chante pour toi : cuiii !", "Mary Ann cuit un gâteau géant.", "Le Professeur publie ton score !", "Ceinture noire des blocs !", "Tapis rouge sur la plage !", "Le radeau est presque fini !"]
    /// Sous-titres de l'histoire, par StoryPhase.description (GilliganStory.swift).
    static let sousTitresPhase: [String: String] = [
        "arrivee-ile": "Terre en vue ! Pis une chute !",
        "vol-stationnaire-gags": "La caméra fait des niaiseries",
        "plage-naufrages": "Bienvenue chez les naufragés !",
        "seisme-sauvetage": "Ça brasse ! L'île cale !",
        "orbite-radeau": "Tour guidé du radeau-toucan",
        "debarquement-banc": "Un banc de sable pis un cocotier",
        "orbite-sam": "Sam redevient toucan. Cui !",
        "coup-de-fesses": "Boing ! La caméra a fessé Sam",
        "fondu-noir": "À suivre… dans les blocs !",
    ]
    static let sousTitreEspace = "Trois heures de croisière… oups"
    /// Sous-moments (temps StoryTimeline, s) : prioritaires sur le sous-titre de la phase.
    static let sousMoments: [(debut: Float, fin: Float, texte: String)] = [(24.0, 33.0, "Sam se change en radeau !"), (48.2, 50.6, "Sam redevient toucan. Cui !")]

    /// Sous-titre à afficher : nil = rien (avant le globe, île sans histoire, fin).
    static func sousTitre(storyTime: Float?, storyPhase: StoryPhase?, globePhase: GlobePhase) -> String? {
        if let s = storyTime, let p = storyPhase {
            if p == .finished { return nil }
            for m in sousMoments where s >= m.debut && s < m.fin { return m.texte }
            return sousTitresPhase[p.description]
        }
        switch globePhase {
        case .stars, .zoom, .orbit, .descent: return sousTitreEspace
        default: return nil
        }
    }
}

/// Tirage au hasard sans répéter le même choix deux fois de suite (par clé).
struct GilliganTirage {
    private var derniers: [String: Int] = [:]
    mutating func choisir(_ cle: String, parmi n: Int) -> Int {
        guard n > 1 else { return 0 }
        var i = Int.random(in: 0..<n)
        if let d = derniers[cle], d == i { i = (i + 1 + Int.random(in: 0..<(n - 1))) % n }
        derniers[cle] = i
        return i
    }
    /// Personnage au hasard (pas le même que la dernière fois pour ce déclencheur), puis une de ses répliques.
    mutating func replique(_ declencheur: String) -> (Int, GilliganReplique)? {
        guard let parPerso = GilliganTextes.repliques[declencheur], !parPerso.isEmpty else { return nil }
        let who = choisir(declencheur, parmi: parPerso.count)
        let lst = parPerso[who]
        guard !lst.isEmpty else { return nil }
        return (who, lst[choisir("\(declencheur)/\(who)", parmi: lst.count)])
    }
    mutating func niveau(_ n: Int) -> (Int, GilliganReplique)? {
        guard let lst = GilliganTextes.niveaux[n], !lst.isEmpty else { return nil }
        return lst[choisir("niveau/\(n)", parmi: lst.count)]
    }
    mutating func phrase(_ cle: String, _ lst: [String]) -> String {
        lst.isEmpty ? "" : lst[choisir(cle, parmi: lst.count)]
    }
}
