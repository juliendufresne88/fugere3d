import CBlocFugeur
import Foundation

/// Migration des sauvegardes et des réglages après le changement de nom.
/// Copie seulement : n'écrase pas une donnée déjà présente, ne supprime pas l'ancien dossier.
enum BlocFugereSaveMigrate {
    static let newSupportName = "Bloc-Fugere3D"
    static let oldSupportNames = [
        "Bloc-Fugeur3D-complet",
        "Bloc-Fugeur3D",
        "BlocFugeur3D",
        "Bloc-Fugeur3D-Gilligan",
        "BlocFugere3D",
    ]

    static let oldBundleIds = [
        "ca.blocfugeur.jeu",
        "ca.crackhead.blocfugeur3d.staging",
        "ca.blocfugeur.jeu.staging",
    ]

    static let keyMap: [(old: String, new: String)] = [
        ("blocfugeur.volume", "blocfugere.volume"),
        ("blocfugeur.voice", "blocfugere.voice"),
        ("blocfugeur.music", "blocfugere.music"),
        ("blocfugeur.musicStyle", "blocfugere.musicStyle"),
        ("blocfugeur.startLevel", "blocfugere.startLevel"),
        ("blocfugeur.pleinEcranAligne", "blocfugere.pleinEcranAligne"),
    ]

    static func run() {
        migrateDefaults()
        migrateSupportFolders()
    }

    static func supportBase() -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
    }

    static func newSupportDir() -> URL {
        supportBase().appendingPathComponent(newSupportName, isDirectory: true)
    }

    private static func migrateSupportFolders() {
        let dest = newSupportDir()
        for name in oldSupportNames {
            let src = supportBase().appendingPathComponent(name, isDirectory: true)
            src.path.withCString { oldPath in
                dest.path.withCString { newPath in
                    _ = bf_save_migrate_dir(oldPath, newPath)
                }
            }
        }
        try? FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
    }

    private static func migrateDefaults() {
        let standard = UserDefaults.standard
        for pair in keyMap {
            if standard.object(forKey: pair.new) != nil { continue }
            if let value = standard.object(forKey: pair.old) {
                standard.set(value, forKey: pair.new)
                continue
            }
            for bundle in oldBundleIds {
                guard let suite = UserDefaults(suiteName: bundle) else { continue }
                if let value = suite.object(forKey: pair.new) ?? suite.object(forKey: pair.old) {
                    standard.set(value, forKey: pair.new)
                    break
                }
            }
        }
        /* Autres clés de l'ancien domaine : copiées seulement si le nouveau domaine ne les a pas. */
        for bundle in oldBundleIds {
            guard let suite = UserDefaults(suiteName: bundle) else { continue }
            for (key, value) in suite.dictionaryRepresentation() {
                if key.hasPrefix("NS") || key.hasPrefix("Apple") { continue }
                let destKey = keyMap.first(where: { $0.old == key })?.new ?? key
                if standard.object(forKey: destKey) == nil {
                    standard.set(value, forKey: destKey)
                }
            }
        }
    }
}
