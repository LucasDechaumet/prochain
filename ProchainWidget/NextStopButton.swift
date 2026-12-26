import AppIntents
import SwiftUI
import WidgetKit

/// La flèche du petit widget : passe à l'arrêt suivant sans ouvrir l'app.
struct NextStopButton: View {
    static let size: CGFloat = 44
    let entry: StopEntry

    var body: some View {
        if let item = entry.item {
            Button(intent: NextStopIntent(widget: entry.widgetKey, current: item.stop.id)) {
                Image(systemName: "chevron.right")
                    .font(.headline)
                    .frame(width: 34, height: 34)
                    .background(.primary.opacity(0.18), in: .circle)
                    .frame(width: Self.size, height: Self.size)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Arrêt suivant")
        }
    }
}

struct NextStopIntent: AppIntent {
    static let title: LocalizedStringResource = "Arrêt suivant"
    static let isDiscoverable = false

    @Parameter(title: "Widget") var widget: String
    @Parameter(title: "Arrêt affiché") var current: String

    init() {}

    init(widget: String, current: String) {
        self.widget = widget
        self.current = current
    }

    func perform() async throws -> some IntentResult {
        let ids = SharedStops.load().map(\.stop.id)
        guard !ids.isEmpty else { return .result() }
        let next = ids.firstIndex(of: current).map { ($0 + 1) % ids.count } ?? 0
        ShownStop.save(ids[next], for: widget)
        return .result()
    }
}

/// L'arrêt affiché par chaque petit widget, repéré par l'arrêt choisi dans ses réglages.
enum ShownStop {
    private static let key = "shownStops"

    static func id(for widget: String) -> String? {
        SharedStops.defaults?.dictionary(forKey: key)?[widget] as? String
    }

    static func save(_ id: String, for widget: String) {
        var all = SharedStops.defaults?.dictionary(forKey: key) ?? [:]
        all[widget] = id
        SharedStops.defaults?.set(all, forKey: key)
    }
}
