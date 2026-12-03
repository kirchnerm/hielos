#if DEBUG
import HielosKit
import SwiftUI
import WidgetKit

/// Nur für Tests im Simulator: `-widgetSnapshots YES` rendert die Widget-Ansichten als PNG
/// nach Documents/widget-*.png (WidgetKit-Hintergründe fehlen dabei, das Layout stimmt).
@MainActor
enum WidgetSnapshots {
    static func renderIfRequested(schedule: Schedule?) {
        guard UserDefaults.standard.bool(forKey: "widgetSnapshots"), let schedule else { return }
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let entry = HielosEntry(date: AppClock.now(), schedule: schedule)
        let sizes: [(WidgetFamily, CGSize, String)] = [
            (.systemSmall, CGSize(width: 170, height: 170), "small"),
            (.systemMedium, CGSize(width: 364, height: 170), "medium"),
            (.accessoryRectangular, CGSize(width: 172, height: 76), "lock"),
        ]
        for (family, size, name) in sizes {
            let view = HielosWidgetView(entry: entry, familyOverride: family)
                .padding(16)
                .frame(width: size.width, height: size.height)
                .background(family == .accessoryRectangular ? Color(.systemBackground)
                            : HielosWidgetView.background(for: family))
            let renderer = ImageRenderer(content: view)
            renderer.scale = 3
            if let data = renderer.uiImage?.pngData() {
                try? data.write(to: dir.appendingPathComponent("widget-\(name).png"))
            }
        }
    }
}
#endif
