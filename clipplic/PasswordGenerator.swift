//
//  PasswordGenerator.swift
//  clipplic
//

import AppKit
import Foundation
import Observation

/// What kind of password to make. Saved between launches; passwords themselves never are.
public struct PasswordOptions: Codable, Equatable, Sendable {
    public enum Style: String, Codable, CaseIterable, Identifiable, Sendable {
        case characters
        case words

        public var id: String { rawValue }
        public var title: String { self == .characters ? "Random" : "Words" }
    }

    public static let lengthRange = 8...64
    public static let wordCountRange = 4...10

    public var style: Style = .characters
    public var length = 20
    public var includesNumbers = true
    public var includesSymbols = true
    public var avoidsLookAlikes = true
    public var wordCount = 7

    public init() {}

    /// Keeps values read from disk inside the supported ranges.
    var clamped: PasswordOptions {
        var copy = self
        copy.length = min(max(length, Self.lengthRange.lowerBound), Self.lengthRange.upperBound)
        copy.wordCount = min(max(wordCount, Self.wordCountRange.lowerBound), Self.wordCountRange.upperBound)
        return copy
    }
}

/// Makes passwords with the system's cryptographically secure random generator.
public enum PasswordGenerator {
    static let lookAlikes: Set<Character> = ["O", "0", "o", "I", "l", "1"]
    static let lowercase = Array("abcdefghijklmnopqrstuvwxyz")
    static let uppercase = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
    static let digits = Array("0123456789")
    /// Symbols that sign-up forms commonly accept.
    static let symbols = Array("!@#$%^&*-_=+?")

    /// The character groups in use. Every password contains at least one from each.
    static func groups(for options: PasswordOptions) -> [[Character]] {
        var groups = [lowercase, uppercase]
        if options.includesNumbers { groups.append(digits) }
        if options.includesSymbols { groups.append(symbols) }
        guard options.avoidsLookAlikes else { return groups }
        return groups.map { $0.filter { !lookAlikes.contains($0) } }
    }

    public static func generate(_ options: PasswordOptions) -> String {
        var random = SystemRandomNumberGenerator()
        return generate(options, using: &random)
    }

    static func generate<R: RandomNumberGenerator>(_ options: PasswordOptions, using random: inout R) -> String {
        let options = options.clamped
        switch options.style {
        case .characters:
            let groups = groups(for: options)
            let alphabet = groups.flatMap { $0 }
            // Draw whole passwords until one has every group. Forcing a digit into a fixed spot
            // instead would make some passwords likelier than others.
            while true {
                let password = (0..<options.length).map { _ in alphabet.randomElement(using: &random)! }
                if groups.allSatisfy({ group in password.contains(where: group.contains) }) {
                    return String(password)
                }
            }
        case .words:
            let words = (0..<options.wordCount).map { _ in PasswordWordList.words.randomElement(using: &random)! }
            return words.joined(separator: "-")
        }
    }

    /// log2 of how many equally likely passwords these options can produce.
    public static func entropyBits(_ options: PasswordOptions) -> Double {
        let options = options.clamped
        switch options.style {
        case .words:
            return Double(options.wordCount) * log2(Double(PasswordWordList.words.count))
        case .characters:
            let sizes = groups(for: options).map(\.count)
            let total = sizes.reduce(0, +)
            // Inclusion–exclusion: share of random strings that contain every group.
            var share = 0.0
            for mask in 0..<(1 << sizes.count) {
                let excluded = sizes.indices.filter { mask & (1 << $0) != 0 }
                let left = total - excluded.reduce(0) { $0 + sizes[$1] }
                let term = pow(Double(left) / Double(total), Double(options.length))
                share += excluded.count.isMultiple(of: 2) ? term : -term
            }
            return Double(options.length) * log2(Double(total)) + log2(share)
        }
    }

    public enum Strength: String, Sendable {
        case fair = "Fair"
        case strong = "Strong"
        case veryStrong = "Very strong"

        init(bits: Double) {
            switch bits {
            case ..<65: self = .fair
            case ..<100: self = .strong
            default: self = .veryStrong
            }
        }
    }
}

/// State of the generator screen in the HUD.
@Observable
@MainActor
public final class PasswordGeneratorModel {
    public static let shared = PasswordGeneratorModel()

    private static let optionsKey = "clipplic_password_options"
    private let defaults: UserDefaults

    public private(set) var isPresented = false
    public private(set) var password = ""
    /// True after Copy, until a new password is made.
    public private(set) var didCopy = false

    public var options: PasswordOptions {
        didSet {
            guard options != oldValue else { return }
            if let data = try? JSONEncoder().encode(options) { defaults.set(data, forKey: Self.optionsKey) }
            if isPresented { regenerate() }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.options = defaults.data(forKey: Self.optionsKey)
            .flatMap { try? JSONDecoder().decode(PasswordOptions.self, from: $0) }?.clamped ?? PasswordOptions()
    }

    public func present() {
        regenerate()
        isPresented = true
    }

    /// Closes the screen and forgets the password shown.
    public func dismiss() {
        guard isPresented else { return }
        isPresented = false
        password = ""
        didCopy = false
    }

    public func regenerate() {
        password = PasswordGenerator.generate(options)
        didCopy = false
    }

    public func copy() {
        PasteStackService.shared.stop()
        SecretClipboard.shared.copy(password)
        didCopy = true
    }

    static let passwordsAppURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Passwords")

    /// Copies the password and opens Apple Passwords, so it can be pasted into a new entry there.
    /// (Apple offers no way for other Mac apps to add the entry themselves.)
    public func copyAndOpenPasswords() {
        guard let url = Self.passwordsAppURL else { return }
        copy()
        FloatingPanelController.shared.hide()
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    /// Pastes into the app the user came from.
    public func paste() {
        PasteService.shared.restoreAndPaste(secret: password)
    }
}
