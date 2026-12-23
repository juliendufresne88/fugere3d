import CBlocFugeur
import Foundation
import simd

/// Renfort de lisibilité de la pause du jeu principal.
/// La carte, les boutons et le silence de la PR #16 restent en place.
/// Windows titre la pause en accent, plus grand que le `pal.frame` 16 pt du Mac.
enum MacPauseLisible {
    static let titrePoints: Float = 22
    static let aidePoints: Float = 12
    static let voileAlpha: Float = 0.62
    static let plaqueAlpha: Float = 0.94

    static func doitRenforcer(phase: Int32, optionsOuvert: Bool, styleOuvert: Bool) -> Bool {
        phase == Int32(BF_PHASE_PAUSE) && !optionsOuvert && !styleOuvert
    }

    static func échelle(_ points: Float, pointScale: Float) -> Float {
        points * max(pointScale, 1) / Float(PixelFont.rows)
    }

    /// Recouvre le voile trop léger, pose une plaque sous le titre, puis réécrit
    /// le titre en accent. Les boutons déjà posés par `Hud.swift` ne bougent pas.
    static func renforcer(
        _ ui: inout InterfaceModel,
        largeur: Float,
        hauteur: Float,
        titre: String,
        pointScale: Float
    ) {
        let pal = ui.palette
        /* Le voile 0,45 de Hud.swift laisse trop voir le puits. On le densifie
           sur place pour ne pas recouvrir la carte déjà dessinée. */
        for i in ui.marks.indices {
            if case .fill(let r, let c, let a) = ui.marks[i],
               r.x == 0, r.y == 0, abs(r.w - largeur) < 1, abs(r.h - hauteur) < 1, a < voileAlpha {
                ui.marks[i] = .fill(r, c, voileAlpha)
            }
        }

        var zc = BfPauseChrome()
        bf_pause_chrome(largeur, hauteur, &zc)
        let u = max(zc.u, 0.7)
        let pad = bf_frame_pad(8 * u, u)
        let plaque = UIRect(
            x: zc.card.x + pad,
            y: zc.card.y + pad * 0.35,
            w: max(8, zc.card.w - pad * 2),
            h: 52 * u
        )
        ui.marks.append(.fill(plaque, pal.well, plaqueAlpha))

        let titreAffiche = titre.isEmpty ? "PAUSE" : titre
        ui.marks.append(.text(
            zc.card.x + zc.card.w * 0.5,
            plaque.y + 6 * u,
            échelle(titrePoints, pointScale: pointScale),
            titreAffiche,
            pal.accent,
            plaque.w - 8 * u,
            true
        ))
        ui.marks.append(.text(
            zc.card.x + zc.card.w * 0.5,
            plaque.y + 30 * u,
            échelle(aidePoints, pointScale: pointScale),
            "P : reprendre     F11 : plein écran",
            pal.text,
            plaque.w - 8 * u,
            true
        ))
    }
}
