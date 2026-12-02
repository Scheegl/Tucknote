import AppKit
import SwiftUI

@MainActor
struct EntryList: View {
    let inbox: Inbox
    let entries: [Entry]
    @Binding var selected: UUID?
    let compact: Bool
    let showStatus: Bool
    let keyboardEnabled: Bool
    let focusList: () -> Void
    let edit: (Entry) -> Void
    let filterSource: (String) -> Void
    var searchActions = false
    var selectableTitles = false
    var protectTextEditing = false
    var bulkSelection: Binding<Set<UUID>>? = nil

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(entries) { entry in
                        HStack(spacing: 4) {
                            if let bulkSelection {
                                Toggle("Select \(entry.title)", isOn: Binding(
                                    get: { bulkSelection.wrappedValue.contains(entry.id) },
                                    set: { enabled in
                                        if enabled { bulkSelection.wrappedValue.insert(entry.id) }
                                        else { bulkSelection.wrappedValue.remove(entry.id) }
                                    }
                                ))
                                .toggleStyle(.checkbox)
                                .labelsHidden()
                                .accessibilityLabel("Select \(entry.title)")
                            }
                            EntryRow(inbox: inbox, entry: entry, selected: selected == entry.id,
                                 compact: compact, showStatus: showStatus, filterSource: filterSource,
                                 choose: selectableTitles ? { selected = entry.id } : nil,
                                 edit: { edit(entry) })
                        }
                        .id(entry.id)
                        Divider()
                    }
                }
            }
            .onAppear { if let selected { proxy.scrollTo(selected) } }
            .onChange(of: selected) { if let id = $0 { proxy.scrollTo(id) } }
        }
        .background {
            EntryKeyboard { event in
                guard keyboardEnabled,
                      !protectTextEditing || !(event.window?.firstResponder is NSTextView)
                else { return false }
                return EntryKeyboard.handle(event, entries: entries, selected: $selected,
                    focusList: focusList, edit: { entry in
                        if searchActions { openSearchEntry(entry) } else { edit(entry) }
                    }, archive: { archive($0) }, copy: searchActions ? copyEntry : nil)
            }
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
        }
    }

    private func openSearchEntry(_ entry: Entry) {
        if let url = entry.url.flatMap({ webURL($0.absoluteString) }) {
            NSWorkspace.shared.open(url)
        } else {
            edit(entry)
        }
    }

    private func archive(_ entry: Entry) {
        guard inbox.changeStatus([entry.id], to: .archived), !showStatus else { return }
        let remaining = entries.filter { $0.id != entry.id }
        let index = entries.firstIndex { $0.id == entry.id } ?? 0
        selected = remaining.isEmpty ? nil : remaining[min(index, remaining.count - 1)].id
    }
}

struct CategoryPicker: View {
    var categories = Category.builtIn
    @Binding var category: Category?

    var body: some View {
        Picker("Category", selection: $category) {
            Text("No category").tag(nil as Category?)
            ForEach(categories) { Text($0.label).tag(Optional($0)) }
        }
        .pickerStyle(.menu)
        .buttonStyle(.borderless)
        .labelsHidden()
        .accessibilityLabel("Category")
    }
}

@MainActor
private struct EntryRow: View {
    let inbox: Inbox
    let entry: Entry
    let selected: Bool
    let compact: Bool
    let showStatus: Bool
    let filterSource: (String) -> Void
    let choose: (() -> Void)?
    var edit: () -> Void

    private var title: String {
        guard let url = entry.url, !entry.titleWasEdited, LinkMetadata.needsTitle(entry.title, for: url) else {
            return entry.title
        }
        if let canonical = LinkMetadata.canonicalYouTubeURL(for: url),
           let id = URLComponents(url: canonical, resolvingAgainstBaseURL: false)?.queryItems?.first {
            return "YouTube \(id.name == "list" ? "playlist" : "video") · \(id.value ?? "")"
        }
        return url.host.map { $0 + (url.path == "/" ? "" : url.path) } ?? entry.title
    }

    var body: some View {
        HStack(spacing: 6) {
            if entry.status == .inbox || entry.status == .completed {
                let completed = entry.status == .completed
                Button {
                    setStatus(completed ? .inbox : .completed)
                } label: {
                    Image(systemName: completed ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.tint)
                        .frame(width: 25, height: 24)
                }
                .buttonStyle(.borderless)
                .help(completed ? "Move to Inbox" : "Mark as Completed")
                .accessibilityLabel(completed ? "Move to Inbox" : "Mark as Completed")
            } else {
                Color.clear.frame(width: 25, height: 24).accessibilityHidden(true)
            }
            if let choose {
                Button(action: choose) {
                    Text(title).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.borderless)
                .help(title)
                .contextMenu { entryMenu }
            } else if let url = entry.url, webURL(url.absoluteString) != nil {
                Button { NSWorkspace.shared.open(url) } label: {
                    Text(title).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.tint)
                .help([title, entry.linkDescription, url.absoluteString, entry.note].compactMap { $0 }.joined(separator: "\n"))
                .contextMenu { entryMenu }
            } else {
                Text(title).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .help(title + (entry.note.map { "\n" + $0 } ?? ""))
            }
            if entry.pinned {
                Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.secondary)
                    .accessibilityLabel("Pinned")
            }
            if let tag = entry.siteTag {
                Button { filterSource(tag) } label: {
                    Text(tag).font(.caption2.weight(.medium)).lineLimit(1)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(.tint.opacity(0.12), in: Capsule())
                        .frame(maxWidth: 88)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.borderless)
                .help("Filter by \(tag)")
                .accessibilityLabel("Filter by \(tag)")
                .contextMenu { entryMenu }
            }
            if let category = entry.category {
                Text(category.label).font(.caption2).foregroundStyle(category.color)
                    .lineLimit(1).fixedSize()
            }
            if showStatus, entry.status == .archived {
                Image(systemName: "archivebox").foregroundStyle(.secondary)
                    .help("Archived").accessibilityLabel("Archived")
            }
            if compact {
                Menu { entryMenu } label: { Image(systemName: "ellipsis") }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Entry Actions")
                    .accessibilityLabel("Entry Actions")
            } else {
                action("Edit", icon: "pencil", perform: edit)
                if entry.status == .inbox {
                    action("Archive", icon: "archivebox") { setStatus(.archived) }
                } else if entry.status == .archived {
                    action("Move to Inbox", icon: "arrow.uturn.backward") { setStatus(.inbox) }
                }
                action("Delete", icon: "trash") { inbox.delete(entry) }
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .background {
            if selected { RoundedRectangle(cornerRadius: 6).fill(.tint.opacity(0.15)) }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .contextMenu { entryMenu }
    }

    @ViewBuilder
    private var entryMenu: some View {
        Button("Edit Entry…", action: edit)
        Button(entry.pinned ? "Unpin" : "Pin") { inbox.update(entry.id) { $0.pinned.toggle() } }
        Picker("Category", selection: Binding(
            get: { entry.category },
            set: { category in inbox.update(entry.id) { $0.category = category } }
        )) {
            Text("No category").tag(nil as Category?)
            ForEach(inbox.categories) { Text($0.label).tag(Optional($0)) }
        }
        .pickerStyle(.menu)
        if let url = entry.url, webURL(url.absoluteString) != nil {
            Divider()
            Button("Open Link") { NSWorkspace.shared.open(url) }
            Button("Copy Link") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(url.absoluteString, forType: .string)
            }
        }
        Divider()
        if entry.status == .inbox {
            Button("Mark as Completed") { setStatus(.completed) }
            Button("Archive") { setStatus(.archived) }
        } else {
            Button("Move to Inbox") { setStatus(.inbox) }
        }
        Divider()
        Button("Delete", role: .destructive) { inbox.delete(entry) }
    }

    private func setStatus(_ status: EntryStatus) {
        if status == .inbox { inbox.snooze(entry.id, until: nil) }
        else { _ = inbox.changeStatus([entry.id], to: status) }
    }

    private func action(_ title: String, icon: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) { Image(systemName: icon).frame(width: 18, height: 20) }
            .buttonStyle(.borderless).help(title).accessibilityLabel(title)
    }
}

struct InboxFeedback: View {
    @ObservedObject var inbox: Inbox

    var body: some View {
        if let error = inbox.error {
            VStack(alignment: .leading, spacing: 6) {
                Text(error).font(.caption).textSelection(.enabled)
                Button("Dismiss") { inbox.error = nil }.buttonStyle(.borderless)
            }
        }
        if !inbox.archivedForUndo.isEmpty {
            HStack {
                Text("Archived \(inbox.archivedForUndo.count)")
                Spacer()
                Button("Undo Archive") { inbox.undoArchive() }
            }
            .font(.callout)
        }
        if inbox.deleted != nil {
            HStack {
                Text("Entry deleted").foregroundStyle(.secondary)
                Spacer()
                Button("Undo") { inbox.undoDelete() }
            }
            .font(.callout)
        }
    }
}


struct EntryEmptyView: View {
    let searching: Bool

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: searching ? "magnifyingglass" : "tray")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text(searching ? "No matches" : "No entries")
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
