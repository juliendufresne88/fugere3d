import Foundation

/// Copie des réglages UserDefaults après le changement de bundle.
/// Lit uniquement `persistentDomain(forName:)` : jamais NSGlobalDomain ni les clés système.
/// Copie clé par clé, sans écraser une clé déjà présente dans le nouveau domaine.
/// L'ancien domaine n'est jamais supprimé.
enum BlocFugereSaveMigrateDefaults {
    static let flagKey = "blocfugere.saveMigrateDefaults"

    static let keyMap: [(old: String, new: String)] = [
        ("blocfugeur.volume", "blocfugere.volume"),
        ("blocfugeur.voice", "blocfugere.voice"),
        ("blocfugeur.music", "blocfugere.music"),
        ("blocfugeur.musicStyle", "blocfugere.musicStyle"),
        ("blocfugeur.startLevel", "blocfugere.startLevel"),
        ("blocfugeur.pleinEcranAligne", "blocfugere.pleinEcranAligne"),
    ]

    /// Anciens domaines du jeu et du staging. Un domaine absent = rien à migrer.
    static let baseOldBundleIds = [
        "ca.blocfugeur.jeu",
        "ca.crackhead.blocfugeur3d.staging",
        "ca.blocfugeur.jeu.staging",
    ]

    /// Ancien et nouveau bundle Tetris Gilligan : copiés seulement s'ils portent des clés du jeu.
    static let gilliganBundleIds = [
        "ca.blocfugeur.jeu.gilligan",
        "ca.krackhead.tetrisgilligan",
    ]

    static func mappedKey(_ key: String) -> String {
        keyMap.first(where: { $0.old == key })?.new ?? key
    }

    static func isForbiddenKey(_ key: String) -> Bool {
        key.hasPrefix("NS")
            || key.hasPrefix("Apple")
            || key.hasPrefix("AK")
            || key.hasPrefix("com.apple.")
    }

    static func domainHoldsGameKeys(_ domain: [String: Any]) -> Bool {
        for key in domain.keys {
            if isForbiddenKey(key) { continue }
            if key.hasPrefix("blocfugeur.") || key.hasPrefix("blocfugere.") { return true }
            if keyMap.contains(where: { $0.old == key || $0.new == key }) { return true }
        }
        return false
    }

    static func oldBundleIds(readDomain: (String) -> [String: Any]?) -> [String] {
        var ids = baseOldBundleIds
        for id in gilliganBundleIds {
            if let domain = readDomain(id), domainHoldsGameKeys(domain) {
                ids.append(id)
            }
        }
        return ids
    }

    /// Écrit une clé puis relit. Un échec d'écriture laisse la migration retentable.
    static func persist(_ standard: UserDefaults, _ value: Any, _ key: String) -> Bool {
        standard.set(value, forKey: key)
        return standard.object(forKey: key) != nil
    }

    /// Copie les clés d'un dictionnaire de domaine vers `standard`, sans écraser.
    @discardableResult
    static func copyDomain(
        _ domain: [String: Any],
        into standard: UserDefaults,
        write: ((UserDefaults, Any, String) -> Bool)? = nil
    ) -> Bool {
        let writer = write ?? persist
        var ok = true
        for pair in keyMap {
            if standard.object(forKey: pair.new) != nil { continue }
            if let value = domain[pair.new] ?? domain[pair.old] {
                if !writer(standard, value, pair.new) { ok = false }
            }
        }
        for (key, value) in domain {
            if isForbiddenKey(key) { continue }
            let destKey = mappedKey(key)
            if standard.object(forKey: destKey) == nil {
                if !writer(standard, value, destKey) { ok = false }
            }
        }
        return ok
    }

    enum DomainRead {
        case absent
        case unreadable
        case present([String: Any])
    }

    /// `persistentDomain` nil + fichier absent = rien à migrer.
    /// Fichier présent mais illisible = lecture impossible, on ne pose pas le drapeau.
    static func readPersistentDomain(_ id: String) -> DomainRead {
        if let domain = UserDefaults.standard.persistentDomain(forName: id) {
            return .present(domain)
        }
        let plist = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Preferences/\(id).plist")
        if !FileManager.default.fileExists(atPath: plist.path) {
            return .absent
        }
        guard let data = try? Data(contentsOf: plist),
              let obj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = obj as? [String: Any] else {
            return .unreadable
        }
        return .present(dict)
    }

    static func migrate(
        standard: UserDefaults,
        readDomain: (String) -> [String: Any]?
    ) {
        migrate(
            standard: standard,
            read: { id in
                if let domain = readDomain(id) { return .present(domain) }
                return .absent
            }
        )
    }

    @discardableResult
    static func migrate(
        standard: UserDefaults,
        read: (String) -> DomainRead,
        write: ((UserDefaults, Any, String) -> Bool)? = nil
    ) -> Bool {
        if standard.bool(forKey: flagKey) { return true }

        let writer = write ?? persist
        var ok = true

        for pair in keyMap {
            if standard.object(forKey: pair.new) != nil { continue }
            if let value = standard.object(forKey: pair.old) {
                if !writer(standard, value, pair.new) { ok = false }
            }
        }

        var ids = baseOldBundleIds
        for id in gilliganBundleIds {
            switch read(id) {
            case .unreadable:
                return false
            case .absent:
                continue
            case .present(let domain):
                if domainHoldsGameKeys(domain) { ids.append(id) }
            }
        }

        for bundle in ids {
            switch read(bundle) {
            case .unreadable:
                return false
            case .absent:
                continue
            case .present(let domain):
                if !copyDomain(domain, into: standard, write: writer) { ok = false }
            }
        }

        if !ok { return false }

        if !writer(standard, true, flagKey) { return false }
        return standard.bool(forKey: flagKey)
    }
}
