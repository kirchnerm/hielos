// Aufruf im Ordner app/: swift android/tools/make_feature.swift build/brand/logo-nacht.svg build/brand/cubito-offen.svg playstore/feature-1024x500.png
// Icon für Play: swift android/tools/render_png.swift build/brand/icon.svg playstore/icon-512.png 512
// Feature-Grafik 1024x500: gelber Grund, Wortmarke links, großer Cubito rechts.
import AppKit
import ImageIO
import UniformTypeIdentifiers
let a = CommandLine.arguments // wortmarke.svg cubito.svg out.png
let W = 1024, H = 500
let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
NSColor(srgbRed: 1, green: 0xC9/255.0, blue: 0x3C/255.0, alpha: 1).setFill()
NSRect(x: 0, y: 0, width: W, height: H).fill()
let word = NSImage(contentsOfFile: a[1])!, cub = NSImage(contentsOfFile: a[2])!
// Cubito rechts, groß
let cs: CGFloat = 380
cub.draw(in: NSRect(x: 1024 - cs - 70, y: (500 - cs) / 2 - 5, width: cs, height: cs))
// Wortmarke links, vertikal mittig
let ww: CGFloat = 470, wh = ww * word.size.height / word.size.width
word.draw(in: NSRect(x: 80, y: (500 - wh) / 2, width: ww, height: wh))
NSGraphicsContext.current = nil
let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: a[3]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(d, ctx.makeImage()!, nil); CGImageDestinationFinalize(d)
