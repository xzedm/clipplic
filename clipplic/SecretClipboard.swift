//
//  SecretClipboard.swift
//  clipplic
//

import AppKit
import Foundation

/// Puts a secret on the clipboard so it stays off other devices, is marked for other clipboard
/// apps to skip, and is removed after a while.
@MainActor
public final class SecretClipboard {
    public static let shared = SecretClipboard()

    public static let lifetimeSeconds = 60

    private let pasteboard: NSPasteboard
    private let lifetime: Duration
    private var clearTask: Task<Void, Never>?
    private var secretChangeCount: Int?

    /// Called after every write, so the clipboard monitor can skip it.
    var onWrite: (() -> Void)?

    init(pasteboard: NSPasteboard = .general, lifetime: Duration = .seconds(SecretClipboard.lifetimeSeconds)) {
        self.pasteboard = pasteboard
        self.lifetime = lifetime
    }

    public func copy(_ secret: String) {
        // Not offered to the user's other devices through Universal Clipboard.
        pasteboard.prepareForNewContents(with: .currentHostOnly)
        let item = NSPasteboardItem()
        item.setString(secret, forType: .string)
        item.setString("", forType: .init("org.nspasteboard.ConcealedType"))
        item.setString("", forType: .init("org.nspasteboard.TransientType"))
        pasteboard.writeObjects([item])
        secretChangeCount = pasteboard.changeCount
        onWrite?()

        clearTask?.cancel()
        // The continuous clock keeps counting while the Mac sleeps.
        clearTask = Task { [weak self, lifetime] in
            try? await Task.sleep(for: lifetime, clock: .continuous)
            guard !Task.isCancelled else { return }
            self?.clear()
        }
    }

    /// Removes the secret, unless something else was copied since.
    public func clear() {
        clearTask?.cancel()
        clearTask = nil
        defer { secretChangeCount = nil }
        guard let secretChangeCount, pasteboard.changeCount == secretChangeCount else { return }
        pasteboard.clearContents()
        onWrite?()
    }
}
