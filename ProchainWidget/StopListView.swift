import SwiftUI
import WidgetKit

/// Format large : jusqu'à 4 arrêts, chacun avec son propre lien.
struct StopListView: View {
    let items: [SharedStop]

    /// Une ligne jusqu'à 2 arrêts, deux lignes au-delà.
    private var rows: [[SharedStop]] {
        stride(from: 0, to: items.count, by: 2).map { Array(items[$0..<min($0 + 2, items.count)]) }
    }

    var body: some View {
        Group {
            if items.isEmpty {
                Text("Ajoute des arrêts dans l'app").font(.headline)
            } else {
                VStack(spacing: 8) {
                    ForEach(rows, id: \.self) { row in
                        HStack(spacing: 8) {
                            ForEach(row, id: \.stop.id) { item in
                                if let url = StopLink.url(for: item.stop) {
                                    Link(destination: url) { StopTile(item: item) }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct StopTile: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let item: SharedStop

    private var isFullColor: Bool { renderingMode == .fullColor }

    var body: some View {
        HStack(spacing: 8) {
            Text(item.stop.line)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: 42)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.stop.name)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                Text(item.subtitle)
                    .font(.caption2)
                    .lineLimit(1)
                    .opacity(0.85)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(isFullColor ? AnyShapeStyle(item.stop.textColor) : AnyShapeStyle(.primary))
        // Icônes teintées : iOS remplace les couleurs, un fond translucide garde le texte lisible.
        .background(
            isFullColor ? AnyShapeStyle(item.stop.color.gradient) : AnyShapeStyle(.primary.opacity(0.15)),
            in: .rect(cornerRadius: 14)
        )
        .accessibilityElement(children: .combine)
    }
}
