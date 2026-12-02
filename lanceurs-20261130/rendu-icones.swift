import AppKit
let out = CommandLine.arguments[1]
let apps = ["Bloc-Fugeur 3D", "Tetris Gilligan", "Pong 3D"]
let W = 3 * 360 + 80, H = 460
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: W, pixelsHigh: H, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSColor(white: 0.93, alpha: 1).setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill()
let titre = "Icônes dans /Applications (rendu macOS, NSWorkspace)" as NSString
titre.draw(at: NSPoint(x: 40, y: H - 45), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 22), .foregroundColor: NSColor.darkGray])
for (i, a) in apps.enumerated() {
    let icon = NSWorkspace.shared.icon(forFile: "/Applications/\(a).app")
    icon.size = NSSize(width: 320, height: 320)
    let x = 40 + i * 360
    icon.draw(in: NSRect(x: x + 20, y: 80, width: 320, height: 320))
    let s = "/Applications/\(a).app" as NSString
    let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 18), .foregroundColor: NSColor.black]
    let w = s.size(withAttributes: attrs).width
    s.draw(at: NSPoint(x: CGFloat(x) + 180 - w / 2, y: 40), withAttributes: attrs)
}
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
