// Werbebilder für den App Store aus den Rohbildern von tools/make_screenshots.sh.
// Aufruf: swift tools/compose_screenshots.swift <Rohbilder> <Ausgabe>
// Jedes Bild: Farbfläche der Marke, Überschrift, darunter der Bildschirm im Rahmen. Ohne Alphakanal,
// so wie App Store Connect es verlangt.
import AppKit
import CoreImage

let args = CommandLine.arguments
guard args.count == 3 else { fatalError("Aufruf: swift tools/compose_screenshots.swift <Rohbilder> <Ausgabe>") }
let rawDir = URL(fileURLWithPath: args[1])
let outDir = URL(fileURLWithPath: args[2])
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

func hex(_ v: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
            blue: CGFloat(v & 0xFF) / 255, alpha: a)
}
let nacht = hex(0x0B1D3F), planblau = hex(0x10509A), eis = hex(0xEAF6FD), flutlicht = hex(0xFFC93C)
let tinte = hex(0x4A5F85), nachtHell = hex(0xA9C4E8), spur = hex(0x2F4F8C)

func rounded(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
    let base = NSFont.systemFont(ofSize: size, weight: weight)
    return NSFont(descriptor: base.fontDescriptor.withDesign(.rounded)!, size: size) ?? base
}

func image(_ name: String) -> CGImage {
    let url = rawDir.appendingPathComponent(name)
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fatalError("fehlt: \(url.path)") }
    return img
}

func svg(_ path: String) -> NSImage {
    guard let img = NSImage(contentsOf: root.appendingPathComponent(path)) else { fatalError("fehlt: \(path)") }
    return img
}

let first = image("jetzt.png")
let W = CGFloat(first.width), H = CGFloat(first.height)
let margin = W * 0.075
let contentW = W - 2 * margin

/// Zeichnet in eine Fläche W × H, Ursprung oben links.
func render(_ name: String, background: NSColor, _ draw: (CGContext) -> Void) {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.translateBy(x: 0, y: H)
    ctx.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
    background.setFill()
    CGRect(x: 0, y: 0, width: W, height: H).fill()
    draw(ctx)
    NSGraphicsContext.current = nil
    let url = outDir.appendingPathComponent(name)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    guard CGImageDestinationFinalize(dest) else { fatalError("nicht geschrieben: \(url.path)") }
    print("geschrieben: \(url.path)")
}

/// Text in einem Rahmen der Breite `width`; gibt die Unterkante zurück.
@discardableResult
func text(_ s: String, font: NSFont, color: NSColor, x: CGFloat, y: CGFloat, width: CGFloat,
          lineHeight: CGFloat = 1.1, align: NSTextAlignment = .left) -> CGFloat {
    let para = NSMutableParagraphStyle()
    para.alignment = align
    para.lineBreakMode = .byWordWrapping
    para.minimumLineHeight = font.pointSize * lineHeight
    para.maximumLineHeight = font.pointSize * lineHeight
    let attr = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: para])
    let box = attr.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                options: [.usesLineFragmentOrigin, .usesFontLeading])
    attr.draw(with: CGRect(x: x, y: y, width: width, height: ceil(box.height)),
              options: [.usesLineFragmentOrigin, .usesFontLeading])
    return y + ceil(box.height)
}

/// Überschrift und Unterzeile oben; gibt die Unterkante zurück.
func header(_ title: String, _ sub: String, titleColor: NSColor, subColor: NSColor) -> CGFloat {
    let bottom = text(title, font: rounded(W * 0.086, .bold), color: titleColor,
                      x: margin, y: H * 0.055, width: contentW, lineHeight: 1.05)
    return text(sub, font: rounded(W * 0.042, .semibold), color: subColor,
                x: margin, y: bottom + W * 0.03, width: contentW, lineHeight: 1.28)
}

func clip(_ ctx: CGContext, _ rect: CGRect, radius: CGFloat, _ body: () -> Void) {
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
    ctx.clip()
    body()
    ctx.restoreGState()
}

func draw(_ img: CGImage, in rect: CGRect, _ ctx: CGContext) {
    // Der Kontext steht kopf; Bilder wieder aufrichten.
    ctx.saveGState()
    ctx.translateBy(x: rect.minX, y: rect.maxY)
    ctx.scaleBy(x: 1, y: -1)
    ctx.draw(img, in: CGRect(origin: .zero, size: rect.size))
    ctx.restoreGState()
}

func shadow(_ ctx: CGContext, blur: CGFloat, alpha: CGFloat) {
    ctx.setShadow(offset: CGSize(width: 0, height: W * 0.012), blur: blur, color: hex(0x041F40, alpha).cgColor)
}

/// Bildschirm im Rahmen, oben bei `top`, unten vom Bildrand angeschnitten.
func phone(_ shot: CGImage, top: CGFloat, bezel: NSColor, _ ctx: CGContext) -> CGRect {
    let w = W * 0.8
    let screen = CGRect(x: (W - w) / 2, y: top, width: w, height: w * CGFloat(shot.height) / CGFloat(shot.width))
    let ring = W * 0.02
    let frame = screen.insetBy(dx: -ring, dy: -ring)
    let radius = w * 0.13
    ctx.saveGState()
    shadow(ctx, blur: W * 0.06, alpha: 0.35)
    bezel.setFill()
    NSBezierPath(roundedRect: frame, xRadius: radius + ring, yRadius: radius + ring).fill()
    ctx.restoreGState()
    clip(ctx, screen, radius: radius) { draw(shot, in: screen, ctx) }
    return screen
}

/// Mitteilung, wie iOS sie zeigt – mit den Texten, die die App wirklich verschickt.
func notification(title: String, body: String, top: CGFloat, _ ctx: CGContext) {
    let x = margin * 0.55, w = W - 2 * x
    let pad = W * 0.035, icon = W * 0.1
    let titleFont = rounded(W * 0.036, .bold), bodyFont = rounded(W * 0.034, .regular)
    let textX = x + pad + icon + pad * 0.8
    let textW = w - (textX - x) - pad
    let probe = NSAttributedString(string: body, attributes: [.font: bodyFont])
        .boundingRect(with: CGSize(width: textW, height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin)
    let h = pad * 2 + titleFont.pointSize * 1.25 + probe.height + W * 0.005
    let card = CGRect(x: x, y: top, width: w, height: h)
    ctx.saveGState()
    shadow(ctx, blur: W * 0.05, alpha: 0.3)
    NSColor.white.setFill()
    NSBezierPath(roundedRect: card, xRadius: W * 0.055, yRadius: W * 0.055).fill()
    ctx.restoreGState()
    let iconRect = CGRect(x: x + pad, y: top + (h - icon) / 2, width: icon, height: icon)
    let appIcon = NSImage(contentsOf: root.appendingPathComponent("Hielos/Assets.xcassets/AppIcon.appiconset/AppIcon.png"))!
    clip(ctx, iconRect, radius: icon * 0.225) {
        appIcon.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
    let titleBottom = text(title, font: titleFont, color: nacht, x: textX, y: top + pad, width: textW * 0.8, lineHeight: 1.2)
    text("jetzt", font: rounded(W * 0.03, .regular), color: tinte, x: textX, y: top + pad * 1.1, width: textW, align: .right)
    text(body, font: bodyFont, color: tinte, x: textX, y: titleBottom + W * 0.005, width: textW, lineHeight: 1.2)
}

/// Graustufen-Bild (schwarz auf weiß) als weiße Schrift mit Transparenz – fürs Sperrbildschirm-Widget.
func whiteInk(_ img: CGImage) -> CGImage {
    let inverted = CIImage(cgImage: img).applyingFilter("CIColorInvert").applyingFilter("CIMaskToAlpha")
    return CIContext().createCGImage(inverted, from: inverted.extent)!
}

// --- 1 Jetzt ------------------------------------------------------------------------------
render("01-jetzt.png", background: nacht) { ctx in
    let bottom = header("Ist das Eis offen?",
                        "Alle vier Flächen der Eissporthalle Frankfurt auf einen Blick – und wie lange noch.",
                        titleColor: flutlicht, subColor: .white)
    _ = phone(image("jetzt.png"), top: bottom + W * 0.085, bezel: spur, ctx)
}

// --- 2 Abfrage ----------------------------------------------------------------------------
render("02-abfrage.png", background: eis) { ctx in
    let bottom = header("Heute, morgen, irgendwann.",
                        "Tag und Uhrzeit wählen – und sehen, was dann offen ist.",
                        titleColor: nacht, subColor: tinte)
    _ = phone(image("abfrage.png"), top: bottom + W * 0.085, bezel: nacht, ctx)
}

// --- 3 Widgets ----------------------------------------------------------------------------
render("03-widgets.png", background: planblau) { ctx in
    var y = header("Ein Blick reicht.", "Widgets für den Homescreen und den Sperrbildschirm.",
                   titleColor: .white, subColor: hex(0xD6EBF8)) + W * 0.09
    let gap = W * 0.05
    let radius = W * 0.065

    let medium = image("widget-medium.png")
    let mRect = CGRect(x: margin, y: y, width: contentW, height: contentW * CGFloat(medium.height) / CGFloat(medium.width))
    ctx.saveGState(); shadow(ctx, blur: W * 0.05, alpha: 0.35); nacht.setFill()
    NSBezierPath(roundedRect: mRect, xRadius: radius, yRadius: radius).fill(); ctx.restoreGState()
    clip(ctx, mRect, radius: radius) { draw(medium, in: mRect, ctx) }
    y = mRect.maxY + gap

    let side = (contentW - gap) / 2
    let small = image("widget-small.png")
    let sRect = CGRect(x: margin, y: y, width: side, height: side)
    ctx.saveGState(); shadow(ctx, blur: W * 0.05, alpha: 0.35); NSColor.white.setFill()
    NSBezierPath(roundedRect: sRect, xRadius: radius, yRadius: radius).fill(); ctx.restoreGState()
    clip(ctx, sRect, radius: radius) { draw(small, in: sRect, ctx) }

    // Sperrbildschirm: Uhrzeit groß, darunter das Widget in Weiß.
    let lRect = CGRect(x: margin + side + gap, y: y, width: side, height: side)
    NSColor(white: 1, alpha: 0.14).setFill()
    NSBezierPath(roundedRect: lRect, xRadius: radius, yRadius: radius).fill()
    let inner = lRect.insetBy(dx: side * 0.08, dy: side * 0.08)
    var ly = text("Donnerstag, 3. Dezember", font: rounded(W * 0.026, .semibold), color: .white,
                  x: inner.minX, y: inner.minY, width: inner.width, align: .center)
    ly = text("17:15", font: rounded(W * 0.115, .bold), color: .white,
              x: inner.minX, y: ly, width: inner.width, lineHeight: 1.0, align: .center)
    let lock = whiteInk(image("widget-lock.png"))
    let lw = inner.width
    let lh = lw * CGFloat(lock.height) / CGFloat(lock.width)
    draw(lock, in: CGRect(x: inner.minX, y: min(ly + W * 0.02, inner.maxY - lh), width: lw, height: lh), ctx)
    y = sRect.maxY

    // Darunter Cubito, so groß, wie Platz ist.
    let room = H - y - H * 0.02
    let c = min(room, W * 0.75)
    svg("Shared/Brand.xcassets/CubitoOffen.imageset/cubito-offen.svg")
        .draw(in: CGRect(x: (W - c) / 2, y: y + (room - c) / 2 + H * 0.01, width: c, height: c),
              from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
}

// --- 4 Hinweise ---------------------------------------------------------------------------
render("04-hinweise.png", background: flutlicht) { ctx in
    let bottom = header("Nie mehr vor verschlossener Tür.",
                        "Cubito meldet sich, bevor deine Fläche aufmacht – bei Öffnung oder bis zu einer Stunde vorher.",
                        titleColor: nacht, subColor: nacht)
    let screen = phone(image("hinweise.png"), top: bottom + W * 0.2, bezel: nacht, ctx)
    notification(title: "Große Halle öffnet in 30 Min.",
                 body: "Eislauf von 17:45 bis 22:00 Uhr. Kufen schnüren!",
                 top: screen.minY - W * 0.13, ctx)
}

// --- 5 Abends -----------------------------------------------------------------------------
render("05-abends.png", background: eis) { ctx in
    let bottom = header("Alles zu? Dann eben morgen.",
                        "Abends zeigt die App gleich den Plan für den nächsten Tag. Auch im Dunkelmodus.",
                        titleColor: nacht, subColor: tinte)
    _ = phone(image("abends.png"), top: bottom + W * 0.085, bezel: nacht, ctx)
}
