//
//  SearchQuery.swift
//  clipplic
//

import Foundation

/// A history search with optional filters typed into the search field:
/// `app:Safari` (or `app:"Google Chrome"`), `date:today`, `date:yesterday`, `date:week`, `is:pinned`.
/// Everything else is matched as text.
public struct SearchQuery: Equatable, Sendable {
    public enum DateFilter: String, Sendable {
        case today, yesterday, week
    }

    public var text: String = ""
    public var app: String?
    public var date: DateFilter?
    public var pinnedOnly = false

    public var isEmpty: Bool { text.isEmpty && app == nil && date == nil && !pinnedOnly }

    public static func parse(_ raw: String) -> SearchQuery {
        var query = SearchQuery()
        var words: [String] = []
        for token in tokenize(raw) {
            let lower = token.lowercased()
            if lower.hasPrefix("app:"), token.count > 4 {
                query.app = String(token.dropFirst(4))
            } else if lower.hasPrefix("date:"), let filter = DateFilter(rawValue: String(lower.dropFirst(5))) {
                query.date = filter
            } else if lower == "is:pinned" {
                query.pinnedOnly = true
            } else {
                words.append(token)
            }
        }
        query.text = words.joined(separator: " ")
        return query
    }

    public func matches(_ item: ClipboardItem, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        if pinnedOnly && !item.isPinned { return false }
        if let app {
            guard let name = item.sourceAppName, name.localizedCaseInsensitiveContains(app) else { return false }
        }
        if let date, !Self.date(item.createdAt, matches: date, now: now, calendar: calendar) { return false }
        guard !text.isEmpty else { return true }
        if let content = item.textContent, content.localizedCaseInsensitiveContains(text) { return true }
        if let name = item.sourceAppName, name.localizedCaseInsensitiveContains(text) { return true }
        if let files = item.filePaths, files.contains(where: { $0.localizedCaseInsensitiveContains(text) }) { return true }
        return false
    }

    private static func date(_ date: Date, matches filter: DateFilter, now: Date, calendar: Calendar) -> Bool {
        switch filter {
        case .today:
            return calendar.isDate(date, inSameDayAs: now)
        case .yesterday:
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: now) else { return false }
            return calendar.isDate(date, inSameDayAs: yesterday)
        case .week:
            guard let start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)) else { return false }
            return date >= start
        }
    }

    /// Splits on spaces, keeping quoted parts together: `app:"Google Chrome" notes` → [app:Google Chrome, notes].
    private static func tokenize(_ raw: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        var inQuotes = false
        for character in raw {
            if character == "\"" {
                inQuotes.toggle()
            } else if character == " " && !inQuotes {
                if !current.isEmpty { tokens.append(current) }
                current = ""
            } else {
                current.append(character)
            }
        }
        if !current.isEmpty { tokens.append(current) }
        return tokens
    }
}
