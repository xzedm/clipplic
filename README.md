# 🍎 Clipplic — Native macOS Clipboard Manager

> **A fast, lightweight, privacy-first clipboard manager handcrafted for macOS using Swift, SwiftUI, and AppKit.**

[![Platform](https://img.shields.io/badge/Platform-macOS%2014.0%2B-blue?logo=apple&style=flat-square)](#)
[![Language](https://img.shields.io/badge/Swift-6.0%20%2F%20SwiftUI-orange?logo=swift&style=flat-square)](#)
[![License](https://img.shields.io/badge/License-MIT-green?style=flat-square)](#)
[![Privacy](https://img.shields.io/badge/Privacy-100%25%20Local--First-success?style=flat-square)](#)

---

## 🌟 Overview

**Clipplic** is a modern, native macOS clipboard manager designed to live quietly in your menu bar and trigger instantly with a global hotkey (**`⌘ + Shift + V`**). It offers a Spotlight-style HUD, automatic screenshot capture, Finder file support, live Quick Look preview, and robust privacy exclusions for sensitive apps.

### Core Principles

* 🔒 **100% Local-First:** No cloud upload, no analytics, no network telemetry, no external servers.
* ⚡ **Ultra-Lightweight:** 0.0% idle CPU usage and under 25 MB RAM.
* 🍎 **Pure macOS Native:** Handcrafted with SwiftUI, AppKit (`NSPasteboard`), Carbon Hotkeys, and `ServiceManagement`.
* 🛡️ **Privacy by Design:** Automatically detects and filters password managers and sensitive credentials.

---

## ✨ Key Features

### 1. 🚀 Global Spotlight HUD (`⌘ + Shift + V`)
* Trigger an ultra-responsive, floating Spotlight-style overlay from **any application** (VS Code, Chrome, Terminal, Slack, etc.).
* **Keyboard-First Workflow:** Navigate with `↑` / `↓`, quick-paste top items with `⌘1`–`⌘9`, paste as plain text with `⇧↵`, toggle pin with `⌘P`, delete with `⌘⌫`, and dismiss with `Esc`.
* **Compact Layout:** A single history list with search, source-app icons, and filter buttons below the search bar. Clearly labeled Preview, Pin, and Paste buttons keep everyday actions visible without shortcut clutter; deletion and settings live in the actions menu. The expand icon opens a wider HUD with an automatic preview beside the history list.

### Menu Bar Controls
* Clicking the Clipplic menu-bar icon opens app controls: capture status, history counts, pause/resume capture, automatic screenshot copying, Settings, About, and Quit.
* Open clipboard history with the configured global shortcut (default **`⌘ + Shift + V`**).

### 2. ⚡ Auto-Paste Simulation
* Press **`Enter`** on any item to automatically restore it to the clipboard, refocus your previous application, and paste directly into your active text field via synthetic `⌘V` keystrokes.
* Press **`Shift + Enter`** (or choose **Paste as Plain Text** from the right-click menu) to paste without fonts, colours, or other rich-text formatting.

### 3. 🖼️ Screenshots & Rich Media Support
* **Full Image Support:** Captures PNG, TIFF, and clipboard image data.
* **Automated Screenshot Watcher:** Automatically detects and captures screenshots created with `⌘⇧3` and `⌘⇧4` into your history without needing to manually copy them.
* **Fast Screenshot Paste (Instant `⌘V`):** Newly captured screenshots are automatically copied to the system clipboard in universal formats (`public.png`, `public.tiff`, and file URL). You can immediately press **`⌘V`** in Telegram, Slack, Discord, Chrome, Figma, or Notes to paste the screenshot without touching `⌘⇧V`.
* **Image Thumbnails:** Compact thumbnails in the history list and a larger, aspect-fit preview on demand.

### 3a. 🔤 Text in Screenshots (OCR)
* Clipplic reads the text in screenshots and copied images using Apple's Vision framework, entirely on your Mac. Nothing is uploaded.
* **Search finds words inside images:** type part of an error message to find the screenshot it came from.
* Copy or paste the text out of an image from its preview, the right-click menu, or the ••• menu. Images with text show a small text icon.
* Mixed languages (for example English and Russian) are detected automatically. Turn it off in Settings → General → Screenshots.

### 3b. ✂️ Paste As… (Text Tools)
* Right-click a text item (or use the ••• menu) and choose **Paste As…** to paste a cleaned-up version without changing your history:
  * **Trimmed:** removes extra spaces and blank lines.
  * **Clean Link:** strips tracking codes such as `utm_source`, `fbclid`, and `gclid` from links.
  * **Single Line:** joins lines, handy for text copied from PDFs.
  * **Formatted JSON:** pretty-prints JSON.
  * **UPPERCASE**, **lowercase**, and **Title Case**.
* Only the options that fit the selected text are shown.

### 4. 👁️ Spacebar Preview
* Tap **`Spacebar`** on a highlighted item to open its preview. Press Space or Esc to return to history.
* Displays image geometry ($W \times H\text{ px}$), exact file sizes, and file system paths.

### 5. 📁 Finder Files & Multi-File Selections
* Copying files or folders in Finder records their file URLs and native macOS file icons.
* Detail pane lists individual file sizes, parent directory paths, and includes a **"Reveal in Finder"** quick action.

### 6. 🔍 Real-Time Search & Category Filters
* Instant case-insensitive search across text contents, URLs, code snippets, file paths, and source app names.
* Filter buttons below the HUD search bar offer **All**, **Images**, **Files**, **Text**, **Links**, **Code**, and **Rich text**.

### 7. 🛡️ Privacy Controls & App Blacklisting
* **Password Manager Protection:** Automatically skips passwords and transient tokens from 1Password, Bitwarden, KeePassXC, and Apple Keychain.
* **Ignored Applications Blacklist:** Exclude specific applications (e.g., Terminal, iTerm2) so sensitive commands or tokens are never recorded.

### 8. 💾 Storage Management & Retention Rules
* Configurable history limits ($100$, $300$, $500$, $1,000$, or $5,000$ items).
* Auto-delete unpinned items older than $7\text{ days}$, $30\text{ days}$, $90\text{ days}$, or $1\text{ year}$.
* Pinned items (`isPinned = true`) are permanent and never auto-deleted.
* In-memory `NSCache` with a 50 MB hard ceiling for zero-latency image decoding and automatic memory purging under system pressure.

### 9. 🔄 Automatic Updates
* Clipplic checks for new versions once a day with [Sparkle](https://sparkle-project.org) and installs them after you confirm. Use **Check for Updates…** in the menu bar menu to check right away, or turn automatic checks off in Settings.

### 10. 🚀 Launch at Login
* Native macOS `SMAppService` integration configurable with one click in Settings.

---

## 📦 Installation & macOS Security

### 1. Download & Install
Download the latest release and drag **`Clipplic.app`** into your `/Applications` folder.

### 2. Allowing the App to Run (Gatekeeper & Security Settings)
Because Clipplic is an open-source application distributed outside the Mac App Store, macOS may block it on first launch with a warning such as:
> *"Clipplic cannot be opened because Apple cannot check it for malicious software"* or *"unidentified developer"*.

**To allow Clipplic to open:**
1. Open **System Settings** ( > **System Settings...**).
2. Go to **Privacy & Security** in the sidebar.
3. Scroll down to the **Security** section.
4. Look for the message: *"Clipplic was blocked from use because it is not from an identified developer"*.
5. Click **Open Anyway** and confirm with your password or Touch ID.
6. Click **Open** in the alert dialog.

> [!TIP]
> **Alternative Quick Open:** Right-click (or `Control`-click) **`Clipplic.app`** in Finder, choose **Open** from the context menu, and click **Open** in the confirmation dialog.
>
> **Terminal Bypass:** You can also remove the quarantine flag via Terminal:
> ```bash
> xattr -cr /Applications/Clipplic.app
> ```

### 3. Accessibility Permissions (Required for Auto-Paste)
To allow Clipplic to automatically paste (`⌘V`) items directly into your active apps:
1. Open **System Settings > Privacy & Security > Accessibility**.
2. Ensure **Clipplic** is toggled **ON**.

---

## ⌨️ Keyboard Shortcuts Reference

| Shortcut | Action | Scope |
| :--- | :--- | :--- |
| **`⌘ + Shift + V`** | Open / Toggle Floating Spotlight HUD | Global (Any App) |
| **`↑` / `↓`** | Select Previous / Next Item | Floating HUD |
| **`↵` (Return)** | Paste Selected Item into Active App | Floating HUD |
| **`Space`** | Open / Close Item Preview | Floating HUD |
| **`⌘1` .. `⌘9`** | Quick-Paste Items 1 through 9 | Floating HUD |
| **`⌘F`** | Focus Search | Floating HUD |
| **`⌘P`** | Pin / Unpin Selected Item | Floating HUD |
| **`⌘⌫` (Backspace)** | Delete Selected Item | Floating HUD |
| **`⌘,`** | Open Preferences / Settings Window | Floating HUD / Menu Bar |
| **`Esc`** | Dismiss Preview / Close Floating HUD | Floating HUD |

---

## 🏗️ Architecture & Tech Stack

### Building the installer DMG

Export the Release `.app` from Xcode, then package it on macOS:

```bash
python3 -m venv build/dmg-tools
build/dmg-tools/bin/python -m pip install -r packaging/requirements.txt
build/dmg-tools/bin/python packaging/build_dmg.py /path/to/clipplic.app
```

The output is `build/Clipplic-<app-version>.dmg`. Use `--output /path/to/new-name.dmg`
to choose another filename. Existing output files are never overwritten.

Always use this script for release DMGs: it embeds a 560 × 320 Finder window,
80-point icons, and fixed app/Applications positions in the image's `.DS_Store`.
The installer artwork includes a drag arrow and Retina resolution. To update it,
edit `packaging/render_background.swift` and run
`swift packaging/render_background.swift packaging` before packaging again.

```
┌─────────────────────────────────────────────────────────────┐
│                 UI Layer (SwiftUI + AppKit)                 │
│  • MenuBarExtra (App Controls & Capture Status)              │
│  • FloatingPanel (Custom NSPanel Floating HUD)              │
│  • SettingsView (Multi-Tab Preferences Window)              │
└──────────────────────────────▲──────────────────────────────┘
                               │ (@Observable / Swift 6)
┌──────────────────────────────┴──────────────────────────────┐
│                  ClipboardManager (State)                   │
│  • In-memory history, deduplication, search indexing        │
│  • Write-back to NSPasteboard, pin & retention control      │
└──────────────▲───────────────▲───────────────▲──────────────┘
               │               │               │
┌──────────────┴──────────┐ ┌──┴───────────┐ ┌─┴──────────────┐
│    ClipboardMonitor     │ │StorageService│ │ HotkeyManager  │
│ • NSPasteboard polling  │ │ • JSON Store │ │ • Carbon API   │
│ • Privacy filter        │ │ • Disk Image │ │ • ⌘⇧V Listener │
│ • ScreenshotWatcher     │ │   Cache      │ │                │
└─────────────────────────┘ └──────────────┘ └────────────────┘
```

### Decoupled Subsystems:
* **`ClipboardItem.swift`:** Codable data model supporting Text, URL, Code, RTF, Image, and File types with SHA-256 deduplication hashing.
* **`ClipboardMonitor.swift`:** Sub-millisecond timer polling of `NSPasteboard.general.changeCount` with self-write suppression.
* **`ScreenshotWatcher.swift`:** `DispatchSourceFileSystemObject` directory monitor tracking desktop screenshot outputs.
* **`StorageService.swift`:** Atomic local JSON persistence (`~/Library/Application Support/clipplic/history.json`) and isolated image cache (`clipplic/images/`).
* **`HotkeyManager.swift`:** Native Carbon `RegisterEventHotKey` listener for instant global activation without accessibility prompts for shortcut triggering.
* **`PasteService.swift`:** App activation manager and `CGEvent` keyboard event synthesizer for automated `⌘V` pasting.
* **`PreferencesService.swift`:** `UserDefaults` state coordinator with `SMAppService` launch-at-login integration.

---

## 📂 Project Structure

```
clipplic/
├── clipplicApp.swift              # App entry point, MenuBarExtra scene & AppDelegate
├── MenuBarControlsView.swift      # Menu bar status, capture controls & settings
├── FloatingHUDView.swift          # Compact history list & on-demand preview
├── FloatingPanelController.swift  # Floating NSPanel window management
├── ClipboardManager.swift         # Main Observable coordinator
├── ClipboardMonitor.swift         # NSPasteboard observer & sensitive data filters
├── ScreenshotWatcher.swift        # Background folder watcher for macOS screenshots
├── StorageService.swift           # Local JSON persistence & image cache
├── PasteService.swift             # CGEvent auto-paste simulation & target app focus
├── HotkeyManager.swift            # Carbon global hotkey listener (⌘⇧V)
├── PreferencesService.swift       # Settings state, App exclusions & SMAppService
├── SettingsView.swift             # Multi-tab native Settings interface
├── SettingsWindowController.swift # Settings NSWindow lifecycle controller
├── UIComponents.swift             # AppIconView, KeycapBadge, MetadataPill, Glass backgrounds
└── ClipboardItem.swift            # Core data model & content type representations
```

---

## 📊 Performance & System Impact

* **Idle CPU:** $\approx 0.0001\%$ (Effectively **0.0%**).
* **Idle Memory:** $\approx 18 - 28\text{ MB}$ RAM.
* **Image Memory Cache:** Capped at $50\text{ MB}$ with automatic system memory pressure purging.
* **Binary Size:** Compact native binary ($< 5\text{ MB}$) with zero external framework dependencies.

---

## 🚢 Releasing an Update

Sparkle only installs updates signed with the project's EdDSA key.

**One-time setup**
1. Open the project in Xcode once so it downloads the Sparkle package.
2. Run Sparkle's `generate_keys` (in DerivedData under `SourcePackages/artifacts/sparkle/Sparkle/bin/`). It saves the private key in your login Keychain and prints the public key.
3. Put the public key in `SUPublicEDKey` in [`Config/Info.plist`](Config/Info.plist). Until then, the app turns updates off. Back up the private key (`generate_keys -x key-backup.txt`): without it you can't ship updates to existing installs.

**Each release**
1. Raise `CURRENT_PROJECT_VERSION` (the build number Sparkle compares) and `MARKETING_VERSION`.
2. Archive, sign with Developer ID, notarize, and build the DMG as usual.
3. Run `packaging/publish_update.sh build/Clipplic-<version>.dmg v<version> [notes.md]` to sign the DMG and update `appcast.xml`.
4. Upload the DMG to the GitHub release with that tag, then push `appcast.xml` to `main`.

---

## 📄 License

This project is licensed under the **MIT License** — see the [LICENSE](LICENSE.md) file for details.
