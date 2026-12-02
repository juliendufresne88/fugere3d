// Outils du banc v2/v3 (pas pour l'app) : percentiles, planche contact (CoreGraphics + CoreText), PNG.
import Foundation
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers
import CameraGags3DGilligan

public enum G3DStats {
    /// Percentile par interpolation linéaire (p dans [0, 100]) ; tableau vide → nan.
    public static func percentile(_ xs: [Double], _ p: Double) -> Double {
        guard !xs.isEmpty else { return .nan }
        let s = xs.sorted()
        if s.count == 1 { return s[0] }
        let r = min(max(p, 0), 100) / 100 * Double(s.count - 1)
        let lo = Int(r.rounded(.down)), hi = min(s.count - 1, lo + 1)
        return s[lo] + (s[hi] - s[lo]) * (r - Double(lo))
    }
    public static func mean(_ xs: [Double]) -> Double { xs.isEmpty ? .nan : xs.reduce(0, +) / Double(xs.count) }
}

public enum G3DContactSheet {
    /// Assemble des PNG en grille avec une légende sous chaque image.
    public static func make(_ items: [(url: URL, label: String)], columns: Int, cellWidth: Int, title: String, to out: URL) throws {
        let imgs: [(CGImage, String)] = items.compactMap { it in
            guard let src = CGImageSourceCreateWithURL(it.url as CFURL, nil), let im = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
            return (im, it.label)
        }
        guard let first = imgs.first?.0 else { throw NSError(domain: "planche", code: 1) }
        let cw = cellWidth, ch = Int(Double(cellWidth) * Double(first.height) / Double(first.width))
        let pad = 8, lab = 22, head = 40
        let cols = max(1, columns), rows = (imgs.count + cols - 1) / cols
        let W = cols * (cw + pad) + pad, H = head + rows * (ch + lab + pad) + pad
        guard let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw NSError(domain: "planche", code: 2) }
        ctx.setFillColor(CGColor(red: 0.08, green: 0.08, blue: 0.1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
        func text(_ s: String, _ x: Int, _ y: Int, _ size: CGFloat) {
            let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
            let attr = NSAttributedString(string: s, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font,
                                                                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0.92, alpha: 1)])
            let line = CTLineCreateWithAttributedString(attr)
            ctx.textPosition = CGPoint(x: x, y: y)
            CTLineDraw(line, ctx)
        }
        text(title, pad, H - 28, 18)
        for (i, (im, label)) in imgs.enumerated() {
            let c = i % cols, r = i / cols
            let x = pad + c * (cw + pad)
            let yTop = H - head - r * (ch + lab + pad)
            ctx.draw(im, in: CGRect(x: x, y: yTop - ch, width: cw, height: ch))
            text(label, x + 2, yTop - ch - 16, 12)
        }
        guard let img = ctx.makeImage(), let dst = CGImageDestinationCreateWithURL(out as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw NSError(domain: "planche", code: 3)
        }
        CGImageDestinationAddImage(dst, img, nil)
        guard CGImageDestinationFinalize(dst) else { throw NSError(domain: "planche", code: 4) }
    }
}

/// Journal ligne par ligne (stdout non tamponné + fichier).
public final class G3DLog: @unchecked Sendable {
    private let h: FileHandle?
    private let lock = NSLock()
    public init(_ url: URL) {
        if !FileManager.default.fileExists(atPath: url.path) { FileManager.default.createFile(atPath: url.path, contents: nil) }
        h = try? FileHandle(forWritingTo: url)
        _ = try? h?.seekToEnd()
        setvbuf(stdout, nil, _IOLBF, 0)
    }
    public func callAsFunction(_ s: String) {
        lock.lock(); defer { lock.unlock() }
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
        let line = "[\(f.string(from: Date()))] \(s)\n"
        print(line, terminator: "")
        h?.write(line.data(using: .utf8)!)
    }
}

// MARK: - v3 : accessoires d'aperçu (profondeur)

public enum G3DV3Props {
    /// Rocher rayé centré (à l'écran) sur l'impact de la vitre à l'instant t, à `depth` m de l'objectif.
    public static func rockBehindImpact(t: Float, aspect: Float, depth: Float = 0.34, radius: Float = 0.04) -> G3DPreviewProps {
        let L = G3DLensSpace(aspect: aspect)
        let f = LensOverlay3D.build(t: t, space: L)
        var p = G3DPreviewProps()
        p.sphereCenter = L.point(f.glass.impact, depth: depth)
        p.sphereRadius = radius
        return p
    }
    /// Mur quadrillé plein écran à `depth` m.
    public static func wall(_ depth: Float) -> G3DPreviewProps { var p = G3DPreviewProps(); p.wallDepth = depth; return p }
    /// Décor seul (mer / ciel), avec profondeur.
    public static var plain: G3DPreviewProps { G3DPreviewProps() }
}
