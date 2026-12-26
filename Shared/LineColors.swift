import SwiftUI

/// Couleurs officielles TCL, issues des jeux de données « lignes » de Data Grand Lyon (décembre 2026).
/// Gris : lignes publiées sans vraie couleur.
struct LineColor {
    private let rgb: Int

    init(line: String) {
        // Toutes les lignes scolaires Junior Direct partagent la même couleur.
        rgb = line.hasPrefix("JD") ? 0x17297B : Self.byLine[line] ?? 0xE2001A
    }

    var background: Color {
        Color(red: channel(16), green: channel(8), blue: channel(0))
    }

    /// Noir sur les couleurs claires (jaune, citron, rose pâle), blanc ailleurs.
    var foreground: Color {
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(channel(16)) + 0.7152 * linear(channel(8)) + 0.0722 * linear(channel(0))
        return luminance > 0.35 ? .black : .white
    }

    private func channel(_ shift: Int) -> Double {
        Double((rgb >> shift) & 0xFF) / 255
    }

    private static let byLine: [String: Int] = {
        var result: [String: Int] = [:]
        for (rgb, lines) in groups {
            for line in lines.split(separator: " ") { result[String(line)] = rgb }
        }
        return result
    }()

    private static let groups: [(Int, String)] = [
        (0x836C77, "C20 79 102 114"),
        (0x00336A, "C24 64 71 103"),
        (0xF191A4, "104 219 241"),
        (0x009E3D, "BRMD C23 D 52 55 89 97 122 139 140 153 245 104B"),
        (0x6BA230, "C27 T2 32 34 105 135 142 156 213 215 235 240 106EX"),
        (0x312783, "33 106 136"),
        (0xEC6608, "BRMC C C5 C205 N186 T5 40 107 111 123 126 131 155 211 239"),
        (0xBCA3CE, "C22 35 70 108 138 154"),
        (0xF191A3, "C14 T6 82 86 109"),
        (0x0075BF, "B BRMB C201 PL2 37 62 110 152"),
        (0x6E8997, "36 87 150 164 218 222 110EX"),
        (0x83C491, "C6 38 76 112 141 143 147"),
        (0x6E6E73, "A32 A71 BRF2 BRT1 T36 113"),
        (0x662483, "BRT4 C8 T4 31 66 69 78 115 132 161 236"),
        (0xF59C00, "BR60 C203 C20EX 60 81 116 120 146"),
        (0x80682E, "C22EX TB12 46 84 117 128"),
        (0x006F9E, "F2 85 118 148"),
        (0xC88817, "C9 50 88 119 149 151"),
        (0xE50069, "C2 41 93 121 165"),
        (0x00A3A6, "BRT3 C18 PL3 T3 54 90 124 134"),
        (0xE8308A, "A PL4 57 72 125"),
        (0x992358, "BRF1 F1 PL1 T7 59 96 127 216 230"),
        (0x2699D6, "C26 C204 49 68 130 204 212 214 237 248 285 99EX"),
        (0x004F9F, "C1 T1 39 77 133 243"),
        (0xFDC300, "C25 C200 TB11 45 137 144 231 232 247"),
        (0xD682B5, "C10 43 80 145"),
        (0xD3D800, "C15 44 61 98 217 220"),
        (0xE5007D, "265"),
        (0x9F9825, "52EX 89EX"),
        (0x0099BC, "C12 C21 63"),
        (0xC57E65, "C16 65"),
        (0xC20344, "C13 67"),
        (0x3F4E55, "C17 95 98EX"),
        (0xE2001A, "BRRX"),
        (0x83C492, "C202"),
    ]
}
