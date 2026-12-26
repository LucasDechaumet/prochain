import SwiftUI

struct HomeView: View {
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSettings = false

    private struct RefreshKey: Equatable {
        let stop: StopChoice?
        let connected: Bool
        let active: Bool
    }

    var body: some View {
        Group {
            if store.isReady {
                pages
            } else {
                ContentUnavailableView {
                    Label(store.hasAccount ? "Choisis tes arrêts" : "Connecte-toi", systemImage: "tram.fill")
                } description: {
                    Text("Ajoute ton compte Data Grand Lyon et les arrêts à suivre.")
                } actions: {
                    Button("Configurer") { showSettings = true }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        // Fixe pendant le swipe, sur la même ligne que l'arrêt.
        .overlay(alignment: .topTrailing) {
            SettingsButton { showSettings = true }
                .padding(.trailing, 20)
                .padding(.top, 8)
        }
        .onOpenURL { url in
            showSettings = false
            store.open(url)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        // Interroge l'arrêt affiché, seulement quand l'app est à l'écran.
        // Changer de page relance la tâche, donc met à jour tout de suite.
        .task(id: RefreshKey(
            stop: store.selectedStop,
            connected: store.hasAccount,
            active: scenePhase == .active && !showSettings
        )) {
            guard scenePhase == .active, !showSettings, let stop = store.selectedStop else { return }
            while !Task.isCancelled {
                await store.refresh(stop)
                await store.refreshAlerts()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    private var pages: some View {
        TabView(selection: Binding(
            get: { store.selectedStop?.id ?? "" },
            set: { store.selectedID = $0 }
        )) {
            ForEach(store.stops) { stop in
                TimelineView(.periodic(from: .now, by: 5)) { context in
                    page(stop, now: context.date)
                }
                .tag(stop.id)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .automatic))
        .indexViewStyle(.page(backgroundDisplayMode: .always))
    }

    private func page(_ stop: StopChoice, now: Date) -> some View {
        let board = store.boards[stop.id]
        let error = store.errors[stop.id]
        let next = board?.upcoming(at: now) ?? []
        return VStack(spacing: 0) {
            header(stop, direction: next.first?.direction ?? store.direction(of: stop))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 20)
                .padding(.trailing, 20 + SettingsButton.size + 12)
                .padding(.top, 8)
            departures(stop, board: board, next: next, error: error, now: now)
        }
    }

    private func departures(
        _ stop: StopChoice, board: Board?, next: [Departure], error: String?, now: Date
    ) -> some View {
        // Sans réponse récente ni erreur, la demande est en cours : on ne conclut rien.
        let isLoading = error == nil && board?.isFresh(at: now) != true
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(store.alerts(for: stop, at: now), id: \.self) { alert in
                    AlertCard(alert: alert, now: now)
                }
                if let first = next.first {
                    DepartureCard(title: "Prochain", departure: first, now: now, stop: stop, isMain: true)
                } else if isLoading {
                    DepartureSkeleton(title: "Prochain", stop: stop, isMain: true)
                }
                if next.count > 1 {
                    DepartureCard(title: "Suivant", departure: next[1], now: now, stop: stop, isMain: false)
                } else if isLoading {
                    DepartureSkeleton(title: "Suivant", stop: stop, isMain: false)
                }
                if next.isEmpty, error == nil, !isLoading {
                    ContentUnavailableView("Aucun passage annoncé", systemImage: "moon.zzz")
                }

                if let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                }
                if let board, !(isLoading && next.isEmpty) {
                    Text("Mis à jour à \(board.updatedAt.formatted(date: .omitted, time: .standard))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(20)
            .padding(.bottom, 40)
        }
        .refreshable { await Task { await store.refresh(stop) }.value }
    }

    private func header(_ stop: StopChoice, direction: String?) -> some View {
        HStack(spacing: 14) {
            LineBadge(stop: stop)
            VStack(alignment: .leading, spacing: 2) {
                Text(stop.name)
                    .font(.title2.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let direction, !direction.isEmpty {
                    Text("vers \(direction)")
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct SettingsButton: View {
    static let size: CGFloat = 48
    let action: () -> Void

    var body: some View {
        let button = Button(action: action) {
            Image(systemName: "gearshape")
                .font(.title3)
                .foregroundStyle(.primary)
                .frame(width: Self.size, height: Self.size)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Réglages")

        if #available(iOS 26, *) {
            button.glassEffect(.regular.interactive(), in: .circle)
        } else {
            button.background(.regularMaterial, in: .circle)
        }
    }
}

struct LineBadge: View {
    let stop: StopChoice

    var body: some View {
        Text(stop.line)
            .font(.headline.bold())
            .foregroundStyle(stop.textColor)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 8)
            .frame(minWidth: 48, minHeight: 48)
            .background(stop.color.gradient, in: .rect(cornerRadius: 14))
            .accessibilityLabel("\(stop.mode.rawValue) \(stop.line)")
    }
}

struct DepartureCard: View {
    let title: String
    let departure: Departure
    let now: Date
    let stop: StopChoice
    let isMain: Bool

    private var minutes: Int { departure.minutes(from: now) }

    /// Sans suivi en direct, TCL ne donne que l'horaire de la fiche : jamais « Imminent ».
    private var wait: String {
        guard departure.isRealtime else { return "≈ \(minutes) min" }
        if departure.time < now { return "En approche" }
        return departure.isImminent(at: now) ? "Imminent" : "\(minutes) min"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Text(departure.time.formatted(date: .omitted, time: .shortened))
                    .font(.headline.monospacedDigit())
            }
            .opacity(0.8)

            Text(wait)
                .font(.system(size: isMain ? 84 : 48, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .animation(.snappy, value: minutes)

            if !departure.isRealtime {
                Text("Horaire prévu, pas suivi en direct")
                    .font(.subheadline)
                    .opacity(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .foregroundStyle(isMain ? AnyShapeStyle(stop.textColor) : AnyShapeStyle(.primary))
        .background(
            isMain ? AnyShapeStyle(stop.color.gradient) : AnyShapeStyle(Color(.secondarySystemBackground)),
            in: .rect(cornerRadius: 28)
        )
        .accessibilityElement(children: .combine)
    }
}
