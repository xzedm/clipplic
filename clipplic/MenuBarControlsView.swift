//
//  MenuBarControlsView.swift
//  clipplic
//

import SwiftUI

struct MenuBarControlsView: View {
    @Environment(ClipboardManager.self) private var manager
    private let preferences = PreferencesService.shared

    var body: some View {
        Text(manager.isMonitoring ? "Clipboard capture is active" : "Clipboard capture is paused")
        Text("\(manager.items.count) items in history · \(manager.pinnedCount) pinned")

        Divider()

        Button {
            manager.toggleMonitoring()
        } label: {
            Label(manager.isMonitoring ? "Pause Clipboard Capture" : "Resume Clipboard Capture", systemImage: manager.isMonitoring ? "pause.circle" : "play.circle")
        }

        if PasteStackService.shared.isActive {
            Button {
                PasteStackService.shared.stop()
            } label: {
                Label("Stop Paste Stack (\(PasteStackService.shared.currentPosition) of \(PasteStackService.shared.total))", systemImage: "square.stack.3d.up.slash")
            }
        }

        Button {
            PasteService.shared.recordFrontmostApp()
            PasswordGeneratorModel.shared.present()
            FloatingPanelController.shared.show()
        } label: {
            Label("Generate Password…", systemImage: "key")
        }

        Toggle("Copy Screenshots Automatically", isOn: Bindable(preferences).autoCopyScreenshots)

        Divider()

        Button {
            FloatingPanelController.shared.hide()
            SettingsWindowController.shared.show()
        } label: {
            Label("Settings…", systemImage: "gearshape")
        }
        .keyboardShortcut(",", modifiers: .command)

        Button {
            FloatingPanelController.shared.hide()
            NSApp.activate()
            NSApp.orderFrontStandardAboutPanel(options: [.applicationName: "Clipplic"])
        } label: {
            Label("About Clipplic", systemImage: "info.circle")
        }

        if UpdaterService.shared.isConfigured {
            Button {
                FloatingPanelController.shared.hide()
                UpdaterService.shared.checkForUpdates()
            } label: {
                Label("Check for Updates…", systemImage: "arrow.down.circle")
            }
            .disabled(!UpdaterService.shared.canCheckForUpdates)
        }

        Divider()

        Button {
            NSApp.terminate(nil)
        } label: {
            Label("Quit Clipplic", systemImage: "power")
        }
        .keyboardShortcut("q", modifiers: .command)
    }
}
