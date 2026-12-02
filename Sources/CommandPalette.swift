import SwiftUI

struct PaletteCommand: Identifiable {
    let id: String
    let title: String
    let icon: String
    let action: () -> Void
}

struct CommandPalette: View {
    let commands: [PaletteCommand]
    let entries: [Entry]
    let choose: (Entry) -> Void
    let dismiss: () -> Void

    @State private var query = ""
    @FocusState private var focused: Bool

    private var results: [PaletteCommand] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let actions = commands.filter { command in
            words.allSatisfy { command.title.localizedStandardContains($0) }
        }
        guard !words.isEmpty else { return actions }
        let matches = entries.lazy.filter { $0.matches(words) }.prefix(15).map { entry in
            PaletteCommand(id: entry.id.uuidString, title: entry.title, icon: "tray") { choose(entry) }
        }
        return actions + Array(matches)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Search commands or entries", text: $query)
                .focused($focused)
                .onSubmit {
                    if let first = results.first { run(first) }
                }
                .modifier(TucknoteField(icon: "magnifyingglass"))
            if results.isEmpty {
                EntryEmptyView(searching: true).frame(minHeight: 100)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(results) { command in
                            Button { run(command) } label: {
                                Label(command.title, systemImage: command.icon)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 4)
                            }
                        }
                    }
                }
                .frame(maxHeight: 280)
            }
            Button("Cancel", action: dismiss).keyboardShortcut(.cancelAction)
        }
        .padding(18)
        .frame(width: 440)
        .modifier(TucknoteSurface())
        .onAppear { DispatchQueue.main.async { focused = true } }
    }

    private func run(_ command: PaletteCommand) {
        dismiss()
        command.action()
    }
}
