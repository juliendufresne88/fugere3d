import Foundation

/// Copie des réglages UserDefaults après le changement de bundle.
/// Lit uniquement `persistentDomain(forName:)` : jamais NSGlobalDomain ni les clés système.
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

    /// Copie les clés d'un dictionnaire de domaine vers `standard`, sans écraser.
    static func copyDomain(_ domain: [String: Any], into standard: UserDefaults) {
        for pair in keyMap {
            if standard.object(forKey: pair.new) != nil { continue }
            if let value = domain[pair.new] ?? domain[pair.old] {
                standard.set(value, forKey: pair.new)
            }
        }
        for (key, value) in domain {
            if isForbiddenKey(key) { continue }
            let destKey = mappedKey(key)
            if standard.object(forKey: destKey) == nil {
                standard.set(value, forKey: destKey)
            }
        }
    }

    static func migrate(
        standard: UserDefaults,
        readDomain: (String) -> [String: Any]?
    ) {
        if standard.bool(forKey: flagKey) { return }

        for pair in keyMap {
            if standard.object(forKey: pair.new) != nil { continue }
            if let value = standard.object(forKey: pair.old) {
                standard.set(value, forKey: pair.new)
            }
        }

        for bundle in oldBundleIds(readDomain: readDomain) {
            guard let domain = readDomain(bundle) else { continue }
            copyDomain(domain, into: standard)
        }

        standard.set(true, forKey: flagKey)
    }
}
