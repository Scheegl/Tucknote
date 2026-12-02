import Foundation

enum SearchScope: String, CaseIterable {
    case all = "All"
    case inbox = "Inbox"
    case archive = "Archive"
    case pinned = "Pinned"

    func includes(_ entry: Entry, at date: Date = Date()) -> Bool {
        switch self {
        case .all: return true
        case .inbox: return entry.isActive(at: date)
        case .archive: return entry.status == .archived
        case .pinned: return entry.pinned
        }
    }
}

extension Entry {
    static func displayOrder(_ left: Entry, _ right: Entry) -> Bool {
        if left.pinned != right.pinned { return left.pinned }
        if left.createdAt != right.createdAt { return left.createdAt < right.createdAt }
        return left.id.uuidString < right.id.uuidString
    }

    func matches(_ words: [String]) -> Bool {
        guard !words.isEmpty else { return true }
        let fields = [title, url?.absoluteString, siteTag, linkDescription, note, category?.label]
            .compactMap { $0 }
        return words.allSatisfy { word in fields.contains { $0.localizedStandardContains(word) } }
    }
}
