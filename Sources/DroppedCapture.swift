import SwiftUI
import UniformTypeIdentifiers

@MainActor
enum DroppedCapture {
    // WebKit and Chromium use this pasteboard type for browser bookmarks.
    static let browserBookmarks = UTType("dyn.ah62d4rv4gu8zs3pcnzme2641rf4guzdmsv0gn64uqm10c6xenv61a3k")!
    static let types: [UTType] = [browserBookmarks, .url, .plainText]

    static func receive(_ providers: [NSItemProvider], deliver: @escaping @MainActor ([String]) -> Void) -> Bool {
        guard !providers.isEmpty else { return false }
        Task { @MainActor in
            var values: [String] = []
            var seenURLs = Set<String>()
            for provider in providers {
                for value in await load(provider) {
                    if webURL(value) != nil, !seenURLs.insert(value).inserted { continue }
                    values.append(value)
                }
            }
            deliver(values)
        }
        return true
    }

    private static func load(_ provider: NSItemProvider) async -> [String] {
        if let data = await representation(of: browserBookmarks, from: provider),
           let bookmarks = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [[String]],
           bookmarks.count == 2, bookmarks[0].count == bookmarks[1].count {
            let urls = bookmarks[0].compactMap(httpAddress)
            if !urls.isEmpty { return urls }
        }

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

        guard !provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) else { return [] }
        let plain = text.flatMap(CaptureInput.validate)
        if let plain {
            let words = plain.split(whereSeparator: \.isWhitespace).map(String.init)
            if words.count > 1, words.allSatisfy({ webURL($0) != nil }) { return words }
        }

        if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            let url: URL?
            if provider.canLoadObject(ofClass: NSURL.self) {
                url = await withCheckedContinuation { continuation in
                    provider.loadObject(ofClass: NSURL.self) { item, _ in
                        continuation.resume(returning: item as? URL)
                    }
                }
            } else {
                url = nil
            }
            if let url { return httpAddress(url.absoluteString).map { [$0] } ?? [] }
            if let data = await representation(of: .url, from: provider),
               let address = String(data: data, encoding: .utf8).flatMap(httpAddress) {
                return [address]
            }
        }

        return plain.map { [$0] } ?? []
    }

    private static func httpAddress(_ raw: String) -> String? {
        CaptureInput.validate(raw).flatMap(webURL)?.absoluteString
    }

    private static func representation(of type: UTType, from provider: NSItemProvider) async -> Data? {
        let identifier = type.identifier
        guard provider.hasItemConformingToTypeIdentifier(identifier) else { return nil }
        return await withCheckedContinuation { continuation in
            provider.loadDataRepresentation(forTypeIdentifier: identifier) { data, _ in
                continuation.resume(returning: data)
            }
        }
    }
}
