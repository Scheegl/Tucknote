import Foundation
import SwiftUI

enum EntryStatus: String, Codable {
    case inbox, completed, archived
}

struct Entry: Codable, Identifiable {
    var id = UUID()
    var title: String
    var url: URL?
    var category: Category?
    var note: String?
    var linkDescription: String?
    var createdAt = Date()
    var status: EntryStatus = .inbox
    var titleWasEdited = false
    var pinned = false
    var snoozedUntil: Date?

    func isSnoozed(at date: Date) -> Bool {
        status == .inbox && (snoozedUntil.map { $0 > date } ?? false)
    }

    func isActive(at date: Date) -> Bool { status == .inbox && !isSnoozed(at: date) }

    var siteTag: String? { url.flatMap(LinkMetadata.siteTag(for:)) }
}

extension Entry {
    private enum CodingKeys: String, CodingKey {
        case id, title, url, category, note, linkDescription, createdAt, status, titleWasEdited, pinned, snoozedUntil
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        id = try fields.decode(UUID.self, forKey: .id)
        title = try fields.decode(String.self, forKey: .title)
        url = try fields.decodeIfPresent(URL.self, forKey: .url)
        category = try fields.decodeIfPresent(Category.self, forKey: .category)
        note = try fields.decodeIfPresent(String.self, forKey: .note)
        linkDescription = try fields.decodeIfPresent(String.self, forKey: .linkDescription)
        createdAt = try fields.decode(Date.self, forKey: .createdAt)
        status = try fields.decode(EntryStatus.self, forKey: .status)
        titleWasEdited = try fields.decodeIfPresent(Bool.self, forKey: .titleWasEdited) ?? false
        pinned = try fields.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        snoozedUntil = try fields.decodeIfPresent(Date.self, forKey: .snoozedUntil)
    }
}

func webURL(_ text: String) -> URL? {
    guard !text.contains(where: { $0.isWhitespace }),
          let url = URL(string: text), let scheme = url.scheme?.lowercased(),
          ["https", "http"].contains(scheme), let host = url.host, !host.isEmpty else { return nil }
    return url
}

enum AddEntryResult {
    case saved(Entry), duplicate(Entry), failed
}

private func linkIdentity(_ url: URL) -> String {
    if let youtube = LinkMetadata.canonicalYouTubeURL(for: url) { return youtube.absoluteString }
    guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
        return url.absoluteString
    }
    components.host = components.host?.lowercased()
    components.scheme = components.scheme?.lowercased()
    if components.path.isEmpty { components.path = "/" }
    let originalQuery = components.percentEncodedQueryItems
    if let originalQuery {
        let clean = originalQuery.filter { !$0.name.lowercased().hasPrefix("utm_") }
        if clean.count != originalQuery.count { components.percentEncodedQueryItems = clean.isEmpty ? nil : clean }
    }
    return components.string ?? url.absoluteString
}

struct EntryImport {
    let additions: [Entry]
    let skipped: Int
}

struct InboxBackup: Codable {
    let entries: [Entry]
    let categories: [Category]

    static func decode(_ data: Data) throws -> InboxBackup {
        let decoder = JSONDecoder()
        if let legacy = try? decoder.decode([Entry].self, from: data) {
            return InboxBackup(entries: legacy, categories: [])
        }
        return try decoder.decode(InboxBackup.self, from: data)
    }
}

@MainActor
final class Inbox: ObservableObject {
    @Published private(set) var entries: [Entry] = []
    @Published private(set) var now = Date()
    @Published private(set) var customCategories: [Category] = []
    private var snoozeTimer: Timer?
    private let preferences: UserDefaults
    private static let categoriesKey = "customCategories"
    private(set) var orderedEntries: [Entry] = []
    @Published var error: String?
    @Published private(set) var deleted: Entry?
    @Published private(set) var archivedForUndo: [UUID: EntryStatus] = [:]
    @Published private(set) var isRefreshingTitles = false
    private var queuedTitles: [UUID: Bool] = [:]
    private var checkedTitles: [UUID: URL] = [:]

    var canRefreshTitles: Bool { entries.contains { titleURL(for: $0) != nil } }
    var onChange: (() -> Void)?
    static let automaticTitlesKey = "autoFetchLinkTitles"
    private var fetchAutomatically: Bool { UserDefaults.standard.object(forKey: Self.automaticTitlesKey) as? Bool ?? true }
    private let store: InboxStore
    private var snapshot: InboxStore.Snapshot?
    var count: Int { entries.lazy.filter { $0.isActive(at: self.now) }.count }
    var categories: [Category] {
        let saved = Category.builtIn + customCategories
        let inferred = Set(entries.compactMap(\.category)).subtracting(saved)
        return saved + inferred.sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
    }

    init(file: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Laterfold/inbox.json"), preferences: UserDefaults = .standard) {
        self.preferences = preferences
        customCategories = (preferences.stringArray(forKey: Self.categoriesKey) ?? []).map(Category.init(id:))
        store = InboxStore(file: file)
        loadIfNeeded()
    }

    private func loadIfNeeded() {
        guard snapshot == nil else { return }
        do {
            apply(try store.read())
        } catch {
            self.error = "Could not read the inbox at \(store.file.path). \(error.localizedDescription)"
        }
    }

    private func apply(_ snapshot: InboxStore.Snapshot) {
        self.snapshot = snapshot
        orderedEntries = snapshot.entries.sorted(by: Entry.displayOrder)
        entries = snapshot.entries
        refreshSnoozes()
    }

    func refreshSnoozes() {
        let date = Date()
        now = date
        snoozeTimer?.invalidate()
        snoozeTimer = nil
        if let next = entries.filter({ $0.isSnoozed(at: date) }).compactMap(\.snoozedUntil).min() {
            snoozeTimer = Timer.scheduledTimer(withTimeInterval: max(0.1, next.timeIntervalSince(date)),
                                               repeats: false) { [weak self] _ in
                guard let inbox = self else { return }
                Task { @MainActor in inbox.refreshSnoozes() }
            }
        }
        onChange?()
    }

    @discardableResult
    func snooze(_ id: UUID, until date: Date?) -> Bool {
        guard date.map({ $0 > Date() }) ?? true else { return false }
        return update(id) { entry in
            entry.status = .inbox
            entry.snoozedUntil = date
        }
    }

    func snoozeUntilTomorrow(_ id: UUID) {
        let calendar = Calendar.current
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: Date()),
              let date = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) else { return }
        snooze(id, until: date)
    }

    func createCategory(_ input: String, hue: Category.Hue) -> Category? {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 30,
              !categories.contains(where: { $0.label.caseInsensitiveCompare(name) == .orderedSame }) else {
            return nil
        }
        let category = Category(name: name, hue: hue)
        mergeCategories([category])
        return category
    }

    func moveCategory(_ category: Category, by offset: Int) {
        guard let index = customCategories.firstIndex(of: category),
              customCategories.indices.contains(index + offset) else { return }
        customCategories.swapAt(index, index + offset)
        saveCategories()
    }

    private func mergeCategories(_ candidates: [Category]) {
        var known = Set(Category.builtIn + customCategories)
        customCategories += candidates.filter { known.insert($0).inserted }
        saveCategories()
    }

    private func saveCategories() {
        preferences.set(customCategories.map(\.id), forKey: Self.categoriesKey)
    }

    @discardableResult
    private func persist(_ next: [Entry]) -> Bool {
        guard let snapshot else { return false }
        do {
            apply(try store.write(next, replacing: snapshot.revision))
            error = nil
            return true
        } catch InboxStore.Failure.changed(let current) {
            apply(current)
            error = InboxStore.Failure.changed(current).localizedDescription
            return false
        } catch {
            self.error = "Could not save changes. \(error.localizedDescription)"
            return false
        }
    }

    private func duplicate(of url: URL, excluding id: UUID? = nil) -> Entry? {
        let identity = linkIdentity(url)
        return entries.first { $0.id != id && $0.url.map(linkIdentity) == identity }
    }

    func add(_ input: String, category: Category?) -> AddEntryResult {
        let title = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return .failed }
        loadIfNeeded()
        let url = webURL(title)
        if let url, let existing = duplicate(of: url) { return .duplicate(existing) }
        let entry = Entry(title: title, url: url, category: category)
        guard persist(entries + [entry]) else { return .failed }
        enqueueTitles([entry], manual: false)
        return .saved(entry)
    }

    @discardableResult
    func update(_ id: UUID, _ transform: (inout Entry) -> Void) -> Bool {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return false }
        var next = entries
        transform(&next[index])
        return persist(next)
    }

    func categorize(_ ids: Set<UUID>, as category: Category?) -> Bool {
        persist(entries.map { entry in
            var next = entry
            if ids.contains(entry.id) { next.category = category }
            return next
        })
    }

    func changeStatus(_ ids: Set<UUID>, to status: EntryStatus) -> Bool {
        let changed = entries.filter { ids.contains($0.id) && $0.status != status }
        guard !changed.isEmpty else { return false }
        let previous = Dictionary(uniqueKeysWithValues: changed.map { ($0.id, $0.status) })
        let success = persist(entries.map { entry in
            var next = entry
            if previous[entry.id] != nil { next.status = status }
            return next
        })
        if success {
            archivedForUndo = status == .archived ? previous : archivedForUndo.filter { previous[$0.key] == nil }
        }
        return success
    }

    func undoArchive() {
        let updated = entries.map { entry in
            var next = entry
            if entry.status == .archived, let previous = archivedForUndo[entry.id] { next.status = previous }
            return next
        }
        if persist(updated) { archivedForUndo = [:] }
    }

    func previewImport(_ candidates: [Entry]) -> EntryImport {
        var ids = Set(entries.map(\.id))
        var links = Set(entries.compactMap { $0.url.map(linkIdentity) })
        let additions = candidates.filter { entry in
            guard !ids.contains(entry.id) else { return false }
            if let url = entry.url {
                guard webURL(url.absoluteString) != nil, links.insert(linkIdentity(url)).inserted else { return false }
            }
            ids.insert(entry.id)
            return true
        }
        return EntryImport(additions: additions, skipped: candidates.count - additions.count)
    }

    func importEntries(_ candidates: [Entry], fetchTitles: Bool = false) -> Bool {
        loadIfNeeded()
        let additions = previewImport(candidates).additions
        guard additions.isEmpty || persist(entries + additions) else { return false }
        if fetchTitles { enqueueTitles(additions, manual: false) }
        return true
    }

    func importBackup(_ backup: InboxBackup) -> Bool {
        guard importEntries(backup.entries) else { return false }
        mergeCategories(backup.categories)
        return true
    }

    func exportBackup(to destination: URL) throws {
        if destination.resolvingSymlinksInPath().standardizedFileURL == store.file.resolvingSymlinksInPath().standardizedFileURL {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let current = try store.read()
        try JSONEncoder().encode(InboxBackup(entries: current.entries, categories: customCategories))
            .write(to: destination, options: .atomic)
    }

    func edit(_ draft: Entry, originalTitle: String) -> Bool {
        guard let current = entries.first(where: { $0.id == draft.id }) else { return false }
        let changedTitle = draft.title != originalTitle
        let changedURL = draft.url != current.url
        if changedURL, let url = draft.url, let existing = duplicate(of: url, excluding: draft.id) {
            error = "That link is already saved as “\(existing.title)”."
            return false
        }
        let saved = update(draft.id) {
            if changedTitle {
                $0.titleWasEdited = true
                $0.title = draft.title
            } else if changedURL, !$0.titleWasEdited, let url = draft.url {
                $0.title = url.absoluteString
            }
            if changedURL { $0.linkDescription = nil }
            $0.url = draft.url
            $0.category = draft.category
            $0.note = draft.note
        }
        if saved, changedURL, let updated = entries.first(where: { $0.id == draft.id }), !updated.titleWasEdited {
            enqueueTitles([updated], manual: false)
        }
        return saved
    }

    func refreshVisibleLinkTitles() {
        enqueueTitles(entries.filter { $0.isActive(at: now) }, manual: false)
    }

    func refreshLinkTitles() {
        enqueueTitles(entries, manual: true)
    }

    func delete(_ entry: Entry) {
        guard let current = entries.first(where: { $0.id == entry.id }),
              persist(entries.filter { $0.id != entry.id }) else { return }
        deleted = current
    }

    func undoCapture(_ id: UUID) -> Bool {
        guard entries.contains(where: { $0.id == id }) else { return true }
        return persist(entries.filter { $0.id != id })
    }

    func undoDelete() {
        guard let deleted, persist(entries + [deleted]) else { return }
        self.deleted = nil
    }

    private func titleURL(for entry: Entry) -> URL? {
        guard !entry.titleWasEdited, let url = entry.url,
              LinkMetadata.allowsRequest(to: url),
              LinkMetadata.needsTitle(entry.title, for: url) else { return nil }
        return url
    }

    private func enqueueTitles(_ candidates: [Entry], manual: Bool) {
        for entry in candidates {
            if !manual, let url = entry.url, checkedTitles[entry.id] == url { continue }
            guard let url = titleURL(for: entry) else { continue }
            let youtube = LinkMetadata.canonicalYouTubeURL(for: url) != nil
            guard manual || fetchAutomatically || youtube else { continue }
            queuedTitles[entry.id] = manual || queuedTitles[entry.id] == true
        }
        guard !isRefreshingTitles, !queuedTitles.isEmpty else { return }
        isRefreshingTitles = true
        Task { [weak self] in await self?.drainTitles() }
    }

    private func drainTitles() async {
        defer { isRefreshingTitles = false }
        while let (id, manual) = queuedTitles.first {
            queuedTitles.removeValue(forKey: id)
            guard let entry = entries.first(where: { $0.id == id }),
                  let url = titleURL(for: entry) else { continue }
            let allowPageFetch = manual || fetchAutomatically
            let youtube = LinkMetadata.canonicalYouTubeURL(for: url) != nil
            guard allowPageFetch || youtube else { continue }
            checkedTitles[id] = url
            guard let preview = await LinkMetadata.preview(for: url, allowPageFetch: allowPageFetch),
                  let latest = entries.first(where: { $0.id == id }),
                  titleURL(for: latest) == url,
                  preview.title != nil || (preview.description != nil && preview.description != latest.linkDescription)
            else { continue }
            update(id) {
                if let title = preview.title { $0.title = title }
                if let description = preview.description { $0.linkDescription = description }
            }
        }
    }
}
