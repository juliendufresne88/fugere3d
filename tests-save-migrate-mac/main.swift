import Foundation

var echecs = 0
var verifs = 0

/* Swift 6 isole les globales de main.swift sur le MainActor. */
@MainActor
func verifie(_ ok: Bool, _ msg: String) {
    verifs += 1
    if !ok {
        echecs += 1
        print("ÉCHEC : \(msg)")
    }
}

@MainActor
func suiteNeuve(_ nom: String) -> UserDefaults {
    let suite = UserDefaults(suiteName: nom)!
    suite.removePersistentDomain(forName: nom)
    return suite
}

let destName = "ca.pr30.migrate.dest.\(UUID().uuidString)"
let dest = suiteNeuve(destName)

let oldGame: [String: Any] = [
    "blocfugeur.volume": 0.42,
    "blocfugeur.voice": false,
    "gilligan.custom": "garde",
]
let gilliganAvecCles: [String: Any] = [
    "blocfugeur.music": true,
]
let gilliganSansCles: [String: Any] = [
    "com.apple.trackpad.forceClick": true,
    "AKLastLocale": "fr_CA",
]
let domainePiege: [String: Any] = [
    "blocfugeur.startLevel": 3,
    "AppleLanguages": ["fr"],
    "NSLanguages": ["fr"],
    "AKLastIDMSEnvironment": 1,
    "com.apple.sound.beep.flash": 0,
]
let stagingAncien: [String: Any] = [
    "blocfugeur.musicStyle": "nes",
    "blocfugeur.pleinEcranAligne": true,
]

var domaines: [String: [String: Any]] = [
    "ca.blocfugeur.jeu": oldGame,
    "ca.blocfugeur.jeu.staging": stagingAncien,
    "ca.blocfugeur.jeu.gilligan": gilliganAvecCles,
    "ca.krackhead.tetrisgilligan": gilliganSansCles,
    "ca.crackhead.blocfugeur3d.staging": domainePiege,
]

@MainActor
func lire(_ id: String) -> [String: Any]? { domaines[id] }

let ids = BlocFugereSaveMigrateDefaults.oldBundleIds(readDomain: lire)
verifie(ids.contains("ca.blocfugeur.jeu"), "domaine jeu historique inclus")
verifie(ids.contains("ca.blocfugeur.jeu.staging"), "domaine staging historique inclus")
verifie(ids.contains("ca.blocfugeur.jeu.gilligan"), "Gilligan inclus s'il a des clés blocfugeur.*")
verifie(!ids.contains("ca.krackhead.tetrisgilligan"), "Gilligan nouveau ignoré sans clés du jeu")

BlocFugereSaveMigrateDefaults.migrate(standard: dest, readDomain: lire)

let copie = dest.persistentDomain(forName: destName) ?? [:]
verifie((copie["blocfugere.volume"] as? Double) == 0.42, "blocfugeur.volume devient blocfugere.volume")
verifie(copie["blocfugeur.volume"] == nil, "ancienne clé volume non recopiée telle quelle")
verifie(copie["blocfugere.voice"] as? Bool == false, "blocfugeur.voice devient blocfugere.voice")
verifie(copie["blocfugere.music"] as? Bool == true, "clé Gilligan blocfugeur.music migrée")
verifie(copie["gilligan.custom"] as? String == "garde", "autre clé du domaine de jeu copiée")
verifie((copie["blocfugere.startLevel"] as? Int) == 3, "startLevel staging migré")
verifie(copie["blocfugere.musicStyle"] as? String == "nes", "musicStyle du staging historique migré")
verifie(copie["blocfugere.pleinEcranAligne"] as? Bool == true, "pleinEcranAligne du staging historique migré")
verifie(copie["AppleLanguages"] == nil, "clé Apple non copiée")
verifie(copie["NSLanguages"] == nil, "clé NS non copiée")
verifie(copie["AKLastIDMSEnvironment"] == nil, "clé AK* non copiée")
verifie(copie["AKLastLocale"] == nil, "clé AKLastLocale non copiée")
verifie(copie["com.apple.trackpad.forceClick"] == nil, "clé com.apple.* non copiée")
verifie(copie["com.apple.sound.beep.flash"] == nil, "clé com.apple.sound non copiée")
verifie(copie[BlocFugereSaveMigrateDefaults.flagKey] as? Bool == true, "drapeau one-shot posé")

dest.set(0.91, forKey: "blocfugere.volume")
domaines["ca.blocfugeur.jeu"] = ["blocfugeur.volume": 0.11]
BlocFugereSaveMigrateDefaults.migrate(standard: dest, readDomain: lire)
verifie((dest.persistentDomain(forName: destName)?["blocfugere.volume"] as? Double) == 0.91, "one-shot : pas de seconde migration")

let dest2Name = "ca.pr30.migrate.dest2.\(UUID().uuidString)"
let dest2 = suiteNeuve(dest2Name)
dest2.set(0.77, forKey: "blocfugere.volume")
BlocFugereSaveMigrateDefaults.migrate(standard: dest2, readDomain: lire)
verifie((dest2.persistentDomain(forName: dest2Name)?["blocfugere.volume"] as? Double) == 0.77, "clé déjà présente dans le nouveau domaine non écrasée")

verifie(domaines["ca.blocfugeur.jeu"]?["blocfugeur.volume"] as? Double == 0.11, "ancien domaine inchangé")
verifie(domaines["ca.blocfugeur.jeu.staging"]?["blocfugeur.musicStyle"] as? String == "nes", "ancien domaine staging inchangé")

/* Domaine absent : rien à migrer, le drapeau peut être posé. */
let destAbsentName = "ca.pr30.migrate.absent.\(UUID().uuidString)"
let destAbsent = suiteNeuve(destAbsentName)
let absentOk = BlocFugereSaveMigrateDefaults.migrate(standard: destAbsent, read: { _ in .absent })
verifie(absentOk, "domaine absent : rien à migrer")
verifie(destAbsent.bool(forKey: BlocFugereSaveMigrateDefaults.flagKey), "domaine absent : drapeau posé")
destAbsent.removePersistentDomain(forName: destAbsentName)

/* Domaine illisible : ne pas poser le drapeau, pour retenter au prochain lancement. */
let destBadName = "ca.pr30.migrate.bad.\(UUID().uuidString)"
let destBad = suiteNeuve(destBadName)
let badOk = BlocFugereSaveMigrateDefaults.migrate(standard: destBad, read: { id in
    id == "ca.blocfugeur.jeu" ? .unreadable : .absent
})
verifie(!badOk, "domaine illisible : migration refusée")
verifie(!destBad.bool(forKey: BlocFugereSaveMigrateDefaults.flagKey), "domaine illisible : drapeau non posé")

/* Relance après domaine illisible : la migration reprend dès que le domaine redevient lisible. */
let relanceOk = BlocFugereSaveMigrateDefaults.migrate(standard: destBad, read: { id in
    id == "ca.blocfugeur.jeu" ? .present(["blocfugeur.volume": 0.55]) : .absent
})
verifie(relanceOk, "relance après domaine illisible : migration réussie")
verifie((destBad.persistentDomain(forName: destBadName)?["blocfugere.volume"] as? Double) == 0.55, "relance : volume copié")
verifie(destBad.bool(forKey: BlocFugereSaveMigrateDefaults.flagKey), "relance : drapeau posé après succès")
destBad.set(0.12, forKey: "blocfugere.volume")
let relanceEncore = BlocFugereSaveMigrateDefaults.migrate(standard: destBad, read: { id in
    id == "ca.blocfugeur.jeu" ? .present(["blocfugeur.volume": 0.01]) : .absent
})
verifie(relanceEncore, "relance après succès : déjà migré")
verifie((destBad.persistentDomain(forName: destBadName)?["blocfugere.volume"] as? Double) == 0.12, "relance après succès : clé neuve conservée")
destBad.removePersistentDomain(forName: destBadName)

/* Staging illisible : même règle, pas de drapeau. */
let destStagingBadName = "ca.pr30.migrate.stagingbad.\(UUID().uuidString)"
let destStagingBad = suiteNeuve(destStagingBadName)
let stagingBadOk = BlocFugereSaveMigrateDefaults.migrate(standard: destStagingBad, read: { id in
    id == "ca.blocfugeur.jeu.staging" ? .unreadable : .absent
})
verifie(!stagingBadOk, "staging illisible : migration refusée")
verifie(!destStagingBad.bool(forKey: BlocFugereSaveMigrateDefaults.flagKey), "staging illisible : drapeau non posé")
destStagingBad.removePersistentDomain(forName: destStagingBadName)

/* Échec d'écriture : le drapeau n'est pas posé, la relance peut réessayer. */
let destWriteName = "ca.pr30.migrate.write.\(UUID().uuidString)"
let destWrite = suiteNeuve(destWriteName)
let writeOk = BlocFugereSaveMigrateDefaults.migrate(
    standard: destWrite,
    read: { id in
        id == "ca.blocfugeur.jeu" ? .present(["blocfugeur.volume": 0.64]) : .absent
    },
    write: { _, _, _ in false }
)
verifie(!writeOk, "échec d'écriture : migration refusée")
verifie(!destWrite.bool(forKey: BlocFugereSaveMigrateDefaults.flagKey), "échec d'écriture : drapeau non posé")
verifie(destWrite.object(forKey: "blocfugere.volume") == nil, "échec d'écriture : rien n'est écrit")
let writeRetry = BlocFugereSaveMigrateDefaults.migrate(
    standard: destWrite,
    read: { id in
        id == "ca.blocfugeur.jeu" ? .present(["blocfugeur.volume": 0.64]) : .absent
    }
)
verifie(writeRetry, "relance après échec d'écriture : migration réussie")
verifie((destWrite.persistentDomain(forName: destWriteName)?["blocfugere.volume"] as? Double) == 0.64, "relance après échec d'écriture : volume copié")
verifie(destWrite.bool(forKey: BlocFugereSaveMigrateDefaults.flagKey), "relance après échec d'écriture : drapeau posé")
destWrite.removePersistentDomain(forName: destWriteName)

/* Copie partielle : une clé du principal échoue, les autres réussissent.
   Le staging ne doit pas prendre la place du principal. Relance : priorité du principal. */
let destPartialName = "ca.pr30.migrate.partial.\(UUID().uuidString)"
let destPartial = suiteNeuve(destPartialName)
var bloquerVolume = true
let partialRead: (String) -> BlocFugereSaveMigrateDefaults.DomainRead = { id in
    switch id {
    case "ca.blocfugeur.jeu":
        return .present([
            "blocfugeur.volume": 0.42,
            "blocfugeur.voice": false,
        ])
    case "ca.blocfugeur.jeu.staging":
        return .present([
            "blocfugeur.volume": 0.11,
            "blocfugeur.musicStyle": "nes",
        ])
    default:
        return .absent
    }
}
let partialOk = BlocFugereSaveMigrateDefaults.migrate(
    standard: destPartial,
    read: partialRead,
    write: { defaults, value, key in
        if key == "blocfugere.volume", bloquerVolume {
            return false
        }
        return BlocFugereSaveMigrateDefaults.persist(defaults, value, key)
    }
)
verifie(!partialOk, "copie partielle : migration refusée")
verifie(!destPartial.bool(forKey: BlocFugereSaveMigrateDefaults.flagKey), "copie partielle : drapeau non posé")
verifie(destPartial.object(forKey: "blocfugere.volume") == nil, "copie partielle : volume principal non écrit")
verifie(destPartial.object(forKey: "blocfugere.voice") as? Bool == false, "copie partielle : autre clé du principal écrite")
verifie(destPartial.object(forKey: "blocfugere.musicStyle") == nil, "copie partielle : staging non appliqué après l'échec")
bloquerVolume = false
let partialRetry = BlocFugereSaveMigrateDefaults.migrate(standard: destPartial, read: partialRead)
verifie(partialRetry, "relance après copie partielle : migration réussie")
verifie((destPartial.persistentDomain(forName: destPartialName)?["blocfugere.volume"] as? Double) == 0.42, "relance : volume du principal, pas du staging")
verifie(destPartial.persistentDomain(forName: destPartialName)?["blocfugere.voice"] as? Bool == false, "relance : voix du principal conservée")
verifie(destPartial.persistentDomain(forName: destPartialName)?["blocfugere.musicStyle"] as? String == "nes", "relance : clé propre au staging copiée")
verifie(destPartial.bool(forKey: BlocFugereSaveMigrateDefaults.flagKey), "relance après copie partielle : drapeau posé")
destPartial.removePersistentDomain(forName: destPartialName)

/* persist : la valeur relue doit égaler la source, y compris false. */
let destEqName = "ca.pr30.migrate.eq.\(UUID().uuidString)"
let destEq = suiteNeuve(destEqName)
verifie(BlocFugereSaveMigrateDefaults.persist(destEq, 0.42, "blocfugere.volume"), "persist accepte un Double relu égal")
verifie(BlocFugereSaveMigrateDefaults.persist(destEq, false, "blocfugere.voice"), "persist accepte false relu égal")
verifie(!BlocFugereSaveMigrateDefaults.valuesEqual(destEq.object(forKey: "blocfugere.volume"), 0.11), "valeur relue différente refusée")
let blob = Data([0x42, 0x46, 0x33, 0x44])
let instant = Date(timeIntervalSince1970: 1_704_067_200)
let liste: [Any] = ["nes", 3, false]
let dico: [String: Any] = ["style": "nes", "niveau": 2]
verifie(BlocFugereSaveMigrateDefaults.persist(destEq, blob, "blocfugere.blob"), "persist accepte Data relu égal")
verifie(BlocFugereSaveMigrateDefaults.valuesEqual(destEq.object(forKey: "blocfugere.blob"), blob), "égalité Data")
verifie(BlocFugereSaveMigrateDefaults.persist(destEq, instant, "blocfugere.instant"), "persist accepte Date relue égale")
verifie(BlocFugereSaveMigrateDefaults.valuesEqual(destEq.object(forKey: "blocfugere.instant"), instant), "égalité Date")
verifie(BlocFugereSaveMigrateDefaults.persist(destEq, liste, "blocfugere.liste"), "persist accepte un tableau relu égal")
verifie(BlocFugereSaveMigrateDefaults.valuesEqual(destEq.object(forKey: "blocfugere.liste"), liste), "égalité tableau")
verifie(!BlocFugereSaveMigrateDefaults.valuesEqual(destEq.object(forKey: "blocfugere.liste"), ["v4", 3, false]), "tableau différent refusé")
verifie(BlocFugereSaveMigrateDefaults.persist(destEq, dico, "blocfugere.dico"), "persist accepte un dictionnaire relu égal")
verifie(BlocFugereSaveMigrateDefaults.valuesEqual(destEq.object(forKey: "blocfugere.dico"), dico), "égalité dictionnaire")
verifie(!BlocFugereSaveMigrateDefaults.valuesEqual(destEq.object(forKey: "blocfugere.dico"), ["style": "v4", "niveau": 2]), "dictionnaire différent refusé")
destEq.removePersistentDomain(forName: destEqName)

/* Relance : une valeur fausse laissée par une écriture échouée est corrigée.
   Une valeur déjà écrite par l'utilisateur dans le nouveau domaine reste intacte. */
let destFixName = "ca.pr30.migrate.fix.\(UUID().uuidString)"
let destFix = suiteNeuve(destFixName)
let fixRead: (String) -> BlocFugereSaveMigrateDefaults.DomainRead = { id in
    id == "ca.blocfugeur.jeu" ? .present(["blocfugeur.volume": 0.42, "blocfugeur.voice": false]) : .absent
}
let fixOk = BlocFugereSaveMigrateDefaults.migrate(
    standard: destFix,
    read: fixRead,
    write: { defaults, value, key in
        if key == "blocfugere.volume" {
            defaults.set(0.01, forKey: key)
            return false
        }
        return BlocFugereSaveMigrateDefaults.persist(defaults, value, key)
    }
)
verifie(!fixOk, "valeur relue différente : migration refusée")
verifie(!destFix.bool(forKey: BlocFugereSaveMigrateDefaults.flagKey), "valeur relue différente : drapeau non posé")
verifie((destFix.object(forKey: "blocfugere.volume") as? Double) == 0.01, "valeur relue différente : écriture fautive encore présente")
let fixRetry = BlocFugereSaveMigrateDefaults.migrate(standard: destFix, read: fixRead)
verifie(fixRetry, "relance après valeur fautive : migration réussie")
verifie((destFix.persistentDomain(forName: destFixName)?["blocfugere.volume"] as? Double) == 0.42, "relance : valeur fautive corrigée depuis le principal")
verifie(destFix.persistentDomain(forName: destFixName)?["blocfugere.voice"] as? Bool == false, "relance : clé déjà migrée conservée")
destFix.removePersistentDomain(forName: destFixName)

/* L'utilisateur change le volume entre les deux lancements : son choix reste. */
let destUserFixName = "ca.pr30.migrate.userfix.\(UUID().uuidString)"
let destUserFix = suiteNeuve(destUserFixName)
let userFixOk = BlocFugereSaveMigrateDefaults.migrate(
    standard: destUserFix,
    read: fixRead,
    write: { defaults, value, key in
        if key == "blocfugere.volume" {
            defaults.set(0.01, forKey: key)
            return false
        }
        return BlocFugereSaveMigrateDefaults.persist(defaults, value, key)
    }
)
verifie(!userFixOk, "écriture fautive avant choix utilisateur : migration refusée")
destUserFix.set(0.77, forKey: "blocfugere.volume")
let userFixRetry = BlocFugereSaveMigrateDefaults.migrate(standard: destUserFix, read: fixRead)
verifie(userFixRetry, "relance après choix utilisateur : migration réussie")
verifie((destUserFix.persistentDomain(forName: destUserFixName)?["blocfugere.volume"] as? Double) == 0.77, "choix utilisateur conservé malgré le marqueur d'échec")
verifie(destUserFix.object(forKey: BlocFugereSaveMigrateDefaults.failedMarker("blocfugere.volume")) == nil, "marqueur d'échec effacé après choix utilisateur")
destUserFix.removePersistentDomain(forName: destUserFixName)

/* Clé disparue des anciens domaines : le marqueur d'échec est nettoyé. */
let destGoneName = "ca.pr30.migrate.gone.\(UUID().uuidString)"
let destGone = suiteNeuve(destGoneName)
_ = BlocFugereSaveMigrateDefaults.migrate(
    standard: destGone,
    read: fixRead,
    write: { defaults, value, key in
        if key == "blocfugere.volume" {
            defaults.set(0.01, forKey: key)
            return false
        }
        return BlocFugereSaveMigrateDefaults.persist(defaults, value, key)
    }
)
verifie(destGone.object(forKey: BlocFugereSaveMigrateDefaults.failedMarker("blocfugere.volume")) != nil, "marqueur d'échec posé")
let goneRetry = BlocFugereSaveMigrateDefaults.migrate(standard: destGone, read: { _ in .absent })
verifie(goneRetry, "relance sans ancien domaine : rien à migrer")
verifie(destGone.object(forKey: BlocFugereSaveMigrateDefaults.failedMarker("blocfugere.volume")) == nil, "marqueur d'échec nettoyé si la clé a disparu")
verifie((destGone.object(forKey: "blocfugere.volume") as? Double) == 0.01, "valeur fautive laissée si plus aucune source")
destGone.removePersistentDomain(forName: destGoneName)

let destUserName = "ca.pr30.migrate.user.\(UUID().uuidString)"
let destUser = suiteNeuve(destUserName)
destUser.set(0.77, forKey: "blocfugere.volume")
let userOk = BlocFugereSaveMigrateDefaults.migrate(standard: destUser, read: fixRead)
verifie(userOk, "valeur utilisateur : migration réussie")
verifie((destUser.persistentDomain(forName: destUserName)?["blocfugere.volume"] as? Double) == 0.77, "valeur utilisateur du nouveau domaine non écrasée")
verifie(destUser.persistentDomain(forName: destUserName)?["blocfugere.voice"] as? Bool == false, "autre clé absente migrée à côté de la valeur utilisateur")
destUser.removePersistentDomain(forName: destUserName)

/* Marqueurs booléens laissés par l'essai ae43ce57 : nettoyés, réglages intacts. */
let destLegacyName = "ca.pr30.migrate.legacy.\(UUID().uuidString)"
let destLegacy = suiteNeuve(destLegacyName)
destLegacy.set(0.77, forKey: "blocfugere.volume")
destLegacy.set(true, forKey: "blocfugere.saveMigrateDone.blocfugere.volume")
destLegacy.set(true, forKey: BlocFugereSaveMigrateDefaults.failedMarker("blocfugere.volume"))
let legacyOk = BlocFugereSaveMigrateDefaults.migrate(standard: destLegacy, read: fixRead)
verifie(legacyOk, "marqueurs ae43ce57 : migration réussie")
verifie((destLegacy.persistentDomain(forName: destLegacyName)?["blocfugere.volume"] as? Double) == 0.77, "marqueurs ae43ce57 : volume utilisateur conservé")
verifie(destLegacy.object(forKey: "blocfugere.saveMigrateDone.blocfugere.volume") == nil, "marqueur saveMigrateDone nettoyé")
verifie(destLegacy.object(forKey: BlocFugereSaveMigrateDefaults.failedMarker("blocfugere.volume")) == nil, "marqueur d'échec booléen nettoyé")
destLegacy.removePersistentDomain(forName: destLegacyName)

/* Lecteur réel : persistentDomain ne doit ramener que le domaine écrit, pas NSGlobalDomain. */
let liveOld = "ca.pr30.migrate.liveold.\(UUID().uuidString)"
let liveDestName = "ca.pr30.migrate.livedest.\(UUID().uuidString)"
let liveOldSuite = suiteNeuve(liveOld)
liveOldSuite.set(0.33, forKey: "blocfugeur.volume")
liveOldSuite.synchronize()
let liveDomain = UserDefaults.standard.persistentDomain(forName: liveOld) ?? [:]
verifie((liveDomain["blocfugeur.volume"] as? Double) == 0.33, "persistentDomain lit la clé du domaine jetable")
verifie(liveDomain["AppleLanguages"] == nil, "persistentDomain n'inclut pas AppleLanguages")
verifie(liveDomain["com.apple.trackpad.forceClick"] == nil, "persistentDomain n'inclut pas com.apple.trackpad")
let liveDest = suiteNeuve(liveDestName)
BlocFugereSaveMigrateDefaults.copyDomain(liveDomain, into: liveDest)
let liveCopie = liveDest.persistentDomain(forName: liveDestName) ?? [:]
verifie((liveCopie["blocfugere.volume"] as? Double) == 0.33, "migration réelle copie blocfugere.volume")
verifie(liveCopie["AppleLanguages"] == nil, "migration réelle ne copie pas AppleLanguages")
verifie(liveCopie["com.apple.trackpad.forceClick"] == nil, "migration réelle ne copie pas com.apple.*")
liveOldSuite.removePersistentDomain(forName: liveOld)
liveDest.removePersistentDomain(forName: liveDestName)

dest.removePersistentDomain(forName: destName)
dest2.removePersistentDomain(forName: dest2Name)

if echecs == 0 {
    print("OK \(verifs) vérifications migration UserDefaults Mac")
    exit(0)
}
print("\(echecs) échec(s) sur \(verifs)")
exit(1)
