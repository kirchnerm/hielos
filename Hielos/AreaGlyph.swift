import HielosKit
import SwiftUI

/// Kleines Zeichen je Fläche, von oben gesehen: Hallen tragen ein Dach, draußen nicht; der Ring ist ein Ring.
/// Gelb gefüllt heißt offen. Ohne `mood` neutral, z. B. neben einem Schalter.
struct AreaGlyph: View {
    let areaId: String
    var mood: Mood?

    var body: some View {
        Canvas { context, size in
            // Gezeichnet in einem Feld von 48 × 36 Einheiten.
            let unit = min(size.width / 48, size.height / 36)
            context.translateBy(x: (size.width - 48 * unit) / 2, y: (size.height - 36 * unit) / 2)
            context.scaleBy(x: unit, y: unit)

            let outline = GraphicsContext.Shading.color(self.outline)
            let fill = GraphicsContext.Shading.color(self.fill)
            let pen = StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)

            func pill(_ rect: CGRect) {
                let path = Path(roundedRect: rect, cornerRadius: rect.height / 2)
                context.fill(path, with: fill)
                context.stroke(path, with: outline, style: pen)
            }
            func roof(from x0: CGFloat, to x1: CGFloat, y: CGFloat, rise: CGFloat) {
                var path = Path()
                path.move(to: CGPoint(x: x0, y: y))
                path.addQuadCurve(to: CGPoint(x: x1, y: y), control: CGPoint(x: (x0 + x1) / 2, y: y - rise))
                context.stroke(path, with: outline, style: pen)
            }

            switch areaId {
            case "grosse-halle":
                roof(from: 6, to: 42, y: 7, rise: 9)
                pill(CGRect(x: 3, y: 12, width: 42, height: 21))
            case "kleine-halle":
                roof(from: 12, to: 36, y: 11, rise: 7)
                pill(CGRect(x: 10, y: 16, width: 28, height: 17))
            case "aussenring":
                let ring = Path(roundedRect: CGRect(x: 6.5, y: 8.5, width: 35, height: 20), cornerRadius: 10)
                context.stroke(ring, with: outline, lineWidth: 10)
                context.stroke(ring, with: fill, lineWidth: 5)
            default:
                pill(CGRect(x: 3, y: 9, width: 42, height: 21))
            }
        }
        .accessibilityHidden(true)
    }

    private var outline: Color {
        switch mood {
        case .open, .lastRound: Brand.nacht
        case .soon: Brand.segment
        case .closed, .unknown: Brand.glyphOff
        case nil: Brand.ink
        }
    }

    private var fill: Color {
        switch mood {
        // Die Flächen leuchten im Gelb der Marke; ob offen oder gleich zu, sagt die Pille daneben.
        case .open, .lastRound: Brand.flutlicht
        default: Brand.well
        }
    }
}
