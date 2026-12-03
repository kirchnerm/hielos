// App-Icon zeichnen: Eisfläche von oben, Mittelkreis als Uhr.
// Aufruf: swift tools/make_icon.swift Hielos/Assets.xcassets/AppIcon.appiconset/AppIcon.png
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!
// Ohne Alphakanal – App Store verlangt ein deckendes Icon.
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
let S = CGFloat(size)

// Hintergrund: Blau der Halle, oben heller
let bg = CGGradient(colorsSpace: space, colors: [rgb(0x1F6FCC), rgb(0x0B3A73)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: S), end: CGPoint(x: 0, y: 0), options: [])

// Eisfläche: Stadionform mit Bande
let rink = CGRect(x: 112, y: 262, width: 800, height: 500)
let rinkPath = CGPath(roundedRect: rink, cornerWidth: 190, cornerHeight: 190, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 40, color: rgb(0x041F40, 0.45))
ctx.addPath(rinkPath)
ctx.setFillColor(rgb(0xFFFFFF))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(rinkPath)
ctx.clip()
let ice = CGGradient(colorsSpace: space, colors: [rgb(0xF4FAFF), rgb(0xD3E6F8)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(ice, start: CGPoint(x: 0, y: rink.maxY), end: CGPoint(x: 0, y: rink.minY), options: [])

// Kufenspuren
ctx.setLineCap(.round)
ctx.setStrokeColor(rgb(0x8FB8E0, 0.55))
ctx.setLineWidth(7)
for (dy, bend) in [(-120.0, 60.0), (-95.0, 75.0), (130.0, -55.0)] {
    ctx.move(to: CGPoint(x: rink.minX + 40, y: S / 2 + dy))
    ctx.addCurve(to: CGPoint(x: rink.maxX - 40, y: S / 2 + dy + bend * 0.3),
                 control1: CGPoint(x: rink.minX + 260, y: S / 2 + dy + bend),
                 control2: CGPoint(x: rink.maxX - 260, y: S / 2 + dy - bend))
    ctx.strokePath()
}

// Blaue Linien
ctx.setStrokeColor(rgb(0x10509A, 0.85))
ctx.setLineWidth(16)
for x in [S / 2 - 215, S / 2 + 215] {
    ctx.move(to: CGPoint(x: x, y: rink.minY))
    ctx.addLine(to: CGPoint(x: x, y: rink.maxY))
}
ctx.strokePath()
ctx.restoreGState()

// Bande
ctx.addPath(rinkPath)
ctx.setStrokeColor(rgb(0xFFFFFF))
ctx.setLineWidth(14)
ctx.strokePath()

// Mittelkreis als Uhr
let c = CGPoint(x: S / 2, y: S / 2)
let r: CGFloat = 150
ctx.setFillColor(rgb(0xFFFFFF))
ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
ctx.setStrokeColor(rgb(0xD7303A))
ctx.setLineWidth(18)
ctx.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))

// Stundenmarken
ctx.setStrokeColor(rgb(0x10509A, 0.5))
ctx.setLineWidth(10)
for i in 0..<12 where i % 3 == 0 {
    let a = CGFloat(i) * .pi / 6
    ctx.move(to: CGPoint(x: c.x + sin(a) * (r - 30), y: c.y + cos(a) * (r - 30)))
    ctx.addLine(to: CGPoint(x: c.x + sin(a) * (r - 52), y: c.y + cos(a) * (r - 52)))
}
ctx.strokePath()

// Zeiger: 10:10 – freundlich und gut lesbar. Winkel ab 12 Uhr im Uhrzeigersinn.
func hand(angle: CGFloat, length: CGFloat, width: CGFloat) {
    ctx.setStrokeColor(rgb(0x0B3A73))
    ctx.setLineWidth(width)
    ctx.setLineCap(.round)
    ctx.move(to: c)
    ctx.addLine(to: CGPoint(x: c.x + sin(angle) * length, y: c.y + cos(angle) * length))
    ctx.strokePath()
}
hand(angle: -.pi / 3 + (10.0 / 60.0) * (.pi / 6), length: 72, width: 24)  // Stundenzeiger auf 10
hand(angle: .pi / 3, length: 108, width: 18)  // Minutenzeiger auf 2
ctx.setFillColor(rgb(0xD7303A))
ctx.fillEllipse(in: CGRect(x: c.x - 16, y: c.y - 16, width: 32, height: 32))

let image = ctx.makeImage()!
let url = URL(fileURLWithPath: out)
let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, image, nil)
guard CGImageDestinationFinalize(dest) else { fatalError("PNG konnte nicht geschrieben werden") }
print("geschrieben: \(out)")
