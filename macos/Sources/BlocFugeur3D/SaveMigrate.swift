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
        BlocFugereSaveMigrateDefaults.migrate(
            standard: UserDefaults.standard,
            readDomain: { UserDefaults.standard.persistentDomain(forName: $0) }
        )
    }
}
