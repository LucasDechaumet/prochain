import SwiftUI

struct StopPicker: View {
    @Environment(Store.self) private var store

    @State private var mode: Mode = .metro
    @State private var search = ""
    @State private var all: [Entry] = []
    @State private var failed = false
    @State private var attempt = 0

    private struct Entry: Identifiable {
        let stop: StopChoice
        let mode: Mode
        let words: [String]
        var id: String { stop.id }
    }

    private var results: [Entry] {
        let terms = Self.words(search)
        let matches = all.lazy.filter { entry in
            entry.mode == mode && terms.allSatisfy { term in
                entry.words.contains { $0.hasPrefix(term) }
            }
        }
        return Array(matches.prefix(150))
    }

    var body: some View {
        List {
            Picker("Transport", selection: $mode) {
                ForEach(Mode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .listRowSeparator(.hidden)

            if all.isEmpty {
                if failed {
                    Button("Liste indisponible. Réessayer") { attempt += 1 }
                } else {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Chargement des arrêts")
                    }
                }
            } else {
                let found = results
                if found.isEmpty {
                    ContentUnavailableView.search(text: search)
                        .listRowSeparator(.hidden)
                }
                ForEach(found) { entry in
                    Button {
                        store.toggle(entry.stop)
                    } label: {
                        HStack {
                            StopRowView(stop: entry.stop)
                            Spacer()
                            if store.stops.contains(entry.stop) {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Ajouter des arrêts")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
            text: $search,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Arrêt, ligne ou ville"
        )
        .autocorrectionDisabled()
        .task(id: attempt) { await load() }
    }

    private func load() async {
        if let current = store.stops.last, attempt == 0 { mode = current.mode }
        failed = false
        do {
            let stops = try await StopCatalog.load()
            all = await Task.detached {
                stops.map {
                    Entry(stop: $0, mode: $0.mode, words: Self.words("\($0.line) \($0.name) \($0.city)"))
                }
            }.value
        } catch {
            failed = !Task.isCancelled
        }
    }

    /// « Part-Dieu » devient ["part", "dieu"], sans accents ni majuscules.
    nonisolated private static func words(_ text: String) -> [String] {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }
}
