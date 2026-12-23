import Foundation

/// Instantané des options persistées, calqué sur `persist_if_options_changed` Windows.
struct MacOptionsSnapshot: Equatable {
    var musicOn: Int32
    var style: Int32
    var voiceOn: Int32
    var volume: Int32
    var fullscreen: Int32
    var character: Int32

    static let vide = MacOptionsSnapshot(
        musicOn: -1, style: -1, voiceOn: -1, volume: -1, fullscreen: -1, character: -1
    )
}

enum MacOptionsSauve {
    /// `true` dès qu'une option a changé depuis la dernière écriture.
    static func aChangé(_ actuel: MacOptionsSnapshot, depuis sauvé: MacOptionsSnapshot) -> Bool {
        actuel != sauvé
    }
}
