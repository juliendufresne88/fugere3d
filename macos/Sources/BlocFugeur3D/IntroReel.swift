import AVFoundation
import Cocoa

/// Intro vidéo 1080p (~20 s). Au lancement elle suit le générique de glace et
/// revient au menu. Sautable (clic hors boutons, Entrée, Espace, Échap).
@MainActor
final class IntroReelController: NSObject {
    private var player: AVPlayer?
    private var layer: AVPlayerLayer?
    private var host: NSView?
    private var chrome: IntroChromeBar?
    private var endTok: NSObjectProtocol?
    private var monitor: Any?
    private var onDone: (() -> Void)?
    /// Entrée ou Espace : le menu ne doit pas traiter la même touche comme « Jouer ».
    var onSkipKey: (() -> Void)?
    private var finished = false
    private var paused = false

    static func movieURL() -> URL? {
        if let u = Bundle.main.url(forResource: "intro", withExtension: "mp4") { return u }
        if let u = Bundle.main.url(forResource: "intro-blocfugere-20s", withExtension: "mp4") { return u }
        /* Repli de transition : ancien nom encore présent dans d'anciens bundles. */
        if let u = Bundle.main.url(forResource: "intro-blocfugeur-20s", withExtension: "mp4") { return u }
        if let u = Bundle.main.url(forResource: "intro-blocfugeur-15s", withExtension: "mp4") { return u }
        let dir = Bundle.main.bundleURL.deletingLastPathComponent()
        for name in ["intro-blocfugere-20s.mp4", "intro-blocfugeur-20s.mp4", "intro-blocfugeur-15s.mp4"] {
            let sibling = dir.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: sibling.path) { return sibling }
        }
        return nil
    }

    func present(over window: NSWindow, done: @escaping () -> Void) {
        guard let url = Self.movieURL(), let content = window.contentView else {
            done()
            return
        }
        onDone = done
        let host = NSView(frame: content.bounds)
        host.autoresizingMask = [.width, .height]
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.black.cgColor
        let item = AVPlayerItem(url: url)
        let player = AVPlayer(playerItem: item)
        /* Intro fougères 20 s AVEC le son de la vidéo (demande Julien) ;
           la musique du menu est coupée le temps de l'intro (voir introHold). */
        player.isMuted = false
        player.volume = 1
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspect
        layer.frame = host.bounds
        host.layer?.addSublayer(layer)
        content.addSubview(host)
        let chrome = IntroChromeBar(frame: host.bounds)
        chrome.autoresizingMask = [.width, .height]
        chrome.onPause = { [weak self] in self?.togglePause() }
        chrome.onStyle = { }
        host.addSubview(chrome)
        self.host = host
        self.chrome = chrome
        self.player = player
        self.layer = layer

        endTok = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.finish() }
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { [weak self] ev in
            guard let self else { return ev }
            if ev.type == .keyDown {
                let k = ev.keyCode
                // 36 entrée, 76 pad entrée, 49 espace, 53 échappement
                if k != 36 && k != 76 && k != 49 && k != 53 { return ev }
                if k == 36 || k == 76 || k == 49 {
                    Task { @MainActor in self.onSkipKey?() }
                }
                Task { @MainActor in self.finish() }
                return nil
            }
            let p = ev.locationInWindow
            if let host = self.host, let hit = host.hitTest(p) as? IntroChromeBar {
                let local = hit.convert(p, from: nil)
                if hit.handleClick(local) { return nil }
            }
            Task { @MainActor in self.finish() }
            return nil
        }
        player.play()
    }

    func togglePause() {
        guard let player, !finished else { return }
        paused.toggle()
        if paused { player.pause() } else { player.play() }
        chrome?.setPaused(paused)
    }

    func layout() {
        guard let host else { return }
        layer?.frame = host.bounds
        chrome?.frame = host.bounds
        chrome?.needsDisplay = true
    }

    func finish() {
        if finished { return }
        finished = true
        if let t = endTok { NotificationCenter.default.removeObserver(t) }
        if let m = monitor { NSEvent.removeMonitor(m) }
        player?.pause()
        host?.removeFromSuperview()
        player = nil
        layer = nil
        host = nil
        endTok = nil
        monitor = nil
        let cb = onDone
        onDone = nil
        cb?()
    }
}

/// STYLE + PAUSE en haut à gauche de la vidéo d'intro, textes centrés.
@MainActor
final class IntroChromeBar: NSView {
    var onPause: (() -> Void)?
    var onStyle: (() -> Void)?
    private var paused = false
    private var styleR = NSRect.zero
    private var pauseR = NSRect.zero

    override var isFlipped: Bool { true }

    func setPaused(_ v: Bool) {
        paused = v
        needsDisplay = true
    }

    private func layoutBoxes() {
        let m: CGFloat = 16
        let w: CGFloat = 92
        let h: CGFloat = 40
        styleR = NSRect(x: m, y: m, width: w, height: h)
        pauseR = NSRect(x: m + w + 8, y: m, width: w, height: h)
    }

    func handleClick(_ p: NSPoint) -> Bool {
        layoutBoxes()
        if styleR.contains(p) {
            onStyle?()
            return true
        }
        if pauseR.contains(p) {
            onPause?()
            return true
        }
        return false
    }

    override func draw(_ dirtyRect: NSRect) {
        layoutBoxes()
        drawBox(styleR, title: "STYLE :")
        drawBox(pauseR, title: paused ? "REPRENDRE" : "PAUSE")
    }

    private func drawBox(_ r: NSRect, title: String) {
        NSColor(calibratedRed: 0.16, green: 0.10, blue: 0.08, alpha: 0.88).setFill()
        r.fill()
        NSColor(calibratedRed: 0.85, green: 0.55, blue: 0.18, alpha: 1).setStroke()
        let path = NSBezierPath(rect: r.insetBy(dx: 1, dy: 1))
        path.lineWidth = 3
        path.stroke()
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        let font = NSFont.boldSystemFont(ofSize: 13)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white,
            .paragraphStyle: para
        ]
        let inner = r.insetBy(dx: 4, dy: 8)
        title.draw(in: inner, withAttributes: attrs)
    }
}
