import SwiftUI

struct Category: Codable, Hashable, Identifiable {
    enum Hue: String, CaseIterable {
        case rose, blue, green, orange, purple

        var color: Color {
            switch self {
            case .rose: return .pink
            case .blue: return .blue
            case .green: return .green
            case .orange: return .orange
            case .purple: return .purple
            }
        }
    }

    static let read = Category(id: "Почитать")
    static let watch = Category(id: "Посмотреть")
    static let doIt = Category(id: "Сделать")
    static let idea = Category(id: "Идея")
    static let builtIn: [Category] = [.read, .watch, .doIt, .idea]

    let id: String

    init(id: String) { self.id = id }

    init(name: String, hue: Hue) { id = "custom:\(hue.rawValue):\(name)" }

    var label: String {
        switch self {
        case .read: return "Read"
        case .watch: return "Watch"
        case .doIt: return "Do"
        case .idea: return "Idea"
        default: return id.split(separator: ":", maxSplits: 2).dropFirst(2).first.map(String.init) ?? id
        }
    }

    var color: Color {
        switch self {
        case .read: return .blue
        case .watch: return .purple
        case .doIt: return .orange
        case .idea: return .pink
        default:
            return (id.split(separator: ":", maxSplits: 2).dropFirst().first
                .flatMap { Hue(rawValue: String($0)) } ?? .rose).color
        }
    }

    init(from decoder: Decoder) throws {
        id = try decoder.singleValueContainer().decode(String.self)
    }

    func encode(to encoder: Encoder) throws {
        var value = encoder.singleValueContainer()
        try value.encode(id)
    }
}
