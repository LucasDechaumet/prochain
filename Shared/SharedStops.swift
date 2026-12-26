import Foundation

/// Un arrêt suivi, avec sa dernière destination connue (« Meyzieu Z.i. »).
struct SharedStop: Codable, Hashable {
    let stop: StopChoice
    let direction: String?

    var subtitle: String {
        if let direction, !direction.isEmpty { return "vers \(direction)" }
        return stop.city
    }
}

/// Liste des arrêts suivis, écrite par l'app et lue par le widget.
enum SharedStops {
    private static let key = "followedStops"
    static var defaults: UserDefaults? { UserDefaults(suiteName: "group.com.lucas.prochain") }

    static func load() -> [SharedStop] {
        guard let data = defaults?.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([SharedStop].self, from: data)) ?? []
    }

    static func save(_ stops: [SharedStop]) {
        guard let data = try? JSONEncoder().encode(stops) else { return }
        defaults?.set(data, forKey: key)
    }
}

/// Lien du widget vers un arrêt dans l'app.
enum StopLink {
    static func url(for stop: StopChoice) -> URL? {
        var components = URLComponents()
        components.scheme = "prochain"
        components.host = "stop"
        components.queryItems = [URLQueryItem(name: "id", value: stop.id)]
        return components.url
    }

    static func stopID(from url: URL) -> String? {
        guard url.scheme == "prochain", url.host() == "stop" else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "id" }?.value
    }
}
