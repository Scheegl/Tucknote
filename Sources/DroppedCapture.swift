import SwiftUI
import UniformTypeIdentifiers

@MainActor
enum DroppedCapture {
    static let types: [UTType] = [.url, .plainText]

    static func receive(_ providers: [NSItemProvider], deliver: @escaping @MainActor ([String]) -> Void) -> Bool {
        guard !providers.isEmpty else { return false }
        Task { @MainActor in
            var values: [String] = []
            for provider in providers {
                if let value = await load(provider), let text = CaptureInput.validate(value) {
                    let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
                    if words.count > 1, words.allSatisfy({ webURL($0) != nil }) {
                        values.append(contentsOf: words)
                    } else {
                        values.append(text)
                    }
                }
            }
            deliver(values)
        }
        return true
    }

    private static func load(_ provider: NSItemProvider) async -> String? {
        let text: String?
        if provider.canLoadObject(ofClass: NSString.self) {
            text = await withCheckedContinuation { continuation in
                provider.loadObject(ofClass: NSString.self) { item, _ in
                    continuation.resume(returning: item as? String)
                }
            }
        } else {
            text = nil
        }

        // A text selection can advertise a URL representation synthesized from its first line.
        if let text, text.contains(where: \.isWhitespace),
           let first = text.split(whereSeparator: \.isWhitespace).first,
           text.contains(where: \.isNewline) || webURL(String(first)) != nil {
            return text
        }
        guard provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
              provider.canLoadObject(ofClass: NSURL.self) else { return text }
        let url: URL? = await withCheckedContinuation { continuation in
            provider.loadObject(ofClass: NSURL.self) { item, _ in
                continuation.resume(returning: item as? URL)
            }
        }
        if let url, url.isFileURL { return nil }
        return url.flatMap { webURL($0.absoluteString)?.absoluteString } ?? text
    }
}
