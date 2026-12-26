import SwiftUI

enum Mode: String, CaseIterable, Identifiable {
    case metro = "Métro"
    case tram = "Tram"
    case bus = "Bus"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .metro: "tram.fill.tunnel"
        case .tram: "tram.fill"
        case .bus: "bus.fill"
        }
    }

    init(line: String) {
        if ["A", "B", "C", "D", "F1", "F2"].contains(line) {
            self = .metro
        } else if line.count == 2, line.hasPrefix("T"), Int(line.dropFirst()) != nil {
            // Un seul chiffre : T36 est un bus.
            self = .tram
        } else {
            self = .bus
        }
    }
}

/// Un arrêt + une ligne + un sens : tout ce qu'il faut pour savoir quoi afficher.
struct StopChoice: Codable, Hashable, Identifiable {
    let stopID: Int
    let name: String
    let city: String
    let line: String
    let way: String
    /// Terminus publié par TCL pour ce sens (« Saint-Priest Bel Air »).
    var direction: String?

    // Le terminus peut arriver plus tard : il ne change pas l'identité de l'arrêt.
    static func == (left: Self, right: Self) -> Bool { left.id == right.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    var id: String { "\(stopID)-\(line)-\(way)" }
    var mode: Mode { Mode(line: line) }

    var color: Color { LineColor(line: line).background }
    /// Couleur du texte posé sur `color`.
    var textColor: Color { LineColor(line: line).foreground }
}

/// Derniers passages connus d'un arrêt.
struct Board: Codable {
    let departures: [Departure]
    let updatedAt: Date

    /// Au-delà, les horaires viennent d'une ancienne ouverture : ils ne prouvent plus l'absence de passage.
    func isFresh(at now: Date) -> Bool { now.timeIntervalSince(updatedAt) < 90 }

    func upcoming(at now: Date) -> [Departure] {
        // Un véhicule suivi en direct reste affiché après son heure tant que TCL l'annonce,
        // à condition que les données soient récentes, et 3 minutes au plus.
        let isFresh = isFresh(at: now)
        return Array(departures.filter {
            let limit: TimeInterval = $0.isRealtime && isFresh ? 180 : 20
            return $0.time > now.addingTimeInterval(-limit)
        }.prefix(2))
    }
}

struct Departure: Codable, Hashable {
    let direction: String
    let time: Date
    let isRealtime: Bool

    /// Arrondi vers le haut, comme les panneaux TCL : 2 min 10 s donne 3.
    func minutes(from now: Date) -> Int {
        max(0, Int((time.timeIntervalSince(now) / 60).rounded(.up)))
    }

    func isImminent(at now: Date) -> Bool { time.timeIntervalSince(now) < 60 }
}

/// Perturbation annoncée sur une ligne (grève, travaux, déviation).
struct LineAlert: Codable, Hashable {
    let line: String
    let title: String
    let message: String
    let start: Date
    let end: Date
}

enum LineCode {
    /// L'API suffixe certaines lignes par « A » (ex. « 96A » pour la ligne 96).
    static func normalized(_ raw: String) -> String {
        let code = raw.trimmingCharacters(in: .whitespaces).uppercased()
        guard code.count > 1, code.hasSuffix("A"),
              let previous = code.dropLast().last, previous.isNumber else { return code }
        return String(code.dropLast())
    }
}
