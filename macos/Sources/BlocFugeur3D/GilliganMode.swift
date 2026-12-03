/* Tetris Guiliam — mode caché de Bloc-Fugeur 3D (Crackheads Productions).
   Jalon A : trou noir qui avale l'écran → bouclier Jell-O → fanfare + pets → grille de l'île. */
import AVFoundation
import AppKit
import CBlocFugeur
import QuartzCore
import MetalKit
import GameController
import CoreHaptics

func tgLog(_ msg: String) {
    let line = String(format: "%.3f ", CACurrentMediaTime()) + msg + "\n"
    guard let data = line.data(using: .utf8) else { return }
    let url = URL(fileURLWithPath: "/tmp/tg-gilligan.log")
    if FileManager.default.fileExists(atPath: url.path), let h = try? FileHandle(forWritingTo: url) {
        _ = try? h.seekToEnd()
        try? h.write(contentsOf: data)
        try? h.close()
    } else {
        try? data.write(to: url)
    }
}

final class TgImageBox: @unchecked Sendable {
    let image: CGImage
    init(_ image: CGImage) { self.image = image }
}

@MainActor
final class GilliganSounds {
    private var live: [AVAudioPlayer] = []

    static func url(_ name: String) -> URL? {
        if let u = TgElevenAudio.url(name) { return u }
        for ext in ["mp3", "m4a", "wav"] {
            if let u = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "gilligan") { return u }
            if let u = Bundle.main.url(forResource: name, withExtension: ext) { return u }
        }
        return nil
    }

    /// Lecteur de la fanfare (vumètre pour faire pulser la flaque).
    private(set) var cue: AVAudioPlayer?

    /// Niveau sonore 0..1 de la fanfare (moyenne RMS du lecteur).
    func cueLevel() -> CGFloat {
        guard let c = cue, c.isPlaying else { return 0 }
        c.updateMeters()
        let db = max(-60, min(0, c.averagePower(forChannel: 0)))
        return CGFloat(pow(10, db / 20))
    }

    @discardableResult
    func play(_ name: String, volume: Float) -> Bool {
        live.removeAll { !$0.isPlaying }
        guard let u = Self.url(name), let p = try? AVAudioPlayer(contentsOf: u) else {
            tgLog("son absent: \(name)")
            return false
        }
        p.volume = max(0, min(1, volume))
        if name == "gilligan_transition" {
            p.isMeteringEnabled = true
            cue = p
        }
        p.prepareToPlay()
        let ok = p.play()
        live.append(p)
        tgLog("son \(name) play=\(ok) dur=\(String(format: "%.2f", p.duration))")
        return ok
    }

    func stopAll() {
        for p in live { p.stop() }
        live.removeAll()
        cue = nil
    }
}

/* ---------- Petites aides de dessin ---------- */

func tgColor(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: a)
}

/// Sphère / ellipsoïde lisse : dégradé radial (reflet en haut à gauche, bord sombre).
func tgSphere(_ ctx: CGContext, _ r: CGRect, _ c: (CGFloat, CGFloat, CGFloat), alpha: CGFloat = 1) {
    ctx.saveGState()
    ctx.addEllipse(in: r)
    ctx.clip()
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let hi = tgColor(min(1, c.0 * 0.5 + 0.55), min(1, c.1 * 0.5 + 0.55), min(1, c.2 * 0.5 + 0.55), alpha)
    let mid = tgColor(c.0, c.1, c.2, alpha)
    let lo = tgColor(c.0 * 0.45, c.1 * 0.45, c.2 * 0.45, alpha)
    if let g = CGGradient(colorsSpace: cs, colors: [hi, mid, lo] as CFArray, locations: [0, 0.45, 1]) {
        let start = CGPoint(x: r.minX + r.width * 0.36, y: r.minY + r.height * 0.3)
        ctx.drawRadialGradient(g, startCenter: start, startRadius: 0,
                               endCenter: CGPoint(x: r.midX, y: r.midY), endRadius: max(r.width, r.height) * 0.62,
                               options: [.drawsAfterEndLocation])
    }
    ctx.restoreGState()
}

func tgText(_ s: String, _ p: CGPoint, size: CGFloat, color: NSColor, bold: Bool = true, center: Bool = true, shadow: Bool = true) {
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
    str.draw(at: CGPoint(x: center ? p.x - sz.width / 2 : p.x, y: p.y - sz.height / 2))
}

func tgHash(_ i: Int) -> CGFloat {
    var x = UInt32(truncatingIfNeeded: i &* 747796405 &+ 2891336453)
    x = ((x >> ((x >> 28) &+ 4)) ^ x) &* 277803737
    x = (x >> 22) ^ x
    return CGFloat(x % 10000) / 10000
}

/* ---------- La vue du mode caché ---------- */

@MainActor
/// Vue transparente qui dessine par-dessus une sous-vue Metal (blocs du fondu sur le globe).
final class TgOverlayView: NSView {
    var drawer: ((CGContext, CGRect) -> Void)?
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        drawer?(ctx, bounds)
    }
}

/// Accroche pause : no-op par défaut pour que le correctif interface compile seul.
/// Le correctif textes de Monsieur Bonheur définit `pauseBasculee()` sur la classe
/// (avec `guard paused != pauseVue`) : cette implémentation remplace le défaut.
@MainActor
protocol TgPauseAccroche: AnyObject {
    func pauseBasculee()
}
extension TgPauseAccroche {
    func pauseBasculee() {}
}

/// Jetons NotificationCenter retirables hors du MainActor (sûrs depuis `deinit`).
final class TgManetteJetons: @unchecked Sendable {
    private var jetons: [NSObjectProtocol] = []
    private let verrou = NSLock()

    func ajouter(_ jeton: NSObjectProtocol) {
        verrou.lock(); jetons.append(jeton); verrou.unlock()
    }

    func retirerTous() {
        verrou.lock()
        let copie = jetons
        jetons.removeAll()
        verrou.unlock()
        let nc = NotificationCenter.default
        for o in copie { nc.removeObserver(o) }
    }

    deinit { retirerTous() }
}

final class GilliganView: NSView, TgPauseAccroche {

    enum Stage: String { case transition, play, over }

    /* Jalon A — minutage (secondes depuis le 6e appui) */
    static let tHole: Double = 0
    static let tJello: Double = 1.8
    static let tFartBig: Double = 4.2
    static let tFartSmall: Double = 6.0
    static let tGrid: Double = 6.7      /* début du fondu en blocs de pixels (couverture) */
    static let tReveal: Double = 7.7    /* écran couvert : la grille démarre, les blocs s'effacent */
    static let tWipeEnd: Double = 8.7
    /* Jalon D : module globe (Mousse de nombril) à 7,7 s, sous les blocs qui s'effacent (7,7–8,7 s).
       Emplacement poussin/chimpanzé (Mardàmanger) toujours réservé, à insérer avant le globe. */
    static let tStars: Double = 7.7     /* début du globe (ou ciel étoilé de secours 1 s si le globe échoue) */
    static let tGags: Double = 8.7      /* fin du fondu des blocs ; repli : début des gags si pas de globe */
    /* Jalon D : globe (étoiles 3 + zoom 7 + orbite 2 + descente 9) puis histoire continue 57 s dans la même scène */
    static let globeNominal: Double = 21.0 + Double(StoryTimeline.total)
    static let totalTransition: Double = tStars + globeNominal

    weak var host: GameView?
    var stage: Stage = .transition
    var start = CACurrentMediaTime()
    var last = CACurrentMediaTime()
    var snapshot: CGImage?
    var sounds = GilliganSounds()
    var volume: Float = 0.8
    var firedBig = false
    var firedSmall = false
    var shake: CGFloat = 0
    var revealStart: Double = GilliganView.tReveal
    /* Sauvegarde du mode caché : record + 10 meilleurs scores Tetris Guiliam, même format que scores.txt
       (bf_scores_*), dans ~/Library/Application Support/Bloc-Fugeur3D-Gilligan/gilligan-scores.txt */
    var bestScore = 0
    var scoreRecorded = false
    /* Module camera-gags de Madame Proprette (copié de contrib/camera-gags) */
    var intro: GilliganIntroController?
    var gagAudio: GagAudioPlayer?
    /* Sons g3d additionnels (salete après le flash, noir au fondu) : n'écrasent pas GagAudio/ElevenLabs */
    var g3dExtras = G3DExtraSounds()
    /* contrib/audio (Madame Proprette) : sons de la nouvelle séquence, moteur séparé */
    var sfx: TgSfxPlayer?
    var sfxNext = 0
    var sfxLastS: Float = -1
    var musique = TgMusiquePlayer()
    var gagEleven = TgGagElevenCache()
    var gagsStarted = false
    var skipping = false
    var fadeFromBlack: Double = -100
    /* Module globe (copié de contrib/globe, option B : même module) */
    var globe: GlobeView?
    var globeCover: TgOverlayView?
    var globeStarted = false
    var globeDone = false
    var globeFailed = false
    var pulseLevel: CGFloat = 0          /* flaque : pulsation lissée sur la fanfare */
    var labelRects: [CGRect] = []        /* étiquettes déjà posées (anti-chevauchement) */

    var game = TgGame()
    var creditsManuel: Double = -100
    var held = Set<UInt16>()
    var pulse: UInt32 = 0
    var paused = false
    /* Couche d'interface (contrib/interface) : titre, HUD, pause, naufrage, crédits, succès. */
    var ui = TgUiState()
    var highScores = TgHighScores()
    var textes: TgInterfaceTextes?
    var succes: TgSuccesCatalogue?
    var bubbleWho = -1
    var bubbleText = ""
    var bubbleUntil: Double = 0
    var jelloFlash: Double = 0
    var lastStageLogged = ""
    var autoDemo = false
    /* Textes de Monsieur Bonheur (GilliganTextes.swift, généré depuis contrib/textes/) */
    var tirage = GilliganTirage()
    var pauseVue = false
    var pauseDepuis: Double = 0
    var derniereRepliquePause: Double = -100
    var derniereRepliqueRetour: Double = -100
    var phrasePause = ""
    var phraseNaufrage = ""
    var phraseRecord = ""
    /* Manette (GameController) : navigation menus. Toutes les commandes passent par appliquerAction(ui.handle(...)). */
    var manetteSaisie = TgManetteSaisie()
    var manetteCrochets = TgManetteCrochetsSaisie()
    let manetteJetons = TgManetteJetons()
    /* Commandes de pièce : mêmes masques que keysMask() / tg_tick (pas de logique de jeu dupliquée). */
    var manetteJeu = TgManetteJeuSaisie()
    var manetteMasque: UInt32 = 0
    var manetteImpulsion: UInt32 = 0
    var manetteHaptiqueMoteur: CHHapticEngine?


    static let names = ["Capitaine Master-Bait LaVerge", "Professeur Dufrane", "Ginger", "Mary Ann", "Daniel San", "Sam le toucan (Gilligan)"]

    nonisolated(unsafe) static let sandImage: CGImage? = {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("globe/story/00_diff.jpg"),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }()

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func begin(volume: Float) {
        self.volume = volume
        start = CACurrentMediaTime()
        last = start
        stage = .transition
        loadGilliganScores()
        brancherGagEleven()
        sounds.play("gilligan_blackhole", volume: volume)
        sounds.play("gilligan_transition", volume: volume)
        tgLog("transition: début (trou noir) au même appui")
        logStage("trou-noir")
        /* préchargement des sons de la séquence (~0,14 s) pendant le bouclier Jell-O, pas au déclenchement */
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
            guard let self, self.stage == .transition, self.sfx == nil else { return }
            self.sfx = TgSfxPlayer(masterVolume: self.volume)
            self.sfx?.preload()
            tgLog("sfx: \(self.sfx == nil ? "indisponible" : "préchargé")")
        }
    }

    func gilliganScoresPath() -> String? {
        guard let opt = host?.bfOptionsPath() else { return nil }
        return URL(fileURLWithPath: opt).deletingLastPathComponent().appendingPathComponent("gilligan-scores.txt").path
    }

    func loadGilliganScores() {
        chargerTextes()
        guard let path = gilliganScoresPath() else { return }
        var sc = BfScores()
        bf_scores_clear(&sc)
        let ok = bf_scores_load(path, &sc) != 0
        bestScore = Int(sc.best)
        var entries: [Int] = []
        withUnsafeBytes(of: sc.entries) { raw in
            let buf = raw.bindMemory(to: Int32.self)
            for i in 0..<min(Int(sc.n), buf.count) { entries.append(Int(buf[i])) }
        }
        highScores = TgHighScores(scores: entries, best: Int(sc.best))
        /* Lecture seule du JSON proposé : on ne le crée ni ne l'écrit. */
        let jsonPath = URL(fileURLWithPath: path).deletingLastPathComponent().appendingPathComponent("gilligan-sauvegarde.json")
        if FileManager.default.isReadableFile(atPath: jsonPath.path),
           let loaded = try? TgHighScores.parseSauvegarde(url: jsonPath) {
            highScores = loaded
            bestScore = max(bestScore, loaded.best)
            tgLog("sauvegarde: JSON lu record=\(bestScore) (\(loaded.entries.count) entrées) \(jsonPath.path)")
        }
        appliquerNoms()
        tgLog("sauvegarde: lecture \(ok ? "ok" : "aucun fichier") record=\(bestScore) (\(sc.n) scores) \(path)")
        if FileManager.default.isReadableFile(atPath: jsonPath.path),
           let etat = try? TgSuccesCatalogue.lireEtat(url: jsonPath) {
            if var s = succes ?? textes?.succes {
                s.appliquerEtat(etat, source: jsonPath)
                succes = s
                if var tui = textes { tui.succes = s; textes = tui }
                tgLog("sauvegarde: succès lus (lecture seule) \(s.nombreDebloques)/\(s.total) \(jsonPath.path)")
            }
        }
    }

    /// Enregistre la partie en cours (fin de partie, Échap, Cmd-Q, nouvelle partie) une seule fois par partie.
    func recordGilliganScore(_ why: String) {
        guard stage == .play || stage == .over, !scoreRecorded, game.score > 0, let path = gilliganScoresPath() else { return }
        scoreRecorded = true
        var sc = BfScores()
        bf_scores_clear(&sc)
        _ = bf_scores_load(path, &sc)
        _ = bf_scores_add(&sc, game.score)
        let ok = bf_scores_save(path, &sc) != 0
        bestScore = max(bestScore, Int(sc.best))
        let iso = ISO8601DateFormatter().string(from: Date())
        highScores.add(score: Int(game.score), nom: "???", lignes: Int(game.lines), niveau: Int(game.level), date: iso, mode: "gilligan")
        tgLog("sauvegarde: score \(game.score) (\(why)) \(ok ? "écrit" : "ÉCHEC d'écriture errno=\(errno)") record=\(sc.best) \(path)")
    }

    func shutdown() {
        validerNom()
        if sourisCapturee { capturerSouris(false) }
        NotificationCenter.default.removeObserver(self, name: NSApplication.didResignActiveNotification, object: nil)
        recordGilliganScore("sortie")
        sounds.stopAll()
        musique.stopAll(fade: 0)
        gagAudio?.shutdown()
        gagAudio = nil
        g3dExtras.stopAll()
        sfx?.shutdown()
        sfx = nil
        intro = nil
        removeGlobe()
    }

    /// Étapes 10-11 : ciel étoilé → zoom Terre → orbite → descente → île → noir → gags.
    func startGlobe() {
        guard !globeStarted else { return }
        globeStarted = true
        guard let g = GlobeView(frame: bounds, config: GlobeConfig()) else {
            globeFailed = true
            tgLog("globe: indisponible (\(String(describing: GlobeView.lastError))) → ciel étoilé de secours 1 s")
            return
        }
        g.autoresizingMask = [.width, .height]
        tgLog("particules: \(GilliganStoryFX.status)")
        g.onPhaseChange = { [weak self] p in
            tgLog("globe: phase \(p)")
            self?.logStage("globe \(p)")
            switch p {
            case .stars, .zoom, .orbit, .descent:
                self?.musique.setGlobe(true)
            default:
                self?.musique.setGlobe(false)
            }
        }
        g.onFinished = { [weak self] in
            DispatchQueue.main.async { self?.finishGlobe() }
        }
        /* sons de l'histoire : accroche contrib/audio (hook) ; en attendant, sons synthé de GagAudio */
        let a = GagAudioPlayer()
        a?.volume = volume
        gagAudio = a
        g.scene.onCue = { [weak self] cue in
            guard let self else { return }
            tgLog("histoire: son \(cue.hook) t=\(String(format: "%.2f", cue.time))")
            if cue.hook == "gag-lentille", cue.fallback == .bonk {
                self.g3dExtras.play("g3d_salete", volume: 0.6, delay: 0.03)
            }
            if cue.hook == "fondu" {
                self.g3dExtras.play("g3d_noir", volume: 0.5)
            }
            if self.sfx != nil && StoryTimeline.hooksCoveredBySfx.contains(cue.hook) { return }
            if let e = cue.fallback { self.gagAudio?.handle(e) }
        }
        if let v = ProcessInfo.processInfo.environment["TG_STORY_SEEK"], let s = Double(v) {
            /* vérification seulement : démarre l'histoire à s secondes (captures ciblées) */
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak g] in g?.seekStory(s) }
        }
        addSubview(g)
        /* les blocs du fondu s'effacent PAR-DESSUS le globe (vue transparente au-dessus) */
        let c = TgOverlayView(frame: bounds)
        c.autoresizingMask = [.width, .height]
        c.drawer = { [weak self] ctx, b in
            guard let self else { return }
            let t = self.elapsed
            if t < Self.tGags {
                self.drawPixelWipe(ctx, b, cover: 1, reveal: CGFloat((t - Self.tStars) / (Self.tGags - Self.tStars)), t: t)
            }
            /* gags de lentille (pigeon, punk, raclette) par-dessus la scène 3D, pendant le vol stationnaire */
            if let sc = self.globe?.scene, !sc.gags3DActive, let lt = sc.lensTime {   // la passe 3D (GlobeScene) remplace ce calque
                let lv = LensOverlay.build(t: lt, width: Float(b.width), height: Float(b.height))
                var k = 0
                while k + 2 < lv.count {
                    let c = lv[k].rgba
                    if c.w > 0.002 {
                        ctx.setFillColor(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: CGFloat(min(1, c.w)))
                        ctx.beginPath()
                        ctx.move(to: CGPoint(x: CGFloat(lv[k].xy.x), y: CGFloat(lv[k].xy.y)))
                        ctx.addLine(to: CGPoint(x: CGFloat(lv[k + 1].xy.x), y: CGFloat(lv[k + 1].xy.y)))
                        ctx.addLine(to: CGPoint(x: CGFloat(lv[k + 2].xy.x), y: CGFloat(lv[k + 2].xy.y)))
                        ctx.closePath()
                        ctx.fillPath()
                    }
                    k += 3
                }
            }
            /* sous-titres de l'histoire (contrib/textes/sous-titres-histoire.json) */
            if let sc = self.globe?.scene,
               let st = GilliganTextes.sousTitre(storyTime: sc.storyTime, storyPhase: sc.storyPhase, globePhase: sc.phase) {
                self.drawSousTitre(ctx, b, st)
            }
        }
        addSubview(c)
        globe = g
        globeCover = c
        g.start()
        tgLog("globe: début (t=\(String(format: "%.2f", elapsed)) s)")
    }

    func finishGlobe() {
        guard !globeDone else { return }
        globeDone = true
        tgLog("globe: fin (t=\(String(format: "%.2f", elapsed)) s)")
        removeGlobe()
        gagAudio?.shutdown()
        gagAudio = nil
        /* jalon D : l'histoire complète est jouée dans la scène du globe → directement la grille (sortie du noir) */
        if stage == .transition, !skipping { startPlay(fromGags: true, showTitle: true) }
    }

    func removeGlobe() {
        globeCover?.removeFromSuperview()
        globeCover = nil
        if let g = globe {
            g.isPaused = true
            g.onFinished = nil
            g.onPhaseChange = nil
            g.removeFromSuperview()
        }
        globe = nil
    }

    /// Lance la séquence camera-gags (pigeon → punk → hélico → plage → 360° → front de Sam → sable → noir).
    func startGags() {
        guard !gagsStarted else { return }
        gagsStarted = true
        let i = GilliganIntroController()
        let a = GagAudioPlayer()          /* init failable : sans audio, la séquence joue en silence */
        a?.volume = volume
        gagAudio = a
        if a == nil { tgLog("gags: synthé audio indisponible") }
        i.onAudioEvent = { [weak self] e in
            self?.gagAudio?.handle(e)
            if e == .bonk { self?.g3dExtras.play("g3d_salete", volume: 0.6, delay: 0.03) }
            if e == .fadeOut { self?.g3dExtras.play("g3d_noir", volume: 0.5) }
            if e == .stopAll { self?.g3dExtras.stopAll() }
        }
        i.onPhaseChange = { [weak self] p in
            tgLog("gags: phase \(p)")
            self?.logStage("gags \(p)")
        }
        intro = i
        tgLog("gags: début (t=\(String(format: "%.2f", elapsed)) s)")
        i.start { [weak self] in
            guard let self else { return }
            self.gagAudio?.shutdown()
            self.gagAudio = nil
            self.intro = nil
            if self.stage == .transition { self.startPlay(fromGags: !self.skipping, showTitle: true) }
        }
    }

    func logStage(_ s: String) {
        if s != lastStageLogged {
            lastStageLogged = s
            tgLog("étape: \(s)")
        }
    }

    var elapsed: Double { CACurrentMediaTime() - start }

    var autoSkipDone = false

    func skipTransition() {
        guard stage == .transition else { return }
        sfx?.stopAll(fadeOut: 0)
        musique.stopAll(fade: 0)
        g3dExtras.stopAll()
        skipping = true
        tgLog("transition sautée à t=\(String(format: "%.2f", elapsed)) s")
        if let i = intro, i.active {
            i.skip()              /* émet .stopAll puis appelle onFinished → startPlay */
        } else if globe != nil {
            gagAudio?.handle(.stopAll)
            gagAudio?.shutdown()
            gagAudio = nil
            removeGlobe()
            startPlay()
        } else {
            startPlay()
        }
    }

    func startPlay(fromGags: Bool = false, showTitle: Bool = false) {
        recordGilliganScore("nouvelle partie")
        scoreRecorded = false
        stage = .play
        musique.stopAll(fade: 0.5)
        sfx?.start(.tropicalLoop, volume: 0.5 * max(0, min(1, ui.options.volumeMusique)), fadeIn: 1.5)
        if fromGags {
            /* fin naturelle : on sort du noir de la caméra couchée dans le sable, sans blocs */
            revealStart = -100
            fadeFromBlack = elapsed
        } else {
            revealStart = elapsed
        }
        chargerTextes()
        ui.musicOn = host?.settings.musicOn ?? ui.musicOn
        let forcePlay = autoDemo || ProcessInfo.processInfo.environment["TG_SAVETEST"] != nil
        if showTitle && !forcePlay {
            ui.ouvrirTitre()
            logStage("écran titre Gilligan")
            return
        }
        amorcerPartie()
    }

    func chargerTextes() {
        guard textes == nil else { return }
        var extra: [URL] = []
        if let u = Bundle.main.url(forResource: "textes-interface", withExtension: "json", subdirectory: "gilligan") { extra.append(u) }
        if let u = Bundle.main.url(forResource: "textes-interface", withExtension: "json") { extra.append(u) }
        let home = FileManager.default.homeDirectoryForCurrentUser
        extra.append(home.appendingPathComponent("TetrisGilligan/contrib/interface/textes-interface.json"))
        extra.append(home.appendingPathComponent("TetrisGilligan/contrib/textes/textes-interface.json"))
        textes = try? TgInterfaceTextes.load(extra: extra)
        if succes == nil { succes = textes?.succes }
        if let c = textes?.choixSons { ui.choixSons = c }
        chargerOptionsSiPresentes()
        tgLog("textes interface: \(textes?.sourceURL?.path ?? "introuvable")")
        tgLog("crédits: \(textes?.credits?.sourceURL?.path ?? (textes?.credits?.depuisSecours == true ? "secours" : "introuvable"))")
        tgLog("succès: \(succes?.sourceURL?.path ?? "introuvable") (\(succes?.total ?? 0) définitions)")
    }


    func urlOptionsGilligan() -> URL? {
        guard let opt = host?.bfOptionsPath() else { return nil }
        return URL(fileURLWithPath: opt).deletingLastPathComponent().appendingPathComponent(TgOptionsStore.nomFichier)
    }

    /// Lecture seule si le fichier existe déjà : on ne le crée pas au chargement.
    func chargerOptionsSiPresentes() {
        guard let url = urlOptionsGilligan(), FileManager.default.isReadableFile(atPath: url.path),
              let o = try? TgOptionsStore.load(from: url) else { return }
        ui.options = o
        tgLog("options: lues (lecture) \(url.path)")
        appliquerOptions(persister: false)
        if let h = host {
            h.settings.volume = o.volumeMusique
            if let g = h.game {
                h.music.apply(style: h.settings.style, musicOn: h.settings.musicOn, voiceOn: h.settings.voiceOn, volume: o.volumeMusique, game: g)
            }
        }
    }

    func appliquerOptions(persister: Bool = false) {
        let o = ui.options
        volume = o.volumeEffets
        musique.volume = 0.7 * max(0, min(1, o.volumeMusique))
        sfx?.setVolume(.tropicalLoop, 0.5 * max(0, min(1, o.volumeMusique)))
        sfx?.masterVolume = max(0, min(1, o.volumeEffets))
        switch o.sonsVersion {
        case .v1: TgElevenAudio.surchargeVersion = .v1
        case .v2: TgElevenAudio.surchargeVersion = .v2
        case .mix: TgElevenAudio.surchargeVersion = .mix
        }
        Self.utilisePaletteDaltonienne = o.paletteDaltonienne
        if let sc = globe?.scene {
            sc.ventActif = o.ventActif
            sc.ombresFeuillesActives = o.ombresFeuilles
            sc.feuillesActives = o.feuilles
        }
        if let h = host {
            h.afficheFPS = o.afficheFPS
            /* settings.volume écrit UserDefaults : seulement quand on persiste (écran options ou chargement volontaire). */
            if persister {
                h.settings.volume = o.volumeMusique
                if let g = h.game {
                    h.music.apply(style: h.settings.style, musicOn: h.settings.musicOn, voiceOn: h.settings.voiceOn, volume: o.volumeMusique, game: g)
                }
            }
        }
        if persister { persisterOptions() }
    }

    /// Écriture atomique uniquement depuis le jeu patché, jamais depuis les tests.
    func persisterOptions() {
        guard let url = urlOptionsGilligan() else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try TgOptionsStore.save(ui.options, to: url)
        } catch {
            tgLog("options: écriture impossible \(error)")
        }
    }

    func appliquerAction(_ action: TgUiAction) {
        let etaitEnPause = paused
        if let h = host, ui.musicOn != h.settings.musicOn {
            h.toggleMusicOnly()
            ui.musicOn = h.settings.musicOn
        }
        switch action {
        case .none:
            break
        case .startGame:
            paused = false
            amorcerPartie()
        case .exitMode:
            host?.exitGilligan()
        case .resume:
            paused = false
        }
        /* Échap quitte le mode : on sort aussi de la pause. Sinon, comme en 14:16, paused suit l'écran. */
        if action == .exitMode { paused = false }
        else { paused = (ui.screen == .pause) }
        /* Accroche unique : entrée/sortie de pause (P, Reprendre, Échap). Signature : func pauseBasculee(). */
        if paused != etaitEnPause { pauseBasculee() }
        appliquerOptions(persister: ui.screen == .options)
        bornerSucces()
        needsDisplay = true
    }

    func bornerSucces() {
        if let cat = succes ?? textes?.succes {
            ui.indexSucces = min(ui.indexSucces, max(0, cat.lignesAffichees().count - 1))
        }
    }

    func amorcerPartie() {
        validerNom()
        stage = .play
        scoreRecorded = false
        held.removeAll()
        ui.entrerPartie()
        paused = false
        pauseVue = false
        var seed = UInt32(Date().timeIntervalSince1970) & 0x7FFFFFFF
        if seed == 0 { seed = 1 }
        tg_init(&game, seed, 0)
        if autoDemo { prefillDemo() }
        if let v = ProcessInfo.processInfo.environment["TG_SAVETEST"] {
            /* vérification seulement (TG_SAVETEST) : nombre = score forcé puis Échap ; « gameover » = vraies touches
               Espace jusqu'à la fin de partie ; « cmdq » = 6 chutes rapides puis vrai Cmd-Q clavier */
            func key(_ code: UInt16, _ ch: String, _ mods: NSEvent.ModifierFlags = []) {
                for t in [NSEvent.EventType.keyDown, .keyUp] {
                    if let e = NSEvent.keyEvent(with: t, location: .zero, modifierFlags: mods, timestamp: ProcessInfo.processInfo.systemUptime,
                                                windowNumber: window?.windowNumber ?? 0, context: nil, characters: ch,
                                                charactersIgnoringModifiers: ch, isARepeat: false, keyCode: code) {
                        if t == .keyDown { keyDown(with: e) } else { keyUp(with: e) }
                    }
                }
            }
            if let n = Int32(v) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                    guard let self, self.stage == .play else { return }
                    self.game.score = n
                    tgLog("sauvegarde: test, score forcé à \(n), sortie Échap")
                    self.host?.exitGilligan()
                }
            } else if v == "gameover" || v == "cmdq" {
                var drops = 0
                func tick() {
                    guard window != nil else { return }
                    if stage != .play { tgLog("sauvegarde: test \(v), fin de partie atteinte après \(drops) chutes"); return }
                    if v == "cmdq" && drops >= 6 {
                        tgLog("sauvegarde: test cmdq, score \(game.score), envoi Cmd-Q clavier")
                        key(12, "q", .command)
                        return
                    }
                    key(49, " "); drops += 1
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { tick() }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { tick() }
            }
        }
        logStage("grille Tetris Guiliam (partie)")
        say(5, "Capitaine ! On est sur l'île de Tetris Guiliam !", 3.5)
    }

    /// Démo de vérification : quelques rangées trouées pour montrer le Jell-O.
    func prefillDemo() {
        for y in 0..<4 {
            for x in 0..<10 where x != (y * 3 + 2) % 10 {
                tg_debug_set_cell(&game, Int32(x), Int32(y), Int32(1 + (x + y) % 7))
            }
        }
        for x in 2...7 { tg_debug_set_cell(&game, Int32(x), 5, 3) }
        game.next_jello = 1
    }

    /// Dit une réplique tirée au hasard dans GilliganTextes (personnage = index de names).
    func direTexte(_ declencheur: String) {
        if let (who, r) = tirage.replique(declencheur) { say(who, r.texte, r.secs) }
    }

    /// Témoin de TgPauseAccroche.pauseBasculee() (exigence du protocole @MainActor : remplace le no-op de l'extension).
    /// Appelée par appliquerAction quand `paused` change (P, Reprendre, Échap, Options/Menu) ; la garde pauseVue évite tout doublon.
    /// Pause : 1 réplique au plus toutes les 1,5 s. Retour : au plus toutes les 1,5 s, et rien si la pause a duré moins de 1 s.
    func pauseBasculee() {
        guard paused != pauseVue else { return }
        pauseVue = paused
        held.removeAll()
        let t = elapsed
        if paused {
            pauseDepuis = t
            phrasePause = tirage.phrase("ui/pause", GilliganTextes.pause)
            if t - derniereRepliquePause >= 1.5 { derniereRepliquePause = t; direTexte("pause") }
        } else if stage == .play, ui.screen == .play, t - pauseDepuis >= 1.0, t - derniereRepliqueRetour >= 1.5 {
            derniereRepliqueRetour = t
            direTexte("retour_au_jeu")
        }
    }

    /// Bandeau de sous-titre en bas de l'écran, dans le calque au-dessus du globe.
    func drawSousTitre(_ ctx: CGContext, _ b: CGRect, _ s: String) {
        let size = max(18, b.height * 0.035)
        let band = CGRect(x: 0, y: b.height * 0.86, width: b.width, height: size * 1.9)
        ctx.setFillColor(tgColor(0, 0, 0, 0.45))
        ctx.fill(band)
        tgText(s, CGPoint(x: b.midX, y: band.midY), size: size, color: .white)
    }

    func say(_ who: Int, _ text: String, _ secs: Double) {
        bubbleWho = who
        bubbleText = text
        bubbleUntil = elapsed + secs
        if let h = host, h.settings.voiceOn {
            h.speech.speak(text, rate: 0.5, volume: h.settings.volume)
        }
    }

    func keysMask() -> UInt32 {
        var m: UInt32 = 0
        if held.contains(123) || held.contains(0) { m |= UInt32(TG_K_LEFT) }
        if held.contains(124) || held.contains(2) { m |= UInt32(TG_K_RIGHT) }
        if held.contains(125) || held.contains(1) { m |= UInt32(TG_K_SOFT) }
        if held.contains(7) || held.contains(126) || held.contains(13) { m |= UInt32(TG_K_CW) }
        if held.contains(6) { m |= UInt32(TG_K_CCW) }
        if held.contains(49) { m |= UInt32(TG_K_FAST) }
        return m | pulse | manetteMasque | manetteImpulsion
    }

    func bit(_ code: UInt16) -> UInt32 {
        switch code {
        case 123, 0: return UInt32(TG_K_LEFT)
        case 124, 2: return UInt32(TG_K_RIGHT)
        case 125, 1: return UInt32(TG_K_SOFT)
        case 7, 126, 13: return UInt32(TG_K_CW)
        case 6: return UInt32(TG_K_CCW)
        case 49: return UInt32(TG_K_FAST)
        default: return 0
        }
    }


    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { brancherManettes() }
        else { debrancherManettes() }
    }

    deinit { manetteJetons.retirerTous() }

    /// Écoute connexion / déconnexion (notifications GameController) et découverte sans fil.
    func brancherManettes() {
        debrancherManettes()
        let nc = NotificationCenter.default
        manetteJetons.ajouter(nc.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.rafraichirManettes(raison: "connexion") }
        })
        manetteJetons.ajouter(nc.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.rafraichirManettes(raison: "deconnexion") }
        })
        GCController.startWirelessControllerDiscovery(completionHandler: nil)
        rafraichirManettes(raison: "ecoute")
    }

    func debrancherManettes() {
        manetteJetons.retirerTous()
    }

    func rafraichirManettes(raison: String) {
        let noms = GCController.controllers().map { $0.vendorName ?? $0.productCategory }
        let avant = ui.manette.connectee
        ui.manette = TgManetteEtat.depuis(controleurs: noms)
        if ui.manette.connectee != avant {
            let etat = ui.manette.connectee ? "branchee \(ui.manette.nom) (\(ui.manette.profil.rawValue))" : "retiree"
            tgLog("manette : \(raison) — \(etat)")
            needsDisplay = true
        }
    }

    /// Lecture D-pad / stick / boutons. Cross/A valider, Circle/B retour, Options/Menu pause.
    /// Chaque commande est envoyée à `appliquerAction(ui.handle(...))` pour que `pauseBasculee()` se déclenche.
    func pollerManette() {
        guard let pad = GCController.controllers().first?.extendedGamepad else {
            if ui.manette.connectee {
                ui.manette = .deconnectee
                needsDisplay = true
            }
            manetteMasque = 0
            manetteImpulsion = 0
            return
        }
        let ctrl = pad.controller
        let nom = ctrl?.vendorName ?? ctrl?.productCategory ?? ""
        let nouvel = TgManetteEtat(connectee: true, profil: TgManetteCartographie.profil(nom: nom), nom: nom)
        if nouvel != ui.manette { ui.manette = nouvel; needsDisplay = true }

        var maintenus = Set<TgManetteBouton>()
        if pad.buttonA.isPressed { maintenus.insert(.valider) }
        if pad.buttonB.isPressed { maintenus.insert(.retour) }
        if pad.buttonY.isPressed { maintenus.insert(.triangleOuY) }
        if pad.buttonMenu.isPressed { maintenus.insert(.pause) }
        if pad.dpad.up.isPressed { maintenus.insert(.haut) }
        if pad.dpad.down.isPressed { maintenus.insert(.bas) }
        if pad.dpad.left.isPressed { maintenus.insert(.gauche) }
        if pad.dpad.right.isPressed { maintenus.insert(.droite) }
        let x = pad.leftThumbstick.xAxis.value
        let y = pad.leftThumbstick.yAxis.value
        let r1 = pad.rightShoulder.isPressed
        let maintenant = CACurrentMediaTime()

        let cadreCrochets = manetteCrochets.cadrer(maintenus: maintenus, ecran: ui.screen, enIntro: stage == .transition, maintenant: maintenant)
        for effet in cadreCrochets.effets {
            TgManetteTable.partagee.executer(effet, cible: self)
        }

        /* En partie : les commandes de pièce passent par keysMask() → tg_tick, comme le clavier.
           Options/Menu reste une pause via appliquerAction (pauseBasculee).
           Dans les menus, Cross/A valide et Circle/B retourne (étape 5). */
        let enPartie = (stage == .play && ui.peutJouer && ui.screen == .play)
        if enPartie {
            manetteJeu.das.profil = ui.options.das
            let cadre = manetteJeu.cadrer(maintenus: maintenus, axeX: x, axeY: y, epauleDroite: r1, maintenant: maintenant)
            manetteMasque = cadre.masqueMaintenu
            manetteImpulsion |= cadre.impulsion
            if cadre.pause {
                appliquerAction(ui.handle(.pauseToggle))
            }
            return
        }
        manetteMasque = 0
        var cmds = manetteSaisie.cadrer(maintenus: maintenus, axeX: x, axeY: y, maintenant: maintenant)
        if cadreCrochets.ignorerValider { cmds.removeAll { cmd in cmd == .confirm } }
        if cadreCrochets.ignorerRetour { cmds.removeAll { cmd in cmd == .cancel } }
        guard !cmds.isEmpty else { return }
        let layout: TgUiLayout? = {
            guard let textes else { return nil }
            return TgUiLayout.make(bounds: bounds, screen: ui.screen, musicOn: ui.musicOn, textes: textes)
        }()
        for cmd in cmds {
            appliquerAction(ui.handle(cmd, layout: layout))
        }
        needsDisplay = true
    }

    /// Haptique léger sur une ligne, plus fort sur un Tetris. No-op si le contrôleur n'offre pas de moteur.
    func declencherHaptiqueManette(lignes: Int) {
        guard ui.options.vibrationManette else { return }
        guard let controller = GCController.controllers().first, let haptics = controller.haptics else { return }
        let plan = TgManetteHaptiquePlan.pour(lignes: lignes, supporte: true, vibrationActive: true)
        guard plan.doitJouer else { return }
        do {
            if manetteHaptiqueMoteur == nil {
                manetteHaptiqueMoteur = haptics.createEngine(withLocality: .default)
                try manetteHaptiqueMoteur?.start()
            }
            guard let engine = manetteHaptiqueMoteur else { return }
            let ev = CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: plan.intensite),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: plan.nettete),
                ],
                relativeTime: 0
            )
            let pattern = try CHHapticPattern(events: [ev], parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: 0)
        } catch {
            /* Pas de retour haptique : no-op gracieux. */
            manetteHaptiqueMoteur = nil
        }
    }

    override func keyDown(with event: NSEvent) {
        let k = event.keyCode
        if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers == "q" {
            recordGilliganScore("Cmd-Q")
            NSApp.terminate(nil)
            return
        }
        if ui.screen == .over && ui.saisieNomActive && stage != .transition {
            switch k {
            case 36, 76: validerNom(); return
            case 51, 117: ui.effacerCaractere(); needsDisplay = true; return
            case 53: validerNom() /* puis sortie normale ci-dessous */
            default:
                if let c = event.charactersIgnoringModifiers, !c.isEmpty, !event.modifierFlags.contains(.command) {
                    for ch in c { ui.saisirCaractere(ch) }
                }
                needsDisplay = true
                return
            }
        }
        if k == 53 { /* Échap : retour à Bloc-Fugeur 3D (passe par appliquerAction pour l'accroche pause) */
            tgLog("sortie du mode caché (Échap)")
            appliquerAction(.exitMode)
            return
        }
        if stage == .transition {
            if k == 36 || k == 76 { skipTransition() }
            return
        }
        chargerTextes()
        if let textes, ui.screen != .play || !ui.peutJouer {
            let layout = TgUiLayout.make(bounds: bounds, screen: ui.screen, musicOn: ui.musicOn, textes: textes)
            let cmd: TgUiCommand?
            switch k {
            case 126: cmd = .up
            case 125: cmd = .down
            case 123: cmd = .left
            case 124: cmd = .right
            case 36, 76, 49: cmd = .confirm
            case 35: cmd = .pauseToggle
            case 51, 117: cmd = .cancel  /* Retour arrière / Forward Delete : overlay précédent, sans quitter le mode */
            default: cmd = nil
            }
            if let cmd { appliquerAction(ui.handle(cmd, layout: layout)) }
            return
        }
        if k == 35 {
            appliquerAction(ui.handle(.pauseToggle))
            return
        }
        if k == 46 { host?.toggleMusicOnly(); ui.musicOn = host?.settings.musicOn ?? ui.musicOn; return }
        held.insert(k)
        if !event.isARepeat { pulse |= bit(k) }
    }

    override func keyUp(with event: NSEvent) { held.remove(event.keyCode) }

    override func scrollWheel(with event: NSEvent) {
        let dy = event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 0.05 : 1)
        if ui.screen == .credits { ui.defilementCredits = max(0, ui.defilementCredits - dy); creditsManuel = elapsed }
        else if ui.screen == .commentJouer { ui.indexGuide = max(0, ui.indexGuide - Int(dy.rounded())) }
        else if ui.screen == .succes {
            accuMolette += dy
            let pas = Int(accuMolette.rounded(.towardZero))
            if pas != 0 { accuMolette -= CGFloat(pas); ui.indexSucces = max(0, ui.indexSucces - pas); bornerSucces() }
        }
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        if stage == .transition, elapsed > 0.5 { skipTransition(); return }
        chargerTextes()
        guard let textes else { return }
        if ui.saisieNomActive { validerNom() }
        let p = convert(event.locationInWindow, from: nil)
        let layout = TgUiLayout.make(bounds: bounds, screen: ui.screen, musicOn: ui.musicOn, textes: textes)
        appliquerAction(ui.handle(.click(p), layout: layout))
    }

    /* ---------- Survol souris et capture (passe 17 points) ---------- */

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for a in trackingAreas where a.owner === self { removeTrackingArea(a) }
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }

    override func mouseMoved(with event: NSEvent) {
        guard stage != .transition, let textes else { return }
        if ui.screen == .play && ui.peutJouer { return }
        let p = convert(event.locationInWindow, from: nil)
        let layout = TgUiLayout.make(bounds: bounds, screen: ui.screen, musicOn: ui.musicOn, textes: textes)
        if let id = layout.button(at: p), let i = ui.buttons.firstIndex(of: id) {
            if ui.screen == .options {
                if id == .retour && ui.indexOption != ui.nombreLignesOptions - 1 { ui.indexOption = ui.nombreLignesOptions - 1; needsDisplay = true }
            } else if ui.focus != i { ui.focus = i; needsDisplay = true }
            NSCursor.pointingHand.set()
        } else {
            NSCursor.arrow.set()
        }
    }

    override func mouseExited(with event: NSEvent) { if !sourisCapturee { NSCursor.arrow.set() } }

    var sourisCapturee = false
    var observeurInactif = false
    var accuMolette: CGFloat = 0

    /// Pendant le jeu, la souris est cachée et ne peut plus sortir de la fenêtre ; libérée dans les menus, en pause, au naufrage et dès que l'app perd le focus.
    func capturerSouris(_ on: Bool) {
        guard on != sourisCapturee else { return }
        sourisCapturee = on
        if on { CGAssociateMouseAndMouseCursorPosition(0); NSCursor.hide() }
        else { CGAssociateMouseAndMouseCursorPosition(1); NSCursor.unhide() }
    }

    @objc func appDevenueInactive(_ n: Notification) {
        capturerSouris(false)
        held.removeAll()
    }

    func majCaptureSouris() {
        if !observeurInactif {
            observeurInactif = true
            NotificationCenter.default.addObserver(self, selector: #selector(appDevenueInactive(_:)), name: NSApplication.didResignActiveNotification, object: nil)
        }
        let actif = NSApp.isActive && (window?.isKeyWindow ?? false)
        capturerSouris(actif && stage == .play && ui.peutJouer && ui.screen == .play && !paused)
        if !actif && !held.isEmpty { held.removeAll() }
    }

    /* ---------- Saisie du nom (3 caractères) ---------- */

    struct TgNomScore: Codable { var nom: String; var score: Int; var lignes: Int?; var niveau: Int?; var date: String? }

    func urlNoms() -> URL? {
        gilliganScoresPath().map { URL(fileURLWithPath: $0).deletingLastPathComponent().appendingPathComponent("gilligan-noms.json") }
    }

    func validerNom() {
        guard ui.saisieNomActive else { return }
        ui.saisieNomActive = false
        let r = highScores.lastRank
        guard r > 0, r <= highScores.entries.count else { return }
        let nom = TgScoreEntry.normaliserNom(ui.saisieNom)
        highScores.entries[r - 1].nom = nom
        sauverNoms()
        tgLog("meilleurs scores : nom \(nom) inscrit au rang \(r)")
        needsDisplay = true
    }

    func sauverNoms() {
        guard let u = urlNoms() else { return }
        var liste: [TgNomScore] = (try? JSONDecoder().decode([TgNomScore].self, from: Data(contentsOf: u))) ?? []
        for e in highScores.entries where e.nom != TgScoreEntry.nomDefaut {
            if !liste.contains(where: { $0.score == e.score && $0.nom == e.nom && $0.date == e.date }) {
                liste.append(TgNomScore(nom: e.nom, score: e.score, lignes: e.lignes, niveau: e.niveau, date: e.date))
            }
        }
        liste.sort { $0.score > $1.score }
        liste = Array(liste.prefix(50))
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? enc.encode(liste).write(to: u, options: .atomic)
    }

    func appliquerNoms() {
        guard let u = urlNoms(), let data = try? Data(contentsOf: u),
              var liste = try? JSONDecoder().decode([TgNomScore].self, from: data) else { return }
        for i in highScores.entries.indices where highScores.entries[i].nom == TgScoreEntry.nomDefaut {
            if let j = liste.firstIndex(where: { $0.score == highScores.entries[i].score }) {
                let n = liste.remove(at: j)
                highScores.entries[i].nom = TgScoreEntry.normaliserNom(n.nom)
                if highScores.entries[i].lignes == nil { highScores.entries[i].lignes = n.lignes }
                if highScores.entries[i].niveau == nil { highScores.entries[i].niveau = n.niveau }
                if highScores.entries[i].date == nil { highScores.entries[i].date = n.date }
            }
        }
    }

    /// Appelé à chaque image par GameView.frame().
    func step() {
        pollerManette()
        majCaptureSouris()
        let now = CACurrentMediaTime()
        let dt = min(0.05, max(0, now - last))
        last = now
        let t = elapsed
        sfx?.update(dt: Float(dt))
        musique.update(dt: Float(dt))
        g3dExtras.update()
        if stage == .transition { musique.updateHorloge("GilliganMode", t: t) }
        switch stage {
        case .transition:
            /* Vérification seulement : TG_AUTOSKIP=<s> envoie un vrai keyDown Entrée à t secondes. */
            if !autoSkipDone, let v = ProcessInfo.processInfo.environment["TG_AUTOSKIP"], let at = Double(v), t >= at {
                autoSkipDone = true
                tgLog("autotest: Entrée (skip) à t=\(String(format: "%.2f", t)) s")
                if let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                            windowNumber: window?.windowNumber ?? 0, context: nil,
                                            characters: "\r", charactersIgnoringModifiers: "\r",
                                            isARepeat: false, keyCode: 36) { keyDown(with: e) }
            }
            if t < Self.tJello { logStage("trou-noir") } else if t < Self.tFartBig { logStage("bouclier Jell-O") } else if t < Self.tGrid { logStage("pets") } else if t < Self.tStars { logStage("fondu en blocs (couverture)") }
            if !firedBig, t >= Self.tFartBig {
                firedBig = true
                sounds.play("gilligan_fart_big", volume: volume)
                shake = 1
            }
            if !firedSmall, t >= Self.tFartSmall {
                firedSmall = true
                sounds.play("gilligan_fart_small", volume: volume)
                shake = max(shake, 0.35)
            }
            if t >= Self.tStars, !globeStarted { startGlobe() }
            if globeFailed, t >= Self.tGags, !gagsStarted { globeDone = true; startGags() }
            if let i = intro, i.active { i.tick(Float(dt)) }
            if globeFailed, t >= Self.tStars, t < Self.tGags { logStage("ciel étoilé (secours, 1 s)") }
            if let c = globeCover { c.needsDisplay = true }
            if let s = globe?.scene.storyTime {
                self.musique.setGlobe(false)
                self.musique.updateHorloge("StoryTimeline", t: Double(s))
                let cues = StoryTimeline.sfx
                let jumped = s - sfxLastS > 2      /* saut (TG_STORY_SEEK) : on ne rejoue pas le passé */
                while sfxNext < cues.count, cues[sfxNext].time <= s {
                    if !jumped || sfxLastS < 0 && s < 0.5 {
                        sfx?.perform(cues[sfxNext].action)
                        tgLog("sfx \(sfx == nil ? "(muet)" : "joue") t=\(String(format: "%.2f", s)) \(cues[sfxNext].action)")
                    }
                    sfxNext += 1
                }
                sfxLastS = s
            }
        case .play:
            if ui.peutJouer {
                tg_tick(&game, keysMask(), dt * 1000)
                pulse = 0
                manetteImpulsion = 0
                let ev = tg_take_events(&game)
                handle(ev)
            }
        case .over:
            break
        }
        let lv = sounds.cueLevel()
        pulseLevel += (min(1, lv * 1.8) - pulseLevel) * min(1, CGFloat(dt) * 12)
        if stage != .transition, t >= revealStart + (Self.tWipeEnd - Self.tReveal) { logStage("fondu terminé : grille visible") }
        shake = max(0, shake - CGFloat(dt) * 1.4)
        if jelloFlash > 0 { jelloFlash = max(0, jelloFlash - dt) }
        if ui.screen == .credits {
            if t - creditsManuel > 2 { ui.defilementCredits += CGFloat(dt) * 1.4 }
        } else { ui.defilementCredits = 0 }
        needsDisplay = true
    }

    func handle(_ ev: Int32) {
        if ev == 0 { return }
        if ev & Int32(TG_EV_JELLO) != 0 {
            jelloFlash = 0.8
            sounds.play("gilligan_jello", volume: volume)
            say(1, game.last_jello_fill > 0 ? "Mon Jell-O a bouché \(game.last_jello_fill) trous ! Breveté !" : "Du Jell-O anti-trou noir, mes amis !", 2.5)
            tgLog("jello verrouillé, trous comblés=\(game.last_jello_fill)")
        }
        if ev & Int32(TG_EV_CLEAR) != 0 {
            let n = Int(game.last_clear)
            declencherHaptiqueManette(lignes: n)
            if n >= 4 { say(0, "TETRIS ! Tout le monde sur le pont, matelot !", 2.5) }
            else if n == 3 { say(2, "Trois lignes ? Quelle performance, chéri !", 2.2) }
            else if n == 2 { direTexte("deux_lignes") }
            else if ev & Int32(TG_EV_JELLO) == 0 { say(5, "Oups ! C'est pas moi, Capitaine !", 2.0) }
        }
        if ev & Int32(TG_EV_LEVEL) != 0 {
            if let (who, r) = tirage.niveau(Int(game.level)) { say(who, r.texte, r.secs) }
            else { say(4, "Pose le bloc, enlève le bloc. Niveau \(game.level) !", 2.5) }
        }
        if ev & Int32(TG_EV_OVER) != 0 {
            stage = .over
            let recordBattu = bestScore > 0 && Int(game.score) > bestScore
            phraseNaufrage = tirage.phrase("ui/over", GilliganTextes.gameOver)
            phraseRecord = recordBattu ? tirage.phrase("ui/record", GilliganTextes.record) : ""
            direTexte("game_over")
            tgLog("partie terminée score=\(game.score)")
            highScores.lastRank = 0
            recordGilliganScore("fin de partie")
            ui.entrerNaufrage()
            if highScores.lastRank > 0 { ui.saisieNomActive = true; ui.saisieNom = "" }
            if let n = textes?.gameOver.count, n > 0 { ui.indexNaufrage = Int(game.score) % n }
            if let n = textes?.record.count, n > 0 { ui.indexRecord = Int(game.score) % n }
        }
    }

    /* ---------- Dessin ---------- */

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let b = bounds
        ctx.saveGState()
        if shake > 0 {
            let s = shake * 14
            ctx.translateBy(x: CGFloat.random(in: -s...s), y: CGFloat.random(in: -s...s))
        }
        switch stage {
        case .transition:
            let t = elapsed
            if let i = intro, i.active {
                GagCGRenderer.draw(ctx, in: b, controller: i)
            } else if gagsStarted || globe != nil || (globeStarted && !globeFailed) {
                ctx.setFillColor(tgColor(0, 0, 0, 1)); ctx.fill(b)   /* sous le globe / entre deux modules */
            } else if t >= Self.tStars {
                /* emplacement réservé : ciel étoilé, les blocs s'effacent dessus */
                ctx.setFillColor(tgColor(0.01, 0.01, 0.05, 1)); ctx.fill(b)
                drawStars(ctx, b, alpha: 1)
                drawPixelWipe(ctx, b, cover: 1, reveal: CGFloat((t - Self.tStars) / (Self.tGags - Self.tStars)), t: t)
            } else if t < Self.tJello {
                drawBlackHole(ctx, b, p: CGFloat(t / Self.tJello), t: t)
            } else {
                drawJelloShield(ctx, b, p: CGFloat((t - Self.tJello) / (Self.tGrid - Self.tJello)), t: t)
            }
            if t >= Self.tGrid, t < Self.tStars {
                drawPixelWipe(ctx, b, cover: CGFloat((t - Self.tGrid) / (Self.tReveal - Self.tGrid)), reveal: 0, t: t)
            }
        case .play, .over:
            drawIsland(ctx, b, t: elapsed)
            drawPlay(ctx, b)
            let t = elapsed
            if t < revealStart + (Self.tWipeEnd - Self.tReveal) {
                drawPixelWipe(ctx, b, cover: 1, reveal: CGFloat((t - revealStart) / (Self.tWipeEnd - Self.tReveal)), t: t)
            }
            if t < fadeFromBlack + 0.7 {
                ctx.setFillColor(tgColor(0, 0, 0, CGFloat(1 - (t - fadeFromBlack) / 0.7)))
                ctx.fill(b)
            }
        }
        ctx.restoreGState()
        if stage == .transition {
            TgInterfaceDraw.drawIntroAide(ctx, bounds: b, state: ui, textes: textes)
        }
    }

    func drawStars(_ ctx: CGContext, _ b: CGRect, alpha: CGFloat) {
        for i in 0..<220 {
            let x = tgHash(i * 3) * b.width
            let y = tgHash(i * 3 + 1) * b.height
            let s = 0.6 + tgHash(i * 3 + 2) * 2.2
            ctx.setFillColor(tgColor(1, 1, 1, alpha * (0.4 + tgHash(i * 7) * 0.6)))
            ctx.fillEllipse(in: CGRect(x: x, y: y, width: s, height: s))
        }
    }

    /// (2) Trou noir : l'écran du jeu est aspiré en spirale dans un disque d'accrétion.
    func drawBlackHole(_ ctx: CGContext, _ b: CGRect, p: CGFloat, t: Double) {
        let c = CGPoint(x: b.midX, y: b.midY)
        let maxR = hypot(b.width, b.height) / 2
        let e = p * p * (3 - 2 * p)
        if let snap = snapshot {
            ctx.setFillColor(tgColor(0, 0, 0, 1))
            ctx.fill(b)
            drawStars(ctx, b, alpha: e)
            drawPuddle(ctx, b, t: t)
            ctx.saveGState()
            ctx.translateBy(x: c.x, y: c.y)
            ctx.rotate(by: e * e * 4 * .pi)
            let s = max(0.01, 1 - pow(e, 0.85))
            ctx.scaleBy(x: s, y: -s) /* l'image CG est à l'endroit dans une vue retournée */
            ctx.setAlpha(1 - max(0, (p - 0.8) * 5))
            ctx.draw(snap, in: CGRect(x: -b.width / 2, y: -b.height / 2, width: b.width, height: b.height))
            ctx.restoreGState()
        }
        /* Disque d'accrétion : anneaux orangés / magenta qui tournent, aplatis. */
        let diskR = 30 + e * maxR * 0.75
        ctx.saveGState()
        ctx.translateBy(x: c.x, y: c.y)
        ctx.scaleBy(x: 1, y: 0.38)
        for k in 0..<26 {
            let rr = diskR * (0.55 + CGFloat(k) * 0.03)
            let a0 = CGFloat(t) * (3.0 - CGFloat(k) * 0.06) + CGFloat(k) * 0.7
            let hue = CGFloat(k) / 26
            ctx.setStrokeColor(tgColor(1, 0.45 + 0.4 * hue, 0.15 + 0.6 * (1 - hue), 0.55 - CGFloat(k) * 0.015))
            ctx.setLineWidth(3 + (1 - hue) * 5)
            ctx.addArc(center: .zero, radius: rr, startAngle: a0, endAngle: a0 + 3.6, clockwise: false)
            ctx.strokePath()
        }
        ctx.restoreGState()
        /* Cœur noir avec halo violet */
        let core = 14 + e * maxR * 0.42
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        if let g = CGGradient(colorsSpace: cs, colors: [tgColor(0, 0, 0, 1), tgColor(0, 0, 0, 1), tgColor(0.45, 0.1, 0.6, 0.6), tgColor(0.2, 0, 0.3, 0)] as CFArray, locations: [0, 0.78, 0.86, 1]) {
            ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: core * 1.25, options: [])
        }
        /* Bras de spirale aspirés */
        ctx.saveGState()
        ctx.translateBy(x: c.x, y: c.y)
        for arm in 0..<5 {
            let path = CGMutablePath()
            for i in 0...60 {
                let u = CGFloat(i) / 60
                let ang = CGFloat(arm) * 2 * .pi / 5 + u * 5 - CGFloat(t) * 2.2
                let r = core + (1 - u) * maxR * (0.4 + e)
                let pt = CGPoint(x: cos(ang) * r, y: sin(ang) * r)
                if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
            ctx.addPath(path)
            ctx.setStrokeColor(tgColor(0.75, 0.4, 1, 0.25 + 0.3 * e))
            ctx.setLineWidth(2 + 4 * e)
            ctx.strokePath()
        }
        ctx.restoreGState()
        if p > 0.15 {
            let fl: CGFloat = (Int(t * 10) % 2 == 0) ? 1 : 0.7
            tgText("TROU NOIR !", CGPoint(x: b.midX, y: b.height * 0.12), size: b.height * 0.06, color: NSColor(calibratedRed: 1, green: 0.4, blue: 0.9, alpha: fl))
        }
    }

    /// (3) Bouclier Jell-O : la bulle verte nous met à l'abri pendant la traversée.
    func drawJelloShield(_ ctx: CGContext, _ b: CGRect, p: CGFloat, t: Double) {
        let c = CGPoint(x: b.midX, y: b.midY)
        let maxR = hypot(b.width, b.height) / 2
        ctx.setFillColor(tgColor(0, 0, 0, 1))
        ctx.fill(b)
        drawStars(ctx, b, alpha: 1)
        drawPuddle(ctx, b, t: t)
        /* Bulle-bouclier (calculée d'abord : le trou noir ne tourne QUE dehors) */
        let grow = min(1, p * 4)
        let wob = CGFloat(sin(t * 9)) * 0.03
        let R = min(b.width, b.height) * (0.08 + 0.38 * grow)
        let bubble = CGRect(x: c.x - R * (1 + wob), y: c.y - R * (1 - wob), width: R * 2 * (1 + wob), height: R * 2 * (1 - wob))
        /* Le trou noir tourne encore autour */
        ctx.saveGState()
        let outside = CGMutablePath()
        outside.addRect(b.insetBy(dx: -40, dy: -40))
        outside.addEllipse(in: bubble)
        ctx.addPath(outside)
        ctx.clip(using: .evenOdd)
        ctx.translateBy(x: c.x, y: c.y)
        for arm in 0..<7 {
            let path = CGMutablePath()
            for i in 0...70 {
                let u = CGFloat(i) / 70
                let ang = CGFloat(arm) * 2 * .pi / 7 + u * 6 - CGFloat(t) * 2.6
                let r = (1 - u) * maxR * 1.1
                let pt = CGPoint(x: cos(ang) * r, y: sin(ang) * r)
                if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
            ctx.addPath(path)
            ctx.setStrokeColor(tgColor(0.7, 0.3, 1, 0.45))
            ctx.setLineWidth(5)
            ctx.strokePath()
        }
        ctx.restoreGState()
        /* Bulle-bouclier autour de la vue */
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        ctx.saveGState()
        ctx.addEllipse(in: bubble)
        ctx.clip()
        if let g = CGGradient(colorsSpace: cs, colors: [tgColor(0.35, 1, 0.45, 0.10), tgColor(0.2, 0.95, 0.35, 0.28), tgColor(0.1, 0.8, 0.25, 0.75)] as CFArray, locations: [0, 0.75, 1]) {
            ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: R * 1.05, options: [])
        }
        ctx.restoreGState()
        ctx.setStrokeColor(tgColor(0.6, 1, 0.6, 0.9))
        ctx.setLineWidth(4)
        ctx.strokeEllipse(in: bubble)
        /* reflet de la bulle */
        ctx.setFillColor(tgColor(1, 1, 1, 0.35))
        ctx.fillEllipse(in: CGRect(x: bubble.minX + R * 0.35, y: bubble.minY + R * 0.18, width: R * 0.5, height: R * 0.22))
        /* Le cube de Jell-O qui tremblote au centre */
        let js = R * 0.55 * min(1, p * 5)
        let jx = 1 + CGFloat(sin(t * 13)) * 0.07
        let jy = 1 - CGFloat(sin(t * 13)) * 0.07
        let jr = CGRect(x: c.x - js * jx / 2, y: c.y - js * jy / 2 + js * 0.08, width: js * jx, height: js * jy)
        let thrust = 0.55 + CGFloat(max(0, 1 - Double(p))) * 0.4
        drawJelloCube(ctx, jr, alpha: 1, time: t, thrust: thrust)
        tgText("« jello, qui met à l'abri d'un trou noir »", CGPoint(x: b.midX, y: b.height * 0.88), size: b.height * 0.045, color: NSColor(calibratedRed: 0.55, green: 1, blue: 0.55, alpha: min(1, p * 3)))
        tgText("Brevet 523064 VQ1081 — professeur Dufrane", CGPoint(x: b.midX, y: b.height * 0.94), size: b.height * 0.022, color: NSColor(calibratedWhite: 0.9, alpha: min(1, p * 3)), bold: false)
        if firedBig {
            let since = elapsed - Self.tFartBig
            if since < 1.6 {
                tgText("PROUUUUT !!!", CGPoint(x: b.midX, y: b.height * 0.13), size: b.height * (0.08 + 0.02 * CGFloat(sin(since * 20))), color: NSColor(calibratedRed: 0.55, green: 0.38, blue: 0.15, alpha: 1))
            }
        }
        if firedSmall {
            tgText("pfffrt…", CGPoint(x: b.midX + b.width * 0.22, y: b.height * 0.22), size: b.height * 0.04, color: NSColor(calibratedRed: 0.8, green: 0.7, blue: 0.4, alpha: 1))
        }
    }

    /// (6) Flaque de diarrhée cartoon en 3D, sous tout le reste pendant toute la transition :
    /// elle pulse sur la fanfare (vumètre) et fait des vaguelettes à chaque pet.
    func drawPuddle(_ ctx: CGContext, _ b: CGRect, t: Double) {
        let appear = CGFloat(min(1, t / 0.6))
        let c = CGPoint(x: b.midX, y: b.height * 0.68)
        let pulse = 1 + pulseLevel * 0.16 + CGFloat(sin(t * 7.3)) * 0.012
        let rx = b.width * 0.44 * pulse * (0.4 + 0.6 * appear)
        let ry = b.height * 0.2 * pulse * (0.4 + 0.6 * appear)
        /* vaguelettes des pets : amplitude qui décroît */
        func fartWave(_ at: Double, _ amp: CGFloat) -> (CGFloat, CGFloat) {
            let since = t - at
            guard since >= 0, since < 2.4 else { return (0, -1) }
            return (amp * CGFloat(exp(-since * 1.6)), CGFloat(since))
        }
        let w1 = firedBig ? fartWave(Self.tFartBig, 1.0) : (0, -1)
        let w2 = firedSmall ? fartWave(Self.tFartSmall, 0.45) : (0, -1)
        /* contour ondulé */
        let outline = CGMutablePath()
        let n = 96
        for i in 0...n {
            let a = CGFloat(i) / CGFloat(n) * 2 * .pi
            var r: CGFloat = 1
            r += 0.07 * sin(a * 3 + CGFloat(t) * 0.8) + 0.05 * sin(a * 5 - CGFloat(t) * 1.3) + 0.03 * sin(a * 9)
            r += w1.0 * 0.09 * sin(a * 11 - CGFloat(t) * 18) + w2.0 * 0.07 * sin(a * 15 - CGFloat(t) * 26)
            let p = CGPoint(x: c.x + cos(a) * rx * r, y: c.y + sin(a) * ry * r)
            if i == 0 { outline.move(to: p) } else { outline.addLine(to: p) }
        }
        outline.closeSubpath()
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        /* ombre portée */
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: ry * 0.08), blur: ry * 0.25, color: tgColor(0, 0, 0, 0.7))
        ctx.addPath(outline)
        ctx.setFillColor(tgColor(0.3, 0.18, 0.06, appear))
        ctx.fillPath()
        ctx.restoreGState()
        /* volume : dégradé radial brun (bord foncé, centre bombé plus clair) */
        ctx.saveGState()
        ctx.addPath(outline)
        ctx.clip()
        if let g = CGGradient(colorsSpace: cs, colors: [tgColor(0.66, 0.46, 0.2, appear), tgColor(0.48, 0.3, 0.1, appear), tgColor(0.26, 0.15, 0.05, appear)] as CFArray, locations: [0, 0.55, 1]) {
            ctx.drawRadialGradient(g, startCenter: CGPoint(x: c.x - rx * 0.15, y: c.y - ry * 0.3), startRadius: 0,
                                   endCenter: c, endRadius: rx * 1.05, options: [.drawsAfterEndLocation])
        }
        /* ondes concentriques des pets */
        for (wave, speed) in [(w1, CGFloat(0.55)), (w2, CGFloat(0.8))] where wave.1 >= 0 {
            for k in 0..<4 {
                let rr = (wave.1 * speed - CGFloat(k) * 0.12)
                guard rr > 0, rr < 1.2 else { continue }
                ctx.setStrokeColor(tgColor(0.85, 0.65, 0.35, wave.0 * 0.8 * (1 - rr / 1.2)))
                ctx.setLineWidth(3 + wave.0 * 5)
                ctx.strokeEllipse(in: CGRect(x: c.x - rx * rr, y: c.y - ry * rr, width: rx * rr * 2, height: ry * rr * 2))
            }
        }
        /* grumeaux et bulles qui éclatent */
        for i in 0..<14 {
            let ang = tgHash(i * 5) * 2 * .pi
            let dist = 0.2 + tgHash(i * 5 + 1) * 0.6
            let px = c.x + cos(ang) * rx * dist
            let py = c.y + sin(ang) * ry * dist
            let life = (t * (0.5 + Double(tgHash(i * 5 + 2))) + Double(tgHash(i * 5 + 3)) * 3).truncatingRemainder(dividingBy: 1.6)
            let s = rx * 0.05 * (0.5 + tgHash(i * 5 + 4))
            if i % 3 == 0 {
                tgSphere(ctx, CGRect(x: px - s / 2, y: py - s * 0.35, width: s, height: s * 0.7), (0.4, 0.24, 0.08), alpha: appear)
            } else if life < 1.2 {
                let bs = s * CGFloat(life / 1.2) * (1 + pulseLevel * 0.5)
                ctx.setStrokeColor(tgColor(0.9, 0.72, 0.45, 0.7 * appear))
                ctx.setLineWidth(1.5)
                ctx.strokeEllipse(in: CGRect(x: px - bs / 2, y: py - bs * 0.4, width: bs, height: bs * 0.8))
                ctx.setFillColor(tgColor(1, 0.9, 0.7, 0.6 * appear))
                ctx.fillEllipse(in: CGRect(x: px - bs * 0.25, y: py - bs * 0.3, width: bs * 0.2, height: bs * 0.14))
            }
        }
        /* reflets brillants (aspect mouillé 3D) */
        ctx.setFillColor(tgColor(1, 0.95, 0.85, 0.35 * appear))
        ctx.fillEllipse(in: CGRect(x: c.x - rx * 0.55, y: c.y - ry * 0.62, width: rx * 0.45, height: ry * 0.16))
        ctx.setFillColor(tgColor(1, 0.95, 0.85, 0.22 * appear))
        ctx.fillEllipse(in: CGRect(x: c.x + rx * 0.15, y: c.y - ry * 0.5, width: rx * 0.22, height: ry * 0.09))
        ctx.restoreGState()
        /* rebord épais */
        ctx.addPath(outline)
        ctx.setStrokeColor(tgColor(0.2, 0.11, 0.03, 0.9 * appear))
        ctx.setLineWidth(max(2, ry * 0.035))
        ctx.strokePath()
        /* Éclaboussures et grumeaux autour de la flaque, mêmes bruns. */
        for i in 0..<8 {
            let ang = tgHash(i * 9 + 2) * 2 * .pi + CGFloat(t) * 0.15
            let dist = 1.02 + tgHash(i * 9 + 4) * 0.22
            let px = c.x + cos(ang) * rx * dist
            let py = c.y + sin(ang) * ry * dist
            let s = rx * (0.035 + tgHash(i * 9 + 6) * 0.04)
            tgSphere(ctx, CGRect(x: px - s, y: py - s * 0.55, width: s * 2, height: s * 1.1), (0.48, 0.30, 0.10), alpha: appear * 0.9)
            tgSphere(ctx, CGRect(x: px - s * 0.35, y: py - s * 0.7, width: s * 0.5, height: s * 0.28), (0.66, 0.46, 0.20), alpha: appear)
        }
        for i in 0..<5 {
            let ang = tgHash(i * 4 + 1) * 2 * .pi
            let px = c.x + cos(ang) * rx * (0.35 + tgHash(i * 4) * 0.4)
            let py = c.y + sin(ang) * ry * (0.2 + tgHash(i * 4 + 3) * 0.35)
            let wob = 1 + 0.08 * CGFloat(sin(t * 2.2 + Double(i)))
            tgSphere(ctx, CGRect(x: px - rx * 0.05 * wob, y: py - ry * 0.04, width: rx * 0.1 * wob, height: ry * 0.08), (0.26, 0.15, 0.05), alpha: appear)
        }
    }

    /// (7) Fondu en blocs de pixels : vague diagonale de blocs, chacun avec son propre fondu
    /// d'opacité et de couleur (décalé), jusqu'à couvrir l'écran ; puis la grille apparaît dessous.
    func drawPixelWipe(_ ctx: CGContext, _ b: CGRect, cover: CGFloat, reveal: CGFloat, t: Double) {
        let bs = max(24, b.height / 16)
        let cols = Int(ceil(b.width / bs)), rows = Int(ceil(b.height / bs))
        /* Jalon D : drapeau jamaïcain seulement (vert, or, noir) — sautoir or, triangles verts haut/bas, noirs gauche/droite */
        let green: (CGFloat, CGFloat, CGFloat) = (0.0, 0.61, 0.23), gold: (CGFloat, CGFloat, CGFloat) = (1.0, 0.78, 0.0), black: (CGFloat, CGFloat, CGFloat) = (0.035, 0.035, 0.03)
        let diag = sqrt(b.width * b.width + b.height * b.height)
        let cov = max(0, min(1, cover)), rev = max(0, min(1, reveal))
        for j in 0..<rows {
            for i in 0..<cols {
                let idx = j * cols + i
                let wave = (CGFloat(i) / CGFloat(max(1, cols - 1))) * 0.62 + (CGFloat(j) / CGFloat(max(1, rows - 1))) * 0.38
                let jit = tgHash(idx * 7 + 1) * 0.16
                let w = min(1, wave * 0.84 + jit)
                let span: CGFloat = 0.22 + tgHash(idx * 7 + 2) * 0.12
                let ain = max(0, min(1, (cov * (1 + span) - w) / span))
                let aout = max(0, min(1, (rev * (1 + span) - w) / span))
                let a = ain * (1 - aout)
                if a <= 0.001 { continue }
                /* couleur : dégradé à travers l'écran + teinte propre au bloc, qui glisse pendant son fondu */
                let cx = (CGFloat(i) + 0.5) * bs, cy = (CGFloat(j) + 0.5) * bs
                let d1 = abs(cx * b.height - cy * b.width) / diag, d2 = abs(cx * b.height - (b.height - cy) * b.width) / diag
                let base: (CGFloat, CGFloat, CGFloat)
                var isBlack = false
                if min(d1, d2) < b.height * 0.085 { base = gold }
                else if abs(cy - b.height / 2) / b.height > abs(cx - b.width / 2) / b.width { base = green }
                else { base = black; isBlack = true }
                let shade = 0.88 + tgHash(idx * 7 + 3) * 0.24       /* chaque bloc a sa nuance */
                let r = min(1, base.0 * shade), g = min(1, base.1 * shade), bl = min(1, base.2 * shade)
                let shrink = (1 - a) * bs * 0.35
                let rect = CGRect(x: CGFloat(i) * bs + shrink / 2, y: CGFloat(j) * bs + shrink / 2, width: bs - shrink + 0.5, height: bs - shrink + 0.5)
                ctx.setFillColor(tgColor(r, g, bl, a))
                ctx.fill(rect)
                /* biseau : haut clair, bas sombre ; les blocs noirs ont un liseré or/vert discret pour se lire sur l'espace */
                ctx.setFillColor(tgColor(1, 1, 1, a * (isBlack ? 0.16 : 0.25)))
                ctx.fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height * 0.14))
                ctx.setFillColor(tgColor(0, 0, 0, a * 0.18))
                ctx.fill(CGRect(x: rect.minX, y: rect.maxY - rect.height * 0.14, width: rect.width, height: rect.height * 0.14))
                if isBlack {
                    ctx.setStrokeColor(tgColor(0.55, 0.62, 0.25, a * 0.55))
                    ctx.setLineWidth(1.2)
                    ctx.stroke(rect.insetBy(dx: 0.8, dy: 0.8))
                }
            }
        }
        /* feuille de cannabis au centre, pendant le fondu */
        let la = max(0, min(1, (cov - 0.15) / 0.5)) * (1 - max(0, min(1, (rev - 0.25) / 0.6)))
        if la > 0.01 {
            let size = b.height * (0.40 + 0.03 * CGFloat(sin(t * 3)))
            drawCannabisLeaf(ctx, center: CGPoint(x: b.midX, y: b.midY + size * 0.08), size: size, alpha: la, t: t)
        }
    }

    /// Feuille de cannabis procédurale (dessin original) : 7 folioles dentelées, nervures, ombrage, pétiole.
    func drawCannabisLeaf(_ ctx: CGContext, center: CGPoint, size: CGFloat, alpha: CGFloat, t: Double) {
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let base = CGPoint(x: center.x, y: center.y + size * 0.42)      /* point d'attache (vue isFlipped : y vers le bas) */
        let specs: [(ang: CGFloat, len: CGFloat)] = [(0, 1.0), (-0.47, 0.86), (0.47, 0.86), (-1.0, 0.66), (1.0, 0.66), (-1.62, 0.36), (1.62, 0.36)]
        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        /* ombre portée douce */
        ctx.setShadow(offset: CGSize(width: size * 0.012, height: size * 0.02), blur: size * 0.05, color: tgColor(0, 0, 0, 0.55))
        for (k, sp) in specs.enumerated().reversed() {
            let L = size * 0.62 * sp.len, W = L * 0.115
            let dir = CGPoint(x: sin(sp.ang), y: -cos(sp.ang)), nrm = CGPoint(x: -dir.y, y: dir.x)
            func pt(_ s: CGFloat, _ side: CGFloat) -> CGPoint {
                let teeth: CGFloat = 15 + CGFloat(k % 3)
                let saw = s > 0.08 && s < 0.97 ? (1 - (s * teeth).truncatingRemainder(dividingBy: 1)) * 0.22 : 0
                let hw = W * pow(sin(.pi * pow(s, 0.75)), 1.15) * (1 + saw)
                let along = L * s + (saw > 0 ? L * 0.012 * saw / 0.22 : 0)      /* dents inclinées vers la pointe */
                return CGPoint(x: base.x + dir.x * along + nrm.x * hw * side, y: base.y + dir.y * along + nrm.y * hw * side)
            }
            let path = CGMutablePath()
            path.move(to: base)
            let n = 120
            for i in 1...n { path.addLine(to: pt(CGFloat(i) / CGFloat(n), 1)) }
            for i in stride(from: n - 1, through: 1, by: -1) { path.addLine(to: pt(CGFloat(i) / CGFloat(n), -1)) }
            path.closeSubpath()
            ctx.saveGState()
            ctx.addPath(path)
            ctx.setFillColor(tgColor(0.08, 0.35, 0.1, 1))
            ctx.fillPath()
            ctx.setShadow(offset: .zero, blur: 0, color: nil)
            /* dégradé : sombre au centre (nervure), clair vers les bords, lumière en haut */
            ctx.addPath(path)
            ctx.clip()
            if let g = CGGradient(colorsSpace: cs, colors: [tgColor(0.15, 0.55, 0.16, 1), tgColor(0.32, 0.72, 0.22, 1), tgColor(0.07, 0.32, 0.08, 1)] as CFArray, locations: [0, 0.55, 1]) {
                let a = CGPoint(x: base.x + nrm.x * W, y: base.y + nrm.y * W)
                let c = CGPoint(x: base.x - nrm.x * W, y: base.y - nrm.y * W)
                ctx.drawLinearGradient(g, start: a, end: c, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            if let g2 = CGGradient(colorsSpace: cs, colors: [tgColor(1, 1, 0.8, 0.0), tgColor(1, 1, 0.8, 0.18)] as CFArray, locations: [0, 1]) {
                ctx.drawLinearGradient(g2, start: base, end: CGPoint(x: base.x + dir.x * L, y: base.y + dir.y * L), options: [])
            }
            /* nervure centrale + nervures secondaires inclinées vers la pointe */
            ctx.setStrokeColor(tgColor(0.62, 0.85, 0.45, 0.85))
            ctx.setLineWidth(max(1, size * 0.006))
            ctx.move(to: base); ctx.addLine(to: pt(0.97, 0)); ctx.strokePath()
            ctx.setStrokeColor(tgColor(0.5, 0.78, 0.38, 0.55))
            ctx.setLineWidth(max(0.6, size * 0.0025))
            var s: CGFloat = 0.1
            while s < 0.92 {
                for side: CGFloat in [-1, 1] {
                    let a = pt(s, 0), e = pt(min(0.99, s + 0.06), side * 0.92)
                    ctx.move(to: a); ctx.addLine(to: e)
                }
                s += 0.065
            }
            ctx.strokePath()
            ctx.restoreGState()
            /* liseré sombre du contour */
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: 0, color: nil)
            ctx.addPath(path)
            ctx.setStrokeColor(tgColor(0.03, 0.18, 0.04, 0.9))
            ctx.setLineWidth(max(0.8, size * 0.003))
            ctx.strokePath()
            ctx.restoreGState()
        }
        /* pétiole */
        ctx.setShadow(offset: .zero, blur: 0, color: nil)
        let stem = CGMutablePath()
        stem.move(to: CGPoint(x: base.x - size * 0.012, y: base.y))
        stem.addQuadCurve(to: CGPoint(x: base.x + size * 0.03, y: base.y + size * 0.3), control: CGPoint(x: base.x - size * 0.02, y: base.y + size * 0.18))
        stem.addLine(to: CGPoint(x: base.x + size * 0.045, y: base.y + size * 0.3))
        stem.addQuadCurve(to: CGPoint(x: base.x + size * 0.012, y: base.y), control: CGPoint(x: base.x + size * 0.0, y: base.y + size * 0.17))
        stem.closeSubpath()
        ctx.addPath(stem)
        ctx.setFillColor(tgColor(0.18, 0.45, 0.14, 1))
        ctx.fillPath()
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    func drawJelloCube(_ ctx: CGContext, _ r: CGRect, alpha: CGFloat, time: Double = 0, thrust: CGFloat = 0) {
        let wobX = CGFloat(sin(time * 9.2 + Double(r.minX) * 0.02))
        let wobY = CGFloat(sin(time * 7.4 + 0.6))
        var box = r.insetBy(dx: r.width * wobX * 0.035, dy: -r.height * wobY * 0.04)
        if thrust > 0.01 {
            let extra = box.height * 0.58 * thrust
            box.origin.y -= extra
            box.size.height += extra
            box = box.insetBy(dx: box.width * 0.05 * thrust, dy: 0)
        }
        let cr = min(box.width, box.height) * 0.16
        let d = min(box.width, box.height) * 0.26 * (1 - 0.22 * thrust)
        let jc = Self.pieceColors[min(8, Self.pieceColors.count - 1)]
        let back = box.offsetBy(dx: d, dy: -d)
        ctx.setFillColor(tgColor(jc.0 * 0.35, jc.1 * 0.55, jc.2 * 0.35, 0.55 * alpha))
        ctx.addPath(CGPath(roundedRect: back, cornerWidth: cr, cornerHeight: cr, transform: nil))
        ctx.fillPath()
        let top = CGMutablePath()
        top.move(to: CGPoint(x: box.minX + cr, y: box.minY))
        top.addLine(to: CGPoint(x: back.minX + cr, y: back.minY))
        top.addLine(to: CGPoint(x: back.maxX - cr, y: back.minY))
        top.addLine(to: CGPoint(x: box.maxX - cr, y: box.minY))
        top.closeSubpath()
        ctx.setFillColor(tgColor(min(1, jc.0 * 0.55 + 0.35), min(1, jc.1 * 0.45 + 0.5), min(1, jc.2 * 0.55 + 0.35), 0.62 * alpha))
        ctx.addPath(top)
        ctx.fillPath()
        let side = CGMutablePath()
        side.move(to: CGPoint(x: box.maxX, y: box.minY + cr))
        side.addLine(to: CGPoint(x: back.maxX, y: back.minY + cr))
        side.addLine(to: CGPoint(x: back.maxX, y: back.maxY - cr))
        side.addLine(to: CGPoint(x: box.maxX, y: box.maxY - cr))
        side.closeSubpath()
        ctx.setFillColor(tgColor(jc.0 * 0.45, jc.1 * 0.72, jc.2 * 0.4, 0.6 * alpha))
        ctx.addPath(side)
        ctx.fillPath()
        func plug(_ p: CGPoint, _ rad: CGFloat, _ c: (CGFloat, CGFloat, CGFloat)) {
            ctx.setFillColor(tgColor(c.0, c.1, c.2, 0.7 * alpha))
            ctx.fillEllipse(in: CGRect(x: p.x - rad, y: p.y - rad, width: rad * 2, height: rad * 2))
        }
        plug(CGPoint(x: back.minX + cr, y: back.minY + cr), cr * 0.95, (min(1, jc.0 * 0.55 + 0.35), min(1, jc.1 * 0.45 + 0.5), min(1, jc.2 * 0.55 + 0.35)))
        plug(CGPoint(x: back.maxX - cr, y: back.minY + cr), cr * 0.95, (jc.0 * 0.5, jc.1 * 0.68, jc.2 * 0.42))
        plug(CGPoint(x: back.maxX - cr, y: back.maxY - cr), cr * 0.95, (jc.0 * 0.4, jc.1 * 0.6, jc.2 * 0.36))
        let front = CGPath(roundedRect: box, cornerWidth: cr, cornerHeight: cr, transform: nil)
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        ctx.saveGState()
        ctx.addPath(front)
        ctx.clip()
        if let g = CGGradient(colorsSpace: cs, colors: [tgColor(0.55, 1, 0.5, 0.75 * alpha), tgColor(0.1, 0.7, 0.2, 0.6 * alpha)] as CFArray, locations: [0, 1]) {
            ctx.drawLinearGradient(g, start: CGPoint(x: box.minX, y: box.minY), end: CGPoint(x: box.maxX, y: box.maxY), options: [])
        }
        ctx.setFillColor(tgColor(1, 1, 1, 0.45 * alpha))
        ctx.fillEllipse(in: CGRect(x: box.minX + box.width * 0.12, y: box.minY + box.height * 0.1, width: box.width * 0.35, height: box.height * 0.16))
        for i in 0..<5 {
            let bx = box.minX + tgHash(i * 11) * box.width * 0.8 + box.width * 0.1
            let by = box.minY + tgHash(i * 13) * box.height * 0.7 + box.height * 0.25
            let bs = box.width * (0.03 + tgHash(i * 17) * 0.05)
            ctx.setStrokeColor(tgColor(1, 1, 1, 0.5 * alpha))
            ctx.setLineWidth(1)
            ctx.strokeEllipse(in: CGRect(x: bx, y: by, width: bs, height: bs))
        }
        ctx.restoreGState()
        ctx.addPath(front)
        ctx.setStrokeColor(tgColor(min(1, jc.0 + 0.25), min(1, jc.1), min(1, jc.2 + 0.2), 0.9 * alpha))
        ctx.setLineWidth(max(1.25, cr * 0.16))
        ctx.strokePath()
        if thrust > 0.05 || time > 0 {
            for i in 0..<4 {
                let u = CGFloat((time * (0.7 + Double(i) * 0.15) + Double(tgHash(i * 3))).truncatingRemainder(dividingBy: 1.3))
                let s = box.width * (0.05 + 0.04 * CGFloat(i)) * (1 - u / 1.3)
                let x = box.midX + CGFloat(sin(time + Double(i))) * box.width * 0.2
                let y = box.minY - u * box.height * (0.35 + thrust)
                ctx.setFillColor(tgColor(0.55, 1, 0.55, (1 - u / 1.3) * 0.75 * alpha))
                ctx.fillEllipse(in: CGRect(x: x, y: y, width: s, height: s * 1.3))
            }
        }
    }

    /// Décor simple de l'île : ciel, soleil, mer, plage, palmiers.
    func drawIsland(_ ctx: CGContext, _ b: CGRect, t: Double) {
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let horizon = b.height * 0.52
        if let g = CGGradient(colorsSpace: cs, colors: [tgColor(0.15, 0.55, 0.95), tgColor(0.55, 0.85, 1), tgColor(1, 0.85, 0.6)] as CFArray, locations: [0, 0.75, 1]) {
            ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: horizon), options: [])
        }
        let sun = CGPoint(x: b.width * 0.82, y: b.height * 0.16)
        if let g = CGGradient(colorsSpace: cs, colors: [tgColor(1, 1, 0.8, 1), tgColor(1, 0.85, 0.3, 0.9), tgColor(1, 0.7, 0.2, 0)] as CFArray, locations: [0, 0.35, 1]) {
            ctx.drawRadialGradient(g, startCenter: sun, startRadius: 0, endCenter: sun, endRadius: b.height * 0.13, options: [])
        }
        if let g = CGGradient(colorsSpace: cs, colors: [tgColor(0.0, 0.55, 0.75), tgColor(0.0, 0.75, 0.8), tgColor(0.25, 0.9, 0.85)] as CFArray, locations: [0, 0.6, 1]) {
            ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: horizon), end: CGPoint(x: 0, y: b.height * 0.78), options: [.drawsAfterEndLocation])
        }
        /* vagues */
        ctx.setStrokeColor(tgColor(1, 1, 1, 0.35))
        ctx.setLineWidth(2)
        for row in 0..<6 {
            let y = horizon + CGFloat(row + 1) * b.height * 0.035
            let path = CGMutablePath()
            for i in 0...80 {
                let x = CGFloat(i) / 80 * b.width
                let yy = y + sin(x / 40 + CGFloat(t) * 1.5 + CGFloat(row)) * 3
                if i == 0 { path.move(to: CGPoint(x: x, y: yy)) } else { path.addLine(to: CGPoint(x: x, y: yy)) }
            }
            ctx.addPath(path); ctx.strokePath()
        }
        /* sable */
        let sand = CGMutablePath()
        sand.move(to: CGPoint(x: 0, y: b.height * 0.74))
        sand.addCurve(to: CGPoint(x: b.width, y: b.height * 0.72), control1: CGPoint(x: b.width * 0.3, y: b.height * 0.68), control2: CGPoint(x: b.width * 0.7, y: b.height * 0.78))
        sand.addLine(to: CGPoint(x: b.width, y: b.height))
        sand.addLine(to: CGPoint(x: 0, y: b.height))
        sand.closeSubpath()
        ctx.saveGState()
        ctx.addPath(sand); ctx.clip()
        if let img = GilliganView.sandImage {
            /* sable réaliste (texture CC0 Poly Haven « dense_sand »), éclairci façon plage tropicale */
            let tile = max(160, b.height * 0.28)
            ctx.saveGState()
            ctx.translateBy(x: 0, y: b.height)
            ctx.scaleBy(x: 1, y: -1)
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: tile, height: tile), byTiling: true)
            ctx.restoreGState()
            if let g = CGGradient(colorsSpace: cs, colors: [tgColor(0.45, 0.38, 0.28, 0.55), tgColor(1, 0.95, 0.8, 0.22), tgColor(1, 0.9, 0.7, 0.10)] as CFArray, locations: [0, 0.18, 1]) {
                ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: b.height * 0.69), end: CGPoint(x: 0, y: b.height), options: [])
            }
        } else if let g = CGGradient(colorsSpace: cs, colors: [tgColor(0.98, 0.88, 0.6), tgColor(0.9, 0.75, 0.45)] as CFArray, locations: [0, 1]) {
            ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: b.height * 0.7), end: CGPoint(x: 0, y: b.height), options: [])
        }
        ctx.restoreGState()
        drawPalm(ctx, base: CGPoint(x: b.width * 0.07, y: b.height * 0.8), h: b.height * 0.55, lean: 0.25, t: t)
        drawPalm(ctx, base: CGPoint(x: b.width * 0.95, y: b.height * 0.78), h: b.height * 0.5, lean: -0.3, t: t + 1)
    }

    func drawPalm(_ ctx: CGContext, base: CGPoint, h: CGFloat, lean: CGFloat, t: Double) {
        let top = CGPoint(x: base.x + h * lean, y: base.y - h)
        let trunk = CGMutablePath()
        trunk.move(to: base)
        trunk.addQuadCurve(to: top, control: CGPoint(x: base.x + h * lean * 0.2, y: base.y - h * 0.6))
        ctx.addPath(trunk)
        ctx.setStrokeColor(tgColor(0.5, 0.33, 0.15))
        ctx.setLineWidth(h * 0.05)
        ctx.setLineCap(.round)
        ctx.strokePath()
        for i in 0..<7 {
            let a = CGFloat(i) / 7 * 2 * .pi + CGFloat(sin(t * 1.3 + Double(i))) * 0.06
            let len = h * 0.36
            let end = CGPoint(x: top.x + cos(a) * len, y: top.y + sin(a) * len * 0.55 + len * 0.25)
            let leaf = CGMutablePath()
            leaf.move(to: top)
            leaf.addQuadCurve(to: end, control: CGPoint(x: top.x + cos(a) * len * 0.6, y: top.y - len * 0.25))
            ctx.addPath(leaf)
            ctx.setStrokeColor(tgColor(0.1, 0.55 + 0.1 * CGFloat(i % 2), 0.2))
            ctx.setLineWidth(h * 0.035)
            ctx.strokePath()
        }
        tgSphere(ctx, CGRect(x: top.x - h * 0.035, y: top.y - h * 0.01, width: h * 0.05, height: h * 0.05), (0.45, 0.3, 0.12))
        tgSphere(ctx, CGRect(x: top.x + h * 0.005, y: top.y + h * 0.01, width: h * 0.05, height: h * 0.05), (0.45, 0.3, 0.12))
    }

    /// Bascule palette île / Okabe-Ito (réglage Options, appliqué par appliquerOptions).
    static var utilisePaletteDaltonienne = false
    static let pieceColorsIle: [(CGFloat, CGFloat, CGFloat)] = [
        (0, 0, 0),
        (0.1, 0.8, 0.95),   // Barre : lagon
        (1, 0.85, 0.15),    // Carré : banane
        (0.85, 0.3, 0.85),  // Té : hibiscus
        (0.2, 0.45, 0.95),  // Crochet gauche : mer profonde
        (1, 0.55, 0.15),    // Crochet droit : mangue
        (0.45, 0.85, 0.2),  // Esse : lime
        (1, 0.35, 0.35),    // Zède : corail
        (0.3, 0.95, 0.35),  // Jell-O
    ]
    /// Même série qu'`TgIslandColor.pieceColorsDalton` (Okabe-Ito + menthe pour le Jell-O).
    static let pieceColorsDalton: [(CGFloat, CGFloat, CGFloat)] = TgIslandColor.pieceColorsDalton
    static var pieceColors: [(CGFloat, CGFloat, CGFloat)] {
        utilisePaletteDaltonienne ? pieceColorsDalton : pieceColorsIle
    }

    func drawCell(_ ctx: CGContext, _ r: CGRect, _ id: Int, alpha: CGFloat = 1, t: Double) {
        if id == Int(TG_JELLO) {
            let w = CGFloat(sin(t * 10 + Double(r.minX + r.minY) * 0.05)) * 0.05
            let jr = r.insetBy(dx: r.width * w, dy: -r.height * w)
            drawJelloCube(ctx, jr.insetBy(dx: 1, dy: 1), alpha: alpha, time: t)
            return
        }
        let c = Self.pieceColors[max(0, min(7, id))]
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
        ctx.setFillColor(tgColor(c.0 * 0.55, c.1 * 0.55, c.2 * 0.55, alpha))
        ctx.addPath(side); ctx.fillPath()
        ctx.setFillColor(tgColor(min(1, c.0 * 0.6 + 0.4), min(1, c.1 * 0.6 + 0.4), min(1, c.2 * 0.6 + 0.4), alpha))
        ctx.addPath(top); ctx.fillPath()
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        ctx.saveGState()
        ctx.clip(to: r)
        if let g = CGGradient(colorsSpace: cs, colors: [tgColor(min(1, c.0 + 0.15), min(1, c.1 + 0.15), min(1, c.2 + 0.15), alpha), tgColor(c.0 * 0.75, c.1 * 0.75, c.2 * 0.75, alpha)] as CFArray, locations: [0, 1]) {
            ctx.drawLinearGradient(g, start: CGPoint(x: r.minX, y: r.minY), end: CGPoint(x: r.maxX, y: r.maxY), options: [])
        }
        ctx.restoreGState()
        ctx.setStrokeColor(tgColor(0, 0, 0, 0.25 * alpha))
        ctx.setLineWidth(1)
        ctx.stroke(r)
    }

    func drawPlay(_ ctx: CGContext, _ b: CGRect) {
        let t = elapsed
        let cs = min(b.height * 0.84 / 20, b.width * 0.5 / 10)
        let wellW = cs * 10, wellH = cs * 20
        let wx = b.midX - wellW / 2
        let wy = b.height * 0.07
        /* cadre en bambou */
        let frame = CGRect(x: wx - cs * 0.35, y: wy - cs * 0.35, width: wellW + cs * 0.7, height: wellH + cs * 0.7)
        ctx.setFillColor(tgColor(0.55, 0.42, 0.18))
        ctx.fill(frame)
        ctx.setFillColor(tgColor(0.02, 0.12, 0.2, 0.82))
        ctx.fill(CGRect(x: wx, y: wy, width: wellW, height: wellH))
        ctx.setStrokeColor(tgColor(0.35, 0.25, 0.08))
        ctx.setLineWidth(2)
        var yy = frame.minY
        while yy < frame.maxY { ctx.stroke(CGRect(x: frame.minX, y: yy, width: cs * 0.35, height: cs)); ctx.stroke(CGRect(x: frame.maxX - cs * 0.35, y: yy, width: cs * 0.35, height: cs)); yy += cs }
        func cellRect(_ x: Int, _ y: Int) -> CGRect {
            CGRect(x: wx + CGFloat(x) * cs, y: wy + CGFloat(19 - y) * cs, width: cs, height: cs)
        }
        ctx.saveGState()
        ctx.clip(to: CGRect(x: wx, y: wy, width: wellW + cs * 0.2, height: wellH))
        for y in 0..<20 {
            for x in 0..<10 {
                let v = Int(tg_cell(&game, Int32(x), Int32(y)))
                if v > 0 { drawCell(ctx, cellRect(x, y), v, t: t) }
            }
        }
        var cells = [Int32](repeating: 0, count: 8)
        let n = cells.withUnsafeMutableBufferPointer { tg_active_cells(&game, $0.baseAddress) }
        if n == 4 {
            let gy = tg_ghost_y(&game)
            let dy = Int(game.py) - Int(gy)
            for i in 0..<4 where Int(cells[i * 2 + 1]) - dy < 20 {
                let r = cellRect(Int(cells[i * 2]), Int(cells[i * 2 + 1]) - dy)
                ctx.setStrokeColor(tgColor(1, 1, 1, 0.35))
                ctx.setLineWidth(2)
                ctx.stroke(r.insetBy(dx: 3, dy: 3))
            }
            for i in 0..<4 where cells[i * 2 + 1] < 20 {
                drawCell(ctx, cellRect(Int(cells[i * 2]), Int(cells[i * 2 + 1])), game.jello != 0 ? Int(TG_JELLO) : Int(game.piece), t: t)
            }
        }
        if game.clear_flash > 0 {
            ctx.setFillColor(tgColor(1, 1, 1, CGFloat(game.clear_flash) / 40))
            ctx.fill(CGRect(x: wx, y: wy, width: wellW, height: wellH))
        }
        if jelloFlash > 0 {
            ctx.setFillColor(tgColor(0.3, 1, 0.4, CGFloat(jelloFlash) * 0.35))
            ctx.fill(CGRect(x: wx, y: wy, width: wellW, height: wellH))
        }
        ctx.restoreGState()

        let px = wx - cs * 7.6
        let rx = wx + wellW + cs
        if let textes {
            let layout = TgUiLayout.make(bounds: b, screen: ui.screen, musicOn: ui.musicOn, textes: textes)
            let snap = TgHudSnapshot(
                score: Int(game.score), best: bestScore, level: Int(game.level), lines: Int(game.lines),
                jelloLocked: Int(game.jello_locked), jelloFilled: Int(game.jello_filled_total),
                nextPiece: max(1, Int(game.next)), nextIsJello: game.next_jello != 0, musicOn: ui.musicOn
            )
            if ui.screen == .title {
                TgInterfaceDraw.drawTitle(ctx, layout: layout, state: ui, textes: textes, t: t)
                return
            }
            if ui.screen == .credits {
                TgInterfaceDraw.drawCredits(ctx, layout: layout, state: ui, textes: textes, credits: textes.credits)
                return
            }
            if ui.screen == .succes {
                TgInterfaceDraw.drawSucces(ctx, layout: layout, state: ui, textes: textes, catalogue: succes ?? textes.succes)
                return
            }
            if ui.screen == .options {
                TgInterfaceDraw.drawOptions(ctx, layout: layout, state: ui, textes: textes, options: ui.options, choix: ui.choixSons)
                return
            }
            if ui.screen == .commentJouer {
                TgInterfaceDraw.drawCommentJouer(ctx, layout: layout, state: ui, textes: textes, guide: textes.guide)
                return
            }
            if ui.screen != .over { TgInterfaceDraw.drawHUD(ctx, layout: layout, snap: snap, textes: textes, t: t, state: ui) }
        } else {
        /* Panneau gauche : titre et score */
        let panel = CGRect(x: px, y: wy, width: cs * 6.6, height: cs * 10.45)
        ctx.setFillColor(tgColor(0.05, 0.2, 0.3, 0.78))
        ctx.addPath(CGPath(roundedRect: panel, cornerWidth: 14, cornerHeight: 14, transform: nil)); ctx.fillPath()
        tgText("TETRIS", CGPoint(x: panel.midX, y: panel.minY + cs * 0.9), size: cs * 1.05, color: NSColor(calibratedRed: 1, green: 0.8, blue: 0.2, alpha: 1))
        tgText("GUILIAM", CGPoint(x: panel.midX, y: panel.minY + cs * 2.0), size: cs * 0.95, color: NSColor(calibratedRed: 0.3, green: 1, blue: 0.85, alpha: 1))
        tgText("Crackheads Productions", CGPoint(x: panel.midX, y: panel.minY + cs * 2.9), size: cs * 0.36, color: .white, bold: false)
        let rows: [(String, String)] = [(GilliganTextes.hudScore, String(format: "%06d", Int(game.score))), (GilliganTextes.hudRecord, String(format: "%06d", max(bestScore, Int(game.score)))), (GilliganTextes.hudNiveau, "\(game.level)"), (GilliganTextes.hudLignes, "\(game.lines)"), (GilliganTextes.hudJello, "\(game.jello_locked) (trous \(game.jello_filled_total))")]
        for (i, r) in rows.enumerated() {
            let y = panel.minY + cs * (4.0 + CGFloat(i) * 1.25)
            tgText(r.0, CGPoint(x: panel.minX + cs * 0.4, y: y), size: cs * 0.42, color: NSColor(calibratedWhite: 0.8, alpha: 1), center: false)
            tgText(r.1, CGPoint(x: panel.minX + cs * 0.4, y: y + cs * 0.5), size: cs * 0.55, color: .white, center: false)
        }
        /* Panneau droit : prochaine pièce + aide */
        let np = CGRect(x: rx, y: wy, width: cs * 6, height: cs * 5)
        ctx.setFillColor(tgColor(0.05, 0.2, 0.3, 0.78))
        ctx.addPath(CGPath(roundedRect: np, cornerWidth: 14, cornerHeight: 14, transform: nil)); ctx.fillPath()
        tgText(game.next_jello != 0 ? GilliganTextes.hudSuivantJello : GilliganTextes.hudSuivant, CGPoint(x: np.midX, y: np.minY + cs * 0.6), size: cs * 0.45, color: game.next_jello != 0 ? NSColor(calibratedRed: 0.4, green: 1, blue: 0.4, alpha: 1) : .white)
        var nc = [Int32](repeating: 0, count: 8)
        _ = nc.withUnsafeMutableBufferPointer { tg_piece_cells(game.next, 0, 0, 0, $0.baseAddress) }
        for i in 0..<4 {
            let r = CGRect(x: np.midX + CGFloat(nc[i * 2]) * cs * 0.8 - cs * 0.4, y: np.minY + cs * 2.2 - CGFloat(nc[i * 2 + 1]) * cs * 0.8, width: cs * 0.8, height: cs * 0.8)
            drawCell(ctx, r, game.next_jello != 0 ? Int(TG_JELLO) : Int(game.next), t: t)
        }
        let help = ["← → déplacer   ↓ descendre", "X / ↑ tourner   Z anti-horaire", "Espace chute rapide   P pause", "M musique   Échap retour Bloc-Fugeur"]
        for (i, h) in help.enumerated() {
            tgText(h, CGPoint(x: rx, y: np.maxY + cs * (0.6 + CGFloat(i) * 0.6)), size: cs * 0.36, color: .white, bold: false, center: false)
        }
        }
        /* La gang des naufragés sur la plage */
        labelRects.removeAll()
        let footY = b.height * 0.97
        let h = b.height * 0.26
        let leftXs: [CGFloat] = [px + cs * 0.6, px + cs * 3.2, px + cs * 5.7]
        let rightXs: [CGFloat] = [rx + cs * 0.6, rx + cs * 3.2, rx + cs * 5.8]
        for i in 0..<3 { drawCharacter(ctx, i, CGPoint(x: leftXs[i], y: footY), h: h * (i == 0 ? 1.08 : 1), t: t) }
        for i in 0..<3 { drawCharacter(ctx, i + 3, CGPoint(x: rightXs[i], y: footY), h: h * (i == 2 ? 0.8 : 1), t: t) }
        /* bulle */
        if bubbleWho >= 0, elapsed < bubbleUntil {
            let xs = leftXs + rightXs
            let bx = xs[bubbleWho]
            let by = footY - h * 1.25
            let font = NSFont.boldSystemFont(ofSize: cs * 0.42)
            let sz = NSAttributedString(string: bubbleText, attributes: [.font: font]).size()
            var br = CGRect(x: bx - sz.width / 2 - 14, y: by - sz.height - 14, width: sz.width + 28, height: sz.height + 20)
            br.origin.x = max(8, min(b.width - br.width - 8, br.origin.x))
            ctx.setFillColor(tgColor(1, 1, 1, 0.95))
            ctx.addPath(CGPath(roundedRect: br, cornerWidth: 12, cornerHeight: 12, transform: nil)); ctx.fillPath()
            let tail = CGMutablePath()
            tail.move(to: CGPoint(x: bx - 10, y: br.maxY - 1)); tail.addLine(to: CGPoint(x: bx, y: br.maxY + 16)); tail.addLine(to: CGPoint(x: bx + 10, y: br.maxY - 1))
            ctx.addPath(tail); ctx.fillPath()
            tgText(bubbleText, CGPoint(x: br.midX, y: br.midY), size: cs * 0.42, color: NSColor(calibratedRed: 0.1, green: 0.1, blue: 0.2, alpha: 1), shadow: false)
        }
        if let textes {
            let layout = TgUiLayout.make(bounds: b, screen: ui.screen, musicOn: ui.musicOn, textes: textes)
            let snap = TgHudSnapshot(
                score: Int(game.score), best: bestScore, level: Int(game.level), lines: Int(game.lines),
                jelloLocked: Int(game.jello_locked), jelloFilled: Int(game.jello_filled_total),
                nextPiece: max(1, Int(game.next)), nextIsJello: game.next_jello != 0, musicOn: ui.musicOn
            )
            if ui.screen == .pause { TgInterfaceDraw.drawPause(ctx, layout: layout, state: ui, textes: textes) }
            if ui.screen == .over || stage == .over {
                TgInterfaceDraw.drawOver(ctx, layout: layout, state: ui, snap: snap, scores: highScores, textes: textes)
            }
        } else {
            if paused {
                tgText("PAUSE", CGPoint(x: wx + wellW / 2, y: wy + wellH / 2), size: cs * 1.4, color: .white)
                if !phrasePause.isEmpty { tgText(phrasePause, CGPoint(x: wx + wellW / 2, y: wy + wellH * 0.58), size: cs * 0.42, color: .white) }
            }
            if stage == .over {
                ctx.setFillColor(tgColor(0, 0, 0, 0.55))
                ctx.fill(CGRect(x: wx, y: wy, width: wellW, height: wellH))
                tgText("NAUFRAGE !", CGPoint(x: wx + wellW / 2, y: wy + wellH * 0.42), size: cs * 1.1, color: NSColor(calibratedRed: 1, green: 0.5, blue: 0.3, alpha: 1))
                tgText("Entrée : rejouer   Échap : retour", CGPoint(x: wx + wellW / 2, y: wy + wellH * 0.52), size: cs * 0.4, color: .white)
                if !phraseRecord.isEmpty { tgText(phraseRecord, CGPoint(x: wx + wellW / 2, y: wy + wellH * 0.32), size: cs * 0.45, color: NSColor(calibratedRed: 1, green: 0.85, blue: 0.2, alpha: 1)) }
                if !phraseNaufrage.isEmpty { tgText(phraseNaufrage, CGPoint(x: wx + wellW / 2, y: wy + wellH * 0.62), size: cs * 0.42, color: .white) }
            }
        }
    }

    /// Personnages originaux stylisés (formes lisses, aucun visuel de la série).
    func drawCharacter(_ ctx: CGContext, _ who: Int, _ foot: CGPoint, h: CGFloat, t: Double) {
        let bob = CGFloat(sin(t * 2.2 + Double(who))) * h * 0.012
        let talking = bubbleWho == who && elapsed < bubbleUntil
        let cx = foot.x
        let skin: (CGFloat, CGFloat, CGFloat) = [ (0.96, 0.75, 0.6), (0.95, 0.78, 0.65), (0.98, 0.8, 0.68), (0.95, 0.76, 0.6), (0.85, 0.66, 0.5), (0, 0, 0) ][who]
        if who == 5 {
            /* Sam le toucan (Gilligan) : corps noir, bavette blanche, gros bec, chapeau cloche blanc, chandail rouge */
            let body = CGRect(x: cx - h * 0.17, y: foot.y - h * 0.62 + bob, width: h * 0.34, height: h * 0.5)
            tgSphere(ctx, body, (0.12, 0.12, 0.14))
            tgSphere(ctx, CGRect(x: cx - h * 0.15, y: foot.y - h * 0.42 + bob, width: h * 0.3, height: h * 0.24), (0.85, 0.15, 0.12))
            tgSphere(ctx, CGRect(x: cx - h * 0.1, y: foot.y - h * 0.6 + bob, width: h * 0.2, height: h * 0.16), (0.98, 0.98, 0.95))
            let head = CGRect(x: cx - h * 0.13, y: foot.y - h * 0.86 + bob, width: h * 0.26, height: h * 0.26)
            tgSphere(ctx, head, (0.12, 0.12, 0.14))
            let beak = CGRect(x: cx + h * 0.06, y: foot.y - h * (talking ? 0.8 : 0.78) + bob, width: h * 0.34, height: h * 0.13)
            tgSphere(ctx, beak, (1, 0.6, 0.1))
            tgSphere(ctx, CGRect(x: beak.maxX - h * 0.08, y: beak.minY + h * 0.02, width: h * 0.08, height: h * 0.08), (0.9, 0.2, 0.1))
            ctx.setFillColor(tgColor(1, 1, 1)); ctx.fillEllipse(in: CGRect(x: cx - h * 0.02, y: foot.y - h * 0.79 + bob, width: h * 0.07, height: h * 0.07))
            ctx.setFillColor(tgColor(0, 0, 0)); ctx.fillEllipse(in: CGRect(x: cx + h * 0.005, y: foot.y - h * 0.775 + bob, width: h * 0.035, height: h * 0.035))
            tgSphere(ctx, CGRect(x: cx - h * 0.17, y: foot.y - h * 0.9 + bob, width: h * 0.34, height: h * 0.08), (0.97, 0.97, 0.93))
            tgSphere(ctx, CGRect(x: cx - h * 0.1, y: foot.y - h * 0.98 + bob, width: h * 0.2, height: h * 0.13), (0.97, 0.97, 0.93))
            ctx.setFillColor(tgColor(1, 0.6, 0.1))
            ctx.fill(CGRect(x: cx - h * 0.08, y: foot.y - h * 0.13, width: h * 0.03, height: h * 0.13))
            ctx.fill(CGRect(x: cx + h * 0.05, y: foot.y - h * 0.13, width: h * 0.03, height: h * 0.13))
        } else {
            let outfit: (CGFloat, CGFloat, CGFloat) = [(0.15, 0.25, 0.6), (0.95, 0.95, 0.95), (0.1, 0.6, 0.35), (0.95, 0.5, 0.6), (0.97, 0.97, 0.97)][who]
            let legs: (CGFloat, CGFloat, CGFloat) = [(0.9, 0.85, 0.7), (0.3, 0.3, 0.35), (0.1, 0.6, 0.35), (0.25, 0.4, 0.75), (0.97, 0.97, 0.97)][who]
            let wide: CGFloat = who == 0 ? 1.25 : 1
            /* jambes */
            ctx.setFillColor(tgColor(legs.0 * 0.85, legs.1 * 0.85, legs.2 * 0.85))
            if who == 2 {
                let gown = CGMutablePath()
                gown.move(to: CGPoint(x: cx - h * 0.09, y: foot.y - h * 0.5 + bob))
                gown.addLine(to: CGPoint(x: cx + h * 0.09, y: foot.y - h * 0.5 + bob))
                gown.addLine(to: CGPoint(x: cx + h * 0.17, y: foot.y))
                gown.addLine(to: CGPoint(x: cx - h * 0.17, y: foot.y))
                gown.closeSubpath()
                ctx.setFillColor(tgColor(0.1, 0.55, 0.32)); ctx.addPath(gown); ctx.fillPath()
            } else {
                ctx.addPath(CGPath(roundedRect: CGRect(x: cx - h * 0.09, y: foot.y - h * 0.4, width: h * 0.075, height: h * 0.4), cornerWidth: h * 0.03, cornerHeight: h * 0.03, transform: nil))
                ctx.addPath(CGPath(roundedRect: CGRect(x: cx + h * 0.015, y: foot.y - h * 0.4, width: h * 0.075, height: h * 0.4), cornerWidth: h * 0.03, cornerHeight: h * 0.03, transform: nil))
                ctx.fillPath()
            }
            /* corps */
            let body = CGRect(x: cx - h * 0.14 * wide, y: foot.y - h * 0.72 + bob, width: h * 0.28 * wide, height: h * 0.38)
            tgSphere(ctx, body, outfit)
            if who == 3 { /* carreaux vichy */
                ctx.saveGState(); ctx.addEllipse(in: body); ctx.clip()
                ctx.setFillColor(tgColor(1, 1, 1, 0.35))
                var gx = body.minX
                while gx < body.maxX { ctx.fill(CGRect(x: gx, y: body.minY, width: h * 0.025, height: body.height)); gx += h * 0.05 }
                var gy = body.minY
                while gy < body.maxY { ctx.fill(CGRect(x: body.minX, y: gy, width: body.width, height: h * 0.025)); gy += h * 0.05 }
                ctx.restoreGState()
            }
            if who == 4 { /* ceinture noire */
                ctx.setFillColor(tgColor(0.05, 0.05, 0.05))
                ctx.fill(CGRect(x: body.minX + h * 0.02, y: body.midY + h * 0.05, width: body.width - h * 0.04, height: h * 0.035))
            }
            /* bras */
            let armY = foot.y - h * 0.62 + bob
            let armSwing: CGFloat = (who == 4 && talking) ? -h * 0.25 : 0
            tgSphere(ctx, CGRect(x: body.minX - h * 0.06, y: armY, width: h * 0.08, height: h * 0.28), outfit)
            tgSphere(ctx, CGRect(x: body.maxX - h * 0.02, y: armY + armSwing, width: h * 0.08, height: h * 0.28), outfit)
            /* tête */
            let head = CGRect(x: cx - h * 0.12, y: foot.y - h * 0.97 + bob, width: h * 0.24, height: h * 0.26)
            if who == 2 { tgSphere(ctx, head.insetBy(dx: -h * 0.05, dy: -h * 0.03).offsetBy(dx: 0, dy: h * 0.05), (0.85, 0.3, 0.12)) }
            if who == 3 {
                tgSphere(ctx, CGRect(x: head.minX - h * 0.06, y: head.midY, width: h * 0.08, height: h * 0.16), (0.4, 0.25, 0.12))
                tgSphere(ctx, CGRect(x: head.maxX - h * 0.02, y: head.midY, width: h * 0.08, height: h * 0.16), (0.4, 0.25, 0.12))
            }
            tgSphere(ctx, head, skin)
            /* yeux + bouche */
            ctx.setFillColor(tgColor(0.1, 0.1, 0.15))
            ctx.fillEllipse(in: CGRect(x: cx - h * 0.06, y: head.minY + h * 0.1, width: h * 0.035, height: h * 0.04))
            ctx.fillEllipse(in: CGRect(x: cx + h * 0.025, y: head.minY + h * 0.1, width: h * 0.035, height: h * 0.04))
            ctx.setFillColor(tgColor(0.6, 0.15, 0.15))
            ctx.fillEllipse(in: CGRect(x: cx - h * 0.035, y: head.minY + h * 0.18, width: h * 0.07, height: talking ? h * 0.045 : h * 0.018))
            switch who {
            case 0: /* casquette de capitaine */
                tgSphere(ctx, CGRect(x: head.minX - h * 0.02, y: head.minY - h * 0.04, width: head.width + h * 0.04, height: h * 0.1), (0.97, 0.97, 0.97))
                ctx.setFillColor(tgColor(0.05, 0.05, 0.1))
                ctx.fill(CGRect(x: head.minX - h * 0.01, y: head.minY + h * 0.045, width: head.width + h * 0.06, height: h * 0.022))
                ctx.setFillColor(tgColor(0.95, 0.75, 0.2))
                ctx.fillEllipse(in: CGRect(x: cx - h * 0.018, y: head.minY - h * 0.015, width: h * 0.036, height: h * 0.036))
            case 1: /* lunettes, cheveux gris, Jell-O dans la main */
                ctx.setStrokeColor(tgColor(0.1, 0.1, 0.1)); ctx.setLineWidth(max(1.5, h * 0.008))
                ctx.strokeEllipse(in: CGRect(x: cx - h * 0.075, y: head.minY + h * 0.085, width: h * 0.065, height: h * 0.065))
                ctx.strokeEllipse(in: CGRect(x: cx + h * 0.01, y: head.minY + h * 0.085, width: h * 0.065, height: h * 0.065))
                tgSphere(ctx, CGRect(x: head.minX - h * 0.02, y: head.minY - h * 0.02, width: h * 0.09, height: h * 0.08), (0.75, 0.75, 0.78))
                tgSphere(ctx, CGRect(x: head.maxX - h * 0.07, y: head.minY - h * 0.02, width: h * 0.09, height: h * 0.08), (0.75, 0.75, 0.78))
                let w = CGFloat(sin(t * 12)) * 0.06
                drawJelloCube(ctx, CGRect(x: body.maxX + h * 0.0, y: armY + h * 0.17, width: h * 0.14 * (1 + w), height: h * 0.14 * (1 - w)), alpha: 1, time: t)
            case 2: /* grain de beauté */
                ctx.setFillColor(tgColor(0.2, 0.1, 0.05)); ctx.fillEllipse(in: CGRect(x: cx + h * 0.045, y: head.minY + h * 0.165, width: h * 0.012, height: h * 0.012))
            case 4: /* bandeau rouge */
                ctx.setFillColor(tgColor(0.85, 0.1, 0.12))
                ctx.fill(CGRect(x: head.minX, y: head.minY + h * 0.045, width: head.width, height: h * 0.03))
                ctx.fill(CGRect(x: head.maxX - h * 0.01, y: head.minY + h * 0.05, width: h * 0.08, height: h * 0.018))
            default: break
            }
        }
        /* étiquette du nom */
        let name = Self.names[who]
        let size = max(10, h * 0.065)
        let font = NSFont.boldSystemFont(ofSize: size)
        let sz = NSAttributedString(string: name, attributes: [.font: font]).size()
        var lab = CGRect(x: cx - sz.width / 2 - 6, y: foot.y - h * 1.12, width: sz.width + 12, height: sz.height + 4)
        /* Si l'étiquette touche une étiquette déjà posée, on la monte d'un cran (petit trait jusqu'à la tête). */
        var guardN = 0
        while labelRects.contains(where: { $0.insetBy(dx: -4, dy: -2).intersects(lab) }), guardN < 6 {
            lab.origin.y -= lab.height + 6
            guardN += 1
        }
        if guardN > 0 {
            ctx.setStrokeColor(tgColor(0, 0, 0, 0.45)); ctx.setLineWidth(1.5)
            ctx.move(to: CGPoint(x: cx, y: lab.maxY)); ctx.addLine(to: CGPoint(x: cx, y: foot.y - h * 1.0)); ctx.strokePath()
        }
        labelRects.append(lab)
        ctx.setFillColor(tgColor(0, 0, 0, 0.55))
        ctx.addPath(CGPath(roundedRect: lab, cornerWidth: 6, cornerHeight: 6, transform: nil)); ctx.fillPath()
        tgText(name, CGPoint(x: lab.midX, y: lab.midY), size: size, color: .white, shadow: false)
    }
}


/// Tampons ElevenLabs pour GagAudioPlayer (les tests camera-gags n'y ont pas accès).
final class TgGagElevenCache: @unchecked Sendable {
    private var cache: [String: AVAudioPCMBuffer] = [:]
    func tampon(_ event: GagAudioEvent) -> AVAudioPCMBuffer? {
        guard let item = event.elevenItem else { return nil }
        let v = TgElevenAudio.versionEffective(pour: item)
        let key = item + "|" + v.rawValue
        if let b = cache[key] { return b }
        guard let url = TgElevenAudio.url(item, version: v),
              let fmt = AVAudioFormat(standardFormatWithSampleRate: GagSynth.sampleRate, channels: 1),
              let b = TgElevenDecode.pcmBuffer(url: url, format: fmt) else { return nil }
        cache[key] = b
        return b
    }
}

extension GilliganView {
    func brancherGagEleven() {
        let cache = gagEleven
        GagAudioPlayer.tamponExterne = { event in cache.tampon(event) }
    }
}

extension GilliganView: TgManetteCrochetsCible {
    func manetteMusique() {
        /* Comme la touche M du mode Gilligan : bascule seulement, sans avancer le secret 6×MUSIQUE. */
        if let h = host {
            if TgManetteMusiquePolitique.compteLeSecret(enModeGilligan: true) {
                h.musicPressed(source: Int32(TG_SRC_KEY))
            } else {
                h.toggleMusicOnly()
            }
            ui.musicOn = h.settings.musicOn
        } else {
            ui.musicOn.toggle()
        }
        needsDisplay = true
    }

    func manetteSauterIntro() {
        skipTransition()
    }

    func manetteSortie() {
        tgLog("sortie du mode caché (○/B tenu 1 s sur le titre)")
        appliquerAction(.exitMode)
    }
}
