import AppIntents
import SwiftUI
import WidgetKit

@main
struct ProchainWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "StopWidget", intent: SelectStopIntent.self, provider: Provider()) { entry in
            StopWidgetView(entry: entry)
        }
        .configurationDisplayName("Mon arrêt")
        .description("Touche un arrêt pour l'ouvrir dans l'app. En petit, la flèche passe au suivant. Le grand format montre tes 4 premiers arrêts.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular])
    }
}

// MARK: Choix de l'arrêt

struct SelectStopIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choisir l'arrêt"

    @Parameter(title: "Arrêt")
    var stop: StopEntity?

    // Le format large suit l'ordre des réglages de l'app : rien à choisir.
    static var parameterSummary: some ParameterSummary {
        When(widgetFamily: .equalTo, .systemMedium) {
            Summary("Tes 4 premiers arrêts")
        } otherwise: {
            Summary { \.$stop }
        }
    }
}

struct StopEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Arrêt"
    static let defaultQuery = StopQuery()

    let id: String
    let title: String
    let subtitle: String

    init(_ item: SharedStop) {
        id = item.stop.id
        title = "\(item.stop.line) · \(item.stop.name)"
        subtitle = item.subtitle
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: "\(subtitle)")
    }
}

struct StopQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [StopEntity] {
        SharedStops.load().filter { identifiers.contains($0.stop.id) }.map(StopEntity.init)
    }

    func suggestedEntities() async throws -> [StopEntity] {
        SharedStops.load().map(StopEntity.init)
    }

    func defaultResult() async -> StopEntity? {
        SharedStops.load().first.map(StopEntity.init)
    }
}

// MARK: Contenu

struct StopEntry: TimelineEntry {
    let date: Date
    /// L'arrêt choisi, pour les petits formats.
    let item: SharedStop?
    /// Les premiers arrêts suivis, pour le format large.
    let items: [SharedStop]
    /// Repère du widget, pour que la flèche sache lequel faire avancer.
    var widgetKey = ""
}

struct Provider: AppIntentTimelineProvider {
    private static let samples = [
        ("T3", "Gare Part-Dieu Villette", "Meyzieu Z.i."),
        ("D", "Bellecour", "Gare de Vénissieux"),
        ("C13", "Hôtel de Ville", "Montessuy"),
        ("T1", "Perrache", "IUT Feyssine")
    ].enumerated().map { index, sample in
        SharedStop(
            stop: StopChoice(stopID: -index, name: sample.1, city: "Lyon", line: sample.0, way: "A"),
            direction: sample.2
        )
    }

    private static let sampleEntry = StopEntry(date: .now, item: samples.first, items: samples)

    func placeholder(in context: Context) -> StopEntry {
        Self.sampleEntry
    }

    func snapshot(for configuration: SelectStopIntent, in context: Context) async -> StopEntry {
        let entry = entry(for: configuration, in: context)
        return entry.items.isEmpty && context.isPreview ? Self.sampleEntry : entry
    }

    /// Rien ne change avec le temps : l'app recharge le widget quand les arrêts changent.
    func timeline(for configuration: SelectStopIntent, in context: Context) async -> Timeline<StopEntry> {
        Timeline(entries: [entry(for: configuration, in: context)], policy: .never)
    }

    private func entry(for configuration: SelectStopIntent, in context: Context) -> StopEntry {
        let items = SharedStops.load()
        let key = configuration.stop?.id ?? "default"
        // Seul le petit format a la flèche.
        let shown = context.family == .systemSmall ? ShownStop.id(for: key) : nil
        let item = items.first { $0.stop.id == shown }
            ?? items.first { $0.stop.id == configuration.stop?.id }
            ?? items.first
        return StopEntry(date: .now, item: item, items: Array(items.prefix(4)), widgetKey: key)
    }
}

struct StopWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    let entry: StopEntry
    private var item: SharedStop? { entry.item }

    var body: some View {
        content
            // En format large, chaque arrêt a son propre lien.
            .widgetURL(family == .systemMedium ? nil : item.flatMap { StopLink.url(for: $0.stop) })
            .containerBackground(for: .widget) {
                if family == .systemSmall {
                    if let item {
                        Rectangle().fill(item.stop.color.gradient)
                    } else {
                        Color(.secondarySystemBackground)
                    }
                } else if family == .systemMedium {
                    Color(.secondarySystemBackground)
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        if let item {
            switch family {
            case .systemMedium: StopListView(items: entry.items)
            case .accessoryCircular: circular(item)
            case .accessoryRectangular: rectangular(item)
            default: small(item)
            }
        } else if family == .accessoryCircular {
            Image(systemName: "tram.fill")
        } else {
            Text("Ajoute un arrêt dans l'app").font(.headline)
        }
    }

    private func small(_ item: SharedStop) -> some View {
        let hasArrow = entry.items.count > 1
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.stop.line)
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Spacer()
                if hasArrow {
                    Color.clear.frame(width: 34, height: 1)
                } else {
                    Image(systemName: item.stop.mode.icon).font(.title3)
                }
            }
            Spacer(minLength: 0)
            Text(item.stop.name)
                .font(.headline)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Text(item.subtitle)
                .font(.caption)
                .lineLimit(1)
                .opacity(0.85)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .overlay(alignment: .topTrailing) {
            // La zone de toucher dépasse du rond : on la recale sur le bord.
            if hasArrow { NextStopButton(entry: entry).offset(x: 5, y: -1) }
        }
        // Sans fond coloré (StandBy, icônes teintées), le texte reprend la couleur du système.
        .foregroundStyle(showsBackground ? AnyShapeStyle(item.stop.textColor) : AnyShapeStyle(.primary))
    }

    private func rectangular(_ item: SharedStop) -> some View {
        VStack(alignment: .leading) {
            Label(item.stop.line, systemImage: item.stop.mode.icon).font(.headline)
            Text(item.stop.name).lineLimit(1)
            Text(item.subtitle).lineLimit(1).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func circular(_ item: SharedStop) -> some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: item.stop.mode.icon).font(.caption)
                Text(item.stop.line).font(.headline).minimumScaleFactor(0.5).lineLimit(1)
            }
            .padding(4)
        }
    }
}
