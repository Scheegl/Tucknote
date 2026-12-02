import AppKit
import SwiftUI

@MainActor
struct EntryDetail: View {
    @ObservedObject var inbox: Inbox
    let entry: Entry
    @Binding var note: String
    let saveNote: () -> Void
    let edit: () -> Void
    var skip: (() -> Void)? = nil

    @State private var choosingDate = false
    @State private var customDate = Date().addingTimeInterval(3600)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let source = entry.siteTag {
                    Text(source).font(.caption.weight(.semibold)).foregroundStyle(.tint)
                }
                Text(entry.title)
                    .font(.system(.title2, design: .rounded, weight: .semibold))
                    .textSelection(.enabled)
                if let description = entry.linkDescription {
                    Text(description).foregroundStyle(.secondary).textSelection(.enabled)
                }
                if entry.isSnoozed(at: inbox.now), let date = entry.snoozedUntil {
                    Label(date.formatted(date: .abbreviated, time: .shortened), systemImage: "moon")
                        .font(.callout).foregroundStyle(.secondary)
                }
                if let url = entry.url.flatMap({ webURL($0.absoluteString) }) {
                    Button {
                        NSWorkspace.shared.open(url)
                    } label: {
                        Label("Open Link", systemImage: "arrow.up.right")
                    }
                    .buttonStyle(TucknoteFlatButton(emphasized: true))
                }
                Divider()
                Picker("Category", selection: Binding(
                    get: { entry.category },
                    set: { category in inbox.update(entry.id) { $0.category = category } }
                )) {
                    Text("No category").tag(nil as Category?)
                    ForEach(inbox.categories) { Text($0.label).tag(Optional($0)) }
                }
                .pickerStyle(.menu)
                .buttonStyle(.borderless)
                Text("Note").font(.callout.weight(.semibold))
                TextEditor(text: $note)
                    .font(.body)
                    .frame(minHeight: 65, idealHeight: 85)
                    .modifier(TucknoteNoteField())
                    .accessibilityLabel("Note")
                if note != (entry.note ?? "") {
                    Button("Save Note", action: saveNote)
                }
                Divider()
                if entry.status == .inbox {
                    HStack {
                        SnoozeMenu(inbox: inbox, entry: entry, chooseDate: {
                            customDate = Date().addingTimeInterval(3600)
                            choosingDate = true
                        })
                        Button("Complete") { _ = inbox.changeStatus([entry.id], to: .completed) }
                    }
                    HStack {
                        Button("Archive") { _ = inbox.changeStatus([entry.id], to: .archived) }
                        if let skip { Button("Next", action: skip) }
                    }
                } else {
                    Button("Move to Inbox") { inbox.snooze(entry.id, until: nil) }
                }
                HStack {
                    Button(entry.pinned ? "Unpin" : "Pin") { inbox.update(entry.id) { $0.pinned.toggle() } }
                    Button("Edit…", action: edit)
                }
            }
            .buttonStyle(TucknoteFlatButton())
            .padding(17)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(.tint.opacity(0.035))
        .sheet(isPresented: $choosingDate) {
            VStack(alignment: .leading, spacing: 16) {
                DatePicker("Snooze until", selection: $customDate, in: Date()...)
                HStack {
                    Button("Cancel") { choosingDate = false }.keyboardShortcut(.cancelAction)
                    Spacer()
                    Button("Snooze") {
                        if inbox.snooze(entry.id, until: customDate) { choosingDate = false }
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(20)
            .modifier(TucknoteSurface())
        }
    }
}

@MainActor
private struct SnoozeMenu: View {
    let inbox: Inbox
    let entry: Entry
    let chooseDate: () -> Void

    var body: some View {
        Menu {
            Button("Tomorrow") { inbox.snoozeUntilTomorrow(entry.id) }
            Button("This Weekend") { snoozeUntilSaturday() }
            Button("Choose Date…", action: chooseDate)
            if entry.isSnoozed(at: inbox.now) {
                Divider()
                Button("Bring Back Now") { inbox.snooze(entry.id, until: nil) }
            }
        } label: {
            Label("Snooze", systemImage: "moon")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private func snoozeUntilSaturday() {
        let calendar = Calendar.current
        if let date = calendar.nextDate(after: Date(), matching: DateComponents(hour: 9, weekday: 7),
                                        matchingPolicy: .nextTime) {
            inbox.snooze(entry.id, until: date)
        }
    }
}
