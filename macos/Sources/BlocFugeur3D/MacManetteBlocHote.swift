import Foundation
import GameController

/// Découverte sans fil pour le jeu principal. Tetris Gilligan garde son propre branchement.
@MainActor
enum MacManetteBlocHote {
    private static var dejaLance = false

    static func preparerDecouverte() {
        guard !dejaLance else { return }
        dejaLance = true
        GCController.startWirelessControllerDiscovery(completionHandler: nil)
    }

    static func lire(_ pad: GCExtendedGamepad) -> MacManetteBlocPad {
        var snap = MacManetteBlocPad()
        snap.a = pad.buttonA.isPressed
        snap.b = pad.buttonB.isPressed
        snap.y = pad.buttonY.isPressed
        snap.menu = pad.buttonMenu.isPressed
        snap.haut = pad.dpad.up.isPressed
        snap.bas = pad.dpad.down.isPressed
        snap.gauche = pad.dpad.left.isPressed
        snap.droite = pad.dpad.right.isPressed
        snap.epauleDroite = pad.rightShoulder.isPressed
        snap.gachetteDroite = pad.rightTrigger.isPressed
        snap.stickX = pad.leftThumbstick.xAxis.value
        snap.stickY = pad.leftThumbstick.yAxis.value
        return snap
    }
}
