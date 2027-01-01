import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum TgCG {
    public static func color(_ c: (CGFloat, CGFloat, CGFloat), _ a: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: a)
    }

    public static func ns(_ c: (CGFloat, CGFloat, CGFloat), _ a: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: a)
    }

    public static func fill(_ ctx: CGContext, _ r: CGRect, _ c: (CGFloat, CGFloat, CGFloat), _ a: CGFloat = 1) {
        ctx.setFillColor(color(c, a))
        ctx.fill(r)
    }

    public static func fillRound(_ ctx: CGContext, _ r: CGRect, _ c: (CGFloat, CGFloat, CGFloat), _ a: CGFloat = 1, radius: CGFloat = 14) {
        ctx.setFillColor(color(c, a))
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: min(radius, r.width / 2, r.height / 2), cornerHeight: min(radius, r.width / 2, r.height / 2), transform: nil))
        ctx.fillPath()
    }

    public static func strokeRound(_ ctx: CGContext, _ r: CGRect, _ c: (CGFloat, CGFloat, CGFloat), width: CGFloat, radius: CGFloat = 14, alpha: CGFloat = 1) {
        ctx.setStrokeColor(color(c, alpha))
        ctx.setLineWidth(width)
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: min(radius, r.width / 2, r.height / 2), cornerHeight: min(radius, r.width / 2, r.height / 2), transform: nil))
        ctx.strokePath()
    }

    /// Texte AppKit, coordonnées y vers le bas (contexte retourné, comme `GilliganView`).
    public static func text(
        _ s: String,
        at p: CGPoint,
        size: CGFloat,
        color: NSColor,
        bold: Bool = true,
        center: Bool = true,
        shadow: Bool = true,
        maxWidth: CGFloat = 0
    ) {
        let font = bold ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size)
        var attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        if shadow {
            let sh = NSShadow()
            sh.shadowColor = NSColor.black.withAlphaComponent(0.75)
            sh.shadowOffset = NSSize(width: 0, height: -max(1, size * 0.06))
            sh.shadowBlurRadius = size * 0.12
            attrs[.shadow] = sh
        }
        let str = NSAttributedString(string: s, attributes: attrs)
        let sz = str.size()
        let origin = CGPoint(x: center ? p.x - sz.width / 2 : p.x, y: p.y - sz.height / 2)
        if maxWidth > 0, sz.width > maxWidth {
            let para = NSMutableParagraphStyle()
            para.alignment = center ? .center : .left
            var a = attrs
            a[.paragraphStyle] = para
            let boxed = NSAttributedString(string: s, attributes: a)
            let box = CGRect(x: center ? p.x - maxWidth / 2 : p.x, y: p.y - sz.height / 2, width: maxWidth, height: sz.height * 3)
            boxed.draw(with: box, options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            return
        }
        str.draw(at: origin)
        _ = origin
    }
}

public enum TgInterfaceDraw {
    /// Police en blocs 5 × 5 (mots PAUSE, TETRIS) : chaque « # » est un cube 3D de pièce.
    static let policeBlocs: [Character: [String]] = [
        "P": ["####.", "#...#", "####.", "#....", "#...."],
        "A": [".###.", "#...#", "#####", "#...#", "#...#"],
        "U": ["#...#", "#...#", "#...#", "#...#", ".###."],
        "S": [".####", "#....", ".###.", "....#", "####."],
        "E": ["#####", "#....", "####.", "#....", "#####"],
        "T": ["#####", "..#..", "..#..", "..#..", "..#.."],
        "R": ["####.", "#...#", "####.", "#..#.", "#...#"],
        "I": [".###.", "..#..", "..#..", "..#..", ".###."],
    ]
    /// Couleurs des lettres (ids de pièces de l'île) : corail, mangue, banane, lime, lagon, hibiscus.
    static let couleursBlocs = [7, 5, 2, 6, 1, 3]

    /// Largeur totale d'un mot en blocs (5 cases par lettre + 1 d'espace).
    public static func largeurMotBlocs(_ mot: String, cell: CGFloat) -> CGFloat {
        CGFloat(max(0, mot.count * 6 - 1)) * cell
    }

    /// Dessine un mot en cubes 3D centré sur `centre` (le relief vers le haut-droite est compensé pour un centrage exact).
    public static func drawMotBlocs(_ ctx: CGContext, _ mot: String, centre: CGPoint, cell: CGFloat, t: Double = 0, daltonien: Bool = false) {
        let w = largeurMotBlocs(mot, cell: cell)
        let relief = cell * 0.18
        let x0 = centre.x - w / 2 - relief / 2
        let y0 = centre.y - cell * 2.5 + relief / 2
        for (li, ch) in mot.uppercased().enumerated() {
            guard let rows = policeBlocs[ch] else { continue }
            let id = couleursBlocs[li % couleursBlocs.count]
            for (ry, row) in rows.enumerated() {
                for (rx, c) in row.enumerated() where c == "#" {
                    let r = CGRect(x: x0 + CGFloat(li * 6 + rx) * cell, y: y0 + CGFloat(ry) * cell, width: cell, height: cell)
                    drawCell(ctx, r, id: id, t: t, daltonien: daltonien)
                }
            }
        }
    }

    /// Mot « GILLIGAN » façon naufragé : veste rouge en haut, pantalon bleu en bas, petit chapeau blanc de marin, palmier.
    public static func drawMotGilligan(_ ctx: CGContext, centre: CGPoint, taille: CGFloat, t: Double = 0) {
        let font = NSFont.systemFont(ofSize: taille, weight: .black)
        let s = "GILLIGAN"
        let sz = (s as NSString).size(withAttributes: [.font: font])
        let r = CGRect(x: centre.x - sz.width / 2, y: centre.y - sz.height / 2, width: sz.width, height: sz.height)
        func dessiner(_ c: NSColor, _ clip: CGRect?, dx: CGFloat = 0, dy: CGFloat = 0, contour: Bool = false) {
            ctx.saveGState()
            if let clip { ctx.clip(to: clip) }
            var a: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: c]
            if contour { a[.strokeColor] = NSColor.white; a[.strokeWidth] = 5.0 }
            (s as NSString).draw(at: CGPoint(x: r.minX + dx, y: r.minY + dy), withAttributes: a)
            ctx.restoreGState()
        }
        /* ombre de sable, contour blanc, veste rouge (haut 56 %), pantalon bleu (bas) */
        dessiner(NSColor(srgbRed: 0.35, green: 0.22, blue: 0.08, alpha: 0.75), nil, dx: taille * 0.05, dy: taille * 0.06)
        dessiner(.white, nil, contour: true)
        let coupe = r.minY + r.height * 0.56
        dessiner(NSColor(srgbRed: 0.86, green: 0.12, blue: 0.10, alpha: 1), CGRect(x: r.minX - 4, y: r.minY - 4, width: r.width + 8, height: coupe - r.minY + 4))
        dessiner(NSColor(srgbRed: 0.12, green: 0.32, blue: 0.80, alpha: 1), CGRect(x: r.minX - 4, y: coupe, width: r.width + 8, height: r.maxY - coupe + 4))
        /* ceinture (couture) entre veste et pantalon */
        ctx.saveGState()
        ctx.setFillColor(TgCG.color((0.15, 0.10, 0.05), 0.55))
        ctx.fill(CGRect(x: r.minX + taille * 0.04, y: coupe - taille * 0.012, width: r.width - taille * 0.08, height: taille * 0.024))
        ctx.restoreGState()
        /* petit chapeau blanc de marin, penché sur le G */
        let hw = taille * 0.62
        let hx = r.minX + taille * 0.05
        let hy = r.minY + r.height * 0.18 - taille * 0.30
        ctx.saveGState()
        ctx.translateBy(x: hx + hw / 2, y: hy + taille * 0.15)
        ctx.rotate(by: -0.18)
        let bord = CGRect(x: -hw / 2, y: taille * 0.08, width: hw, height: taille * 0.12)
        let calotte = CGMutablePath()
        calotte.move(to: CGPoint(x: -hw * 0.32, y: taille * 0.12))
        calotte.addCurve(to: CGPoint(x: hw * 0.32, y: taille * 0.12), control1: CGPoint(x: -hw * 0.30, y: -taille * 0.16), control2: CGPoint(x: hw * 0.30, y: -taille * 0.16))
        calotte.closeSubpath()
        ctx.setFillColor(TgCG.color((0.97, 0.97, 0.94)))
        ctx.addPath(calotte); ctx.fillPath()
        ctx.fillEllipse(in: bord)
        ctx.setStrokeColor(TgCG.color((0.55, 0.55, 0.6), 0.9)); ctx.setLineWidth(max(1, taille * 0.02))
        ctx.addPath(calotte); ctx.strokePath()
        ctx.strokeEllipse(in: bord)
        ctx.restoreGState()
        /* touche insulaire : petit palmier au bout du mot */
        drawPalm(ctx, base: CGPoint(x: r.maxX + taille * 0.25, y: r.maxY - taille * 0.05), h: taille * 1.15, lean: -0.15, t: t)
    }

    public static func facteurTexte(_ state: TgUiState) -> CGFloat {
        state.options.tailleTexte.facteur
    }

    /// Choisit l'aide courte quand la taille est grande ou que la ligne pleine dépasse la largeur.
    public static func choisirAide(pleine: String, courte: String, taille: CGFloat, largeur: CGFloat, texteGrand: Bool) -> String {
        if courte.isEmpty || courte == pleine { return pleine }
        if texteGrand { return courte }
        if largeur <= 0 { return pleine }
        let font = NSFont.systemFont(ofSize: taille)
        let tw = (pleine as NSString).size(withAttributes: [.font: font]).width
        return tw > largeur ? courte : pleine
    }

    /// Aide clavier, ou glyphes + libellé manette si une manette est branchée.
    public static func drawLigneAide(
        _ ctx: CGContext,
        clavier: String,
        state: TgUiState,
        contexte: TgManetteContexteAide,
        at p: CGPoint,
        size: CGFloat,
        color: NSColor,
        textes: TgInterfaceTextes? = nil,
        maxWidth: CGFloat = 0
    ) {
        let lib = textes?.manetteTextes ?? .secours
        let s = TgManetteAide.texte(clavier: clavier, manette: state.manette, contexte: contexte, libelles: lib)
        if state.manette.connectee {
            let font = NSFont.systemFont(ofSize: size)
            let tw = (s as NSString).size(withAttributes: [.font: font]).width
            let gh = size * 1.35
            let g0: TgManetteGlyphe?
            let g1: TgManetteGlyphe?
            switch contexte {
            case .options, .guide: g0 = .dpad; g1 = .retour
            case .over, .pause: g0 = .valider; g1 = .retour
            case .jeu: g0 = .valider; g1 = .retour
            case .musique, .intro, .titre:
                g0 = nil; g1 = nil
            }
            if let g0 {
                let left = CGRect(x: p.x - tw / 2 - gh * 1.25, y: p.y - gh * 0.45, width: gh, height: gh)
                g0.dessiner(ctx, dans: left, profil: state.manette.profil, color: color)
            }
            if let g1 {
                let right = CGRect(x: p.x + tw / 2 + gh * 0.15, y: p.y - gh * 0.45, width: gh, height: gh)
                g1.dessiner(ctx, dans: right, profil: state.manette.profil, color: color)
            }
        }
        TgCG.text(s, at: p, size: size, color: color, bold: false, maxWidth: maxWidth)
    }



    public static func drawBackground(_ ctx: CGContext, _ b: CGRect, t: Double = 0) {
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        if let g = CGGradient(colorsSpace: cs,
                              colors: [TgCG.color(TgIslandColor.skyTop), TgCG.color(TgIslandColor.skyHorizon)] as CFArray,
                              locations: [0, 1]) {
            ctx.drawLinearGradient(g, start: CGPoint(x: b.midX, y: 0), end: CGPoint(x: b.midX, y: b.height * 0.55), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        /* Soleil */
        let sunR = b.height * 0.09
        let sun = CGRect(x: b.width * 0.72 - sunR, y: b.height * 0.38 - sunR, width: sunR * 2, height: sunR * 2)
        if let g = CGGradient(colorsSpace: cs,
                              colors: [TgCG.color((1, 0.95, 0.65), 0.95), TgCG.color((1, 0.55, 0.2), 0.0)] as CFArray,
                              locations: [0, 1]) {
            ctx.drawRadialGradient(g, startCenter: CGPoint(x: sun.midX, y: sun.midY), startRadius: 0,
                                   endCenter: CGPoint(x: sun.midX, y: sun.midY), endRadius: sunR * 2.4, options: [.drawsAfterEndLocation])
        }
        ctx.setFillColor(TgCG.color((1, 0.9, 0.55)))
        ctx.fillEllipse(in: sun)
        /* Mer */
        let seaY = b.height * 0.55
        if let g = CGGradient(colorsSpace: cs,
                              colors: [TgCG.color(TgIslandColor.seaShallow), TgCG.color(TgIslandColor.seaDeep)] as CFArray,
                              locations: [0, 1]) {
            ctx.drawLinearGradient(g, start: CGPoint(x: b.midX, y: seaY), end: CGPoint(x: b.midX, y: b.maxY), options: [])
        }
        ctx.setStrokeColor(TgCG.color((0.7, 0.95, 0.95), 0.28))
        ctx.setLineWidth(1.5)
        for i in 0..<8 {
            let yy = seaY + b.height * 0.03 * CGFloat(i + 1)
            let amp = 4 + CGFloat(i) * 0.6
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: yy))
            var x: CGFloat = 0
            while x <= b.width {
                let y = yy + sin(x * 0.02 + CGFloat(t) * 1.4 + CGFloat(i)) * amp
                path.addLine(to: CGPoint(x: x, y: y))
                x += 8
            }
            ctx.addPath(path)
            ctx.strokePath()
        }
        /* Plage */
        let sandY = b.height * 0.84
        let sand = CGMutablePath()
        sand.move(to: CGPoint(x: 0, y: b.maxY))
        sand.addLine(to: CGPoint(x: 0, y: sandY))
        var sx: CGFloat = 0
        while sx <= b.width {
            sand.addLine(to: CGPoint(x: sx, y: sandY - 8 * sin(sx * 0.01)))
            sx += 10
        }
        sand.addLine(to: CGPoint(x: b.maxX, y: b.maxY))
        sand.closeSubpath()
        ctx.setFillColor(TgCG.color(TgIslandColor.sand))
        ctx.addPath(sand)
        ctx.fillPath()
        drawPalm(ctx, base: CGPoint(x: b.width * 0.08, y: b.height * 0.92), h: b.height * 0.42, lean: 0.18, t: t)
        drawPalm(ctx, base: CGPoint(x: b.width * 0.93, y: b.height * 0.94), h: b.height * 0.48, lean: -0.22, t: t)
    }

    public static func drawPalm(_ ctx: CGContext, base: CGPoint, h: CGFloat, lean: CGFloat, t: Double) {
        let sway = CGFloat(sin(t * 1.1)) * 0.04
        let top = CGPoint(x: base.x + h * (lean + sway), y: base.y - h)
        ctx.setStrokeColor(TgCG.color((0.42, 0.28, 0.12)))
        ctx.setLineWidth(h * 0.06)
        ctx.setLineCap(.round)
        ctx.move(to: base)
        ctx.addQuadCurve(to: top, control: CGPoint(x: base.x + h * lean * 0.4, y: base.y - h * 0.5))
        ctx.strokePath()
        ctx.setFillColor(TgCG.color((0.18, 0.55, 0.22)))
        for i in 0..<7 {
            let a = CGFloat(i) / 6 * .pi - .pi / 2 + lean
            let leaf = CGMutablePath()
            let tip = CGPoint(x: top.x + cos(a) * h * 0.38, y: top.y + sin(a) * h * 0.22)
            leaf.move(to: top)
            leaf.addQuadCurve(to: tip, control: CGPoint(x: (top.x + tip.x) / 2 + sin(a) * 12, y: (top.y + tip.y) / 2))
            ctx.setStrokeColor(TgCG.color((0.18, 0.55, 0.22)))
            ctx.setLineWidth(h * 0.035)
            ctx.addPath(leaf)
            ctx.strokePath()
        }
    }

    public static func drawBambooFrame(_ ctx: CGContext, _ frame: CGRect, cell: CGFloat) {
        TgCG.fill(ctx, frame, TgIslandColor.bamboo)
        TgCG.fill(ctx, frame.insetBy(dx: cell * 0.35, dy: cell * 0.35), TgIslandColor.well, 0.82)
        ctx.setStrokeColor(TgCG.color(TgIslandColor.bambooDark))
        ctx.setLineWidth(2)
        var yy = frame.minY
        while yy < frame.maxY {
            ctx.stroke(CGRect(x: frame.minX, y: yy, width: cell * 0.35, height: cell))
            ctx.stroke(CGRect(x: frame.maxX - cell * 0.35, y: yy, width: cell * 0.35, height: cell))
            yy += cell
        }
    }

    public static func drawCell(_ ctx: CGContext, _ r: CGRect, id: Int, alpha: CGFloat = 1, t: Double = 0, daltonien: Bool = false) {
        if id == 8 {
            let w = CGFloat(sin(t * 10 + Double(r.minX + r.minY) * 0.05)) * 0.05
            let jr = r.insetBy(dx: r.width * w, dy: -r.height * w).insetBy(dx: 1, dy: 1)
            drawJelloCube(ctx, jr, alpha: alpha, daltonien: daltonien)
            return
        }
        let c = TgIslandColor.piece(id, daltonien: daltonien)
        let d = r.width * 0.18
        let top = CGMutablePath()
        top.move(to: CGPoint(x: r.minX, y: r.minY))
        top.addLine(to: CGPoint(x: r.minX + d, y: r.minY - d))
        top.addLine(to: CGPoint(x: r.maxX + d, y: r.minY - d))
        top.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        top.closeSubpath()
        let side = CGMutablePath()
        side.move(to: CGPoint(x: r.maxX, y: r.minY))
        side.addLine(to: CGPoint(x: r.maxX + d, y: r.minY - d))
        side.addLine(to: CGPoint(x: r.maxX + d, y: r.maxY - d))
        side.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        side.closeSubpath()
        ctx.setFillColor(TgCG.color((c.0 * 0.55, c.1 * 0.55, c.2 * 0.55), alpha))
        ctx.addPath(side); ctx.fillPath()
        ctx.setFillColor(TgCG.color((min(1, c.0 * 0.6 + 0.4), min(1, c.1 * 0.6 + 0.4), min(1, c.2 * 0.6 + 0.4)), alpha))
        ctx.addPath(top); ctx.fillPath()
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        ctx.saveGState()
        ctx.clip(to: r)
        if let g = CGGradient(colorsSpace: cs,
                              colors: [TgCG.color((min(1, c.0 + 0.15), min(1, c.1 + 0.15), min(1, c.2 + 0.15)), alpha),
                                       TgCG.color((c.0 * 0.75, c.1 * 0.75, c.2 * 0.75), alpha)] as CFArray,
                              locations: [0, 1]) {
            ctx.drawLinearGradient(g, start: CGPoint(x: r.minX, y: r.minY), end: CGPoint(x: r.maxX, y: r.maxY), options: [])
        }
        ctx.restoreGState()
        ctx.setStrokeColor(TgCG.color((0, 0, 0), 0.25 * alpha))
        ctx.setLineWidth(1)
        ctx.stroke(r)
    }

    public static func drawJelloCube(_ ctx: CGContext, _ r: CGRect, alpha: CGFloat, daltonien: Bool = false) {
        let c = TgIslandColor.piece(8, daltonien: daltonien)
        ctx.saveGState()
        ctx.setFillColor(TgCG.color(c, 0.45 * alpha))
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: 4, cornerHeight: 4, transform: nil))
        ctx.fillPath()
        ctx.setStrokeColor(TgCG.color((0.7, 1, 0.75), 0.85 * alpha))
        ctx.setLineWidth(2)
        ctx.addPath(CGPath(roundedRect: r.insetBy(dx: 1, dy: 1), cornerWidth: 3, cornerHeight: 3, transform: nil))
        ctx.strokePath()
        ctx.setFillColor(TgCG.color((1, 1, 1), 0.35 * alpha))
        ctx.fillEllipse(in: CGRect(x: r.minX + r.width * 0.15, y: r.minY + r.height * 0.12, width: r.width * 0.28, height: r.height * 0.18))
        ctx.restoreGState()
    }

    public static func drawNextPiece(_ ctx: CGContext, in panel: CGRect, piece: Int, jello: Bool, cell: CGFloat, t: Double, daltonien: Bool = false) {
        let cells = TgPieceShape.cells(piece: piece, rot: 0)
        guard !cells.isEmpty else { return }
        let cs = cell * 0.8
        let xs = cells.map { CGFloat($0.0) }
        let ys = cells.map { CGFloat($0.1) }
        let minX = xs.min()!, maxX = xs.max()!
        let minY = ys.min()!, maxY = ys.max()!
        let id = jello ? 8 : piece
        /* Cases déjà en y vers le haut (tg_piece_cells) : on les recentre dans le panneau (y vers le bas). */
        for c in cells {
            let r = CGRect(
                x: panel.midX + (CGFloat(c.0) - (minX + maxX) / 2) * cs - cs / 2,
                y: panel.minY + cell * 2.35 + ((-CGFloat(c.1)) - ((-maxY - minY) / 2)) * cs - cs / 2,
                width: cs, height: cs
            )
            drawCell(ctx, r, id: id, t: t, daltonien: daltonien)
        }
    }

    public static func drawHUD(_ ctx: CGContext, layout: TgUiLayout, snap: TgHudSnapshot, textes: TgInterfaceTextes, t: Double = 0, state: TgUiState? = nil) {
        let cs = layout.cell
        let f = state.map { facteurTexte($0) } ?? 1
        let dalton = state?.options.paletteDaltonienne ?? false
        let panel = layout.leftPanel
        TgCG.fillRound(ctx, panel, TgIslandColor.panel, 0.78, radius: 14)
        drawMotBlocs(ctx, "TETRIS", centre: CGPoint(x: panel.midX, y: panel.minY + cs * 0.9), cell: min(cs * 0.17, (panel.width - cs * 0.6) / 35), t: t, daltonien: dalton)
        TgCG.text("GILLIGAN", at: CGPoint(x: panel.midX, y: panel.minY + cs * 2.0), size: cs * 0.95 * f, color: TgCG.ns(TgIslandColor.cyan))
        TgCG.text("Krackhead Productions", at: CGPoint(x: panel.midX, y: panel.minY + cs * 2.9), size: cs * 0.36 * f, color: .white, bold: false)
        let rows: [(String, String)] = [
            (textes.hudScore, snap.scoreText),
            (textes.hudRecord, snap.recordText),
            (textes.hudNiveau, "\(snap.level)"),
            (textes.hudLignes, "\(snap.lines)"),
            (textes.hudJello, "\(snap.jelloLocked) (trous \(snap.jelloFilled))"),
        ]
        for (i, r) in rows.enumerated() {
            let y = panel.minY + cs * (4.0 + CGFloat(i) * 1.25)
            TgCG.text(r.0, at: CGPoint(x: panel.minX + cs * 0.4, y: y), size: cs * 0.42 * f, color: TgCG.ns(TgIslandColor.muted), center: false)
            TgCG.text(r.1, at: CGPoint(x: panel.minX + cs * 0.4, y: y + cs * 0.5), size: cs * 0.55 * f, color: .white, center: false)
        }
        let np = layout.nextPanel
        TgCG.fillRound(ctx, np, TgIslandColor.panel, 0.78, radius: 14)
        let nextTitle = snap.nextIsJello ? textes.hudProchaineJello : textes.hudProchaineCourt
        let nextColor = snap.nextIsJello ? TgCG.ns(TgIslandColor.piece(8, daltonien: dalton)) : NSColor.white
        TgCG.text(nextTitle, at: CGPoint(x: np.midX, y: np.minY + cs * 0.6), size: cs * 0.45 * f, color: nextColor)
        drawNextPiece(ctx, in: np, piece: snap.nextPiece, jello: snap.nextIsJello, cell: cs, t: t, daltonien: dalton)
        let help = [
            textes.ligneAstuce(11),
            textes.ligneAstuce(12),
            textes.ligneAstuce(13),
            textes.ligneAstuce(14),
        ]
        /* Fond sombre derrière l'aide et l'explication Jell-O : lisible même devant le soleil. */
        let aideFond = CGRect(x: layout.helpOrigin.x - cs * 0.3, y: layout.helpOrigin.y - cs * 0.45,
                              width: np.width + cs * 0.1, height: cs * (0.6 * 4 + 0.35 + 0.46 * 5 + 0.5))
        TgCG.fillRound(ctx, aideFond, TgIslandColor.panel, 0.78, radius: 12)
        for (i, h) in help.enumerated() {
            TgCG.text(h, at: CGPoint(x: layout.helpOrigin.x, y: layout.helpOrigin.y + cs * 0.6 * CGFloat(i)), size: cs * 0.36 * f, color: .white, bold: false, center: false)
        }
        /* Explication du Jell-O (comportement exact de tg_fill_holes / lock_piece dans gilligan.c). */
        let jy = layout.helpOrigin.y + cs * 0.6 * CGFloat(help.count) + cs * 0.35
        let jello = [
            "JELL-O (bloc vert) :",
            "en se posant, il coule dans tous",
            "les trous sous lui et dans 1 colonne",
            "de chaque côté. Ces cases deviennent",
            "pleines et aident à finir des lignes.",
        ]
        for (i, l) in jello.enumerated() {
            TgCG.text(l, at: CGPoint(x: layout.helpOrigin.x, y: jy + cs * 0.46 * CGFloat(i)), size: cs * 0.31 * f, color: i == 0 ? TgCG.ns(TgIslandColor.piece(8, daltonien: dalton)) : NSColor.white.withAlphaComponent(0.9), bold: i == 0, center: false)
        }
    }

    public static func drawButton(_ ctx: CGContext, _ btn: TgUiButtonFrame, focused: Bool, cell: CGFloat, echelle: CGFloat = 1) {
        let fill = focused ? TgIslandColor.gold : TgIslandColor.panel
        let a: CGFloat = focused ? 0.95 : 0.88
        TgCG.fillRound(ctx, btn.rect, fill, a, radius: 10)
        TgCG.strokeRound(ctx, btn.rect, focused ? TgIslandColor.bambooDark : TgIslandColor.cyan, width: focused ? 3 : 1.5, radius: 10, alpha: focused ? 1 : 0.7)
        let col: NSColor = focused ? NSColor(srgbRed: 0.12, green: 0.08, blue: 0.02, alpha: 1) : .white
        TgCG.text(btn.title, at: CGPoint(x: btn.rect.midX, y: btn.rect.midY), size: max(16, cell * 0.48) * echelle, color: col, shadow: !focused)
    }

    public static func drawTitle(_ ctx: CGContext, layout: TgUiLayout, state: TgUiState, textes: TgInterfaceTextes, t: Double = 0) {
        let b = layout.bounds
        let cs = layout.cell
        let f = facteurTexte(state)
        let dalton = state.options.paletteDaltonienne
        drawMotBlocs(ctx, "TETRIS", centre: CGPoint(x: b.midX, y: b.height * 0.16), cell: cs * 0.30 * f, t: t, daltonien: dalton)
        drawMotGilligan(ctx, centre: CGPoint(x: b.midX, y: b.height * 0.285), taille: cs * 1.9 * f, t: t)
        TgCG.text(textes.slogan, at: CGPoint(x: b.midX, y: b.height * 0.40), size: cs * 0.50 * f, color: .white, bold: false)
        TgCG.text(textes.sousTitre, at: CGPoint(x: b.midX, y: b.height * 0.40 + cs * 0.85), size: cs * 0.42 * f, color: TgCG.ns(TgIslandColor.gold), bold: false)
        /* Pièces décoratives sur les côtés du logo, pour laisser de la place aux 4 boutons. */
        let decor: [(Int, CGFloat, CGFloat)] = [(1, -17.5, 0.20), (8, -17.5, 0.33), (3, 16.0, 0.20), (6, 16.0, 0.33)]
        for (id, ox, oy) in decor {
            let cell = cs * 0.38
            let origin = CGPoint(x: b.midX + ox * cell, y: b.height * oy)
            let cells = id == 8 ? TgPieceShape.cells(piece: 2, rot: 0) : TgPieceShape.cells(piece: id, rot: 0)
            for c in cells {
                let r = CGRect(x: origin.x + CGFloat(c.0) * cell, y: origin.y - CGFloat(c.1) * cell, width: cell, height: cell)
                drawCell(ctx, r, id: id, t: t, daltonien: dalton)
            }
        }
        for (i, btn) in layout.buttons.enumerated() {
            drawButton(ctx, btn, focused: i == state.focus, cell: cs, echelle: f)
        }
        /* aide_musique + aide_titre si une manette est branchée (ps/xbox/gen). */
        if state.manette.connectee {
            let lastY = layout.buttons.last.map { $0.rect.maxY } ?? (b.height * 0.82)
            let yMus = min(lastY + cs * 0.28, b.height * 0.86)
            let yTit = min(yMus + cs * 0.42, b.height * 0.905)
            drawLigneAide(ctx, clavier: "", state: state, contexte: .musique, at: CGPoint(x: b.midX, y: yMus), size: cs * 0.30 * f, color: .white, textes: textes)
            drawLigneAide(ctx, clavier: "", state: state, contexte: .titre, at: CGPoint(x: b.midX, y: yTit), size: cs * 0.30 * f, color: .white, textes: textes)
        }
        TgCG.text(textes.ligneAstuce(state.indexAstuce), at: CGPoint(x: b.midX, y: b.height * 0.93), size: cs * 0.38 * f, color: .white, bold: false)
    }

    /// Aide pendant l'intro Gilligan (stage transition) : aide_intro selon le profil, ou repli clavier.
    public static func drawIntroAide(_ ctx: CGContext, bounds b: CGRect, state: TgUiState, textes: TgInterfaceTextes?, cell: CGFloat? = nil) {
        let cs = cell ?? min(b.height * 0.84 / 20, b.width * 0.5 / 10)
        let f = facteurTexte(state)
        drawLigneAide(
            ctx,
            clavier: "Entrée : sauter l'intro",
            state: state,
            contexte: .intro,
            at: CGPoint(x: b.midX, y: b.height * 0.92),
            size: cs * 0.32 * f,
            color: .white,
            textes: textes
        )
    }

    public static func drawPause(_ ctx: CGContext, layout: TgUiLayout, state: TgUiState, textes: TgInterfaceTextes) {
        let b = layout.bounds
        TgCG.fill(ctx, b, (0, 0, 0), 0.55)
        let card = layout.overlayCard
        TgCG.fillRound(ctx, card, TgIslandColor.panel, 0.96, radius: 16)
        TgCG.strokeRound(ctx, card, TgIslandColor.bamboo, width: 6, radius: 16)
        let cs = layout.cell
        let f = facteurTexte(state)
        let bloc = TgUiLayout.pauseBloc(cs)
        let haut = card.minY + TgUiLayout.pausePad(cs)
        /* PAUSE en blocs 3D, centré exactement sur la carte (donc sur le puits et ses colonnes). */
        drawMotBlocs(ctx, "PAUSE", centre: CGPoint(x: card.midX, y: haut + cs * 0.15 + bloc * 2.5), cell: bloc, daltonien: state.options.paletteDaltonienne)
        TgCG.text(textes.lignePause(state.indexPause), at: CGPoint(x: card.midX, y: haut + bloc * 5 + cs * 0.3 + cs * 0.4), size: cs * 0.44 * f, color: .white, maxWidth: card.width - cs * 1.2)
        let firstPauseBtn = layout.buttons.first?.rect.minY ?? card.maxY
        drawLigneAide(ctx, clavier: "Entrée : valider  Échap : sortir", state: state, contexte: .pause, at: CGPoint(x: card.midX, y: firstPauseBtn - cs * 0.3), size: cs * 0.28 * f, color: .white, textes: textes)
        for (i, btn) in layout.buttons.enumerated() {
            drawButton(ctx, btn, focused: i == state.focus, cell: layout.cell, echelle: f)
        }
    }

    public static func drawOver(_ ctx: CGContext, layout: TgUiLayout, state: TgUiState, snap: TgHudSnapshot, scores: TgHighScores, textes: TgInterfaceTextes) {
        let b = layout.bounds
        TgCG.fill(ctx, b, (0, 0, 0), 0.55)
        let card = layout.overlayCard
        let cs = layout.cell
        let f = facteurTexte(state)
        let top10 = textes.top10
        let titreNaufrage = top10?.naufrage ?? "NAUFRAGE !"
        let titreTable = top10?.titre ?? textes.menuMeilleursScores
        let vide = top10?.vide ?? "Personne encore… à toi !"
        let nouveau = top10?.nouveau ?? textes.ligneRecord(state.indexRecord)
        let taPlace = top10?.taPlace ?? "Ta place :"
        let aide = top10?.aide ?? "Entrée : rejouer  Échap : sortir"
        let colRang = top10?.rang ?? "#"
        let colNom = top10?.nom ?? "NOM"
        let colScore = top10?.score ?? "SCORE"
        let colLignes = top10?.lignes ?? "LIGNES"
        let colNiv = top10?.niveau ?? "NIV."
        let colDate = top10?.date ?? "DATE"
        TgCG.fillRound(ctx, card, TgIslandColor.panel, 0.96, radius: 16)
        TgCG.strokeRound(ctx, card, TgIslandColor.wreck, width: 6, radius: 16)
        TgCG.text(titreNaufrage, at: CGPoint(x: card.midX, y: card.minY + cs * 0.75), size: cs * 0.85 * f, color: TgCG.ns(TgIslandColor.wreck))
        /* Pas de « NAUFRAGE ! » en double : on retire le titre s'il ouvre déjà la phrase. */
        var phraseN = textes.ligneNaufrage(state.indexNaufrage)
        let titreSansEsp = titreNaufrage.trimmingCharacters(in: .whitespaces)
        if !titreSansEsp.isEmpty, phraseN.uppercased().hasPrefix(titreSansEsp.uppercased()) {
            phraseN = String(phraseN.dropFirst(titreSansEsp.count)).trimmingCharacters(in: .whitespaces)
        }
        if !phraseN.isEmpty {
            TgCG.text(phraseN, at: CGPoint(x: card.midX, y: card.minY + cs * 1.45), size: cs * 0.38 * f, color: .white, maxWidth: card.width - cs)
        }
        TgCG.text("\(textes.hudScore)  \(snap.scoreText)", at: CGPoint(x: card.midX, y: card.minY + cs * 2.05), size: cs * 0.48 * f, color: .white)
        var yCursor = card.minY + cs * 2.55
        if scores.lastRank == 1 {
            TgCG.text(nouveau, at: CGPoint(x: card.midX, y: yCursor), size: cs * 0.38 * f, color: TgCG.ns(TgIslandColor.gold), maxWidth: card.width - cs)
            yCursor += cs * 0.5
        }
        if scores.lastRank > 0 {
            TgCG.text("\(taPlace) \(scores.lastRank)", at: CGPoint(x: card.midX, y: yCursor), size: cs * 0.36 * f, color: TgCG.ns(TgIslandColor.cyan))
            yCursor += cs * 0.48
        }
        if state.saisieNomActive {
            /* Saisie du nom : 3 cases (lettres ou chiffres), curseur clignotant. */
            let boite = cs * 0.62
            let ecart = cs * 0.14
            let total = boite * 3 + ecart * 2
            let invite = "TON NOM :"
            let tailleInv = cs * 0.40 * f
            let largInv = (invite as NSString).size(withAttributes: [.font: NSFont.boldSystemFont(ofSize: tailleInv)]).width
            let x0 = card.midX - (largInv + cs * 0.3 + total) / 2
            TgCG.text(invite, at: CGPoint(x: x0, y: yCursor + boite * 0.5), size: tailleInv, color: TgCG.ns(TgIslandColor.gold), center: false)
            let bx = x0 + largInv + cs * 0.3
            let lettres = Array(state.saisieNom)
            let clignote = Int(Date().timeIntervalSinceReferenceDate * 2.5) % 2 == 0
            for i in 0..<3 {
                let r = CGRect(x: bx + CGFloat(i) * (boite + ecart), y: yCursor, width: boite, height: boite)
                TgCG.fillRound(ctx, r, TgIslandColor.well, 0.95, radius: 6)
                let actif = i == lettres.count
                TgCG.strokeRound(ctx, r, actif ? TgIslandColor.gold : TgIslandColor.cyan, width: actif ? 2.5 : 1.2, radius: 6)
                if i < lettres.count {
                    TgCG.text(String(lettres[i]), at: CGPoint(x: r.midX, y: r.midY), size: boite * 0.62, color: .white, shadow: false)
                } else if actif && clignote {
                    TgCG.fill(ctx, CGRect(x: r.midX - boite * 0.22, y: r.maxY - boite * 0.24, width: boite * 0.44, height: max(2, boite * 0.07)), TgIslandColor.gold)
                }
            }
            yCursor += boite + cs * 0.22
            TgCG.text("3 lettres ou chiffres · Retour arrière : effacer · Entrée : valider", at: CGPoint(x: card.midX, y: yCursor), size: cs * 0.27 * f, color: TgCG.ns(TgIslandColor.muted), bold: false, maxWidth: card.width - cs)
            yCursor += cs * 0.42
        }
        TgCG.text(titreTable, at: CGPoint(x: card.midX, y: yCursor), size: cs * 0.36 * f, color: TgCG.ns(TgIslandColor.gold))
        yCursor += cs * 0.45
        let pad = cs * 0.55
        let table = CGRect(x: card.minX + pad, y: yCursor, width: card.width - pad * 2, height: cs * 6.2)
        let cols: [(String, CGFloat, CGFloat)] = [
            /* titre, x relatif, largeur relative */
            (colRang, 0.00, 0.08),
            (colNom, 0.08, 0.14),
            (colScore, 0.22, 0.22),
            (colLignes, 0.44, 0.16),
            (colNiv, 0.60, 0.12),
            (colDate, 0.72, 0.28),
        ]
        func colFrame(_ c: (String, CGFloat, CGFloat), y: CGFloat, h: CGFloat) -> CGRect {
            CGRect(x: table.minX + c.1 * table.width, y: y, width: c.2 * table.width, height: h)
        }
        let headerH = cs * 0.42
        for c in cols {
            let r = colFrame(c, y: table.minY, h: headerH)
            TgCG.text(c.0, at: CGPoint(x: r.minX + 2, y: r.midY), size: cs * 0.28 * f, color: TgCG.ns(TgIslandColor.gold), center: false, shadow: false, maxWidth: r.width)
        }
        let rowH = (table.height - headerH) / CGFloat(TgHighScores.maxCount)
        if scores.entries.isEmpty {
            TgCG.text(vide, at: CGPoint(x: table.midX, y: table.midY + headerH * 0.4), size: cs * 0.38 * f, color: .white, maxWidth: table.width)
        } else {
            for i in 0..<TgHighScores.maxCount {
                let y = table.minY + headerH + CGFloat(i) * rowH
                let highlight = scores.lastRank == i + 1
                if highlight {
                    let hr = CGRect(x: table.minX, y: y, width: table.width, height: rowH * 0.92)
                    TgCG.fillRound(ctx, hr, TgIslandColor.gold, 0.18, radius: 4)
                }
                let col: NSColor = highlight ? TgCG.ns(TgIslandColor.gold) : (i < scores.entries.count ? .white : TgCG.ns(TgIslandColor.muted))
                let values: [String]
                if i < scores.entries.count {
                    let e = scores.entries[i]
                    let nomVu = (highlight && state.saisieNomActive) ? String((state.saisieNom + "___").prefix(3)) : e.nom
                    values = [String(i + 1), nomVu, TgScoreRules.format(e.score), e.lignesAffichees, e.niveauAffiche, e.dateAffichee]
                } else {
                    values = [String(i + 1), "—", "------", "—", "—", "—"]
                }
                for (ci, c) in cols.enumerated() {
                    let r = colFrame(c, y: y, h: rowH)
                    TgCG.text(values[ci], at: CGPoint(x: r.minX + 2, y: r.midY), size: cs * 0.28 * f, color: col, center: false, shadow: false, maxWidth: r.width - 2)
                }
            }
        }
        let firstBtnY = layout.buttons.first?.rect.minY ?? card.maxY - cs
        drawLigneAide(ctx, clavier: aide, state: state, contexte: .over, at: CGPoint(x: card.midX, y: min(table.maxY + cs * 0.35, firstBtnY - cs * 0.35)), size: cs * 0.30 * f, color: TgCG.ns(TgIslandColor.muted), textes: textes)
        for (i, btn) in layout.buttons.enumerated() {
            drawButton(ctx, btn, focused: i == state.focus, cell: cs, echelle: f)
        }
    }

    public static func drawCredits(_ ctx: CGContext, layout: TgUiLayout, state: TgUiState, textes: TgInterfaceTextes, credits: TgCredits? = nil) {
        let b = layout.bounds
        TgCG.fill(ctx, b, (0, 0, 0), 0.62)
        let card = layout.overlayCard
        let cs = layout.cell
        let f = facteurTexte(state)
        TgCG.fillRound(ctx, card, TgIslandColor.panel, 0.96, radius: 16)
        TgCG.strokeRound(ctx, card, TgIslandColor.cyan, width: 5, radius: 16)
        TgCG.text(textes.menuCredits, at: CGPoint(x: card.midX, y: card.minY + cs * 0.95), size: cs * 0.9 * f, color: TgCG.ns(TgIslandColor.cyan))
        let cr = credits ?? textes.credits ?? .secours
        let top = card.minY + cs * 1.7
        let bottom = layout.buttons.first.map { $0.rect.minY - cs * 0.35 } ?? (card.maxY - cs * 1.6)
        let rowH = max(cs * 0.42, min(cs * 0.58, 22))
        ctx.saveGState()
        ctx.clip(to: CGRect(x: card.minX + 4, y: top - rowH * 0.4, width: card.width - 8, height: max(0, bottom - top + rowH * 0.2)))
        /* Défilement : lignes longues enveloppées, décalage bouclé (fin → pause → retour au début). */
        let tailleL = max(10, rowH * 0.72) * f
        let largeurL = card.width - cs * 1.2
        var env: [String] = []
        for line in cr.lignes {
            if line.isEmpty { env.append(""); continue }
            let font = NSFont.boldSystemFont(ofSize: tailleL)
            var cur = ""
            for w in line.split(separator: " ") {
                let essai = cur.isEmpty ? String(w) : cur + " " + w
                if (essai as NSString).size(withAttributes: [.font: font]).width > largeurL, !cur.isEmpty { env.append(cur); cur = String(w) } else { cur = essai }
            }
            env.append(cur)
        }
        let visibles = max(1, (bottom - top) / rowH)
        let maxDef = max(0, CGFloat(env.count) - visibles + 1)
        let cycle = maxDef + 3
        var def = state.defilementCredits.truncatingRemainder(dividingBy: max(1, cycle))
        def = min(def, maxDef)
        var y = top - def * rowH
        for line in env {
            if y > bottom { break }
            if y < top - rowH { y += line.isEmpty ? rowH * 0.45 : rowH; continue }
            if line.isEmpty {
                y += rowH * 0.45
                continue
            }
            /* Les titres de section (reproduits dans `lignes`) sont un peu plus dorés. */
            let estTitre = cr.sections.contains(where: { $0.titre == line })
            let col: NSColor = estTitre ? TgCG.ns(TgIslandColor.gold) : .white
            TgCG.text(line, at: CGPoint(x: card.midX, y: y), size: max(10, rowH * 0.72) * f, color: col, bold: estTitre, shadow: false, maxWidth: card.width - cs * 1.2)
            y += rowH
        }
        ctx.restoreGState()
        for (i, btn) in layout.buttons.enumerated() {
            drawButton(ctx, btn, focused: i == state.focus, cell: cs, echelle: f)
        }
    }

    public static func drawSucces(_ ctx: CGContext, layout: TgUiLayout, state: TgUiState, textes: TgInterfaceTextes, catalogue: TgSuccesCatalogue? = nil) {
        let b = layout.bounds
        TgCG.fill(ctx, b, (0, 0, 0), 0.62)
        let card = layout.overlayCard
        let cs = layout.cell
        let f = facteurTexte(state)
        TgCG.fillRound(ctx, card, TgIslandColor.panel, 0.96, radius: 16)
        TgCG.strokeRound(ctx, card, TgIslandColor.gold, width: 5, radius: 16)
        let cat = catalogue ?? textes.succes ?? TgSuccesCatalogue(libelles: .secours)
        let lib = cat.libelles
        TgCG.text(lib.titre, at: CGPoint(x: card.midX, y: card.minY + cs * 0.85), size: cs * 0.85 * f, color: TgCG.ns(TgIslandColor.gold))
        let prog = lib.ligneProgression(debloques: cat.nombreDebloques, total: cat.total)
        TgCG.text(prog, at: CGPoint(x: card.midX, y: card.minY + cs * 1.55), size: cs * 0.38 * f, color: .white, bold: false)
        let top = card.minY + cs * 2.05
        let bottom = layout.buttons.first.map { $0.rect.minY - cs * 0.55 } ?? (card.maxY - cs * 1.8)
        let lignes = cat.lignesAffichees()
        let rowH = max(cs * 0.62, min(cs * 0.78, (bottom - top) / CGFloat(max(1, lignes.count))))
        let visiblesS = max(1, Int((bottom - top) / rowH))
        let debutS = min(max(0, state.indexSucces), max(0, lignes.count - visiblesS))
        ctx.saveGState()
        ctx.clip(to: CGRect(x: card.minX + 4, y: top - 4, width: card.width - 8, height: max(0, bottom - top + 4)))
        if lignes.isEmpty {
            TgCG.text(lib.vide, at: CGPoint(x: card.midX, y: (top + bottom) / 2), size: cs * 0.4 * f, color: .white, bold: false)
        }
        if debutS > 0 {
            TgCG.text("▲", at: CGPoint(x: card.maxX - cs * 0.6, y: top), size: cs * 0.32, color: TgCG.ns(TgIslandColor.gold), shadow: false)
        }
        if debutS + visiblesS < lignes.count {
            TgCG.text("▼", at: CGPoint(x: card.maxX - cs * 0.6, y: bottom - cs * 0.2), size: cs * 0.32, color: TgCG.ns(TgIslandColor.gold), shadow: false)
        }
        for (i, ligne) in lignes.enumerated() where i >= debutS {
            let y = top + rowH * 0.5 + CGFloat(i - debutS) * rowH
            if y + rowH * 0.45 > bottom + 1 { break }
            let marque = ligne.debloque ? "★" : (ligne.masque ? "?" : "○")
            let nomCol: NSColor = ligne.debloque ? TgCG.ns(TgIslandColor.gold) : (ligne.masque ? NSColor.white.withAlphaComponent(0.7) : .white)
            let descCol = NSColor.white.withAlphaComponent(ligne.debloque ? 0.9 : 0.55)
            TgCG.text(marque, at: CGPoint(x: card.minX + cs * 0.7, y: y), size: max(10, rowH * 0.45) * f, color: nomCol, center: false, shadow: false)
            TgCG.text(ligne.nom, at: CGPoint(x: card.minX + cs * 1.35, y: y - rowH * 0.12), size: max(9, rowH * 0.36) * f, color: nomCol, bold: true, center: false, shadow: false, maxWidth: card.width - cs * 5.2)
            TgCG.text(ligne.description, at: CGPoint(x: card.minX + cs * 1.35, y: y + rowH * 0.28), size: max(8, rowH * 0.30) * f, color: descCol, bold: false, center: false, shadow: false, maxWidth: card.width - cs * 5.2)
            let etat = ligne.debloque ? lib.debloque : lib.verrouille
            let etatCol: NSColor = ligne.debloque ? TgCG.ns(TgIslandColor.lime) : NSColor.white.withAlphaComponent(0.45)
            TgCG.text(etat, at: CGPoint(x: card.maxX - cs * 2.6, y: y), size: max(8, rowH * 0.30) * f, color: etatCol, bold: false, shadow: false, maxWidth: cs * 4.4)
        }
        ctx.restoreGState()
        TgCG.text(lib.aide, at: CGPoint(x: card.midX, y: (layout.buttons.first?.rect.minY ?? card.maxY) - cs * 0.28), size: cs * 0.32 * f, color: .white, bold: false)
        for (i, btn) in layout.buttons.enumerated() {
            drawButton(ctx, btn, focused: i == state.focus, cell: cs, echelle: f)
        }
    }


    public static func drawOptions(_ ctx: CGContext, layout: TgUiLayout, state: TgUiState, textes: TgInterfaceTextes, options: TgOptions? = nil, choix: TgChoixSons? = nil) {
        let b = layout.bounds
        TgCG.fill(ctx, b, (0, 0, 0), 0.62)
        let card = layout.overlayCard
        let cs = layout.cell
        let f = facteurTexte(state)
        TgCG.fillRound(ctx, card, TgIslandColor.panel, 0.96, radius: 16)
        TgCG.strokeRound(ctx, card, TgIslandColor.cyan, width: 5, radius: 16)
        let lib = textes.optionsTextes ?? .secours
        let opt = options ?? state.options
        let ch = choix ?? (state.choixSons.forces.isEmpty ? (textes.choixSons ?? state.choixSons) : state.choixSons)
        TgCG.text(lib.titre, at: CGPoint(x: card.midX, y: card.minY + cs * 0.85), size: cs * 0.85 * f, color: TgCG.ns(TgIslandColor.cyan))
        let top = card.minY + cs * 1.7
        let bottom = layout.buttons.first.map { $0.rect.minY - cs * 0.55 } ?? (card.maxY - cs * 1.8)
        let lignes = TgOptionLigne.allCases
        let rowH = max(cs * 0.55, min(cs * 0.72, (bottom - top) / CGFloat(max(1, lignes.count + 2))))
        for (i, ligne) in lignes.enumerated() {
            let y = top + CGFloat(i) * rowH
            if y > bottom { break }
            let focused = (state.indexOption == i)
            if focused {
                let rr = CGRect(x: card.minX + cs * 0.4, y: y - rowH * 0.4, width: card.width - cs * 0.8, height: rowH * 0.85)
                TgCG.fillRound(ctx, rr, TgIslandColor.gold, 0.22, radius: 8)
                TgCG.strokeRound(ctx, rr, TgIslandColor.gold, width: 1.5, radius: 8, alpha: 0.85)
            }
            let nom: String
            let val: String
            switch ligne {
            case .volumeMusique:
                nom = lib.volumeMusique; val = opt.volumePourcent(opt.volumeMusique)
            case .volumeEffets:
                nom = lib.volumeEffets; val = opt.volumePourcent(opt.volumeEffets)
            case .sonsVersion:
                nom = lib.sonsVersion; val = lib.libelleVersion(opt.sonsVersion)
            case .choixForces:
                nom = lib.choixForces; val = lib.resumeChoix(nombre: ch.forces.count)
            case .vent:
                nom = lib.vent; val = lib.ouiNon(opt.ventActif)
            case .ombresFeuilles:
                nom = lib.ombresFeuilles; val = lib.ouiNon(opt.ombresFeuilles)
            case .feuilles:
                nom = lib.feuilles; val = lib.ouiNon(opt.feuilles)
            case .afficheFPS:
                nom = lib.afficheFPS; val = lib.ouiNon(opt.afficheFPS)
            case .paletteDaltonienne:
                nom = lib.paletteDalton; val = lib.ouiNon(opt.paletteDaltonienne)
            case .tailleTexte:
                nom = lib.tailleTexte; val = lib.libelleTaille(opt.tailleTexte)
            case .commentJouer:
                nom = lib.commentJouer; val = "→"
            case .das:
                let man = textes.manetteTextes ?? .secours
                nom = man.das; val = man.libelleDas(opt.das)
            case .vibration:
                let man = textes.manetteTextes ?? .secours
                nom = man.optionVibration; val = lib.ouiNon(opt.vibrationManette)
            }
            let col: NSColor = focused ? TgCG.ns(TgIslandColor.gold) : .white
            TgCG.text(nom, at: CGPoint(x: card.minX + cs * 0.7, y: y), size: max(10, rowH * 0.42) * f, color: col, bold: focused, center: false, shadow: false, maxWidth: card.width * 0.55)
            TgCG.text(val, at: CGPoint(x: card.maxX - cs * 3.2, y: y), size: max(10, rowH * 0.42) * f, color: col, bold: true, shadow: false, maxWidth: cs * 5.2)
        }
        /* Liste courte des choix forcés (lecture seule), sous la ligne résumé si la place le permet. */
        var yListe = top + CGFloat(lignes.count) * rowH + rowH * 0.1
        if !ch.forces.isEmpty, yListe + rowH * 0.4 < bottom {
            for force in ch.forces.prefix(3) {
                if yListe > bottom { break }
                TgCG.text(force.ligneAffichee, at: CGPoint(x: card.midX, y: yListe), size: max(8, rowH * 0.32) * f, color: NSColor.white.withAlphaComponent(0.7), bold: false, shadow: false, maxWidth: card.width - cs * 1.4)
                yListe += rowH * 0.42
            }
        }
        let largeurAide = card.width - cs * 1.6
        let clavierOptions = choisirAide(pleine: lib.aide, courte: lib.aideCourte, taille: cs * 0.32 * f, largeur: largeurAide, texteGrand: state.options.tailleTexte == .grande)
        drawLigneAide(ctx, clavier: clavierOptions, state: state, contexte: .options, at: CGPoint(x: card.midX, y: (layout.buttons.first?.rect.minY ?? card.maxY) - cs * 0.28), size: cs * 0.32 * f, color: .white, textes: textes, maxWidth: largeurAide)
        for (i, btn) in layout.buttons.enumerated() {
            let focusedBtn = state.focusSurRetourOptions || (state.indexOption >= lignes.count)
            drawButton(ctx, btn, focused: focusedBtn && i == 0, cell: cs, echelle: f)
        }
    }


    public static func drawCommentJouer(_ ctx: CGContext, layout: TgUiLayout, state: TgUiState, textes: TgInterfaceTextes, guide: TgGuideJoueur? = nil) {
        let b = layout.bounds
        TgCG.fill(ctx, b, (0, 0, 0), 0.62)
        let card = layout.overlayCard
        let cs = layout.cell
        let f = facteurTexte(state)
        let g = guide ?? textes.guide ?? .secours
        let lib = g.libelles
        TgCG.fillRound(ctx, card, TgIslandColor.panel, 0.96, radius: 16)
        TgCG.strokeRound(ctx, card, TgIslandColor.cyan, width: 5, radius: 16)
        TgCG.text(lib.titre, at: CGPoint(x: card.midX, y: card.minY + cs * 0.85), size: cs * 0.80 * f, color: TgCG.ns(TgIslandColor.cyan))
        let top = card.minY + cs * 1.7
        let bottom = layout.buttons.first.map { $0.rect.minY - cs * 0.55 } ?? (card.maxY - cs * 1.8)
        let rowH = max(cs * 0.42, min(cs * 0.56, 20) * f)
        let visibles = max(1, Int((bottom - top) / rowH))
        let maxDebut = max(0, g.lignes.count - visibles)
        let debut = min(max(0, state.indexGuide), maxDebut)
        if g.lignes.isEmpty {
            TgCG.text("Guide introuvable.", at: CGPoint(x: card.midX, y: (top + bottom) / 2), size: cs * 0.4 * f, color: .white, bold: false)
        } else {
            for i in 0..<visibles {
                let li = debut + i
                guard g.lignes.indices.contains(li) else { break }
                let line = g.lignes[li]
                if line.isEmpty { continue }
                let y = top + CGFloat(i) * rowH
                let titre = g.ligneEstTitre(li)
                let col = titre ? TgCG.ns(TgIslandColor.gold) : .white
                TgCG.text(line, at: CGPoint(x: card.midX, y: y), size: max(10, rowH * 0.72) * f, color: col, bold: titre, shadow: false, maxWidth: card.width - cs * 1.2)
            }
        }
        let largeurAide = card.width - cs * 1.6
        let clavierGuide = choisirAide(pleine: lib.aide, courte: lib.aideCourte, taille: cs * 0.32 * f, largeur: largeurAide, texteGrand: state.options.tailleTexte == .grande)
        drawLigneAide(ctx, clavier: clavierGuide, state: state, contexte: .guide, at: CGPoint(x: card.midX, y: (layout.buttons.first?.rect.minY ?? card.maxY) - cs * 0.28), size: cs * 0.32 * f, color: .white, textes: textes, maxWidth: largeurAide)
        for (i, btn) in layout.buttons.enumerated() {
            drawButton(ctx, btn, focused: i == state.focus, cell: cs, echelle: f)
        }
    }

    /// Dessine un écran complet (fond île + contenu). `board` : cases occupées (x, y, id) en coordonnées de puits, y vers le haut.
    public static func drawScreen(
        _ ctx: CGContext,
        screen: TgUiScreen,
        bounds: CGRect,
        state: TgUiState,
        snap: TgHudSnapshot,
        scores: TgHighScores,
        textes: TgInterfaceTextes,
        board: [(Int, Int, Int)] = [],
        t: Double = 0,
        credits: TgCredits? = nil,
        succes: TgSuccesCatalogue? = nil,
        options: TgOptions? = nil,
        choix: TgChoixSons? = nil,
        guide: TgGuideJoueur? = nil
    ) {
        let layout = TgUiLayout.make(bounds: bounds, screen: screen, musicOn: state.musicOn, textes: textes)
        drawBackground(ctx, bounds, t: t)
        if screen == .play || screen == .pause || screen == .over {
            drawBambooFrame(ctx, layout.wellFrame, cell: layout.cell)
            ctx.saveGState()
            ctx.clip(to: layout.well)
            let dalton = state.options.paletteDaltonienne
            for cell in board {
                let r = CGRect(
                    x: layout.well.minX + CGFloat(cell.0) * layout.cell,
                    y: layout.well.minY + CGFloat(19 - cell.1) * layout.cell,
                    width: layout.cell, height: layout.cell
                )
                drawCell(ctx, r, id: cell.2, t: t, daltonien: dalton)
            }
            ctx.restoreGState()
            if screen != .over { drawHUD(ctx, layout: layout, snap: snap, textes: textes, t: t, state: state) }
        }
        switch screen {
        case .title: drawTitle(ctx, layout: layout, state: state, textes: textes, t: t)
        case .play: break
        case .pause: drawPause(ctx, layout: layout, state: state, textes: textes)
        case .over: drawOver(ctx, layout: layout, state: state, snap: snap, scores: scores, textes: textes)
        case .credits: drawCredits(ctx, layout: layout, state: state, textes: textes, credits: credits)
        case .succes: drawSucces(ctx, layout: layout, state: state, textes: textes, catalogue: succes)
        case .options: drawOptions(ctx, layout: layout, state: state, textes: textes, options: options, choix: choix)
        case .commentJouer: drawCommentJouer(ctx, layout: layout, state: state, textes: textes, guide: guide)
        }
    }

    public static func makeBitmapContext(width: Int, height: Int) -> (CGContext, UnsafeMutablePointer<UInt8>)? {
        let bpr = width * 4
        guard let data = calloc(height, bpr)?.bindMemory(to: UInt8.self, capacity: height * bpr) else { return nil }
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(
            data: data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: bpr,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            free(data)
            return nil
        }
        return (ctx, data)
    }

    /// Rend un écran hors fenêtre (pas de lancement du jeu) et écrit un PNG. Vue y vers le bas.
    @discardableResult
    public static func renderPNG(
        url: URL,
        screen: TgUiScreen,
        width: Int = 1600,
        height: Int = 900,
        state: TgUiState? = nil,
        snap: TgHudSnapshot = TgHudSnapshot(),
        scores: TgHighScores = TgHighScores(),
        textes: TgInterfaceTextes,
        board: [(Int, Int, Int)] = [],
        t: Double = 1.2,
        credits: TgCredits? = nil,
        succes: TgSuccesCatalogue? = nil,
        options: TgOptions? = nil,
        choix: TgChoixSons? = nil,
        guide: TgGuideJoueur? = nil
    ) -> Bool {
        guard let (ctx, data) = makeBitmapContext(width: width, height: height) else { return false }
        defer { free(data) }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)
        let ns = NSGraphicsContext(cgContext: ctx, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ns
        var st = state ?? TgUiState(screen: screen)
        st.screen = screen
        drawScreen(ctx, screen: screen, bounds: bounds, state: st, snap: snap, scores: scores, textes: textes, board: board, t: t, credits: credits, succes: succes, options: options, choix: choix, guide: guide)
        NSGraphicsContext.restoreGraphicsState()
        ctx.flush()
        guard let image = ctx.makeImage() else { return false }
        return writePNG(image, to: url)
    }

    public static func writePNG(_ image: CGImage, to url: URL) -> Bool {
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest)
    }
}
