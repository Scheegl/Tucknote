import AppKit
import Carbon
import SwiftUI

struct CaptureView: View {
    @ObservedObject var inbox: Inbox
    @ObservedObject var preferences: Preferences
    @ObservedObject var draft: CaptureDraft
    @State var showGuide: Bool
    var openInbox: () -> Void
    var navigate: (InboxDestination) -> Void
    var openSettings: () -> Void
    var setKeepOpen: (Bool) -> Void
    @State private var keepOpen = false
    @FocusState private var focused: Bool
    @State private var editing: Entry?
    @State private var selected: UUID?
    @State private var duplicate: Entry?
    @State private var duplicateFromDraft = false
    @State private var searching = false
    @State private var query = ""
    @State private var scope: SearchScope = .all
    @State private var batch: [Entry] = []
    @State private var pasteMessage: String?
    @State private var dropActive = false
    @State private var lastSaved: Entry?
    @FocusState private var searchFocused: Bool

    private var entries: [Entry] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        return inbox.orderedEntries.filter { entry in
            searching ? scope.includes(entry, at: inbox.now) && entry.matches(words) : entry.isActive(at: inbox.now)
        }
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
        .onAppear(perform: receiveShortcutDrop)
        .onChange(of: draft.droppedValues) { _ in receiveShortcutDrop() }
    }

    private func receiveShortcutDrop() {
        guard let values = draft.droppedValues else { return }
        draft.droppedValues = nil
        if searching { setSearch(false) }
        receiveDrop(values)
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
                .help(searching ? "Close Search" : "Search (⌘F)")
                .accessibilityLabel(searching ? "Close Search" : "Search")
                if !searching {
                    Button(action: pasteLinks) { Image(systemName: "list.bullet.clipboard") }
                        .help("Paste Link List").accessibilityLabel("Paste Link List")
                }
                Button(action: openSettings) { Image(systemName: "gearshape") }
                    .help("Settings").accessibilityLabel("Settings")
            }
            if searching {
                TextField("Search all entries", text: $query)
                    .focused($searchFocused)
                    .modifier(TucknoteField(icon: "magnifyingglass"))
                    .onAppear {
                        DispatchQueue.main.async { if searching { searchFocused = true } }
                    }
                    .onChange(of: query) { _ in selected = nil }
                TucknoteChoices(choices: SearchScope.allCases, selection: $scope) { $0.rawValue }
                .accessibilityLabel("Search Scope")
                .onChange(of: scope) { _ in selected = nil }
            } else {
                if showGuide { captureGuide }
                captureInput
                HStack(spacing: 8) {
                    CaptureDropLabel(active: dropActive, hint: keepOpen ? "Drag a browser link here" : "Drop a link or text")
                        .onDrop(of: DroppedCapture.types, isTargeted: $dropActive) { providers in
                            DroppedCapture.receive(providers) { receiveDrop($0) }
                        }
                    Button {
                        keepOpen.toggle()
                        setKeepOpen(keepOpen)
                    } label: {
                        Label(keepOpen ? "Unpin Window" : "Keep Open", systemImage: keepOpen ? "pin.fill" : "pin")
                            .fixedSize()
                    }
                    .buttonStyle(TucknoteFlatButton(emphasized: keepOpen))
                    .help("Keep this window visible while you drag a link from another app")
                }
                if let lastSaved {
                    HStack {
                        Label("Saved · \(inbox.entries.first(where: { $0.id == lastSaved.id })?.title ?? lastSaved.title)",
                              systemImage: "checkmark.circle.fill")
                            .lineLimit(1)
                            .foregroundStyle(.tint)
                        Spacer()
                        Button("Undo") {
                            if inbox.undoCapture(lastSaved.id) {
                                if draft.input.isEmpty {
                                    draft.input = lastSaved.url?.absoluteString ?? lastSaved.title
                                    draft.category = lastSaved.category
                                }
                                self.lastSaved = nil
                            }
                        }
                    }
                    .font(.callout)
                    .padding(7)
                    .background(.tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 7))
                }
            }
            Divider()
            let visible = entries
            if visible.isEmpty {
                EntryEmptyView(searching: searching)
            } else {
                EntryList(inbox: inbox, entries: visible, selected: $selected, compact: true,
                          showStatus: searching, keyboardEnabled: true,
                          focusList: { focused = false; searchFocused = false }, edit: { editing = $0 },
                          filterSource: { navigate(.source($0)) }, searchActions: searching)
            }
            InboxFeedback(inbox: inbox)
            HStack {
                Button("Open Inbox", action: openInbox).buttonStyle(TucknoteFlatButton())
                Spacer()
                Button("Quit Tucknote") { NSApp.terminate(nil) }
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
        .task(id: lastSaved?.id) {
            guard lastSaved != nil else { return }
            do {
                try await Task.sleep(nanoseconds: 8_000_000_000)
                lastSaved = nil
            } catch {}
        }
        .onChange(of: focused) { if $0 { selected = nil } }
        .onChange(of: searchFocused) { if $0 { selected = nil } }
        .onChange(of: draft.input) { _ in duplicate = nil; selected = nil }
        .onReceive(NotificationCenter.default.publisher(for: .focusCapture)) { _ in
            selected = nil
            if searching { searchFocused = true } else { focused = true }
        }
    }

    private var captureGuide: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Try your first capture", systemImage: "link")
                    .font(.callout.weight(.semibold))
                Spacer()
                Button { showGuide = false } label: { Image(systemName: "xmark") }
                    .accessibilityLabel("Dismiss Capture Guide")
            }
            Text(preferences.hotkeyAvailable
                 ? "Drag a link from your browser. While holding it, press \(preferences.shortcut.label), then drop it in Tucknote."
                 : "The capture shortcut is unavailable. Pick another in Settings, or click Keep Open and drag a link here.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(8)
        .background(.tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 7))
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
                    .modifier(TucknoteField())
                Button("Add", action: add)
                    .buttonStyle(TucknoteFlatButton(emphasized: true))
                    .disabled(draft.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            CategoryPicker(categories: inbox.categories, category: $draft.category)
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
                        if !original.isActive(at: inbox.now) {
                            Button("Move to Inbox") {
                                if inbox.snooze(original.id, until: nil) {
                                    if duplicateFromDraft { draft.clearAndAdvance() }
                                    self.duplicate = nil
                                    focused = true
                                }
                            }
                        }
                        Button("Show Entry") {
                            if duplicateFromDraft { draft.clearAndAdvance() }
                            self.duplicate = nil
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
                    Button("Add Items") {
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

    private func receiveDrop(_ values: [String]) {
        guard !values.isEmpty else {
            pasteMessage = "Couldn’t read this drop. Copy the address and paste it here."
            return
        }
        pasteMessage = nil
        if values.count == 1, let value = values.first {
            switch inbox.add(value, category: draft.category) {
            case .saved(let entry):
                showGuide = false
                lastSaved = entry
            case .duplicate(let entry):
                duplicateFromDraft = false
                duplicate = entry
            case .failed:
                break
            }
        } else {
            batch = values.map { Entry(title: $0, url: webURL($0), category: draft.category) }
        }
    }

    private func add() {
        switch inbox.add(draft.input, category: draft.category) {
        case .saved(let entry):
            showGuide = false
            lastSaved = entry
            draft.clearAndAdvance()
            focused = true
        case .duplicate(let existing):
            duplicateFromDraft = true
            duplicate = existing
        case .failed:
            break
        }
    }
}

struct ShortcutDropTarget: View {
    let accepted: @MainActor () -> Void
    let deliver: @MainActor ([String]) -> Void
    @State private var active = false

    var body: some View {
        CaptureDropLabel(active: active, hint: "Drop to save in Tucknote")
            .padding(10)
            .frame(width: 290, height: 72)
            .modifier(TucknoteSurface())
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .onDrop(of: DroppedCapture.types, isTargeted: $active) { providers in
                guard DroppedCapture.receive(providers, deliver: deliver) else { return false }
                // Let AppKit finish dispatching the drop before closing its window.
                DispatchQueue.main.async(execute: accepted)
                return true
            }
    }
}
