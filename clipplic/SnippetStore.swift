//
//  SnippetStore.swift
//  clipplic
//

import AppKit
import Foundation
import Observation

/// Reusable text the user saves on purpose. Unlike history, snippets never expire.
public struct Snippet: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var title: String
    /// Short word to find it quickly by typing it in search, e.g. "sig" or "addr".
    public var keyword: String
    /// Text to paste; may contain placeholders such as {date} or {clipboard}.
    public var text: String
    public let createdAt: Date

    public init(id: UUID = UUID(), title: String, keyword: String = "", text: String, createdAt: Date = Date()) {
        self.id = id
        self.title = title
        self.keyword = keyword
        self.text = text
        self.createdAt = createdAt
    }
}

@Observable
@MainActor
public final class SnippetStore {
    public static let shared = SnippetStore()

    public private(set) var snippets: [Snippet] = []
    @ObservationIgnored private let fileURL: URL

    public init(folderName: String = "clipplic", fileName: String = "snippets.json") {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = appSupport.appendingPathComponent(folderName, isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        fileURL = directory.appendingPathComponent(fileName)
        if let data = try? Data(contentsOf: fileURL) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            snippets = (try? decoder.decode([Snippet].self, from: data)) ?? []
        }
    }

    @discardableResult
    public func add(title: String, keyword: String = "", text: String) -> Snippet {
        let snippet = Snippet(title: title, keyword: keyword, text: text)
        snippets.insert(snippet, at: 0)
        save()
        return snippet
    }

    /// Saves a history item's text as a snippet, titled with its first line.
    @discardableResult
    public func add(from item: ClipboardItem) -> Snippet? {
        guard let text = item.textContent, !text.isEmpty else { return nil }
        let firstLine = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: .newlines).first ?? ""
        let title = firstLine.isEmpty ? "Untitled snippet" : String(firstLine.prefix(40))
        return add(title: title, text: text)
    }

    public func update(_ snippet: Snippet) {
        guard let index = snippets.firstIndex(where: { $0.id == snippet.id }) else { return }
        snippets[index] = snippet
        save()
    }

    public func delete(id: UUID) {
        snippets.removeAll { $0.id == id }
        save()
    }

    public func snippet(id: UUID) -> Snippet? {
        snippets.first { $0.id == id }
    }

    /// Snippets matching a search: an exact keyword match comes first, then title, keyword and text matches.
    public func matching(_ query: String) -> [Snippet] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return snippets }
        let exact = snippets.filter { !$0.keyword.isEmpty && $0.keyword.caseInsensitiveCompare(query) == .orderedSame }
        let others = snippets.filter { snippet in
            !exact.contains(snippet)
                && (snippet.title.localizedCaseInsensitiveContains(query)
                    || snippet.keyword.localizedCaseInsensitiveContains(query)
                    || snippet.text.localizedCaseInsensitiveContains(query))
        }
        return exact + others
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted]
        guard let data = try? encoder.encode(snippets) else { return }
        try? data.write(to: fileURL, options: [.atomic])
    }
}

/// Fills in snippet placeholders when a snippet is pasted.
public enum SnippetExpander {
    public static let placeholders: [(token: String, meaning: String)] = [
        ("{date}", "today's date"),
        ("{time}", "the current time"),
        ("{datetime}", "date and time"),
        ("{clipboard}", "what's on the clipboard now"),
    ]

    public static func expand(_ template: String, now: Date = Date(), clipboard: String? = nil) -> String {
        var result = template
        result = result.replacingOccurrences(of: "{datetime}", with: now.formatted(date: .abbreviated, time: .shortened))
        result = result.replacingOccurrences(of: "{date}", with: now.formatted(date: .abbreviated, time: .omitted))
        result = result.replacingOccurrences(of: "{time}", with: now.formatted(date: .omitted, time: .shortened))
        if result.contains("{clipboard}") {
            let current = clipboard ?? NSPasteboard.general.string(forType: .string) ?? ""
            result = result.replacingOccurrences(of: "{clipboard}", with: current)
        }
        return result
    }
}

extension ClipboardItem {
    /// Snippets are shown in the HUD as items so they reuse its list, keyboard and preview.
    static func displayItem(for snippet: Snippet) -> ClipboardItem {
        var item = ClipboardItem(
            id: snippet.id,
            contentType: .text,
            textContent: snippet.text,
            createdAt: snippet.createdAt,
            sourceAppName: snippet.keyword.isEmpty ? "Snippet" : "Snippet · \(snippet.keyword)",
            contentHash: "snippet:\(snippet.id.uuidString)"
        )
        item.displayTitle = snippet.title
        return item
    }

    var isSnippet: Bool { contentHash.hasPrefix("snippet:") }
}

/// Lets other windows open Settings on a given tab (e.g. Snippets from the HUD).
@Observable
@MainActor
final class SettingsRouter {
    static let shared = SettingsRouter()
    var tab: SettingsView.SettingsTab = .general
    var selectedSnippetId: UUID?
    private init() {}
}
