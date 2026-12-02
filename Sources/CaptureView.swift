import AppKit
import Carbon
import SwiftUI

struct CaptureView: View {
    @ObservedObject var inbox: Inbox
    @ObservedObject var draft: CaptureDraft
    var openInbox: () -> Void
    var navigate: (InboxDestination) -> Void
    var openSettings: () -> Void
    @FocusState private var focused: Bool
    @State private var editing: Entry?
    @State private var selected: UUID?
    @State private var duplicate: Entry?
    @State private var searching = false
    @State private var query = ""
    @State private var scope: SearchScope = .all
    @State private var batch: [Entry] = []
    @State private var pasteMessage: String?
    @FocusState private var searchFocused: Bool

    private var entries: [Entry] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        return inbox.entries.filter { entry in
            searching ? scope.includes(entry) && entry.matches(words) : entry.status == .inbox
        }.sorted(by: Entry.displayOrder)
    }

    var body: some View {
        Group {
            if let editing {
                EditEntry(inbox: inbox, draft: editing) { self.editing = nil }
            } else {
                capture
            }
        }
        .frame(width: 420, height: 430)
        .modifier(TucknoteSurface())
    }

    private var capture: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                BrandMark()
                Text("Tucknote").font(.system(size: 23, weight: .semibold, design: .rounded))
                Spacer()
                Button {
                    setSearch(!searching)
                } label: {
                    Image(systemName: searching ? "xmark.circle" : "magnifyingglass")
                }
                .buttonStyle(.borderless)
                .help(searching ? "Close Search" : "Search (⌘F)")
                .accessibilityLabel(searching ? "Close Search" : "Search")
                if !searching {
                    Button(action: pasteLinks) { Image(systemName: "list.bullet.clipboard") }
                        .buttonStyle(.borderless).help("Paste Link List").accessibilityLabel("Paste Link List")
                }
                Button(action: openSettings) { Image(systemName: "gearshape") }
                    .buttonStyle(.borderless).help("Settings")
            }
            if searching {
                TextField("Search all entries", text: $query)
                    .focused($searchFocused)
                    .onAppear {
                        DispatchQueue.main.async { if searching { searchFocused = true } }
                    }
                    .onChange(of: query) { _ in selected = nil }
                Picker("Scope", selection: $scope) {
                    ForEach(SearchScope.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .onChange(of: scope) { _ in selected = nil }
            } else {
                captureInput
            }
            Divider()
            let visible = entries
            if visible.isEmpty {
                Text(searching ? "No matches" : "Your inbox is empty").foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                EntryList(inbox: inbox, entries: visible, selected: $selected, compact: true,
                          showStatus: searching, keyboardEnabled: true,
                          focusList: { focused = false; searchFocused = false }, edit: { editing = $0 },
                          filterSource: { navigate(.source($0)) }, searchActions: searching)
            }
            InboxFeedback(inbox: inbox)
            HStack {
                Button("Open Inbox", action: openInbox)
                Spacer()
                Button("Quit Tucknote") { NSApp.terminate(nil) }.buttonStyle(.borderless)
            }
        }
        .padding(18)
        .background {
            EntryKeyboard { event in
                let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
                if modifiers == .command, event.keyCode == UInt16(kVK_ANSI_F) {
                    setSearch(true)
                    return true
                }
                if searching, selected == nil, modifiers.isEmpty, event.keyCode == UInt16(kVK_Escape) {
                    setSearch(false)
                    return true
                }
                return false
            }
            .frame(width: 0, height: 0)
        }
        .onChange(of: focused) { if $0 { selected = nil } }
        .onChange(of: searchFocused) { if $0 { selected = nil } }
        .onChange(of: draft.input) { _ in duplicate = nil; selected = nil }
        .onReceive(NotificationCenter.default.publisher(for: .focusCapture)) { _ in
            selected = nil
            if searching { searchFocused = true } else { focused = true }
        }
    }

    private var captureInput: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TextField("A thought, task, or link", text: $draft.input)
                    .focused($focused)
                    .onAppear {
                        DispatchQueue.main.async { if !searching { focused = true } }
                    }
                    .onSubmit(add)
                Button("Add", action: add)
                    .buttonStyle(.borderedProminent)
                    .disabled(draft.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            CategoryPicker(category: $draft.category)
                .frame(maxWidth: 200)
            if draft.waitingCount > 0 {
                HStack {
                    Text("\(draft.waitingCount) incoming draft(s) waiting").foregroundStyle(.secondary)
                    Spacer()
                    Button("Show Next") { draft.showNextIfEmpty() }
                        .disabled(!draft.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .help("Save or clear the current draft first")
                }
                .font(.callout)
            }
            if let duplicate, let original = inbox.entries.first(where: { $0.id == duplicate.id }) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Already saved: \(original.title)", systemImage: "link.badge.plus")
                        .lineLimit(1)
                        .help(original.title)
                    HStack {
                        if let url = original.url.flatMap({ webURL($0.absoluteString) }) {
                            Button("Open Original") { NSWorkspace.shared.open(url) }
                        }
                        if original.status != .inbox {
                            Button("Move to Inbox") {
                                if inbox.changeStatus([original.id], to: .inbox) {
                                    draft.clearAndAdvance()
                                    focused = true
                                }
                            }
                        }
                        Button("Show Entry") {
                            draft.clearAndAdvance()
                            navigate(.entry(original.id))
                        }
                    }
                }
                .font(.callout)
            }
            if !batch.isEmpty {
                let preview = inbox.previewImport(batch)
                HStack {
                    Text("\(preview.additions.count) to add · \(preview.skipped) skipped")
                    Spacer()
                    Button("Cancel") { batch = [] }
                    Button("Add Links") {
                        if inbox.importEntries(batch, fetchTitles: true) { batch = [] }
                    }
                    .disabled(preview.additions.isEmpty)
                }
                .font(.callout)
            }
            if let pasteMessage { Text(pasteMessage).font(.caption).foregroundStyle(.secondary) }
        }
    }

    private func setSearch(_ enabled: Bool) {
        if searching == enabled {
            if enabled { searchFocused = true }
            return
        }
        searching = enabled
        selected = nil
        focused = false
        searchFocused = false
        if !enabled {
            query = ""
            scope = .all
        }
    }

    private func pasteLinks() {
        let text = NSPasteboard.general.string(forType: .string) ?? ""
        let urls = text.split(whereSeparator: \.isWhitespace).compactMap { webURL(String($0)) }
        batch = urls.map { Entry(title: $0.absoluteString, url: $0, category: draft.category) }
        pasteMessage = batch.isEmpty ? "No HTTP or HTTPS links found on the clipboard." : nil
    }

    private func add() {
        switch inbox.add(draft.input, category: draft.category) {
        case .saved:
            draft.clearAndAdvance()
            focused = true
        case .duplicate(let existing):
            duplicate = existing
        case .failed:
            break
        }
    }
}
