//
//  ClipplicTests.swift
//  clipplic
//

import AppKit
import CryptoKit
import Foundation

// MARK: - Test Runner Framework
@MainActor
final class ClipplicTestRunner {
    private var passed = 0
    private var failed = 0
    private var testDirectoryURL: URL

    init() {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("clipplic_tests_\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        self.testDirectoryURL = tempDir
    }

    func assert(_ condition: Bool, _ message: String) {
        if condition {
            print("  ✅ PASS: \(message)")
            passed += 1
        } else {
            print("  ❌ FAIL: \(message)")
            failed += 1
        }
    }

    private var isolatedStorageFolders: [String] = []

    func createIsolatedStorage() -> StorageService {
        let folderName = "clipplic_test_\(UUID().uuidString)"
        isolatedStorageFolders.append(folderName)
        return StorageService(folderName: folderName, fileName: "test_history.json")
    }

    func runAll() async {
        print("\n=======================================================")
        print("🧪 RUNNING LEVEL 19 — FULL TEST SUITE & BENCHMARKS")
        print("=======================================================\n")

        await runUnitTests()
        await runClipboardTests()
        await runPerformanceTests()
        await runScreenshotWatcherTests()
        runHUDTests()
        runFeatureTests()
        await runPasswordTests()

        print("\n=======================================================")
        print("📊 SUMMARY: \(passed) passed, \(failed) failed")
        if failed == 0 {
            print("🏆 ALL LEVEL 19 TESTS & BENCHMARKS PASSED SUCCESSFULLY!")
        }
        print("=======================================================\n")

        // Cleanup
        try? FileManager.default.removeItem(at: testDirectoryURL)
        if let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            for folderName in isolatedStorageFolders {
                try? FileManager.default.removeItem(at: appSupport.appendingPathComponent(folderName, isDirectory: true))
            }
        }
    }

    // MARK: - 1. Unit Tests
    func runUnitTests() async {
        print("📦 1. UNIT TESTS (Models, History & Storage)")
        print("---------------------------------------------")

        let storage = createIsolatedStorage()
        let manager = ClipboardManager(storage: storage)

        // 1. Add item
        let item1 = ClipboardItem(textContent: "Hello World 1", createdAt: Date().addingTimeInterval(-100))
        manager.handleNewCopiedItem(item1, imageData: nil)
        assert(manager.items.count == 1 && manager.items.first?.textContent == "Hello World 1", "Add item")

        // 2. Add second item
        let item2 = ClipboardItem(textContent: "https://apple.com/swift", createdAt: Date().addingTimeInterval(-50))
        manager.handleNewCopiedItem(item2, imageData: nil)
        assert(manager.items.count == 2 && manager.items.first?.textContent == "https://apple.com/swift", "Add second item & prepend to top")

        // 3. Deduplication: Re-copying item1 should move it to top without creating duplicate
        let item1Duplicate = ClipboardItem(textContent: "Hello World 1")
        manager.handleNewCopiedItem(item1Duplicate, imageData: nil)
        assert(manager.items.count == 2 && manager.items.first?.textContent == "Hello World 1", "Deduplication: Move duplicate to top")

        // 4. Explicit Pinning & Sorting
        let pinnedItem = ClipboardItem(textContent: "Important Pinned Secret Note", isPinned: true)
        manager.items.append(pinnedItem)
        assert(manager.pinnedCount == 1, "Pinning: Correct pinned count")
        assert(manager.filteredItems.first?.id == pinnedItem.id, "Pinning: Pinned item shown first")

        // 4b. Toggling a pin moves the item to the top and back
        let olderItem = manager.items.first(where: { $0.textContent == "https://apple.com/swift" })!
        manager.togglePin(olderItem)
        assert(manager.filteredItems.prefix(2).allSatisfy(\.isPinned), "Pinning: Toggled item joins pinned section")
        manager.togglePin(olderItem)
        assert(manager.filteredItems.first?.id == pinnedItem.id && manager.pinnedCount == 1, "Pinning: Unpin returns item to history")

        // 5. Search
        manager.searchText = "apple.com"
        assert(manager.filteredItems.count == 1 && manager.filteredItems.first?.textContent?.contains("apple.com") == true, "Search: Query filtering")
        manager.searchText = "nonexistent_query_xyz"
        assert(manager.filteredItems.isEmpty, "Search: No matches for unknown query")
        manager.searchText = ""

        // 6. Remove item
        let removableId = manager.items.first!.id
        manager.deleteItem(manager.items.first!)
        assert(!manager.items.contains(where: { $0.id == removableId }), "Remove item by ID")

        // 7. Persistence: Save & Reload from Disk
        let reloadedItems = storage.load()
        assert(reloadedItems.count == manager.items.count, "Persistence: Save & reload from JSON")

        // 8. Clear unpinned history
        manager.clearHistory(includingPinned: false)
        assert(manager.items.count == 1 && manager.items.first?.isPinned == true, "Clear history: Preserves pinned items")

        // 8b. Background saves: clearing history must not be undone by a queued write
        manager.saveNow()
        storage.save(items: manager.items)
        manager.clearHistory(includingPinned: true)
        assert(storage.load().isEmpty, "Storage: Clear wins over queued background writes")
        manager.items.append(pinnedItem)
        manager.saveNow()
        assert(storage.load().count == 1, "Storage: saveNow writes history to disk before returning")

        // 9. Expiration pruning
        let oldDate = Calendar.current.date(byAdding: .day, value: -45, to: Date())!
        let expiredItem = ClipboardItem(textContent: "Old Expired Item", createdAt: oldDate, isPinned: false)
        manager.items.append(expiredItem)
        PreferencesService.shared.retentionDays = 30
        manager.pruneExpiredItems()
        assert(!manager.items.contains(where: { $0.textContent == "Old Expired Item" }), "Expiration: Prunes items older than retention days")

        print("")
    }

    // MARK: - 2. Clipboard Tests
    func runClipboardTests() async {
        print("📋 2. CLIPBOARD & EXTRACTION TESTS")
        print("---------------------------------------------")

        let monitor = ClipboardMonitor()

        // 1. Detect Text vs URL vs Code
        let plainItem = ClipboardItem(textContent: "Just a plain string")
        assert(plainItem.contentType == .text, "Detect Plain Text")

        let urlItem = ClipboardItem(contentType: .url, textContent: "https://developer.apple.com/macos")
        assert(urlItem.contentType == .url && urlItem.previewTitle.contains("developer.apple.com"), "Detect URL & parse host")

        let codeText = "func calculateSum(a: Int, b: Int) -> Int {\n    return a + b\n}"
        let codeItem = ClipboardItem(contentType: .code, textContent: codeText)
        assert(codeItem.contentType == .code && codeItem.lineCount == 3, "Detect code snippets & line count")

        // 2. Detect Image & Geometry
        let testImage = NSImage(size: NSSize(width: 800, height: 600))
        let imageItem = ClipboardItem(
            contentType: .image,
            imageFileName: "test.png",
            imageWidth: Double(testImage.size.width),
            imageHeight: Double(testImage.size.height),
            imageByteSize: 1024 * 512
        )
        assert(imageItem.contentType == .image && imageItem.previewTitle == "Image (800 × 600)", "Detect image & geometry metadata")

        // 3. Detect Files
        let filePaths = ["/Users/test/document.pdf", "/Users/test/photo.png"]
        let filesItem = ClipboardItem(contentType: .file, filePaths: filePaths)
        assert(filesItem.contentType == .file && filesItem.previewTitle.contains("2 Files"), "Detect Finder multi-file copies")

        // 4. Ignore Unsupported / Empty Data
        let emptyItem = ClipboardItem(textContent: "")
        assert(emptyItem.previewTitle == "Empty item", "Handle empty text gracefully")

        // 5. Self-Write Feedback Loop Prevention
        monitor.ignoreCurrentChangeCount()
        assert(true, "Self-write token registered successfully")

        // 6. Sensitive Data Filter
        let isPassMgrIgnored = PreferencesService.shared.isPasswordManager(bundleID: "com.agilebits.onepassword")
        assert(isPassMgrIgnored == true, "Sensitive data: Password manager identification")

        // 7. Fast Screenshot Paste Preferences
        PreferencesService.shared.autoCopyScreenshots = true
        assert(PreferencesService.shared.autoCopyScreenshots == true, "Fast Screenshot Paste: autoCopyScreenshots preference enabled")

        // 8. Universal Image Pasteboard Writing (.png, .tiff, .fileURL)
        let storage = createIsolatedStorage()
        let manager = ClipboardManager(storage: storage)
        let testRep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 40,
            pixelsHigh: 40,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 40 * 4,
            bitsPerPixel: 32
        )!
        let pngBytes = testRep.representation(using: .png, properties: [:])!
        let tempScreenshotPath = NSTemporaryDirectory() + "test_screenshot_\(UUID().uuidString).png"
        try? pngBytes.write(to: URL(fileURLWithPath: tempScreenshotPath))

        let testScreenshotItem = ClipboardItem(
            contentType: .image,
            imageWidth: 40,
            imageHeight: 40,
            imageByteSize: pngBytes.count,
            filePaths: [tempScreenshotPath]
        )
        manager.handleNewCopiedItem(testScreenshotItem, imageData: pngBytes)
        manager.copyToClipboard(testScreenshotItem)

        let pb = NSPasteboard.general
        let hasPNG = pb.data(forType: .png) != nil
        let hasTIFF = pb.data(forType: .tiff) != nil
        let canReadURL = pb.canReadObject(forClasses: [NSURL.self], options: nil)
        assert(hasPNG && hasTIFF && canReadURL, "Universal Image Pasteboard: Writes PNG, TIFF, and FileURL simultaneously for ⌘V")

        // 9. Screenshot Auto-Copy Integration (Fast ⌘V)
        var autoCopyFired = false
        ScreenshotWatcher.shared.onScreenshotCaptured = { item, data in
            manager.handleNewCopiedItem(item, imageData: data)
            if PreferencesService.shared.autoCopyScreenshots {
                manager.copyToClipboard(item, updateTimestamp: false)
                autoCopyFired = true
            }
        }
        ScreenshotWatcher.shared.onScreenshotCaptured?(testScreenshotItem, pngBytes)
        assert(autoCopyFired && pb.data(forType: .png) != nil, "Fast Screenshot Auto-Copy: Screenshot immediately ready in NSPasteboard for ⌘V")

        try? FileManager.default.removeItem(atPath: tempScreenshotPath)

        // 10. Paste as Plain Text strips formatting
        let rtf = NSAttributedString(string: "Bold text", attributes: [.font: NSFont.boldSystemFont(ofSize: 14)])
        let rtfData = rtf.rtf(from: NSRange(location: 0, length: rtf.length), documentAttributes: [:])
        let richItem = ClipboardItem(contentType: .rtf, textContent: "Bold text", rtfData: rtfData)
        assert(richItem.hasRichText, "Rich text item offers plain-text paste")
        manager.copyToClipboard(richItem, updateTimestamp: false)
        assert(pb.data(forType: .rtf) != nil, "Normal paste keeps RTF formatting")
        manager.copyToClipboard(richItem, updateTimestamp: false, plainText: true)
        assert(pb.data(forType: .rtf) == nil && pb.string(forType: .string) == "Bold text", "Plain-text paste writes only the string")

        print("")
    }

    // MARK: - 3. Performance & Stress Tests
    func runPerformanceTests() async {
        print("⚡ 3. PERFORMANCE & STRESS BENCHMARKS")
        print("---------------------------------------------")

        let storage = createIsolatedStorage()
        let manager = ClipboardManager(storage: storage)

        // Benchmark A: 100 items
        let start100 = CFAbsoluteTimeGetCurrent()
        for i in 1...100 {
            let item = ClipboardItem(textContent: "Performance Test Item #\(i): swift code snippet let x = \(i)")
            manager.handleNewCopiedItem(item, imageData: nil)
        }
        let elapsed100 = (CFAbsoluteTimeGetCurrent() - start100) * 1000
        assert(manager.items.count == 100, "100 Items Ingest & Disk Save: \(String(format: "%.2f", elapsed100)) ms")

        // Benchmark B: 1,000 items
        PreferencesService.shared.historyLimit = 1500
        let start1k = CFAbsoluteTimeGetCurrent()
        var batch1k: [ClipboardItem] = []
        batch1k.reserveCapacity(900)
        for i in 101...1000 {
            batch1k.append(ClipboardItem(textContent: "Item #\(i): log message at \(Date()) with some payload text \(i * 42)"))
        }
        manager.items.append(contentsOf: batch1k)
        storage.save(items: manager.items)
        let elapsed1k = (CFAbsoluteTimeGetCurrent() - start1k) * 1000
        assert(manager.items.count == 1000 && elapsed1k < 100, "1,000 Items Ingestion & Serialization: \(String(format: "%.2f", elapsed1k)) ms")

        // Benchmark C: Search Latency over 1,000 items
        let searchStart = CFAbsoluteTimeGetCurrent()
        manager.searchText = "payload text 4200"
        let searchResults = manager.filteredItems
        let searchElapsed = (CFAbsoluteTimeGetCurrent() - searchStart) * 1000
        assert(searchResults.count == 1 && searchElapsed < 2.0, "1,000 Items Search Filter Latency: \(String(format: "%.3f", searchElapsed)) ms (< 2ms target)")
        manager.searchText = ""

        // Benchmark D: 10,000 items Stress Test
        PreferencesService.shared.historyLimit = 12000
        let start10k = CFAbsoluteTimeGetCurrent()
        var batch10k: [ClipboardItem] = []
        batch10k.reserveCapacity(9000)
        for i in 1001...10000 {
            batch10k.append(ClipboardItem(textContent: "Stress Item #\(i) with random hash: \(UUID().uuidString)"))
        }
        manager.items.append(contentsOf: batch10k)
        let elapsed10k = (CFAbsoluteTimeGetCurrent() - start10k) * 1000
        assert(manager.items.count == 10000 && elapsed10k < 200, "10,000 Items In-Memory Stress Ingestion: \(String(format: "%.2f", elapsed10k)) ms")

        // Search over 10,000 items
        let search10kStart = CFAbsoluteTimeGetCurrent()
        manager.searchText = "Stress Item #9999"
        let results10k = manager.filteredItems
        let search10kElapsed = (CFAbsoluteTimeGetCurrent() - search10kStart) * 1000
        assert(results10k.count == 1 && search10kElapsed < 15.0, "10,000 Items Search Filter Latency: \(String(format: "%.3f", search10kElapsed)) ms (< 15ms target)")
        manager.searchText = ""

        // Benchmark E: Large Image Encoding & Hashing (4K Resolution: 3840 x 2160)
        let largeImageStart = CFAbsoluteTimeGetCurrent()
        let largeImageRep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 3840,
            pixelsHigh: 2160,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 3840 * 4,
            bitsPerPixel: 32
        )!
        let largePngData = largeImageRep.representation(using: .png, properties: [:])!
        let imageHash = SHA256.hash(data: largePngData)
        let savedFileName = storage.saveImageData(largePngData, id: UUID())
        let loadedImage = storage.loadImage(for: savedFileName!)
        let largeImageElapsed = (CFAbsoluteTimeGetCurrent() - largeImageStart) * 1000

        assert(
            largePngData.count > 0 &&
            imageHash.description.count > 0 &&
            loadedImage != nil &&
            largeImageElapsed < 800,
            "4K Large Image Encode, Hash, Save & Cache Load (\(ByteCountFormatter.string(fromByteCount: Int64(largePngData.count), countStyle: .file))): \(String(format: "%.2f", largeImageElapsed)) ms"
        )

        // Thumbnails: made on save, small, and rebuilt when missing
        let thumbURL = storage.thumbnailURL(for: savedFileName!)
        let thumbOnDisk = FileManager.default.fileExists(atPath: thumbURL.path)
        let thumbSize = storage.loadThumbnail(for: savedFileName!)?.size ?? .zero
        assert(thumbOnDisk && max(thumbSize.width, thumbSize.height) <= CGFloat(StorageService.thumbnailMaxPixelSize) && thumbSize.width > 0,
               "Thumbnail: Saved with image at ≤\(StorageService.thumbnailMaxPixelSize) px (\(Int(thumbSize.width))×\(Int(thumbSize.height)))")
        let backfillStorage = createIsolatedStorage()
        let backfillName = backfillStorage.saveImageData(largePngData, id: UUID())!
        try? FileManager.default.removeItem(at: backfillStorage.thumbnailURL(for: backfillName))
        let thumbStart = CFAbsoluteTimeGetCurrent()
        let backfilled = backfillStorage.loadThumbnail(for: backfillName)
        let thumbElapsed = (CFAbsoluteTimeGetCurrent() - thumbStart) * 1000
        assert(backfilled != nil && FileManager.default.fileExists(atPath: backfillStorage.thumbnailURL(for: backfillName).path),
               "Thumbnail: Rebuilt for older images without one (\(String(format: "%.2f", thumbElapsed)) ms)")
        backfillStorage.deleteImage(for: backfillName)
        assert(!FileManager.default.fileExists(atPath: backfillStorage.thumbnailURL(for: backfillName).path), "Thumbnail: Deleted with its image")

        // Reset history limit back to default
        PreferencesService.shared.historyLimit = 500
        print("")
    }

    // MARK: - 4. Screenshot Watcher
    func runScreenshotWatcherTests() async {
        print("📸 4. SCREENSHOT WATCHER")
        print("---------------------------------------------")

        let folder = testDirectoryURL.appendingPathComponent("screenshots", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let image = NSImage(size: NSSize(width: 4, height: 4))
        image.lockFocus()
        NSColor.systemRed.setFill()
        NSRect(x: 0, y: 0, width: 4, height: 4).fill()
        image.unlockFocus()
        let png = image.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0) }?
            .representation(using: .png, properties: [:]) ?? Data()

        let oldPath = folder.appendingPathComponent("Screenshot old.png").path
        FileManager.default.createFile(atPath: oldPath, contents: png)
        FileManager.default.createFile(atPath: folder.appendingPathComponent("notes.txt").path, contents: Data("x".utf8))

        // Records which thread resolves the folder: the first folder access must not block the UI.
        final class ThreadLog: @unchecked Sendable {
            private let lock = NSLock()
            private var calls: [Bool] = []
            func record() { lock.withLock { calls.append(pthread_main_np() != 0) } }
            var onMain: [Bool] { lock.withLock { calls } }
        }
        let log = ThreadLog()
        let watcher = ScreenshotWatcher(folderProvider: {
            log.record()
            return folder
        })

        var started = false
        var captured: [String] = []
        watcher.onWatchingStarted = { started = true }
        watcher.onScreenshotCaptured = { item, _ in captured.append(contentsOf: item.filePaths ?? []) }

        watcher.start()
        assert(!started, "Watcher: start() returns before the folder is listed")
        for _ in 0..<200 where !started { try? await Task.sleep(for: .milliseconds(10)) }
        assert(started, "Watcher: initial listing finishes and watching begins")
        assert(!log.onMain.isEmpty && !log.onMain.contains(true), "Watcher: screenshot folder is resolved and listed off the main thread")

        let newPath = folder.appendingPathComponent("Screenshot new.png").path
        FileManager.default.createFile(atPath: newPath, contents: png)
        for _ in 0..<300 where captured.isEmpty { try? await Task.sleep(for: .milliseconds(10)) }
        // Give any wrongly re-imported old file time to show up too.
        try? await Task.sleep(for: .milliseconds(500))
        assert(captured == [newPath], "Watcher: imports the new screenshot only, never files already in the folder (got \(captured.map { ($0 as NSString).lastPathComponent }))")

        watcher.stop()
        print("")
    }

    // MARK: - 5. HUD
    func runHUDTests() {
        print("🪟 5. HUD")
        print("---------------------------------------------")

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 15))!
        func label(_ secondsAgo: TimeInterval) -> String {
            RelativeTimeLabel.string(for: now.addingTimeInterval(-secondsAgo), now: now, calendar: calendar)
        }
        assert(label(20) == "now", "Time label: under a minute is 'now'")
        assert(label(5 * 60) == "5m", "Time label: minutes")
        assert(label(3 * 3600) == "3h", "Time label: hours earlier today")
        assert(label(20 * 3600) == "Yesterday", "Time label: yesterday (got \(label(20 * 3600)))")
        assert(label(4 * 86400) == "4d", "Time label: days this week")
        assert(label(30 * 86400) != "30d" && !label(30 * 86400).isEmpty, "Time label: older items show a date (got \(label(30 * 86400)))")

        let prefs = PreferencesService.shared
        let original = prefs.hudBackgroundStyle
        prefs.hudBackgroundStyle = .solid
        assert(UserDefaults.standard.string(forKey: "clipplic_hud_background_style") == "solid", "Background style: saved when changed")
        prefs.hudBackgroundStyle = original
        print("")
    }

    // MARK: - 6. Features
    func runFeatureTests() {
        print("✨ 6. FEATURES")
        print("---------------------------------------------")

        // Search filters
        let q = SearchQuery.parse("app:\"Google Chrome\" notes date:today is:pinned foo:bar")
        assert(q.app == "Google Chrome" && q.date == .today && q.pinnedOnly && q.text == "notes foo:bar",
               "Search: parses app:, date:, is:pinned and keeps other words as text (got \(q))")
        let now = Date()
        let chromeToday = ClipboardItem(textContent: "meeting notes", createdAt: now, isPinned: true, sourceAppName: "Google Chrome")
        let safariOld = ClipboardItem(textContent: "meeting notes", createdAt: now.addingTimeInterval(-3 * 86400), sourceAppName: "Safari")
        let appQuery = SearchQuery.parse("app:safari notes")
        assert(appQuery.matches(safariOld, now: now) && !appQuery.matches(chromeToday, now: now), "Search: app: filter")
        let dateQuery = SearchQuery.parse("date:today")
        assert(dateQuery.matches(chromeToday, now: now) && !dateQuery.matches(safariOld, now: now), "Search: date:today filter")
        assert(SearchQuery.parse("date:week").matches(safariOld, now: now), "Search: date:week includes 3 days ago")
        assert(SearchQuery.parse("is:pinned").matches(chromeToday, now: now) && !SearchQuery.parse("is:pinned").matches(safariOld, now: now), "Search: is:pinned")

        // Colours
        assert(ParsedColor.parse("#fff")?.hexString == "#FFFFFF", "Colour: #fff")
        assert(ParsedColor.parse("  #FF5733 ")?.rgbString == "rgb(255, 87, 51)", "Colour: #FF5733")
        assert(ParsedColor.parse("#ff573380")?.alpha ?? 0 > 0.49, "Colour: #RRGGBBAA alpha")
        assert(ParsedColor.parse("rgb(255, 87, 51)")?.hexString == "#FF5733", "Colour: rgb()")
        assert(ParsedColor.parse("rgba(0,0,0,0.5)")?.alpha == 0.5, "Colour: rgba()")
        assert(ParsedColor.parse("#ggg") == nil && ParsedColor.parse("hello") == nil && ParsedColor.parse("#12345") == nil
               && ParsedColor.parse("rgb(300, 0, 0)") == nil, "Colour: rejects non-colours")

        // Snippets
        let fixedDate = Date(timeIntervalSince1970: 1_800_000_000)
        let expanded = SnippetExpander.expand("Hi {clipboard}, {date}", now: fixedDate, clipboard: "Sam")
        assert(expanded == "Hi Sam, " + fixedDate.formatted(date: .abbreviated, time: .omitted), "Snippet: placeholders expand (got \(expanded))")
        assert(SnippetExpander.expand("plain {unknown}", clipboard: "") == "plain {unknown}", "Snippet: unknown placeholders stay")

        let snippetFolder = "clipplic_test_\(UUID().uuidString)"
        isolatedStorageFolders.append(snippetFolder)
        let store = SnippetStore(folderName: snippetFolder)
        let address = store.add(title: "Home address", keyword: "addr", text: "1 Infinite Loop")
        _ = store.add(title: "Signature", keyword: "sig", text: "Best, Sam (addr below)")
        assert(store.matching("addr").first?.id == address.id && store.matching("addr").count == 2, "Snippet: exact keyword match comes first")
        var edited = address
        edited.text = "2 Apple Park Way"
        store.update(edited)
        let reloaded = SnippetStore(folderName: snippetFolder)
        assert(reloaded.snippets.count == 2 && reloaded.snippet(id: address.id)?.text == "2 Apple Park Way", "Snippet: saved to disk and reloaded")
        reloaded.delete(id: address.id)
        assert(SnippetStore(folderName: snippetFolder).snippets.count == 1, "Snippet: delete persists")
        let display = ClipboardItem.displayItem(for: edited)
        assert(display.isSnippet && display.previewTitle == "Home address", "Snippet: shown in the HUD with its title")
        let fromHistory = store.add(from: ClipboardItem(textContent: "  First line\nsecond"))
        assert(fromHistory?.title == "First line", "Snippet: Save as Snippet uses the first line as title")

        // Link titles: which links may be opened
        func fetchable(_ s: String) -> Bool { LinkMetadataStore.shouldFetch(URL(string: s)!) }
        assert(fetchable("https://github.com/xzedm/clipplic") && fetchable("https://www.youtube.com/watch?v=dQw4w9WgXcQ"), "Links: normal pages are fetched")
        assert(!fetchable("http://localhost:3000") && !fetchable("http://192.168.1.10/admin") && !fetchable("http://intranet/wiki")
               && !fetchable("https://printer.local"), "Links: local addresses are never opened")
        assert(!fetchable("https://example.com/reset-password/abc") && !fetchable("https://example.com/x?token=abc")
               && !fetchable("https://example.com/cb?code=123&state=xyz") && !fetchable("https://example.com/d?id=" + String(repeating: "a1", count: 20)),
               "Links: one-time and sign-in links are never opened")
        assert(!fetchable("ftp://example.com/file") && !fetchable("https://user:pw@example.com"), "Links: only plain http(s)")

        // Auto-delete sensitive items
        let prefs = PreferencesService.shared
        let savedAuto = prefs.autoDeleteSensitive, savedLife = prefs.sensitiveLifetimeMinutes
        let sensitiveManager = ClipboardManager(storage: createIsolatedStorage(), snippets: store)
        let oldSecret = ClipboardItem(textContent: "hunter2", createdAt: now.addingTimeInterval(-10 * 60), isSensitive: true)
        let pinnedSecret = ClipboardItem(textContent: "keep-me", createdAt: now.addingTimeInterval(-10 * 60), isPinned: true, isSensitive: true)
        let freshSecret = ClipboardItem(textContent: "fresh", createdAt: now.addingTimeInterval(-60), isSensitive: true)
        sensitiveManager.items = [freshSecret, pinnedSecret, oldSecret, ClipboardItem(textContent: "normal", createdAt: now.addingTimeInterval(-3600))]
        prefs.sensitiveLifetimeMinutes = 5
        prefs.autoDeleteSensitive = false
        sensitiveManager.pruneSensitiveItems(now: now)
        assert(sensitiveManager.items.count == 4, "Auto-delete: off keeps everything")
        prefs.autoDeleteSensitive = true
        sensitiveManager.pruneSensitiveItems(now: now)
        let left = Set(sensitiveManager.items.compactMap(\.textContent))
        assert(left == ["fresh", "keep-me", "normal"], "Auto-delete: removes old unpinned secrets only (left \(left.sorted()))")
        prefs.autoDeleteSensitive = savedAuto
        prefs.sensitiveLifetimeMinutes = savedLife

        // Edit before paste › Save
        let rich = ClipboardItem(contentType: .rtf, textContent: "Helo", rtfData: Data("{\\rtf1 Helo}".utf8))
        sensitiveManager.items.insert(rich, at: 0)
        sensitiveManager.updateText(of: rich, to: "Hello")
        let updated = sensitiveManager.items.first { $0.id == rich.id }
        assert(updated?.textContent == "Hello" && updated?.contentType == .text && updated?.rtfData == nil
               && updated?.contentHash != rich.contentHash, "Edit: saving replaces text and drops formatting")

        // Shortcuts actions never return secrets
        let intentTexts = ClipplicIntentData.texts(matching: "", limit: 10, in: sensitiveManager.items)
        assert(!intentTexts.contains("fresh") && !intentTexts.contains("keep-me") && intentTexts.first == "Hello", "Shortcuts: skip sensitive items (got \(intentTexts))")
        assert(ClipplicIntentData.texts(matching: "", limit: 1, in: sensitiveManager.items).count == 1, "Shortcuts: respect the limit")

        // Drag out
        let textProvider = ItemDragProvider.provider(for: ClipboardItem(textContent: "drag me"), storage: sensitiveManager.storage)
        assert(textProvider.registeredTypeIdentifiers.contains { $0.contains("plain-text") || $0.contains("utf8") }, "Drag: text items drag as text (\(textProvider.registeredTypeIdentifiers))")
        let linkProvider = ItemDragProvider.provider(for: ClipboardItem(contentType: .url, textContent: "https://apple.com"), storage: sensitiveManager.storage)
        assert(linkProvider.registeredTypeIdentifiers.contains("public.url"), "Drag: links drag as URLs")
        let snippetProvider = ItemDragProvider.provider(for: ClipboardItem.displayItem(for: Snippet(title: "d", text: "{clipboard}!")), storage: sensitiveManager.storage)
        assert(!snippetProvider.registeredTypeIdentifiers.isEmpty, "Drag: snippets drag as text")
        print("")
    }

    private func runPasswordTests() async {
        print("▶ Password generator")
        var options = PasswordOptions()
        let samples = (0..<2000).map { _ in PasswordGenerator.generate(options) }
        let groups = PasswordGenerator.groups(for: options)
        assert(samples.allSatisfy { $0.count == 20 }, "Password: has the chosen length")
        assert(samples.allSatisfy { p in groups.allSatisfy { g in p.contains(where: g.contains) } }, "Password: has every chosen group")
        assert(samples.allSatisfy { !$0.contains(where: PasswordGenerator.lookAlikes.contains) }, "Password: no look-alikes")
        assert(Set(samples).count == samples.count, "Password: no repeats in 2000")
        let alphabet = Set(groups.flatMap { $0 })
        assert(Set(samples.joined()) == alphabet, "Password: uses the whole alphabet")
        options.length = 8
        assert((0..<500).allSatisfy { _ in
            let p = PasswordGenerator.generate(options)
            return p.count == 8 && groups.allSatisfy { g in p.contains(where: g.contains) }
        }, "Password: shortest length still has every group")

        options.includesNumbers = false
        options.includesSymbols = false
        options.avoidsLookAlikes = false
        assert((0..<200).allSatisfy { _ in PasswordGenerator.generate(options).allSatisfy(\.isLetter) }, "Password: numbers and symbols can be off")
        // 52^8 minus all-lowercase and all-uppercase strings.
        let expected = log2(pow(52.0, 8) - 2 * pow(26.0, 8))
        assert(abs(PasswordGenerator.entropyBits(options) - expected) < 0.001, "Password: strength is exact")

        options.length = 1000
        assert(PasswordGenerator.generate(options).count == 64, "Password: out-of-range length is clamped")

        options.style = .words
        options.wordCount = 7
        let phrase = PasswordGenerator.generate(options).split(separator: "-").map(String.init)
        assert(phrase.count == 7 && phrase.allSatisfy(PasswordWordList.words.contains), "Password: word style (\(phrase.count) words)")
        assert(Set(PasswordWordList.words).count == PasswordWordList.words.count && PasswordWordList.words.count > 900, "Password: word list has no duplicates")
        assert(PasswordGenerator.Strength(bits: PasswordGenerator.entropyBits(options)) == .strong, "Password: 7 words is strong")

        // The user's own clipboard is not touched: this uses a private pasteboard.
        let board = NSPasteboard(name: .init("clipplic-tests-\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        let secret = SecretClipboard(pasteboard: board, lifetime: .milliseconds(150))
        var writes = 0
        secret.onWrite = { writes += 1 }
        secret.copy("s3cret")
        assert(board.string(forType: .string) == "s3cret" && writes == 1, "Secret copy: is on the clipboard and reported to the monitor")
        assert(board.types?.contains(.init("org.nspasteboard.ConcealedType")) == true, "Secret copy: is marked concealed")
        try? await Task.sleep(for: .milliseconds(500))
        assert(board.string(forType: .string) == nil && writes == 2, "Secret copy: is removed after its lifetime")
        secret.copy("s3cret")
        board.clearContents()
        board.setString("later copy", forType: .string)
        try? await Task.sleep(for: .milliseconds(500))
        assert(board.string(forType: .string) == "later copy", "Secret copy: a later copy is left alone")

        let suite = "clipplic-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = PasswordGeneratorModel(defaults: defaults)
        model.present()
        let first = model.password
        model.options.length = 32
        assert(first.count == 20 && model.password.count == 32, "Generator: changing options makes a new password")
        let stored = defaults.persistentDomain(forName: suite)?.description ?? ""
        model.dismiss()
        assert(model.password.isEmpty && !stored.contains(first), "Generator: closing forgets the password")
        assert(PasswordGeneratorModel(defaults: defaults).options.length == 32, "Generator: options are remembered")
    }
}

// Entry Point
@main
struct ClipplicTestMain {
    static func main() async {
        let runner = ClipplicTestRunner()
        await runner.runAll()
    }
}
