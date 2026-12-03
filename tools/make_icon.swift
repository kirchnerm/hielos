// App-Icon aus dem SVG von tools/make_brand.py rendern.
// Aufruf: swift tools/make_icon.swift build/brand/icon.svg Hielos/Assets.xcassets/AppIcon.appiconset/AppIcon.png
// Ein drittes Argument setzt die Kantenlänge in Pixeln (Standard 1024), z. B. um eine Grafik zur Kontrolle anzusehen.
import AppKit
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
guard args.count >= 3, let image = NSImage(contentsOfFile: args[1]) else {
    fatalError("Aufruf: swift tools/make_icon.swift <icon.svg> <AppIcon.png> [Kantenlänge]")
}
let size = args.count > 3 ? Int(args[3]) ?? 1024 : 1024

// Ohne Alphakanal – der App Store verlangt ein deckendes Icon.
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))

NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
image.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
NSGraphicsContext.current = nil

let url = URL(fileURLWithPath: args[2])
let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
guard CGImageDestinationFinalize(dest) else { fatalError("PNG konnte nicht geschrieben werden") }
print("geschrieben: \(args[2])")
