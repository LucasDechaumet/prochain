import Foundation
import Observation
import SwiftUI
import WidgetKit

struct ConnectionError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

@MainActor
@Observable
final class Store {
    private(set) var login: String = UserDefaults.standard.string(forKey: "login") ?? ""
    private(set) var password: String = Keychain.read()

    private(set) var stops: [StopChoice] = Store.loadStops() {
        didSet {
            Store.save(stops, "stops")
            shareWithWidget()
        }
    }
    /// L'arrêt affiché : l'app se rouvre dessus.
    var selectedID: String? = UserDefaults.standard.string(forKey: "selectedID") {
        didSet { UserDefaults.standard.set(selectedID, forKey: "selectedID") }
    }

    // Les derniers passages sont gardés : l'app s'ouvre avec un résultat, puis se met à jour.
    private(set) var boards: [String: Board] = Store.load("boards") ?? [:] {
        didSet {
            Store.save(boards, "boards")
            shareWithWidget()
        }
    }
    private(set) var errors: [String: String] = [:]
    private var alerts: [LineAlert] = []
    private var alertsUpdatedAt = Date.distantPast

    var hasAccount: Bool { !login.isEmpty && !password.isEmpty }
    var isReady: Bool { hasAccount && !stops.isEmpty }
    var selectedStop: StopChoice? { stops.first { $0.id == selectedID } ?? stops.first }

    init() {
        shareWithWidget()
        if stops.contains(where: { $0.direction == nil }) {
            Task { if let all = try? await StopCatalog.load() { fillDirections(from: all) } }
        }
    }

    /// Direction annoncée en direct, sinon le terminus publié par TCL.
    func direction(of stop: StopChoice) -> String? {
        let live = boards[stop.id]?.departures.first?.direction ?? ""
        return live.isEmpty ? stop.direction : live
    }

    /// Complète les arrêts choisis avant que l'app connaisse les terminus.
    private func fillDirections(from all: [StopChoice]) {
        let known = Dictionary(all.map { ($0.id, $0.direction) }, uniquingKeysWith: { first, _ in first })
        var updated = stops
        for index in updated.indices where updated[index].direction == nil {
            updated[index].direction = known[updated[index].id] ?? nil
        }
        if updated.map(\.direction) != stops.map(\.direction) { stops = updated }
    }

    /// Donne au widget les arrêts suivis et leur destination ; ne le recharge que si ça change.
    private func shareWithWidget() {
        let previous = SharedStops.load()
        let current = stops.map { stop in
            SharedStop(
                stop: stop,
                direction: boards[stop.id]?.departures.first?.direction
                    ?? previous.first { $0.stop == stop }?.direction
                    ?? stop.direction
            )
        }
        guard current != previous else { return }
        SharedStops.save(current)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Affiche l'arrêt demandé par le widget, s'il est toujours suivi.
    func open(_ url: URL) {
        guard let id = StopLink.stopID(from: url), stops.contains(where: { $0.id == id }) else { return }
        selectedID = id
    }

    // MARK: Compte

    /// N'enregistre le compte que si Data Grand Lyon l'accepte.
    func connect(login: String, password: String) async throws {
        let user = login.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try await API.checkAccount(login: user, password: password)
        } catch {
            throw ConnectionError(message: Store.message(for: error))
        }
        UserDefaults.standard.set(user, forKey: "login")
        Keychain.save(password)
        self.login = user
        self.password = password
        errors = [:]
    }

    func disconnect() {
        Keychain.save("")
        password = ""
        errors = [:]
    }

    // MARK: Arrêts suivis

    func toggle(_ stop: StopChoice) {
        if let index = stops.firstIndex(of: stop) {
            removeStops(at: IndexSet(integer: index))
        } else {
            stops.append(stop)
        }
    }

    func removeStops(at offsets: IndexSet) {
        for index in offsets {
            boards[stops[index].id] = nil
            errors[stops[index].id] = nil
        }
        stops.remove(atOffsets: offsets)
        if !stops.contains(where: { $0.id == selectedID }) { selectedID = stops.first?.id }
    }

    func moveStops(from source: IndexSet, to destination: Int) {
        stops.move(fromOffsets: source, toOffset: destination)
    }

    // MARK: Passages

    func refresh(_ stop: StopChoice) async {
        guard hasAccount else { return }
        do {
            let result = try await API.departures(for: stop, login: login, password: password)
            guard stops.contains(stop) else { return }
            boards[stop.id] = Board(departures: result, updatedAt: .now)
            errors[stop.id] = nil
        } catch {
            guard !Task.isCancelled, stops.contains(stop) else { return }
            errors[stop.id] = Store.message(for: error)
        }
    }

    // MARK: Perturbations

    /// En cours, puis celles qui commencent dans les 24 heures.
    func alerts(for stop: StopChoice, at now: Date) -> [LineAlert] {
        var seen = Set<String>()
        return alerts
            .filter { $0.line == stop.line && $0.end > now && $0.start < now.addingTimeInterval(86_400) }
            .sorted { $0.start < $1.start }
            // La même alerte revient pour chaque période de travaux.
            .filter { seen.insert($0.title + $0.message).inserted }
    }

    /// Elles changent peu : une lecture toutes les 5 minutes suffit. En cas d'échec, on garde les dernières.
    func refreshAlerts() async {
        guard hasAccount, alertsUpdatedAt.timeIntervalSinceNow < -300 else { return }
        guard let result = try? await API.alerts(login: login, password: password) else { return }
        alerts = result
        alertsUpdatedAt = .now
    }

    private static func message(for error: Error) -> String {
        error is URLError
            ? "Pas de réponse de Data Grand Lyon. Vérifie ta connexion."
            : error.localizedDescription
    }

    // MARK: Stockage local

    private static func loadStops() -> [StopChoice] {
        if let stops: [StopChoice] = load("stops") { return stops }
        // Première version : un seul arrêt, sous la clé « stop ».
        let single: StopChoice? = load("stop")
        return single.map { [$0] } ?? []
    }

    private static func load<Value: Decodable>(_ key: String) -> Value? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    private static func save<Value: Encodable>(_ value: Value?, _ key: String) {
        let data = value.flatMap { try? JSONEncoder().encode($0) }
        UserDefaults.standard.set(data, forKey: key)
    }
}

/// Liste des arrêts, téléchargée une fois puis gardée 30 jours.
enum StopCatalog {
    private static var file: URL {
        URL.cachesDirectory.appending(path: "arrets-terminus.json")
    }

    static func load() async throws -> [StopChoice] {
        let modified = try? FileManager.default
            .attributesOfItem(atPath: file.path())[.modificationDate] as? Date
        if let modified, modified.timeIntervalSinceNow > -30 * 86_400,
           let data = try? Data(contentsOf: file),
           let stops = try? JSONDecoder().decode([StopChoice].self, from: data) {
            return stops
        }
        async let directions = try? API.directions()
        var stops = try await API.stops()
        // Sans les terminus, la liste reste utilisable mais n'est pas gardée.
        guard let names = await directions else { return stops }
        for index in stops.indices {
            stops[index].direction = names[API.directionKey(line: stops[index].line, way: stops[index].way)]
        }
        try? JSONEncoder().encode(stops).write(to: file)
        return stops
    }
}
