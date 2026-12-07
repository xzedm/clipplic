//
//  ClipplicIntents.swift
//  clipplic
//

import AppIntents
import Foundation

// Actions for the Shortcuts app. Sensitive items (passwords, concealed tokens) are never returned.

nonisolated struct GetLatestClipboardItemIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Latest Clipboard Item"
    static let description = IntentDescription("Returns the text of the most recent text item in Clipplic's history.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        .result(value: ClipplicIntentData.texts(matching: "", limit: 1).first ?? "")
    }
}

nonisolated struct SearchClipboardHistoryIntent: AppIntent {
    static let title: LocalizedStringResource = "Search Clipboard History"
    static let description = IntentDescription("Finds text items in Clipplic's history. Supports filters like app:Safari and date:today.")

    @Parameter(title: "Search", default: "")
    var query: String

    @Parameter(title: "Maximum Results", default: 10, inclusiveRange: (1, 100))
    var limit: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Search clipboard history for \(\.$query)") {
            \.$limit
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[String]> {
        .result(value: ClipplicIntentData.texts(matching: query, limit: limit))
    }
}

nonisolated struct OpenClipboardHistoryIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Clipboard History"
    static let description = IntentDescription("Shows Clipplic's clipboard window.")

    @MainActor
    func perform() async throws -> some IntentResult {
        PasteService.shared.recordFrontmostApp()
        FloatingPanelController.shared.show()
        return .result()
    }
}

nonisolated struct ClipplicShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: GetLatestClipboardItemIntent(),
            phrases: ["Get latest clipboard item from \(.applicationName)"],
            shortTitle: "Latest Clipboard Item",
            systemImageName: "doc.on.clipboard"
        )
        AppShortcut(
            intent: SearchClipboardHistoryIntent(),
            phrases: ["Search \(.applicationName) history"],
            shortTitle: "Search Clipboard History",
            systemImageName: "magnifyingglass"
        )
        AppShortcut(
            intent: OpenClipboardHistoryIntent(),
            phrases: ["Open \(.applicationName)"],
            shortTitle: "Open Clipboard History",
            systemImageName: "list.bullet.rectangle"
        )
    }
}

@MainActor
enum ClipplicIntentData {
    /// Text of matching history items, newest first, never sensitive ones.
    static func texts(matching query: String, limit: Int, in items: [ClipboardItem]? = nil) -> [String] {
        let items = items ?? ClipboardManager.shared.items
        let parsed = SearchQuery.parse(query)
        let now = Date()
        return items
            .filter { !$0.isSensitive && $0.textContent?.isEmpty == false && [.text, .code, .url, .rtf].contains($0.contentType) }
            .filter { parsed.matches($0, now: now) }
            .prefix(max(1, limit))
            .compactMap(\.textContent)
    }
}
