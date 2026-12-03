import HielosKit
import SwiftUI
import UIKit

/// Farben der Marke: Flutlicht an heißt offen, Schalrot markiert nur das Jetzt,
/// Planblau (aus den Wochenplänen der Halle) zeigt Öffnungszeiten im Tagesbalken.
enum Brand {
    static let nacht = Color(hex: 0x0B1D3F)
    static let planblau = Color(hex: 0x10509A)
    static let eis = Color(hex: 0xEAF6FD)
    static let flutlicht = Color(hex: 0xFFC93C)
    static let schalrot = Color(hex: 0xE23D4B)

    // Je nach hellem oder dunklem Erscheinungsbild:
    static let ground = Color(light: 0xEAF6FD, dark: 0x0B1D3F)
    static let card = Color(light: 0xFFFFFF, dark: 0x142B57)
    /// Kopfkarte mit Cubito – auch am Tag nachtblau.
    static let hero = Color(light: 0x0B1D3F, dark: 0x142B57)
    static let ink = Color(light: 0x0B1D3F, dark: 0xFFFFFF)
    static let inkSoft = Color(light: 0x4A5F85, dark: 0xA9C4E8)
    /// Trennlinien in Karten.
    static let line = Color(light: 0xEAF6FD, dark: 0x24427A)
    /// Vertiefte Flächen: Pille „Zu“, Mulde der Auswahl.
    static let well = Color(light: 0xEAF6FD, dark: 0x0B1D3F)
    /// Tagesbalken: leer und offen.
    static let track = Color(light: 0xD6EBF8, dark: 0x24427A)
    static let segment = Color(light: 0x10509A, dark: 0x9FD3F2)
    /// Gewählter Knopf einer Auswahl und seine Schrift.
    static let pick = Color(light: 0x0B1D3F, dark: 0xFFC93C)
    static let onPick = Color(light: 0xFFFFFF, dark: 0x0B1D3F)
    /// Flächenzeichen und Statuspunkt, wenn zu.
    static let glyphOff = Color(light: 0x7C93B8, dark: 0x7F9BCB)
    static let dotOff = Color(light: 0xC4DDEE, dark: 0x4E6DA6)

    // Auf Nachtblau (Kopfkarte, mittleres Widget) – in beiden Erscheinungsbildern gleich:
    static let onNight = Color.white
    static let onNightSoft = Color(hex: 0xA9C4E8)
    static let trace = Color(hex: 0x2F4F8C)
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: 1)
    }

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
        })
    }
}

extension Font {
    /// Systemschrift in der runden Form (SF Pro Rounded), mit Dynamic Type.
    static func brand(_ style: Font.TextStyle, _ weight: Font.Weight = .semibold) -> Font {
        .system(style, design: .rounded, weight: weight)
    }
}

/// Cubito in der Stimmung, die zur Lage passt. Schmuck – der Zustand steht immer auch als Text da.
struct Cubito: View {
    let mood: Mood

    var body: some View {
        Image(name)
            .resizable()
            .scaledToFit()
            .accessibilityHidden(true)
    }

    private var name: String {
        switch mood {
        case .open: "CubitoOffen"
        case .lastRound: "CubitoLetzteRunde"
        case .soon: "CubitoGleich"
        case .closed: "CubitoZu"
        case .unknown: "CubitoKeinPlan"
        }
    }
}

/// Statuspunkt für enge Stellen (Widgets): gelb heißt offen.
struct StatusDot: View {
    let isOpen: Bool
    var size: CGFloat = 8

    var body: some View {
        Circle()
            .fill(isOpen ? Brand.flutlicht : Brand.dotOff)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
