//
//  PasteStackService.swift
//  clipplic
//

import AppKit
import Observation
import SwiftUI

/// Pastes several items in order: the first goes on the clipboard, and every ⌘V the user
/// presses in another app loads the next one, until the stack is empty or Esc is pressed.
@Observable
@MainActor
final class PasteStackService {
    static let shared = PasteStackService()

    /// Items still to paste; the first one is on the clipboard now.
    private(set) var remaining: [ClipboardItem] = []
    private(set) var total = 0

    var isActive: Bool { !remaining.isEmpty }
    /// 1-based position of the item currently on the clipboard.
    var currentPosition: Int { total - remaining.count + 1 }

    @ObservationIgnored private var keyMonitor: Any?
    @ObservationIgnored private weak var manager: ClipboardManager?
    @ObservationIgnored private var advanceWork: DispatchWorkItem?

    private init() {}

    /// Starts a stack. Watching for ⌘V in other apps needs the Accessibility permission
    /// (the same one auto-paste uses); without it macOS is asked and nothing starts.
    @discardableResult
    func start(_ items: [ClipboardItem], manager: ClipboardManager) -> Bool {
        guard !items.isEmpty else { return false }
        guard PasteService.isAccessibilityPermissionGranted else {
            PasteService.requestAccessibilityPermission()
            return false
        }
        stop()
        self.manager = manager
        remaining = items
        total = items.count
        loadCurrent()
        keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { event in
            let isPaste = event.keyCode == 9 && event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock) == .command
            let isEscape = event.keyCode == 53
            guard isPaste || isEscape else { return }
            Task { @MainActor in
                if isEscape {
                    PasteStackService.shared.stop()
                } else {
                    PasteStackService.shared.didPaste()
                }
            }
        }
        PasteStackToast.shared.show()
        return true
    }

    func stop() {
        advanceWork?.cancel()
        advanceWork = nil
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
        keyMonitor = nil
        remaining = []
        total = 0
        PasteStackToast.shared.hide()
    }

    /// The target app has just handled ⌘V. Give it a moment to read the clipboard, then load the next item.
    func didPaste() {
        guard isActive else { return }
        advanceWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.advance() }
        }
        advanceWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    /// Moves to the next item; exposed for tests.
    func advance() {
        guard isActive else { return }
        remaining.removeFirst()
        if remaining.isEmpty {
            stop()
        } else {
            loadCurrent()
        }
    }

    private func loadCurrent() {
        guard let item = remaining.first else { return }
        // Keep history order stable while the stack runs.
        manager?.copyToClipboard(item, updateTimestamp: false)
    }
}

// MARK: - Toast

/// A small non-interactive panel at the bottom of the screen showing the stack's progress.
@MainActor
final class PasteStackToast {
    static let shared = PasteStackToast()
    private var panel: NSPanel?

    private init() {}

    func show() {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        position(panel)
        panel.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
    }

    private func makePanel() -> NSPanel {
        let size = NSSize(width: 380, height: 52)
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        let host = NSHostingView(rootView: PasteStackToastView())
        host.frame = NSRect(origin: .zero, size: size)
        panel.contentView = host
        return panel
    }

    private func position(_ panel: NSPanel) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: visible.midX - panel.frame.width / 2, y: visible.minY + 48))
    }
}

private struct PasteStackToastView: View {
    private let stack = PasteStackService.shared
    private let preferences = PreferencesService.shared

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "square.stack.3d.up.fill")
                .font(.system(size: 16))
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text("Paste stack \(stack.currentPosition) of \(stack.total)")
                    .font(.system(size: 12, weight: .semibold))
                Text(stack.remaining.first?.previewTitle ?? "")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            HStack(spacing: 4) {
                KeyHint(key: "⌘V")
                Text("next").font(.system(size: 11)).foregroundStyle(.secondary)
                KeyHint(key: "esc")
                Text("stop").font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .frame(width: 380, height: 52)
        .hudBackground(preferences.hudBackgroundStyle, cornerRadius: 14)
    }
}
