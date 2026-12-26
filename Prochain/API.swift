import Foundation

enum APIError: LocalizedError {
    case badCredentials
    case noAccess
    case server(Int)
    case unreadable
    case lineNotFound(String, [String])

    var errorDescription: String? {
        switch self {
        case .badCredentials:
            "Identifiants refusés. Utilise le mot de passe de la plateforme data, pas celui de GrandLyon Connect."
        case .noAccess:
            "Ton compte n'a pas accès aux prochains passages. Demande l'accès sur Data Grand Lyon."
        case .server(let code):
            "Data Grand Lyon a répondu avec une erreur \(code)."
        case .unreadable:
            "Réponse illisible de Data Grand Lyon."
        case .lineNotFound(let line, let others):
            "Aucun passage annoncé pour \(line). Lignes annoncées ici : \(others.joined(separator: ", "))."
        }
    }
}

enum API {
    private static let base = "https://data.grandlyon.com/fr/datapusher/ws/rdata/"

    // MARK: Connexion

    /// Lit une seule ligne de la table protégée : échoue si le compte est refusé.
    static func checkAccount(login: String, password: String) async throws {
        let _: [PassageRow] = try await fetch(
            table: "tcl_sytral.tclpassagearret",
            query: ["maxfeatures": "1"],
            credentials: (login, password)
        )
    }

    // MARK: Prochains passages

    static func departures(for stop: StopChoice, login: String, password: String) async throws -> [Departure] {
        let rows: [PassageRow] = try await fetch(
            table: "tcl_sytral.tclpassagearret",
            query: ["field": "id", "value": String(stop.stopID), "maxfeatures": "-1"],
            credentials: (login, password)
        )

        let formatter = dateFormatter()

        // On écarte les véhicules qui finissent leur course ici.
        let boardable = rows.filter {
            $0.id.value == stop.stopID && $0.idtarretdestination?.value != stop.stopID
        }
        let wanted = LineCode.normalized(stop.line)
        let matching = boardable.filter { LineCode.normalized($0.ligne) == wanted }

        if matching.isEmpty, !boardable.isEmpty {
            let others = Set(boardable.map { LineCode.normalized($0.ligne) }).sorted()
            throw APIError.lineNotFound(stop.line, others)
        }

        return matching
            .compactMap { row -> Departure? in
                guard let time = formatter.date(from: String(row.heurepassage.prefix(19))) else { return nil }
                return Departure(direction: row.direction ?? "", time: time, isRealtime: row.type == "E")
            }
            .sorted { $0.time < $1.time }
    }

    // MARK: Perturbations

    static func alerts(login: String, password: String) async throws -> [LineAlert] {
        let rows: [AlertRow] = try await fetch(
            table: "tcl_sytral.tclalertetrafic_2",
            query: ["maxfeatures": "-1"],
            credentials: (login, password)
        )
        let formatter = dateFormatter()
        return rows.compactMap { row in
            // OTHER_EFFECT : simples informations (tarifs, renforts), pas des perturbations.
            guard row.typeseverite != "OTHER_EFFECT", let line = row.ligne_cli,
                  let start = formatter.date(from: String(row.debut.prefix(19))) else { return nil }
            let end = row.fin.flatMap { formatter.date(from: String($0.prefix(19))) }
            return LineAlert(
                line: LineCode.normalized(line),
                title: tidy(row.titre ?? "Perturbation").trimmingCharacters(in: CharacterSet(charactersIn: " -")),
                message: tidy(row.message ?? ""),
                start: start,
                end: end ?? .distantFuture
            )
        }
    }

    /// Les messages contiennent des tabulations et des espaces en double.
    private static func tidy(_ text: String) -> String {
        text.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }

    private static func dateFormatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Europe/Paris")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }

    // MARK: Arrêts (données publiques, sans compte)

    static func stops() async throws -> [StopChoice] {
        let rows: [StopRow] = try await fetch(
            table: "tcl_sytral.tclarret",
            query: ["maxfeatures": "-1"],
            credentials: nil
        )
        var seen = Set<String>()
        var choices: [StopChoice] = []
        for row in rows {
            // « C13:R,38:A » : une ligne et un sens par élément.
            for item in (row.desserte ?? "").split(separator: ",") {
                let parts = item.split(separator: ":")
                guard let code = parts.first else { continue }
                let choice = StopChoice(
                    stopID: row.id.value,
                    name: row.nom,
                    city: row.commune ?? "",
                    line: LineCode.normalized(String(code)),
                    way: parts.count > 1 ? String(parts[1]) : ""
                )
                if seen.insert(choice.id).inserted { choices.append(choice) }
            }
        }
        return choices.sorted {
            if $0.name != $1.name {
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
            if $0.line != $1.line {
                return $0.line.localizedStandardCompare($1.line) == .orderedAscending
            }
            return $0.way < $1.way
        }
    }

    // MARK: Terminus (données publiques, sans compte)

    /// Terminus de chaque ligne dans chaque sens, sous la clé « T2-A ».
    static func directions() async throws -> [String: String] {
        async let tram = lines("tcllignetram")
        async let metro = lines("tcllignemf")
        async let bus = lines("tcllignebus")
        let rows = try await tram + metro + bus

        var names: [String: [String]] = [:]
        // Les tracés de travaux (TVX) ne servent que si la ligne n'a rien d'autre.
        for worksOnly in [false, true] {
            let known = Set(names.keys)
            for row in rows where (row.type_trace == "TVX") == worksOnly {
                guard let way = row.sens?.first,
                      let name = row.nom_destination?.trimmingCharacters(in: CharacterSet(charactersIn: " .")),
                      !name.isEmpty else { continue }
                let key = directionKey(line: LineCode.normalized(row.ligne), way: String(way))
                if known.contains(key) || names[key, default: []].contains(name) { continue }
                names[key, default: []].append(name)
            }
        }
        return names.mapValues { $0.joined(separator: " / ") }
    }

    static func directionKey(line: String, way: String) -> String { "\(line)-\(way)" }

    private static func lines(_ table: String) async throws -> [LineRow] {
        var components = URLComponents(string: "https://data.grandlyon.com/geoserver/sytral/ows")
        components?.queryItems = [
            URLQueryItem(name: "SERVICE", value: "WFS"),
            URLQueryItem(name: "VERSION", value: "2.0.0"),
            URLQueryItem(name: "request", value: "GetFeature"),
            URLQueryItem(name: "outputFormat", value: "application/json"),
            URLQueryItem(name: "typename", value: "sytral:tcl_sytral.\(table)_2_0_0"),
            URLQueryItem(name: "propertyName", value: "ligne,sens,type_trace,nom_destination"),
            URLQueryItem(name: "sortBy", value: "gid"),
        ]
        guard let url = components?.url else { throw APIError.unreadable }
        let (data, response) = try await URLSession.shared.data(from: url)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw APIError.server(code) }
        guard let page = try? JSONDecoder().decode(LinePage.self, from: data) else { throw APIError.unreadable }
        return page.features.map(\.properties)
    }

    // MARK: Réseau

    private static func fetch<Row: Decodable>(
        table: String,
        query: [String: String],
        credentials: (login: String, password: String)?
    ) async throws -> [Row] {
        guard var components = URLComponents(string: base + table + "/all.json") else {
            throw APIError.unreadable
        }
        components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = components.url else { throw APIError.unreadable }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        if let credentials {
            let token = Data("\(credentials.login):\(credentials.password)".utf8).base64EncodedString()
            request.setValue("Basic \(token)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: break
        case 401: throw APIError.badCredentials
        case 403: throw APIError.noAccess
        case let code: throw APIError.server(code)
        }
        guard let page = try? JSONDecoder().decode(Page<Row>.self, from: data) else {
            throw APIError.unreadable
        }
        return page.values
    }
}

// MARK: Format JSON

private struct Page<Row: Decodable>: Decodable {
    let values: [Row]
}

private struct PassageRow: Decodable {
    let id: FlexibleInt
    let ligne: String
    let direction: String?
    let heurepassage: String
    let type: String?
    let idtarretdestination: FlexibleInt?
}

private struct LinePage: Decodable {
    struct Feature: Decodable { let properties: LineRow }
    let features: [Feature]
}

private struct LineRow: Decodable {
    let ligne: String
    let sens: String?
    let type_trace: String?
    let nom_destination: String?
}

private struct AlertRow: Decodable {
    let ligne_cli: String?
    let titre: String?
    let message: String?
    let debut: String
    let fin: String?
    let typeseverite: String?
}

private struct StopRow: Decodable {
    let id: FlexibleInt
    let nom: String
    let commune: String?
    let desserte: String?
}

/// Accepte 1700 comme "1700".
private struct FlexibleInt: Decodable {
    let value: Int

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Int.self) {
            value = number
        } else if let number = Int(try container.decode(String.self)) {
            value = number
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Entier attendu")
        }
    }
}
