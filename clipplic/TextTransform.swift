//
//  TextTransform.swift
//  clipplic
//

import Foundation

/// Changes applied to text right before pasting ("Paste As…").
public enum TextTransform: String, CaseIterable, Identifiable, Sendable {
    case trimWhitespace
    case cleanLinks
    case joinLines
    case formatJSON
    case uppercase
    case lowercase
    case titleCase

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .trimWhitespace: "Trimmed"
        case .cleanLinks: "Clean Link (No Tracking)"
        case .joinLines: "Single Line"
        case .formatJSON: "Formatted JSON"
        case .uppercase: "UPPERCASE"
        case .lowercase: "lowercase"
        case .titleCase: "Title Case"
        }
    }

    public var systemImageName: String {
        switch self {
        case .trimWhitespace: "scissors"
        case .cleanLinks: "link"
        case .joinLines: "arrow.right.to.line"
        case .formatJSON: "curlybraces"
        case .uppercase: "textformat.size.larger"
        case .lowercase: "textformat.size.smaller"
        case .titleCase: "textformat"
        }
    }

    /// The transformed text, or nil when this transform doesn't apply or would change nothing.
    public nonisolated func apply(to text: String) -> String? {
        let result: String?
        switch self {
        case .trimWhitespace: result = Self.trimmed(text)
        case .cleanLinks: result = Self.removingTrackingParameters(from: text)
        case .joinLines: result = Self.joinedLines(text)
        case .formatJSON: result = Self.formattedJSON(text)
        case .uppercase: result = text.uppercased()
        case .lowercase: result = text.lowercased()
        case .titleCase: result = text.capitalized
        }
        guard let result, result != text, !result.isEmpty else { return nil }
        return result
    }

    /// Transforms worth offering for this text, in menu order. Uses quick checks that stop early,
    /// because SwiftUI rebuilds menus on every redraw and clips can be megabytes long.
    /// `apply(to:)` still decides the result when one is picked.
    public nonisolated static func available(for text: String) -> [TextTransform] {
        allCases.filter { $0.mightApply(to: text) }
    }

    nonisolated func mightApply(to text: String) -> Bool {
        switch self {
        // Byte and scalar scans: walking a String by Character took ~300 ms on a 2 MB clip.
        case .trimWhitespace:
            return Self.hasExtraWhitespace(text.utf8)
        case .cleanLinks:
            // Foundation's case-insensitive search took ~130 ms here; links are ASCII, so scan bytes.
            let bytes = Array(text.utf8)
            return Self.containsASCII("http", in: bytes) && Self.hasTrackingParameter(in: bytes)
        case .joinLines:
            return text.utf8.contains(where: { $0 == 0x0A || $0 == 0x0D })
        case .formatJSON:
            let first = text.utf8.first(where: { !Self.isASCIIWhitespace($0) })
            return first == UInt8(ascii: "{") || first == UInt8(ascii: "[")
        case .uppercase:
            return Self.containsLetter(in: text, ascii: { (0x61...0x7A).contains($0) }, unicode: \.properties.isLowercase)
        case .lowercase:
            return Self.containsLetter(in: text, ascii: { (0x41...0x5A).contains($0) }, unicode: \.properties.isUppercase)
        case .titleCase:
            return Self.containsLetter(in: text, ascii: { (0x41...0x5A).contains($0) || (0x61...0x7A).contains($0) }, unicode: \.properties.isAlphabetic)
        }
    }

    /// Checks ASCII bytes first and only walks Unicode scalars when the text has non-ASCII characters.
    private nonisolated static func containsLetter(in text: String, ascii: (UInt8) -> Bool, unicode: (Unicode.Scalar) -> Bool) -> Bool {
        var hasNonASCII = false
        for byte in text.utf8 {
            if ascii(byte) { return true }
            if byte >= 0x80 { hasNonASCII = true }
        }
        return hasNonASCII && text.unicodeScalars.contains(where: unicode)
    }

    /// Case-insensitive search for an ASCII needle.
    private nonisolated static func containsASCII(_ needle: String, in bytes: [UInt8]) -> Bool {
        let pattern = Array(needle.lowercased().utf8)
        guard let firstByte = pattern.first else { return true }
        guard bytes.count >= pattern.count else { return false }
        @inline(__always) func lower(_ b: UInt8) -> UInt8 { (0x41...0x5A).contains(b) ? b | 0x20 : b }
        var i = 0
        let end = bytes.count - pattern.count
        while i <= end {
            if lower(bytes[i]) == firstByte {
                var j = 1
                while j < pattern.count && lower(bytes[i + j]) == pattern[j] { j += 1 }
                if j == pattern.count { return true }
            }
            i += 1
        }
        return false
    }

    /// One pass: after each "?" or "&", reads the parameter name up to "=" and checks it against the list.
    private nonisolated static func hasTrackingParameter(in bytes: [UInt8]) -> Bool {
        let maxNameLength = 24
        var i = 0
        while i < bytes.count {
            let byte = bytes[i]
            i += 1
            guard byte == UInt8(ascii: "?") || byte == UInt8(ascii: "&") else { continue }
            var name: [UInt8] = []
            var j = i
            while j < bytes.count, name.count <= maxNameLength {
                let c = bytes[j]
                let isNameByte = (0x30...0x39).contains(c) || (0x41...0x5A).contains(c) || (0x61...0x7A).contains(c) || c == UInt8(ascii: "_")
                guard isNameByte else { break }
                name.append(c)
                j += 1
            }
            if j < bytes.count, bytes[j] == UInt8(ascii: "="), !name.isEmpty,
               isTrackingParameter(String(decoding: name, as: UTF8.self)) {
                return true
            }
        }
        return false
    }

    private nonisolated static func isASCIIWhitespace(_ byte: UInt8) -> Bool {
        byte == 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0D
    }

    /// Whitespace at either end, spaces before a line break, or 2+ blank lines in a row.
    private nonisolated static func hasExtraWhitespace(_ bytes: String.UTF8View) -> Bool {
        guard let first = bytes.first, let last = bytes.last else { return false }
        if isASCIIWhitespace(first) || isASCIIWhitespace(last) { return true }
        var previous: UInt8 = 0
        var beforePrevious: UInt8 = 0
        for byte in bytes {
            if byte == 0x0A {
                if previous == 0x20 || previous == 0x09 || previous == 0x0D { return true }
                if previous == 0x0A && beforePrevious == 0x0A { return true }
            }
            beforePrevious = previous
            previous = byte
        }
        return false
    }

    // MARK: - Implementations

    /// Trims the ends, drops trailing spaces on each line, and keeps at most one blank line in a row.
    nonisolated static func trimmed(_ text: String) -> String {
        var lines: [String] = []
        var blankRun = 0
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            var stripped = String(line)
            while let last = stripped.last, last == " " || last == "\t" || last == "\r" {
                stripped.removeLast()
            }
            if stripped.isEmpty {
                blankRun += 1
                if blankRun > 1 { continue }
            } else {
                blankRun = 0
            }
            lines.append(stripped)
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Joins lines with single spaces, e.g. text copied from a PDF.
    nonisolated static func joinedLines(_ text: String) -> String? {
        guard text.contains(where: \.isNewline) else { return nil }
        return text
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// Pretty-prints a JSON object or array. Returns nil for anything that isn't JSON.
    nonisolated static func formattedJSON(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first, first == "{" || first == "[",
              let data = trimmed.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let pretty = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .withoutEscapingSlashes]) else {
            return nil
        }
        return String(decoding: pretty, as: UTF8.self)
    }

    /// Query parameters used only to track clicks, never to pick the page.
    nonisolated static let trackingParameters: Set<String> = [
        "fbclid", "gclid", "gclsrc", "dclid", "gbraid", "wbraid", "msclkid", "yclid", "twclid", "ttclid",
        "igshid", "igsh", "si", "mc_cid", "mc_eid", "_hsenc", "_hsmi", "mkt_tok", "vero_id", "oly_enc_id", "oly_anon_id",
        "rb_clickid", "s_cid", "ref_src", "ref_url", "__s", "wickedid", "trk", "trkcampaign"
    ]

    nonisolated static func isTrackingParameter(_ name: String) -> Bool {
        let lower = name.lowercased()
        return lower.hasPrefix("utm_") || trackingParameters.contains(lower)
    }

    /// Removes tracking parameters from every web link in the text.
    nonisolated static func removingTrackingParameters(from text: String) -> String? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let matches = detector.matches(in: text, range: NSRange(text.startIndex..., in: text))
        var result = text
        var changed = false
        // Replace from the end so earlier ranges stay valid.
        for match in matches.reversed() {
            guard let range = Range(match.range, in: result) else { continue }
            let original = String(result[range])
            guard var components = URLComponents(string: original),
                  let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
                  let items = components.queryItems, !items.isEmpty else { continue }
            let kept = items.filter { !isTrackingParameter($0.name) }
            guard kept.count != items.count else { continue }
            components.queryItems = kept.isEmpty ? nil : kept
            if let cleaned = components.string {
                result.replaceSubrange(range, with: cleaned)
                changed = true
            }
        }
        return changed ? result : nil
    }
}
