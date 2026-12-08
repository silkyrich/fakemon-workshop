import SwiftUI

enum Element: String, CaseIterable, Codable, Sendable {
    case grove = "Grove", flame = "Flame", tide = "Tide", storm = "Storm", cosmic = "Cosmic"

    var symbol: String {
        switch self {
        case .grove: "leaf.fill"
        case .flame: "flame.fill"
        case .tide: "water.waves"
        case .storm: "bolt.fill"
        case .cosmic: "moon.stars.fill"
        }
    }

    var atmosphere: [Color] {
        switch self {
        case .grove: [Color(red: 0.09, green: 0.29, blue: 0.36), Color(red: 0.03, green: 0.17, blue: 0.14)]
        case .flame: [Color(red: 0.49, green: 0.24, blue: 0.19), Color(red: 0.22, green: 0.07, blue: 0.13)]
        case .tide: [Color(red: 0.12, green: 0.36, blue: 0.44), Color(red: 0.05, green: 0.15, blue: 0.30)]
        case .storm: [Color.indigo.opacity(0.84), Color(red: 0.12, green: 0.08, blue: 0.30)]
        case .cosmic: [Color(red: 0.32, green: 0.19, blue: 0.47), Color(red: 0.12, green: 0.06, blue: 0.27)]
        }
    }
}

enum CreatureColour: String, CaseIterable, Codable, Sendable {
    case fern = "Fern", gold = "Gold", ember = "Ember", coral = "Coral", mist = "Mist"
    case tide = "Tide", iris = "Iris", cloud = "Cloud", slate = "Slate", sand = "Sand"

    var paint: Color {
        switch self {
        case .fern: Color(red: 0.50, green: 0.78, blue: 0.48)
        case .gold: Color(red: 0.99, green: 0.84, blue: 0.47)
        case .ember: Color(red: 0.97, green: 0.51, blue: 0.38)
        case .coral: Color(red: 0.95, green: 0.59, blue: 0.68)
        case .mist: Color(red: 0.61, green: 0.89, blue: 0.82)
        case .tide: Color(red: 0.36, green: 0.66, blue: 0.91)
        case .iris: Color(red: 0.70, green: 0.63, blue: 0.97)
        case .cloud: Color(red: 0.90, green: 0.94, blue: 0.98)
        case .slate: Color(red: 0.45, green: 0.50, blue: 0.68)
        case .sand: Color(red: 0.80, green: 0.66, blue: 0.48)
        }
    }
}

enum Part: String, CaseIterable, Codable, Sendable {
    case body, head, eyes, mouth, tail, pattern

    var label: String {
        switch self {
        case .head: "Crest"
        case .mouth: "Face"
        case .pattern: "Markings"
        default: rawValue.capitalized
        }
    }

    var options: [String] {
        switch self {
        case .body: ["blob", "round", "tall", "bean", "pear"]
        case .head: ["none", "ears", "horns", "leaf", "fin", "antennae"]
        case .eyes: ["dot", "big", "sleepy", "star"]
        case .mouth: ["smile", "open", "fang", "cat"]
        case .tail: ["none", "curl", "fintail", "bolt", "fluff"]
        case .pattern: ["none", "belly", "spots", "stripes"]
        }
    }

    func label(for value: String) -> String {
        switch value {
        case "blob": "Bud"
        case "tall": "Tower"
        case "bean": "Sprout"
        case "pear": "Pod"
        case "dot": "Bright"
        case "big": "Wide"
        case "antennae": "Feelers"
        case "fintail": "Fin"
        case "cat": "Grin"
        default: value.capitalized
        }
    }
}

struct Design: Codable, Equatable, Sendable {
    var type: Element = .grove
    var colours: [CreatureColour] = [.fern, .gold]
    var parts = ["body": "bean", "head": "horns", "eyes": "big", "mouth": "fang", "tail": "fluff", "pattern": "spots"]

    var isValid: Bool {
        colours.count == 2 && Part.allCases.allSatisfy { part in
            parts[part.rawValue].map(part.options.contains) ?? false
        }
    }
}

enum Growth: Int, Codable, Sendable {
    case hatchling, vanguard, champion

    var title: String { String(describing: self).capitalized }
    var cost: Int? {
        switch self {
        case .hatchling: 15
        case .vanguard: 30
        case .champion: nil
        }
    }

    var next: Growth? { Growth(rawValue: rawValue + 1) }
}

struct Creature: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var name = "Bramblefin"
    var design = Design()
    var stage: Growth = .hatchling
    var portrait: String?
    var presentation: URL?

    var cleanName: String { name.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    var hasValidName: Bool {
        let name = cleanName
        return (2...24).contains(name.count) &&
            name.range(of: #"^[\p{L}\p{N}][\p{L}\p{M}\p{N} ’'-]*$"#, options: .regularExpression) != nil
    }

    mutating func updateDesign(_ design: Design) {
        guard self.design != design, design.isValid else { return }
        self.design = design
        portrait = nil
        presentation = nil
    }
}

enum ArtStyle: String, CaseIterable, Identifiable {
    case animated, field, card
    var id: String { rawValue }
    var title: String {
        switch self {
        case .animated: "Animated adventure"
        case .field: "Field guide painting"
        case .card: "Collectible card"
        }
    }
}

enum IdeaGoal: String, CaseIterable, Identifiable {
    case dragon, element, heroic, surprise
    var id: String { rawValue }
    var title: String {
        switch self {
        case .dragon: "Make it more dragon-like"
        case .element: "Bring out its element"
        case .heroic: "Make it look heroic"
        case .surprise: "Surprise me"
        }
    }
}
