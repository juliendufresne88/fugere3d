// g3d-tools <sons|captures|sonde|captures-v3|planche-julien> <dossier v3> — génération des sons WAV (synthèse locale CC0) et des captures hors écran.
// N'ouvre aucune fenêtre, ne joue aucun son.
import Foundation
import Metal
import CameraGags3DGilligan
import G3DHarnessUtil

let args = CommandLine.arguments
guard args.count >= 3 else { print("usage : g3d-tools <sons|captures|sonde|captures-v3|planche-julien> <dossier v3>"); exit(64) }
let cmd = args[1]
let root = URL(fileURLWithPath: args[2])
let log = G3DLog(root.appendingPathComponent("_logs/g3d-tools.log"))

func sons() throws {
    let dir = root.appendingPathComponent("assets/sounds")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    var csv = "fichier,gag,variante,duree_s,crete,rms,echantillons\n"
    for g in G3DGag.allCases {
        for v in G3DSounds.variants(of: g) {
            let x = G3DSounds.samples(for: g, variant: v)
            let name = G3DSounds.fileName(g, variant: v)
            try G3DSounds.wavData(x).write(to: dir.appendingPathComponent(name))
            let peak = x.reduce(Float(0)) { max($0, abs($1)) }
            let rms = sqrt(x.reduce(Float(0)) { $0 + $1 * $1 } / Float(max(1, x.count)))
            csv += String(format: "%@,%@,%d,%.3f,%.3f,%.3f,%d\n", name, g.rawValue, v, Double(x.count) / G3DSounds.sampleRate, peak, rms, x.count)
            log(String(format: "son %@ : %.3f s, crête %.3f, rms %.3f", name, Double(x.count) / G3DSounds.sampleRate, peak, rms))
        }
    }
    try csv.write(to: dir.appendingPathComponent("sons.csv"), atomically: true, encoding: .utf8)
    var cues = "temps_s,gag,variante,gain,evenement_2D\n"
    for c in G3DSounds.cues() { cues += String(format: "%.3f,%@,%d,%.2f,%@\n", c.time, c.gag.rawValue, c.variant, c.gain, c.event2D ?? "(nouveau v2)") }
    try cues.write(to: dir.appendingPathComponent("declenchements.csv"), atomically: true, encoding: .utf8)
    log("sons écrits dans assets/sounds/ (\(G3DSounds.cues().count) déclenchements)")
}

func captures() throws {
    guard let dev = MTLCreateSystemDefaultDevice() else { log("ERREUR : pas de GPU Metal"); exit(2) }
    let r = try CameraGags3DRenderer(device: dev, assetsDirectory: root.appendingPathComponent("assets"))
    log("GPU : \(dev.name) ; atlas : \(r.usingFallbackAtlas ? "SECOURS" : "réel") ; mémoire de tuile : \(r.usesMemorylessAttachments)")
    let out = root.appendingPathComponent("_preview")
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    let W = 1280, H = 720
    let off = try G3DOffscreen(renderer: r, width: W, height: H)
    let shots: [(G3DGag, Float)] = [
        (.pigeon, 0.55), (.flash, 0.93), (.plumes, 1.3), (.vitre, 1.6), (.etoiles, 1.9), (.salete, 4.5), (.punk, 5.0), (.raclette, 5.3),
        (.baguette, 7.4), (.etincelles, 7.9), (.reflet, 8.7), (.vitesse, 8.85), (.tambours, 23.08), (.ailes, 24.0), (.sable, 25.95), (.noir, 26.5),
    ]
    var items: [(url: URL, label: String)] = []
    for (i, (g, t)) in shots.enumerated() {
        let px = try off.render(t: t)
        let s = r.lastStats
        let name = String(format: "v2_gag_%02d_%@_t%05.2f.png", i + 1, g.rawValue, t)
        let u = out.appendingPathComponent(name)
        try G3DOffscreen.writePNG(px, width: W, height: H, to: u)
        items.append((u, String(format: "%@  t=%.2f s  (%@)", g.rawValue, t, s.refractionPath.rawValue)))
        log(String(format: "capture %@ : maillages=%d sprites=%d appels=%d encodeurs=%d copie=%@ réfraction=%@ GPU=%.3f ms",
                   name, s.meshInstances, s.sprites, s.drawCalls, s.renderEncoders, s.copiedTarget ? "oui" : "non", s.refractionPath.rawValue, off.lastGPUTime * 1000))
    }
    try G3DContactSheet.make(items, columns: 4, cellWidth: 480, title: "CameraGags3DGilligan v2 — 16 gags (1280×720, réfraction complète, soft particles, polissage)",
                             to: out.appendingPathComponent("planche_contact_v2.png"))
    // Réfraction : off / cracks (v1) / full (v2) aux mêmes instants.
    var refr: [(url: URL, label: String)] = []
    for t: Float in [1.25, 1.6, 2.6, 5.3, 6.4, 8.0] {
        for m in G3DRefractionMode.allCases {
            r.refractionMode = m
            let px = try off.render(t: t)
            let u = out.appendingPathComponent(String(format: "refraction_%@_t%05.2f.png", m.rawValue, t))
            try G3DOffscreen.writePNG(px, width: W, height: H, to: u)
            refr.append((u, String(format: "t=%.2f s  mode %@  (%@)", t, m.rawValue, r.lastStats.refractionPath.rawValue)))
        }
    }
    r.refractionMode = .full
    try G3DContactSheet.make(refr, columns: 3, cellWidth: 520, title: "Vitre : off | cracks (v1, le long des craques) | full (v2 : normales + IOR 1,52 + dispersion)",
                             to: out.appendingPathComponent("planche_refraction.png"))
    // Soft particles et polissage : v1 (options.v1, sans soft) vs v2.
    var pol: [(url: URL, label: String)] = []
    for t: Float in [0.98, 7.9, 8.75, 23.1, 25.85] {
        for v2 in [false, true] {
            r.softParticles = v2
            r.refractionMode = v2 ? .full : .cracks
            let px = try off.render(t: t, options: v2 ? G3DOptions() : G3DOptions.v1)
            let u = out.appendingPathComponent(String(format: "polissage_%@_t%05.2f.png", v2 ? "v2" : "v1", t))
            try G3DOffscreen.writePNG(px, width: W, height: H, to: u)
            pol.append((u, String(format: "t=%.2f s  %@", t, v2 ? "v2 (polissage + soft particles + réfraction full)" : "v1 (options.v1)")))
        }
    }
    r.softParticles = true; r.refractionMode = .full
    try G3DContactSheet.make(pol, columns: 2, cellWidth: 640, title: "Polissage : v1 (gauche) / v2 (droite)", to: out.appendingPathComponent("planche_polissage.png"))
    log("captures écrites : \(items.count + refr.count + pol.count) + 3 planches")
}

/// v3 : sonde rapide (dans _tmp/sonde/) pour choisir les instants des tests.
func sonde() throws {
    guard let dev = MTLCreateSystemDefaultDevice() else { log("ERREUR : pas de GPU Metal"); exit(2) }
    let r = try CameraGags3DRenderer(device: dev, assetsDirectory: root.appendingPathComponent("assets"))
    let out = root.appendingPathComponent("_tmp/sonde")
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    let W = 960, H = 540
    let off = try G3DOffscreen(renderer: r, width: W, height: H)
    var items: [(url: URL, label: String)] = []
    for t: Float in [1.6, 2.6, 3.0, 3.6, 4.5, 5.3, 6.4, 8.0] {
        let pr = G3DV3Props.rockBehindImpact(t: t, aspect: Float(W) / Float(H))
        for (name, give) in [("sans", false), ("avec", true)] {
            let px = try off.render(t: t, props: pr, giveDepth: give)
            let u = out.appendingPathComponent(String(format: "sonde_t%05.2f_%@.png", t, name))
            try G3DOffscreen.writePNG(px, width: W, height: H, to: u)
            items.append((u, String(format: "t=%.2f %@ profondeur (%@, %@)", t, name, r.lastStats.sceneDepth.rawValue, r.lastStats.depthAwareRefraction ? "réfr. prof." : "v2")))
            log(String(format: "sonde t=%.2f %@ : GPU %.3f ms, statut %@", t, name, off.lastGPUTime * 1000, r.lastStats.sceneDepth.rawValue))
        }
    }
    try G3DContactSheet.make(items, columns: 2, cellWidth: 640, title: "sonde v3", to: out.appendingPathComponent("sonde.png"))
}

/// v3 : captures AVANT (v2 : sceneDepth nil) / APRÈS (v3 : profondeur fournie), zooms, et planche des 16 gags v3.
func capturesV3() throws {
    guard let dev = MTLCreateSystemDefaultDevice() else { log("ERREUR : pas de GPU Metal"); exit(2) }
    let r = try CameraGags3DRenderer(device: dev, assetsDirectory: root.appendingPathComponent("assets"))
    r.refractionMode = .full
    log("GPU : \(dev.name) ; atlas : \(r.usingFallbackAtlas ? "SECOURS" : "réel") ; mémoire de tuile : \(r.usesMemorylessAttachments)")
    let out = root.appendingPathComponent("_preview")
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    let W = 1280, H = 720
    let aspect = Float(W) / Float(H)
    let off = try G3DOffscreen(renderer: r, width: W, height: H)
    let L = G3DLensSpace(aspect: aspect)
    struct Shot { let name: String; let t: Float; let props: G3DPreviewProps; let what: String; let zoom: SIMD2<Float>? }
    func imp(_ t: Float) -> SIMD2<Float> { let i = LensOverlay3D.build(t: t, space: L).glass.impact; return SIMD2(i.x / aspect, i.y) }
    let shots: [Shot] = [
        Shot(name: "rocher_t04.50", t: 4.5, props: G3DV3Props.rockBehindImpact(t: 4.5, aspect: aspect, depth: 0.34, radius: 0.04),
             what: "rocher de la scène à 0,30–0,38 m derrière les craques", zoom: imp(4.5)),
        Shot(name: "rocher_t06.40", t: 6.4, props: G3DV3Props.rockBehindImpact(t: 6.4, aspect: aspect, depth: 0.36, radius: 0.05),
             what: "rocher à 0,31–0,41 m, raclette", zoom: imp(6.4)),
        Shot(name: "pigeon_t01.60", t: 1.6, props: G3DV3Props.plain, what: "pigeon plaqué sur la vitre (objet des gags)", zoom: imp(1.6)),
        Shot(name: "fond_t06.40", t: 6.4, props: G3DV3Props.plain, what: "fond lointain : réfraction conservée", zoom: imp(6.4)),
        Shot(name: "etincelles_mur0.318_t07.90", t: 7.9, props: G3DV3Props.wall(0.318), what: "étincelles, mur de la scène à 0,318 m", zoom: nil),
        Shot(name: "vitesse_mur0.36_t08.85", t: 8.85, props: G3DV3Props.wall(0.36), what: "traits de vitesse, mur à 0,36 m", zoom: nil),
        Shot(name: "tambours_mur0.40_t23.08", t: 23.08, props: G3DV3Props.wall(0.40), what: "lueurs des tambours, mur à 0,40 m", zoom: nil),
    ]
    var pairs: [(url: URL, label: String)] = []
    var zooms: [(url: URL, label: String)] = []
    for s in shots {
        for (tag, give) in [("avant_v2", false), ("apres_v3", true)] {
            let px = try off.render(t: s.t, props: s.props, giveDepth: give)
            let st = r.lastStats
            let u = out.appendingPathComponent("v3_\(s.name)_\(tag).png")
            try G3DOffscreen.writePNG(px, width: W, height: H, to: u)
            pairs.append((u, String(format: "%@ — %@ (t=%.2f s ; profondeur %@%@)", give ? "APRÈS v3" : "AVANT v2", s.what, s.t, st.sceneDepth.rawValue,
                                    st.depthAwareRefraction ? ", réfraction selon la profondeur" : "")))
            log(String(format: "capture v3_%@_%@ : profondeur=%@ réfr.prof=%@ sprites=%d GPU=%.3f ms", s.name, tag, st.sceneDepth.rawValue,
                       st.depthAwareRefraction ? "oui" : "non", st.sprites, off.lastGPUTime * 1000))
            if let z = s.zoom {
                // zoom ×3 (crop 360×240 autour de l'impact) — fait en mémoire, écrit en PNG
                let cw = 360, ch = 240
                let x0 = max(0, min(W - cw, Int(z.x * Float(W)) - cw / 2)), y0 = max(0, min(H - ch, Int(z.y * Float(H)) - ch / 2))
                var crop = [UInt8](repeating: 0, count: cw * ch * 4)
                for y in 0..<ch { for x in 0..<cw { for c in 0..<4 { crop[(y * cw + x) * 4 + c] = px[((y0 + y) * W + x0 + x) * 4 + c] } } }
                let zu = out.appendingPathComponent("v3_zoom_\(s.name)_\(tag).png")
                try G3DOffscreen.writePNG(crop, width: cw, height: ch, to: zu)
                zooms.append((zu, "\(give ? "APRÈS v3" : "AVANT v2") — \(s.what) (zoom)"))
            }
        }
    }
    try G3DContactSheet.make(pairs, columns: 2, cellWidth: 640, title: "v3 — avant (v2, sans profondeur) / après (v3, profondeur de la scène), 1280×720",
                             to: out.appendingPathComponent("planche_avant_apres_v3.png"))
    try G3DContactSheet.make(zooms, columns: 2, cellWidth: 540, title: "v3 — zooms sur les craques : à gauche v2 (rayures du rocher / pigeon décalées), à droite v3",
                             to: out.appendingPathComponent("planche_zooms_v3.png"))
    // 16 gags avec la profondeur (décor d'aperçu + profondeur), comme les captures v2
    let gshots: [(G3DGag, Float)] = [
        (.pigeon, 0.55), (.flash, 0.93), (.plumes, 1.3), (.vitre, 1.6), (.etoiles, 1.9), (.salete, 4.5), (.punk, 5.0), (.raclette, 5.3),
        (.baguette, 7.4), (.etincelles, 7.9), (.reflet, 8.7), (.vitesse, 8.85), (.tambours, 23.08), (.ailes, 24.0), (.sable, 25.95), (.noir, 26.5),
    ]
    var items: [(url: URL, label: String)] = []
    for (i, (g, t)) in gshots.enumerated() {
        let px = try off.render(t: t, props: G3DV3Props.plain, giveDepth: true)
        let u = out.appendingPathComponent(String(format: "v3_gag_%02d_%@_t%05.2f.png", i + 1, g.rawValue, t))
        try G3DOffscreen.writePNG(px, width: W, height: H, to: u)
        items.append((u, String(format: "%@  t=%.2f s  (profondeur %@)", g.rawValue, t, r.lastStats.sceneDepth.rawValue)))
    }
    try G3DContactSheet.make(items, columns: 4, cellWidth: 480, title: "CameraGags3DGilligan v3 — 16 gags avec la profondeur de la scène (1280×720)",
                             to: out.appendingPathComponent("planche_contact_v3.png"))
    log("captures v3 écrites : \(pairs.count) avant/après + \(zooms.count) zooms + \(items.count) gags + 3 planches")
}

do {
    switch cmd {
    case "sons": try sons()
    case "captures": try captures()
    case "sonde": try sonde()
    case "captures-v3": try capturesV3()
    case "planche-julien": try plancheJulien(root: root, log: log)
    default: print("commande inconnue \(cmd)"); exit(64)
    }
} catch {
    log("ERREUR : \(error)")
    exit(1)
}
