// Renders the ChatGPT X launch images from the CGXLaunchView layout (keep in sync
// with ios/ui/CGXLaunchView.m and CGXWelcomeViewController +logoImage):
//   brew install pngquant  # only for regenerating these assets
//   swift ios/ui/tools/render-launch.swift "$PWD" ios/chat/Resources
// Writes Default.png (320×480), Default@2x.png (640×960) and Default-568h@2x.png
// (640×1136), plus the four iPad images. The system draws its status bar over the top 20 pt; the app's root
// view starts below it, so the layout is in view coordinates shifted by 20 pt and
// the linen pattern starts at the view origin, as UIKit draws it. Only the mark is
// drawn: no title or status text (user decision, 10 November 2026).
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
guard args.count == 3 else { fatalError("usage: render-launch.swift <repo> <output-dir>") }
let repo = URL(fileURLWithPath: args[1]), outDir = URL(fileURLWithPath: args[2])

func load(_ path: String) -> CGImage {
    let url = repo.appendingPathComponent(path)
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fatalError("cannot read \(path)") }
    return img
}
func rgba(_ v: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: a)
}
let linen = load("ios/ui/Resources/rc-linen-dark.png")       // 128 px, loaded at scale 1 => 128 pt tile
let markArt = load("ios/ui/Resources/rc-mark-embossed-white@2x.png") // 288 px => 144 pt, drawn at 104 pt

// Draws an image upright into a rect of a top-left (UIKit-like) context.
func put(_ c: CGContext, _ img: CGImage, _ r: CGRect) {
    c.saveGState(); c.translateBy(x: r.minX, y: r.maxY); c.scaleBy(x: 1, y: -1)
    c.draw(img, in: CGRect(origin: .zero, size: r.size)); c.restoreGState()
}

// iPhone: canvas 108×110, mark 104 pt (centre 54, 52); iPad: canvas 154×156, mark
// 150 pt (centre 77, 75), as CGXWelcomeViewController +logoImage draws them.
func render(width: CGFloat, height: CGFloat, scale: CGFloat, name: String, statusBar: CGFloat = 20, pad: Bool = false) {
    let canvasW: CGFloat = pad ? 154 : 108, mark: CGFloat = pad ? 150 : 104, markCentre: CGFloat = pad ? 75 : 52
    let pw = Int(width * scale), ph = Int(height * scale)
    let space = CGColorSpaceCreateDeviceRGB()
    guard let c = CGContext(data: nil, width: pw, height: ph, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { fatalError() }
    c.translateBy(x: 0, y: CGFloat(ph)); c.scaleBy(x: scale, y: -scale) // points, origin top-left
    c.interpolationQuality = .medium
    let h = height - statusBar, w = width
    c.translateBy(x: 0, y: statusBar)                                   // root view coordinates

    // dark linen (UIColor colorWithPatternImage:), phase at the view origin
    c.setFillColor(rgba(0x1e4838)); c.fill(CGRect(x: 0, y: -statusBar, width: w, height: height))
    let t = CGFloat(linen.width)
    var y = -t
    while y < h { var x: CGFloat = 0; while x < w { put(c, linen, CGRect(x: x, y: y, width: t, height: t)); x += t }; y += t }

    // light: one radial gradient from the mark centre to the corners (radius = half
    // the diagonal): jade glow .28 eases out by 60 %, black eases in from 25 % to .45;
    // CGXLaunchView +lightImageForSize: builds the same 13 stops.
    // CGXLaunchView +logoTopForHeight: puts the mark centre on the middle of the view
    let top = (h / 2).rounded() - markCentre
    func ease(_ x: CGFloat) -> CGFloat { let x = min(max(x, 0), 1); return x * x * (3 - 2 * x) }
    let r = CGFloat(0x3f) / 255, g = CGFloat(0xd0) / 255, b = CGFloat(0x8a) / 255
    var comps: [CGFloat] = [], locs: [CGFloat] = []
    for i in 0..<13 {
        let u = CGFloat(i) / 12
        let glow = 0.28 * (1 - ease(u / 0.6)), shade = 0.45 * ease((u - 0.25) / 0.75)
        let a = 1 - (1 - glow) * (1 - shade), k = a > 0 ? glow * (1 - shade) / a : 0
        locs.append(u); comps += [r * k, g * k, b * k, a]
    }
    let light = CGGradient(colorSpace: space, colorComponents: comps, locations: locs, count: 13)!
    let centre = CGPoint(x: w / 2, y: top + markCentre)
    c.drawRadialGradient(light, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: (w * w + h * h).squareRoot() / 2, options: [.drawsAfterEndLocation])

    // logo: CGXWelcomeViewController +logoImage: the bare white embossed mark at (2, 0)
    // of its canvas, no tile, clip, stroke or drop shadow (the artwork has its own)
    let canvas = CGPoint(x: ((w - canvasW) / 2).rounded(), y: top)
    put(c, markArt, CGRect(x: canvas.x + 2, y: canvas.y, width: mark, height: mark))

    let url = outDir.appendingPathComponent(name)
    guard let img = c.makeImage(), let dst = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { fatalError() }
    CGImageDestinationAddImage(dst, img, nil)
    guard CGImageDestinationFinalize(dst) else { fatalError("cannot write \(url.path)") }
    // A small palette keeps the linen texture without encoding every shade.
    // No dithering: retain the original pattern and avoid high-entropy noise.
    let encoder = Process()
    encoder.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    encoder.arguments = ["pngquant", "--speed", "3", "--nofs", "--strip",
                         "--force", "--output", url.path, "64", "--", url.path]
    try! encoder.run()
    encoder.waitUntilExit()
    guard encoder.terminationStatus == 0 else { fatalError("pngquant failed for \(name)") }
    print("\(name) \(pw)x\(ph)")
}

render(width: 320, height: 480, scale: 1, name: "Default.png")
render(width: 320, height: 480, scale: 2, name: "Default@2x.png")
render(width: 320, height: 568, scale: 2, name: "Default-568h@2x.png")
// iPad launch images leave the status bar out (768×1004, 1024×748), so the image is
// the root view itself.
render(width: 768, height: 1004, scale: 1, name: "Default-Portrait~ipad.png", statusBar: 0, pad: true)
render(width: 768, height: 1004, scale: 2, name: "Default-Portrait@2x~ipad.png", statusBar: 0, pad: true)
render(width: 1024, height: 748, scale: 1, name: "Default-Landscape~ipad.png", statusBar: 0, pad: true)
render(width: 1024, height: 748, scale: 2, name: "Default-Landscape@2x~ipad.png", statusBar: 0, pad: true)
