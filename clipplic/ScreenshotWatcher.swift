//
//  ScreenshotWatcher.swift
//  clipplic
//

import AppKit
import CoreServices
import CryptoKit
import Foundation
import ImageIO

/// Watches the screenshot folder and reports new screenshots.
///
/// Every read of the screenshot folder runs off the main thread. The folder is usually
/// ~/Desktop, which is privacy-protected: when the app's (ad-hoc) code signature changes,
/// macOS asks for access again, and `open()` / `contentsOfDirectory` block until the user
/// answers the prompt. Doing that on the main thread froze the app at launch, before the
/// menu bar icon appeared.
@MainActor
public final class ScreenshotWatcher {
    public static let shared = ScreenshotWatcher()

    /// Resolves the folder to watch. Always called off the main thread, because resolving
    /// a custom location checks that it exists, which also touches protected folders.
    private let folderProvider: @Sendable () -> URL

    private var directorySource: DispatchSourceFileSystemObject?
    private var watchedFolderURL: URL?
    private var knownScreenshotPaths = Set<String>()
    private var isWatching = false
    /// Bumped by every start and stop, so results of background work begun for an
    /// earlier start are dropped.
    private var generation = 0
    private var isScanning = false
    private var needsRescan = false

    public var onScreenshotCaptured: ((ClipboardItem, Data) -> Void)?
    /// Called once the initial listing is done and folder events are being watched.
    var onWatchingStarted: (() -> Void)?

    init(folderProvider: @escaping @Sendable () -> URL = ScreenshotWatcher.defaultScreenshotDirectoryURL) {
        self.folderProvider = folderProvider
    }

    /// Starts watching. Returns immediately: the folder is listed and opened in the
    /// background, and new-screenshot detection begins only after every file already in
    /// the folder has been marked as seen, so old screenshots are never re-imported.
    public func start() {
        guard !isWatching else { return }
        isWatching = true
        generation += 1
        let startGeneration = generation
        let provider = folderProvider
        Task {
            let setup = await Self.prepareWatch(folderProvider: provider)
            self.finishStart(setup, generation: startGeneration)
        }
    }

    public func stop() {
        guard isWatching else { return }
        generation += 1
        directorySource?.cancel()
        directorySource = nil
        watchedFolderURL = nil
        isWatching = false
    }

    // MARK: - Startup

    private struct WatchSetup: Sendable {
        let folderURL: URL
        let fileDescriptor: Int32
        /// Paths of every file in the folder, or nil if it could not be listed.
        let existingPaths: [String]?
    }

    @concurrent
    private nonisolated static func prepareWatch(folderProvider: @Sendable () -> URL) async -> WatchSetup {
        let folderURL = folderProvider()
        // Either call may block on the privacy prompt; that is fine here, off the main thread.
        let fd = open(folderURL.path, O_EVTONLY)
        let existing = (try? FileManager.default.contentsOfDirectory(atPath: folderURL.path))?
            .map { folderURL.appendingPathComponent($0).path }
        return WatchSetup(folderURL: folderURL, fileDescriptor: fd, existingPaths: existing)
    }

    private func finishStart(_ setup: WatchSetup, generation startGeneration: Int) {
        guard startGeneration == generation, isWatching else {
            // Stopped (or restarted) while the setup was running.
            if setup.fileDescriptor >= 0 { close(setup.fileDescriptor) }
            return
        }
        guard setup.fileDescriptor >= 0, let existingPaths = setup.existingPaths else {
            // Without a full listing we can't tell old files from new ones, so don't watch.
            print("[ScreenshotWatcher] Failed to open folder: \(setup.folderURL.path)")
            if setup.fileDescriptor >= 0 { close(setup.fileDescriptor) }
            isWatching = false
            return
        }

        // Mark every existing file as seen. Do NOT clear this set: if it were emptied, the next
        // folder event would re-import every old screenshot at once (memory/CPU spike, history flood).
        // Paths are small strings, so even thousands of entries cost very little.
        knownScreenshotPaths.formUnion(existingPaths)
        watchedFolderURL = setup.folderURL

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: setup.fileDescriptor,
            eventMask: [.write, .extend, .attrib],
            queue: DispatchQueue.main
        )

        source.setEventHandler { [weak self] in
            self?.scheduleScan()
        }

        let fd = setup.fileDescriptor
        source.setCancelHandler {
            close(fd)
        }

        source.resume()
        directorySource = source

        // Catch files saved between the listing and the source starting.
        scheduleScan()
        onWatchingStarted?()
    }

    // MARK: - Detecting new files

    private struct ScanResult: Sendable {
        /// Every file not seen before, screenshot or not.
        let newPaths: [String]
        /// The new files that are screenshots.
        let screenshotPaths: [String]
    }

    /// Lists the folder in the background. Scans never overlap: events that arrive during
    /// a scan trigger one more scan after it.
    private func scheduleScan() {
        guard isWatching, let folderURL = watchedFolderURL else { return }
        guard !isScanning else {
            needsRescan = true
            return
        }
        isScanning = true
        let known = knownScreenshotPaths
        let scanGeneration = generation
        Task {
            let result = await Self.scanForNewFiles(in: folderURL, known: known)
            self.finishScan(result, generation: scanGeneration)
        }
    }

    @concurrent
    private nonisolated static func scanForNewFiles(in folderURL: URL, known: Set<String>) async -> ScanResult? {
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: folderURL.path) else { return nil }
        var newPaths: [String] = []
        var screenshotPaths: [String] = []
        for file in files {
            let filePath = folderURL.appendingPathComponent(file).path
            guard !known.contains(filePath) else { continue }
            // Record before classifying so non-screenshot files aren't re-queried in Spotlight on every folder event
            newPaths.append(filePath)
            if isScreenshotFilename(file) || isScreenCapturePath(filePath) {
                screenshotPaths.append(filePath)
            }
        }
        return ScanResult(newPaths: newPaths, screenshotPaths: screenshotPaths)
    }

    private func finishScan(_ result: ScanResult?, generation scanGeneration: Int) {
        isScanning = false
        guard scanGeneration == generation else {
            needsRescan = false
            return
        }
        if let result {
            knownScreenshotPaths.formUnion(result.newPaths)
            for path in result.screenshotPaths {
                // Ultra-low latency: start verifying file readiness in 50ms
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                    self?.processNewScreenshotIfStable(at: path, attempt: 1)
                }
            }
        }
        if needsRescan {
            needsRescan = false
            scheduleScan()
        }
    }

    private func processNewScreenshotIfStable(at path: String, attempt: Int) {
        Task {
            guard let data = await Self.loadCompleteImageData(at: path),
                  let image = NSImage(data: data) else {
                // Progressive retry up to 5 times (100ms, 200ms, 300ms, 400ms, 500ms)
                if attempt < 6 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + Double(attempt) * 0.1) { [weak self] in
                        self?.processNewScreenshotIfStable(at: path, attempt: attempt + 1)
                    }
                }
                return
            }
            self.processScreenshotData(data, image: image, path: path)
        }
    }

    /// Reads the file in the background; nil while it is empty or still being written.
    @concurrent
    private nonisolated static func loadCompleteImageData(at path: String) async -> Data? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: path),
              let size = attrs[.size] as? Int64, size > 0,
              let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetStatus(source) == .statusComplete else {
            return nil
        }
        return data
    }

    private func processScreenshotData(_ data: Data, image: NSImage, path: String) {
        let itemId = UUID()
        let fileName = "\(itemId.uuidString).png"
        let hashString = "img:" + SHA256.hash(data: data).compactMap { String(format: "%02x", $0) }.joined()

        let item = ClipboardItem(
            id: itemId,
            contentType: .image,
            textContent: nil,
            imageFileName: fileName,
            imageWidth: Double(image.size.width),
            imageHeight: Double(image.size.height),
            imageByteSize: data.count,
            filePaths: [path],
            createdAt: Date(),
            isPinned: false,
            sourceAppName: "Screenshot",
            sourceAppBundleID: "com.apple.screencapture",
            contentHash: hashString
        )

        onScreenshotCaptured?(item, data)
    }

    nonisolated static func defaultScreenshotDirectoryURL() -> URL {
        if let customLocation = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location"),
           !customLocation.isEmpty {
            let expanded = NSString(string: customLocation).expandingTildeInPath
            let url = URL(fileURLWithPath: expanded)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }

        // Default: ~/Desktop
        return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Desktop")
    }

    private nonisolated static func isScreenshotFilename(_ name: String) -> Bool {
        let lower = name.lowercased()
        let isImage = lower.hasSuffix(".png") || lower.hasSuffix(".jpg") || lower.hasSuffix(".jpeg") || lower.hasSuffix(".heic")
        guard isImage else { return false }

        // Check custom screenshot name prefix configured by user in screencapture defaults
        if let customName = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "name")?.lowercased(),
           !customName.isEmpty, lower.hasPrefix(customName) {
            return true
        }

        // Common macOS screenshot naming conventions across languages
        let prefixes = [
            "screenshot", "screen shot",
            "снимок экрана",
            "capture d’écran", "capture d'écran",
            "bildschirmfoto",
            "skjermbilde", "skärmavbild",
            "captura de pantalla",
            "schermafbeelding", "schermopname",
            "istantanea",
            "zrzut ekranu",
            "snimka zaslona",
            "ekran görüntüsü", "ekran resmi",
            "skjermdump",
            "kuvakaappaus",
            "截屏", "屏幕快照",
            "スクリーンショット",
            "스크린샷"
        ]

        return prefixes.contains { lower.hasPrefix($0) }
    }

    private nonisolated static func isScreenCapturePath(_ path: String) -> Bool {
        let lower = path.lowercased()
        let isImage = lower.hasSuffix(".png") || lower.hasSuffix(".jpg") || lower.hasSuffix(".jpeg") || lower.hasSuffix(".heic")
        guard isImage else { return false }

        // Spotlight metadata check for native macOS screencapture tags
        let fileURL = URL(fileURLWithPath: path)
        if let mdItem = MDItemCreateWithURL(kCFAllocatorDefault, fileURL as CFURL) {
            if let isCapture = MDItemCopyAttribute(mdItem, "kMDItemIsScreenCapture" as CFString) as? Bool, isCapture {
                return true
            }
            if let isCaptureNum = MDItemCopyAttribute(mdItem, "kMDItemIsScreenCapture" as CFString) as? NSNumber, isCaptureNum.boolValue {
                return true
            }
        }
        return false
    }
}
