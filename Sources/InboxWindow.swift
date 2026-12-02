import AppKit
import SwiftUI
import UniformTypeIdentifiers

private enum SectionFilter: Hashable {
    case inbox, category(Category), uncategorized, completed, archived

    var title: String {
        switch self {
        case .inbox: return "Inbox"
        case .uncategorized: return "Uncategorized"
        case .category(let category): return category == .idea ? "Ideas" : category.label
        case .completed: return "Completed"
        case .archived: return "Archive"
        }
    }

    func includes(_ entry: Entry) -> Bool {
        switch self {
        case .inbox: return entry.status == .inbox
        case .uncategorized: return entry.status == .inbox && entry.category == nil
        case .category(let category): return entry.status == .inbox && entry.category == category
        case .completed: return entry.status == .completed
        case .archived: return entry.status == .archived
        }
    }
}

struct InboxWindow: View {
    @ObservedObject var inbox: Inbox
    @ObservedObject var navigation: InboxNavigation
    @State private var section: SectionFilter? = .inbox
    @State private var search = ""
    @State private var source: String?
    @State private var editing: Entry?
    @State private var selected: UUID?
    @FocusState private var searchFocused: Bool
    @State private var bulkMode = false
    @State private var bulkIDs: Set<UUID> = []
    @State private var scope: SearchScope = .all
    @State private var backup: [Entry]?
    @State private var backupMessage: String?

    private var words: [String] { search.split(whereSeparator: \.isWhitespace).map(String.init) }
    private var showingResults: Bool { !words.isEmpty || source != nil || scope != .all }

    private var entries: [Entry] {
        let query = words
        let global = showingResults
        let section = self.section ?? .inbox
        return inbox.entries.filter { entry in
            guard global else { return section.includes(entry) }
            return scope.includes(entry) && (source == nil || source == entry.siteTag) && entry.matches(query)
        }.sorted(by: Entry.displayOrder)
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $section) {
                Label("Inbox", systemImage: "tray").tag(SectionFilter.inbox)
                ForEach(Category.allCases) { category in
                    Text(category == .idea ? "Ideas" : category.label).tag(SectionFilter.category(category))
                }
                Label("Uncategorized", systemImage: "tag").tag(SectionFilter.uncategorized)
                Label("Completed", systemImage: "checkmark.circle").tag(SectionFilter.completed)
                Label("Archive", systemImage: "archivebox").tag(SectionFilter.archived)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 150, ideal: 185)
        } detail: {
            let results = entries
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    BrandMark()
                    Text(showingResults ? "Search Results" : section?.title ?? "Inbox")
                        .font(.system(.title2, design: .rounded, weight: .semibold))
                    Spacer()
                    TextField("Search all entries", text: $search)
                        .focused($searchFocused)
                        .frame(maxWidth: 220)
                    if !search.isEmpty {
                        Button { search = ""; selected = nil } label: {
                            Image(systemName: "xmark.circle.fill")
                        }
                        .buttonStyle(.borderless)
                        .help("Clear search")
                        .accessibilityLabel("Clear search")
                    }
                    Button {
                        inbox.refreshLinkTitles()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(inbox.isRefreshingTitles || !inbox.canRefreshTitles)
                    .help(inbox.isRefreshingTitles ? "Refreshing link titles…" : "Refresh Link Titles")
                    .accessibilityLabel("Refresh Link Titles")
                    Button(bulkMode ? "Done" : "Select") {
                        bulkMode.toggle()
                        bulkIDs = []
                    }
                    Menu {
                        Button("Export Backup…", action: exportBackup)
                        Button("Import Backup…", action: readBackup)
                    } label: {
                        Label("Backup", systemImage: "externaldrive")
                    }
                    .fixedSize()
                }
                if showingResults {
                    Picker("Scope", selection: $scope) {
                        ForEach(SearchScope.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 350)
                }
                if bulkMode { selectionActions(for: results) }
                if let backupMessage { Text(backupMessage).font(.callout).foregroundStyle(.secondary) }
                if let source {
                    Button {
                        self.source = nil
                        selected = nil
                    } label: {
                        Label(source, systemImage: "xmark.circle.fill")
                    }
                    .help("Clear source filter")
                    .accessibilityLabel("Clear source filter for \(source)")
                }
                if results.isEmpty {
                    Text(showingResults ? "No matches" : "This section is empty")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    EntryList(inbox: inbox, entries: results, selected: $selected, compact: false,
                              showStatus: showingResults, keyboardEnabled: editing == nil && !bulkMode,
                              focusList: { searchFocused = false }, edit: { editing = $0 },
                              filterSource: { source = $0; selected = nil },
                              bulkSelection: bulkMode ? $bulkIDs : nil)
                }
                InboxFeedback(inbox: inbox)
            }
            .padding(20)
            .modifier(TucknoteSurface())
        }
        .frame(minWidth: 650, minHeight: 390)
        .onChange(of: search) { _ in
            if searchFocused { selected = nil }
        }
        .onChange(of: entries.map(\.id)) { ids in bulkIDs.formIntersection(ids) }
        .onChange(of: searchFocused) { if $0 { selected = nil } }
        .onReceive(navigation.$destination) { destination in
            guard let destination else { return }
            searchFocused = false
            search = ""
            scope = .all
            switch destination {
            case .source(let tag):
                source = tag
                selected = nil
            case .entry(let id):
                guard let entry = inbox.entries.first(where: { $0.id == id }) else { return }
                source = nil
                switch entry.status {
                case .inbox: section = .inbox
                case .completed: section = .completed
                case .archived: section = .archived
                }
                selected = id
            }
        }
        .alert("Import Backup", isPresented: Binding(
            get: { backup != nil },
            set: { if !$0 { backup = nil } }
        ), presenting: backup) { candidates in
            Button("Cancel", role: .cancel) {}
            Button("Merge into Inbox") {
                let preview = inbox.previewImport(candidates)
                if inbox.importEntries(candidates) {
                    backupMessage = "Added \(preview.additions.count) · skipped \(preview.skipped)."
                }
            }
            .disabled(inbox.previewImport(candidates).additions.isEmpty)
        } message: { candidates in
            let preview = inbox.previewImport(candidates)
            Text("\(preview.additions.count) entries to add · \(preview.skipped) duplicates or invalid links to skip.")
        }
        .sheet(item: $editing) { entry in
            EditEntry(inbox: inbox, draft: entry) { editing = nil }
                .modifier(TucknoteSurface())
        }
    }

    private func selectionActions(for results: [Entry]) -> some View {
        let ids = Set(results.map(\.id))
        let selection = bulkIDs.intersection(ids)
        return HStack {
            Button(selection == ids && !ids.isEmpty ? "Clear Selection" : "Select All") {
                bulkIDs = selection == ids ? [] : ids
            }
            Text("\(selection.count) selected").foregroundStyle(.secondary)
            Spacer()
            Menu("Category") {
                Button("No category") { applyBulk(inbox.categorize(selection, as: nil)) }
                ForEach(Category.allCases) { category in
                    Button(category.label) { applyBulk(inbox.categorize(selection, as: category)) }
                }
            }
            .disabled(selection.isEmpty)
            Button("Complete") { applyBulk(inbox.changeStatus(selection, to: .completed)) }
                .disabled(!results.contains { selection.contains($0.id) && $0.status != .completed })
            Button("Archive") { applyBulk(inbox.changeStatus(selection, to: .archived)) }
                .disabled(!results.contains { selection.contains($0.id) && $0.status != .archived })
        }
        .font(.callout)
    }

    private func applyBulk(_ success: Bool) {
        if success { bulkIDs = [] }
    }

    private func exportBackup() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "Tucknote Backup.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try inbox.exportBackup(to: url)
            backupMessage = "Backup exported."
        } catch {
            inbox.error = "Could not export the backup. \(error.localizedDescription)"
        }
    }

    private func readBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            backup = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: url))
        } catch {
            inbox.error = "Could not read the backup. \(error.localizedDescription)"
        }
    }

}
