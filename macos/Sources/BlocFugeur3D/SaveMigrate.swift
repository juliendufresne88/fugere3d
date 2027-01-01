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

    static let oldBundleIds = BlocFugereSaveMigrateDefaults.baseOldBundleIds
    static let keyMap = BlocFugereSaveMigrateDefaults.keyMap

    static func run() {
        _ = migrateSupportFolders()
        migrateDefaults()
    }

    static func supportBase() -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
    }

    static func newSupportDir() -> URL {
        supportBase().appendingPathComponent(newSupportName, isDirectory: true)
    }

    private static func migrateSupportFolders() -> Bool {
        let dest = newSupportDir()
        let flag = dest.appendingPathComponent("blocfugere-migre")
        if FileManager.default.fileExists(atPath: flag.path) {
            try? FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
            return true
        }
        var ok = true
        for name in oldSupportNames {
            let src = supportBase().appendingPathComponent(name, isDirectory: true)
            let rc = src.path.withCString { oldPath in
                dest.path.withCString { newPath in
                    bf_save_migrate_dir(oldPath, newPath)
                }
            }
            if rc != 0 { ok = false }
        }
        try? FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        if ok {
            FileManager.default.createFile(atPath: flag.path, contents: Data(), attributes: nil)
        }
        return ok
    }

    private static func migrateDefaults() {
        _ = BlocFugereSaveMigrateDefaults.migrate(
            standard: UserDefaults.standard,
            read: { BlocFugereSaveMigrateDefaults.readPersistentDomain($0) }
        )
    }
}
