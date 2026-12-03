import AppKit
import Carbon
import SwiftUI
import UniformTypeIdentifiers

private enum SectionFilter: Hashable {
    case inbox, pinned, snoozed, category(Category), uncategorized, completed, archived

    var title: String {
        switch self {
        case .inbox: return "Inbox"
        case .pinned: return "Pinned"
        case .snoozed: return "Snoozed"
        case .uncategorized: return "Uncategorized"
        case .category(let category): return category == .idea ? "Ideas" : category.label
        case .completed: return "Completed"
        case .archived: return "Archive"
        }
    }

    func includes(_ entry: Entry, at date: Date) -> Bool {
        switch self {
        case .inbox: return entry.isActive(at: date)
        case .pinned: return entry.pinned
        case .snoozed: return entry.isSnoozed(at: date)
        case .uncategorized: return entry.isActive(at: date) && entry.category == nil
        case .category(let category): return entry.isActive(at: date) && entry.category == category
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
    @State private var backup: InboxBackup?
    @State private var showDetails = true
    @State private var reviewMode = false
    @State private var reviewSkipped: Set<UUID> = []
    @State private var noteDrafts: [UUID: String] = [:]
    @State private var palette = false
    @State private var addingCategory = false
    @State private var categoryName = ""
    @State private var categoryHue: Category.Hue = .rose
    @State private var dropActive = false
    @State private var dropMessage: String?
    @State private var dropped: [Entry] = []
    @State private var backupMessage: String?

    private var words: [String] { search.split(whereSeparator: \.isWhitespace).map(String.init) }
    private var showingResults: Bool { !words.isEmpty || source != nil || scope != .all }

    private var entries: [Entry] {
        let query = words
        let global = showingResults
        let section = self.section ?? .inbox
        return inbox.orderedEntries.filter { entry in
            if reviewMode { return entry.isActive(at: inbox.now) && !reviewSkipped.contains(entry.id) }
            guard global else { return section.includes(entry, at: inbox.now) }
            return scope.includes(entry, at: inbox.now) && (source == nil || source == entry.siteTag) && entry.matches(query)
        }
    }

    var body: some View {
        NavigationSplitView {
            List(selection: Binding(get: { section }, set: selectSection)) {
                Label("Inbox", systemImage: "tray").tag(SectionFilter.inbox)
                Label("Pinned", systemImage: "pin").tag(SectionFilter.pinned)
                Label("Snoozed", systemImage: "moon").tag(SectionFilter.snoozed)
                Label("Uncategorized", systemImage: "tag").tag(SectionFilter.uncategorized)
                Label("Completed", systemImage: "checkmark.circle").tag(SectionFilter.completed)
                Label("Archive", systemImage: "archivebox").tag(SectionFilter.archived)
                Section("Categories") {
                    ForEach(inbox.categories) { category in
                        Label {
                            Text(category.label)
                        } icon: {
                            Circle().fill(category.color).frame(width: 8, height: 8)
                        }
                        .tag(SectionFilter.category(category))
                        .contextMenu {
                            if inbox.customCategories.contains(category) {
                                Button("Move Up") { inbox.moveCategory(category, by: -1) }
                                Button("Move Down") { inbox.moveCategory(category, by: 1) }
                            }
                        }
                    }
                    Button { addingCategory = true } label: { Label("New Category", systemImage: "plus").foregroundStyle(.primary) }
                        .buttonStyle(TucknoteFlatButton(emphasized: true))
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 150, ideal: 185)
        } detail: {
            let results = entries
            let current = results.first(where: { $0.id == selected }) ?? results.first
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        BrandMark()
                        Text(reviewMode ? "Review Inbox" : showingResults ? "Search Results" : section?.title ?? "Inbox")
                            .font(.system(.title2, design: .rounded, weight: .semibold))
                        Spacer()
                        Button { reviewMode ? endReview() : startReview() } label: {
                            Text(reviewMode ? "Done" : "Review Inbox")
                        }
                        .buttonStyle(TucknoteFlatButton(emphasized: true))
                        Button { palette = true } label: { Image(systemName: "command") }
                            .help("Commands (⌘K)").accessibilityLabel("Commands")
                        Button { showDetails.toggle() } label: { Image(systemName: "sidebar.right") }
                            .help("Toggle Details").accessibilityLabel("Toggle Details")
                    }
                    HStack(spacing: 10) {
                        TextField("Search all entries", text: $search)
                            .focused($searchFocused)
                            .modifier(TucknoteField(icon: "magnifyingglass"))
                            .disabled(reviewMode)
                        if !search.isEmpty {
                            Button { search = ""; selected = nil } label: {
                                Image(systemName: "xmark.circle.fill")
                            }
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
                        .disabled(reviewMode)
                        Menu {
                            Button("Export Backup…", action: exportBackup)
                            Button("Import Backup…", action: readBackup)
                        } label: {
                            Label("Backup", systemImage: "externaldrive")
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                    if reviewMode {
                        Label("\(results.count) left to review", systemImage: "checklist")
                            .foregroundStyle(.secondary)
                    }
                    if showingResults && !reviewMode {
                        TucknoteChoices(choices: SearchScope.allCases, selection: $scope) { $0.rawValue }
                            .accessibilityLabel("Search Scope")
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
                        if reviewMode {
                            VStack(spacing: 10) {
                                Image(systemName: "checkmark.circle").font(.title2).foregroundStyle(.tint)
                                Text("Review complete").font(.headline)
                                Button("Back to Inbox", action: endReview)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            EntryEmptyView(searching: showingResults)
                        }
                    } else {
                        EntryList(inbox: inbox, entries: reviewMode ? current.map { [$0] } ?? [] : results,
                                  selected: Binding(get: { current?.id }, set: { selected = $0 }),
                                  compact: false, showStatus: showingResults || section == .snoozed,
                                  keyboardEnabled: editing == nil && !bulkMode && !palette && !addingCategory,
                                  focusList: { searchFocused = false }, edit: { editing = $0 },
                                  filterSource: { if !reviewMode { source = $0; selected = nil } },
                                  searchActions: true, selectableTitles: true, protectTextEditing: !searchFocused,
                                  bulkSelection: bulkMode ? $bulkIDs : nil)
                    }
                    InboxFeedback(inbox: inbox)
                    if let dropMessage {
                        Text(dropMessage).font(.callout).foregroundStyle(.secondary)
                    }
                    CaptureDropLabel(active: dropActive, hint: "Drop a browser link or selected text here")
                }
                .buttonStyle(TucknoteFlatButton())
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onChange(of: results.map(\.id)) { ids in bulkIDs.formIntersection(ids) }
                if (showDetails || reviewMode), let current {
                    Divider()
                    EntryDetail(inbox: inbox, entry: current,
                                note: Binding(get: { noteDrafts[current.id] ?? current.note ?? "" },
                                              set: { noteDrafts[current.id] = $0 }),
                                saveNote: { saveNote(for: current) }, edit: { editing = current },
                                skip: reviewMode ? { reviewSkipped.insert(current.id) } : nil)
                        .id(current.id)
                        .frame(minWidth: 220, idealWidth: 265, maxWidth: 310)
                }
            }
            .background {
                EntryKeyboard { event in
                    let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
                    guard editing == nil, !palette, !addingCategory else { return false }
                    if modifiers == .command, event.keyCode == UInt16(kVK_ANSI_F), !reviewMode {
                        searchFocused = true
                        return true
                    }
                    if modifiers == .command, event.keyCode == UInt16(kVK_ANSI_K) {
                        palette = true
                        return true
                    }
                    if modifiers.isEmpty, event.keyCode == UInt16(kVK_Space),
                       !(event.window?.firstResponder is NSTextView), !reviewMode, !bulkMode, current != nil {
                        showDetails.toggle()
                        return true
                    }
                    return false
                }
                .frame(width: 0, height: 0)
            }
        }
        .frame(minWidth: 790, minHeight: 440)
        .modifier(TucknoteSurface())
        .onDrop(of: DroppedCapture.types, isTargeted: $dropActive) { providers in
            DroppedCapture.receive(providers) { values in
                dropMessage = values.isEmpty
                    ? "Couldn’t read this drop. Copy the address and paste it into quick capture."
                    : nil
                dropped = values.map { Entry(title: $0, url: webURL($0)) }
            }
        }
        .overlay {
            if dropActive {
                RoundedRectangle(cornerRadius: 8).strokeBorder(.tint, style: StrokeStyle(lineWidth: 2, dash: [6]))
                    .padding(5).allowsHitTesting(false)
            }
        }
        .onChange(of: search) { _ in
            if searchFocused { selected = nil }
        }
        .onChange(of: searchFocused) { if $0 { selected = nil } }
        .onReceive(navigation.$destination) { destination in
            guard let destination else { return }
            reviewMode = false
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
                case .inbox: section = entry.isSnoozed(at: inbox.now) ? .snoozed : .inbox
                case .completed: section = .completed
                case .archived: section = .archived
                }
                selected = id
            }
        }
        .alert("Import Backup", isPresented: Binding(
            get: { backup != nil },
            set: { if !$0 { backup = nil } }
        ), presenting: backup) { archive in
            let candidates = archive.entries
            Button("Cancel", role: .cancel) {}
            Button("Merge Backup") {
                let preview = inbox.previewImport(candidates)
                if inbox.importBackup(archive) {
                    backupMessage = "Added \(preview.additions.count) · skipped \(preview.skipped)."
                }
            }
            .disabled(inbox.previewImport(candidates).additions.isEmpty &&
                      archive.categories.allSatisfy { inbox.categories.contains($0) })
        } message: { archive in
            let preview = inbox.previewImport(archive.entries)
            Text("\(preview.additions.count) entries to add · \(preview.skipped) duplicates or invalid links to skip.")
        }
        .confirmationDialog("Save Dropped Items", isPresented: Binding(
            get: { !dropped.isEmpty }, set: { if !$0 { dropped = [] } }
        ), titleVisibility: .visible, presenting: dropped) { candidates in
            Button("Add Items") { _ = inbox.importEntries(candidates, fetchTitles: true) }
                .disabled(inbox.previewImport(candidates).additions.isEmpty)
            Button("Cancel", role: .cancel) {}
        } message: { candidates in
            let preview = inbox.previewImport(candidates)
            Text("\(preview.additions.count) to add · \(preview.skipped) skipped")
        }
        .sheet(isPresented: $palette) {
            CommandPalette(commands: commands, entries: inbox.orderedEntries, choose: {
                navigation.destination = .entry($0.id)
                showDetails = true
            }, dismiss: { palette = false })
        }
        .sheet(isPresented: $addingCategory) { categoryForm }
        .sheet(item: $editing) { entry in
            EditEntry(inbox: inbox, draft: entry) { editing = nil }
        }
    }

    private func selectSection(_ next: SectionFilter?) {
        guard let next, next != section else { return }
        section = next
        reviewMode = false
        search = ""
        source = nil
        scope = .all
        selected = nil
    }

    private func startReview() {
        reviewMode = true
        reviewSkipped = []
        bulkMode = false
        bulkIDs = []
        selected = nil
        search = ""
        source = nil
        scope = .all
        searchFocused = false
        section = .inbox
    }

    private func endReview() {
        reviewMode = false
        selected = nil
    }

    private func saveNote(for entry: Entry) {
        guard let draft = noteDrafts[entry.id] else { return }
        if inbox.update(entry.id, { $0.note = draft.isEmpty ? nil : draft }) {
            noteDrafts.removeValue(forKey: entry.id)
        }
    }

    private var commands: [PaletteCommand] {
        var actions = [
            PaletteCommand(id: "review", title: "Review Inbox", icon: "checklist", action: startReview),
            PaletteCommand(id: "new-category", title: "New Category", icon: "tag") { addingCategory = true },
            PaletteCommand(id: "backup", title: "Export Backup", icon: "externaldrive", action: exportBackup)
        ]
        let results = entries
        if let entry = results.first(where: { $0.id == selected }) ?? results.first {
            actions.append(PaletteCommand(id: "pin", title: entry.pinned ? "Unpin Entry" : "Pin Entry", icon: "pin") {
                inbox.update(entry.id) { $0.pinned.toggle() }
            })
            if entry.status == .inbox {
                actions.append(PaletteCommand(id: "snooze", title: "Snooze Until Tomorrow", icon: "moon") {
                    inbox.snoozeUntilTomorrow(entry.id)
                })
                actions.append(PaletteCommand(id: "complete", title: "Complete Entry", icon: "checkmark.circle") {
                    _ = inbox.changeStatus([entry.id], to: .completed)
                })
                if reviewMode {
                    actions.append(PaletteCommand(id: "next", title: "Next Entry", icon: "arrow.right") {
                        reviewSkipped.insert(entry.id)
                    })
                }
                actions.append(PaletteCommand(id: "archive", title: "Archive Entry", icon: "archivebox") {
                    _ = inbox.changeStatus([entry.id], to: .archived)
                })
            }
            for category in inbox.categories {
                actions.append(PaletteCommand(id: category.id, title: "Set Category · \(category.label)", icon: "tag") {
                    inbox.update(entry.id) { $0.category = category }
                })
            }
        }
        return actions
    }

    private var categoryForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New Category").font(.headline)
            TextField("Category name", text: $categoryName).modifier(TucknoteField())
            Picker("Color", selection: $categoryHue) {
                ForEach(Category.Hue.allCases, id: \.self) { hue in
                    Label(hue.rawValue.capitalized, systemImage: "circle.fill")
                        .foregroundStyle(hue.color).tag(hue)
                }
            }
            .pickerStyle(.menu)
            .buttonStyle(.borderless)
            HStack {
                Button("Cancel") { addingCategory = false }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Create") {
                    if let category = inbox.createCategory(categoryName, hue: categoryHue) {
                        selectSection(.category(category))
                        categoryName = ""
                        addingCategory = false
                    }
                }
                .buttonStyle(TucknoteFlatButton(emphasized: true))
                .keyboardShortcut(.defaultAction)
                .disabled(categoryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                          categoryName.trimmingCharacters(in: .whitespacesAndNewlines).count > 30 ||
                          inbox.categories.contains { $0.label.caseInsensitiveCompare(categoryName.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame })
            }
        }
        .padding(18)
        .frame(width: 310)
        .modifier(TucknoteSurface())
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
                ForEach(inbox.categories) { category in
                    Button(category.label) { applyBulk(inbox.categorize(selection, as: category)) }
                }
            }
            .menuStyle(.borderlessButton)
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
            backup = try InboxBackup.decode(Data(contentsOf: url))
        } catch {
            inbox.error = "Could not read the backup. \(error.localizedDescription)"
        }
    }

}
