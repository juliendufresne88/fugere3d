// g3d-tools planche-julien : planche avant/après de la réfraction de la vitre, pour Julien.
// AVANT = chemin v2 sans réfraction complète (mode .cracks : la scène n'est décalée que le long des craques, sans profondeur).
// APRÈS = v3 : réfraction complète (.full) + profondeur de la scène prêtée. Rendus hors écran du module seul, 1280×720.
// Images intermédiaires dans v3/_tmp/planche-julien/ ; planche dans v3/_preview/planche_refraction_pour_julien.png (≤ 3000 px).
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Metal
import UniformTypeIdentifiers
import CameraGags3DGilligan
import G3DHarnessUtil

func plancheJulien(root: URL, log: G3DLog) throws {
    guard let dev = MTLCreateSystemDefaultDevice() else { log("ERREUR : pas de GPU Metal"); exit(2) }
    let r = try CameraGags3DRenderer(device: dev, assetsDirectory: root.appendingPathComponent("assets"))
    log("planche-julien : GPU \(dev.name) ; atlas \(r.usingFallbackAtlas ? "SECOURS" : "réel")")
    let W = 1280, H = 720
    let aspect = Float(W) / Float(H)
    let off = try G3DOffscreen(renderer: r, width: W, height: H)
    let L = G3DLensSpace(aspect: aspect)
    let tmp = root.appendingPathComponent("_tmp/planche-julien")
    try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
    let sortie = root.appendingPathComponent("_preview/planche_refraction_pour_julien.png")

    struct Moment { let t: Float; let props: G3DPreviewProps; let quoi: String }
    func rocher(_ t: Float, _ d: Float, _ rad: Float = 0.04) -> G3DPreviewProps { G3DV3Props.rockBehindImpact(t: t, aspect: aspect, depth: d, radius: rad) }
    let moments: [Moment] = [
        Moment(t: 1.25, props: G3DV3Props.plain, quoi: "pigeon plaqué sur la vitre, fêlure fraîche ; mer et ciel au loin"),
        Moment(t: 2.6, props: rocher(2.6, 0.32), quoi: "pigeon qui glisse ; rocher rayé de la scène à 0,28–0,36 m derrière l'impact"),
        Moment(t: 4.5, props: rocher(4.5, 0.34), quoi: "vitre sale et fêlée ; rocher à 0,30–0,38 m derrière les craques"),
        Moment(t: 5.3, props: rocher(5.3, 0.36, 0.05), quoi: "raclette du punk ; rocher à 0,31–0,41 m"),
        Moment(t: 6.4, props: rocher(6.4, 0.36, 0.05), quoi: "fin du lavage ; rocher à 0,31–0,41 m"),
        Moment(t: 7.9, props: G3DV3Props.wall(0.318), quoi: "baguette et étincelles ; mur de la scène à 0,318 m (étincelles au contact)"),
        Moment(t: 8.2, props: rocher(8.2, 0.33), quoi: "juste avant la réparation (8,4 s) ; rocher à 0,29–0,37 m"),
    ]
    let colW = 720, cellH = 405, pad = 16, titreLigne = 40, labH = 58, tete = 190
    let Wp = 4 * colW + 5 * pad
    let Hp = tete + moments.count * (titreLigne + cellH + labH + pad) + pad
    precondition(Wp <= 3000)
    let cw = 320, ch = 180     // zoom : 320×180 px réels → 720×405 (×2,25 ; ×4 par rapport aux colonnes 1–2)

    func charger(_ u: URL) throws -> CGImage {
        guard let src = CGImageSourceCreateWithURL(u as CFURL, nil), let im = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            throw NSError(domain: "planche-julien", code: 1)
        }
        return im
    }
    guard let ctx = CGContext(data: nil, width: Wp, height: Hp, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw NSError(domain: "planche-julien", code: 2) }
    ctx.setFillColor(CGColor(red: 0.07, green: 0.07, blue: 0.09, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: Wp, height: Hp))
    ctx.interpolationQuality = .high
    let blanc = CGColor(gray: 0.95, alpha: 1), gris = CGColor(gray: 0.72, alpha: 1)
    let orange = CGColor(red: 1.0, green: 0.62, blue: 0.25, alpha: 1), vert = CGColor(red: 0.45, green: 0.92, blue: 0.5, alpha: 1)
    let jaune = CGColor(red: 1.0, green: 0.9, blue: 0.1, alpha: 1)
    func texte(_ s: String, _ x: Int, _ y: Int, _ taille: CGFloat, _ c: CGColor, gras: Bool = false) {
        let font = CTFontCreateWithName((gras ? "Helvetica-Bold" : "Helvetica") as CFString, taille, nil)
        let attr = NSAttributedString(string: s, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font,
                                                                NSAttributedString.Key(kCTForegroundColorAttributeName as String): c])
        ctx.textPosition = CGPoint(x: x, y: y)
        CTLineDraw(CTLineCreateWithAttributedString(attr), ctx)
    }
    texte("Réfraction de la vitre : AVANT (v2 sans réfraction complète) / APRÈS (v3 : réfraction complète + profondeur de la scène)", pad, Hp - 46, 32, blanc, gras: true)
    texte("Rendus hors écran du module CameraGags3DGilligan seul, 1280×720, décor d'aperçu avec objets proches de la vitre. Colonnes 1–2 : image entière réduite ; colonnes 3–4 : zoom",
          pad, Hp - 84, 21, gris)
    texte("sur le cadre jaune (320×180 px réels agrandis ×2,25). Sous chaque image : chemin de réfraction réellement pris et profondeur, lus dans lastStats après le rendu.",
          pad, Hp - 112, 21, gris)
    let entetes: [(String, CGColor)] = [("AVANT : v2, craques seulement", orange), ("APRÈS : v3, réfraction + profondeur", vert),
                                         ("AVANT : zoom", orange), ("APRÈS : zoom", vert)]
    for (i, (s, c)) in entetes.enumerated() { texte(s, pad + i * (colW + pad), Hp - 165, 27, c, gras: true) }

    var y = Hp - tete
    for (n, m) in moments.enumerated() {
        let actifs = G3DGag.allCases.filter { m.t >= $0.span.start && m.t < $0.span.end }.map(\.rawValue).joined(separator: ", ")
        texte(String(format: "%d) t = %.2f s (temps lentille ; histoire %.2f s) : %@   [gags actifs : %@]", n + 1, m.t, m.t + 10, m.quoi, actifs),
              pad, y - 30, 23, blanc, gras: true)
        let yImg = y - titreLigne - cellH
        let i = LensOverlay3D.build(t: m.t, space: L).glass.impact
        let zx = Int(i.x / aspect * Float(W)), zy = Int(i.y * Float(H))
        let x0 = max(0, min(W - cw, zx - cw / 2)), y0 = max(0, min(H - ch, zy - ch / 2))
        for (j, (tag, mode, prete)) in [("avant", G3DRefractionMode.cracks, false), ("apres", G3DRefractionMode.full, true)].enumerated() {
            r.refractionMode = mode
            let px = try off.render(t: m.t, props: m.props, giveDepth: prete)
            let st = r.lastStats
            let gpu = off.lastGPUTime * 1000
            let nom = String(format: "%02d_t%05.2f_%@", n + 1, m.t, tag)
            let u = tmp.appendingPathComponent(nom + ".png")
            try G3DOffscreen.writePNG(px, width: W, height: H, to: u)
            var crop = [UInt8](repeating: 0, count: cw * ch * 4)
            for yy in 0..<ch { for xx in 0..<cw { for c in 0..<4 { crop[(yy * cw + xx) * 4 + c] = px[((y0 + yy) * W + x0 + xx) * 4 + c] } } }
            let uz = tmp.appendingPathComponent(nom + "_zoom.png")
            try G3DOffscreen.writePNG(crop, width: cw, height: ch, to: uz)
            let xa = pad + j * (colW + pad), xz = pad + (j + 2) * (colW + pad)
            ctx.draw(try charger(u), in: CGRect(x: xa, y: yImg, width: colW, height: cellH))
            ctx.draw(try charger(uz), in: CGRect(x: xz, y: yImg, width: colW, height: cellH))
            let k = Double(colW) / Double(W)
            ctx.setStrokeColor(jaune); ctx.setLineWidth(3)
            ctx.stroke(CGRect(x: Double(xa) + Double(x0) * k, y: Double(yImg) + Double(cellH) - Double(y0 + ch) * k, width: Double(cw) * k, height: Double(ch) * k))
            let coul = j == 0 ? orange : vert
            texte(String(format: "%@ · réfraction : %@", j == 0 ? "AVANT v2" : "APRÈS v3", st.refractionPath.rawValue), xa + 2, yImg - 26, 20, coul, gras: true)
            texte(String(format: "profondeur : %@%@ · GPU %.2f ms", st.sceneDepth.rawValue, st.depthAwareRefraction ? ", réfraction selon la profondeur" : "", gpu),
                  xa + 2, yImg - 50, 18, gris)
            texte(j == 0 ? "zoom AVANT (même cadre)" : "zoom APRÈS (même cadre)", xz + 2, yImg - 26, 20, coul, gras: true)
            log(String(format: "planche-julien %@ : mode=%@ réfraction=%@ profondeur=%@ réfr.prof=%@ GPU=%.3f ms zoom=(%d,%d)", nom, mode.rawValue,
                       st.refractionPath.rawValue, st.sceneDepth.rawValue, st.depthAwareRefraction ? "oui" : "non", gpu, x0, y0))
        }
        y -= titreLigne + cellH + labH + pad
    }
    guard let img = ctx.makeImage(), let dst = CGImageDestinationCreateWithURL(sortie as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "planche-julien", code: 3)
    }
    CGImageDestinationAddImage(dst, img, nil)
    guard CGImageDestinationFinalize(dst) else { throw NSError(domain: "planche-julien", code: 4) }
    log("planche-julien écrite : \(sortie.path) (\(Wp)×\(Hp) px, \(moments.count) moments × 4 vues)")
}
