// SVG als PNG mit Alphakanal rendern (für die Android-Grafiken).
// Aufruf: swift render_png.swift <in.svg> <out.png> <Breite in Pixeln>
// Die Höhe folgt dem Seitenverhältnis der SVG.
import AppKit
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
guard args.count == 4, let image = NSImage(contentsOfFile: args[1]), let width = Int(args[3]) else {
    fatalError("Aufruf: swift render_png.swift <in.svg> <out.png> <Breite>")
}
let height = Int((Double(width) * image.size.height / image.size.width).rounded())
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
image.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
NSGraphicsContext.current = nil

let url = URL(fileURLWithPath: args[2])
let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
guard CGImageDestinationFinalize(dest) else { fatalError("PNG konnte nicht geschrieben werden") }
