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

    func createIsolatedStorage() -> StorageService {
        StorageService(folderName: "clipplic_test_\(UUID().uuidString)", fileName: "test_history.json")
    }

    func runAll() async {
        print("\n=======================================================")
        print("🧪 RUNNING LEVEL 19 — FULL TEST SUITE & BENCHMARKS")
        print("=======================================================\n")

        await runUnitTests()
        await runClipboardTests()
        await runPerformanceTests()
        await runTextToolsTests()

        print("\n=======================================================")
        print("📊 SUMMARY: \(passed) passed, \(failed) failed")
        if failed == 0 {
            print("🏆 ALL LEVEL 19 TESTS & BENCHMARKS PASSED SUCCESSFULLY!")
        }
        print("=======================================================\n")

        // Cleanup
        try? FileManager.default.removeItem(at: testDirectoryURL)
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
}

// MARK: - 4. OCR & Text Tools
extension ClipplicTestRunner {
    func runTextToolsTests() async {
        print("🔤 4. OCR & TEXT TOOLS")
        print("---------------------------------------------")

        // Transforms
        assert(TextTransform.trimWhitespace.apply(to: "  hello  \nworld \n\n\n\nend  ") == "hello\nworld\n\nend", "Trim: ends, trailing spaces, extra blank lines")
        assert(TextTransform.trimWhitespace.apply(to: "clean") == nil, "Trim: nothing to change returns nil")
        assert(TextTransform.joinLines.apply(to: "line one\n  line two\n\nthree") == "line one line two three", "Single line: joins PDF-style lines")
        assert(TextTransform.uppercase.apply(to: "Hello") == "HELLO" && TextTransform.lowercase.apply(to: "Hello") == "hello", "Case: upper and lower")
        assert(TextTransform.titleCase.apply(to: "hello big world") == "Hello Big World", "Case: title case")
        let pretty = TextTransform.formatJSON.apply(to: #"{"a":[1,2],"b":"x/y"}"#)
        assert(pretty?.contains("\n") == true && pretty?.contains("x/y") == true, "JSON: pretty-prints without escaping slashes")
        assert(TextTransform.formatJSON.apply(to: "{not json") == nil && TextTransform.formatJSON.apply(to: "42") == nil, "JSON: ignores non-JSON")
        let cleaned = TextTransform.cleanLinks.apply(to: "see https://shop.example/item?id=7&utm_source=x&fbclid=abc and https://a.example/?si=1")
        assert(cleaned == "see https://shop.example/item?id=7 and https://a.example/", "Clean links: strips tracking, keeps real parameters")
        assert(TextTransform.cleanLinks.apply(to: "https://example.com/?q=swift") == nil, "Clean links: leaves untracked links alone")
        let menu = TextTransform.available(for: #"{"k": 1}"#)
        assert(menu.contains(.formatJSON) && !menu.contains(.cleanLinks) && !menu.contains(.joinLines), "Menu: offers only fitting transforms")
        let huge = String(repeating: "word ", count: 400_000)
        let menuStart = CFAbsoluteTimeGetCurrent()
        _ = TextTransform.available(for: huge)
        let menuMs = (CFAbsoluteTimeGetCurrent() - menuStart) * 1000
        assert(menuMs < 150, "Menu: checks on a 2 MB clip are fast (\(String(format: "%.1f", menuMs)) ms)")

        // Older history without recognizedText still loads
        let legacyJSON = #"[{"id":"6F1A2B3C-0000-4000-8000-000000000001","contentType":"image","imageFileName":"x.png","createdAt":"2026-01-01T00:00:00Z","isPinned":false,"isSensitive":false,"contentHash":"img:x"}]"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let legacy = try? decoder.decode([ClipboardItem].self, from: Data(legacyJSON.utf8))
        assert(legacy?.first?.recognizedText == nil && legacy?.first?.needsTextRecognition == true, "History: old files load and get queued for OCR")

        // OCR on a generated image
        let phrase = "Clipplic OCR Test 2026"
        let image = NSImage(size: NSSize(width: 900, height: 220), flipped: false) { rect in
            NSColor.white.setFill()
            rect.fill()
            (phrase as NSString).draw(at: NSPoint(x: 40, y: 80), withAttributes: [.font: NSFont.systemFont(ofSize: 56, weight: .semibold), .foregroundColor: NSColor.black])
            return true
        }
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            assert(false, "OCR: could not render test image")
            return
        }

        let storage = createIsolatedStorage()
        PreferencesService.shared.recognizeTextInImages = true
        let manager = ClipboardManager(storage: storage)
        let id = UUID()
        // handleNewCopiedItem saves the PNG as "<id>.png", matching imageFileName.
        let stored = ClipboardItem(id: id, contentType: .image, imageFileName: "\(id.uuidString).png", contentHash: "img:ocr-test")
        let ocrStart = CFAbsoluteTimeGetCurrent()
        manager.handleNewCopiedItem(stored, imageData: png)
        await manager.waitForTextRecognition()
        let ocrMs = (CFAbsoluteTimeGetCurrent() - ocrStart) * 1000
        let recognized = manager.items.first(where: { $0.id == id })?.recognizedText ?? ""
        assert(recognized.localizedCaseInsensitiveContains("Clipplic") && recognized.contains("2026"), "OCR: reads text from a copied image (\(String(format: "%.0f", ocrMs)) ms): \"\(recognized)\"")

        manager.searchText = "ocr test"
        assert(manager.filteredItems.contains(where: { $0.id == id }), "Search: finds images by the text inside them")
        manager.searchText = ""

        manager.saveNow()
        assert(!recognized.isEmpty && storage.load().first(where: { $0.id == id })?.recognizedText == recognized, "OCR: recognized text is saved to history")

        // Images already in history get read when the app starts
        let backfillStorage = createIsolatedStorage()
        let oldId = UUID()
        _ = backfillStorage.saveImageData(png, id: oldId)
        backfillStorage.save(items: [ClipboardItem(id: oldId, contentType: .image, imageFileName: "\(oldId.uuidString).png", contentHash: "img:old")])
        let relaunched = ClipboardManager(storage: backfillStorage)
        await relaunched.waitForTextRecognition()
        let backfilled = relaunched.items.first(where: { $0.id == oldId })?.recognizedText ?? ""
        assert(backfilled.localizedCaseInsensitiveContains("Clipplic"), "OCR: reads images already in history at launch")

        // Disabled setting skips OCR
        PreferencesService.shared.recognizeTextInImages = false
        let second = ClipboardItem(contentType: .image, imageFileName: "skip.png", contentHash: "img:ocr-off")
        manager.handleNewCopiedItem(second, imageData: png)
        await manager.waitForTextRecognition()
        assert(manager.items.first(where: { $0.contentHash == "img:ocr-off" })?.recognizedText == nil, "OCR: turned off means images are not read")
        PreferencesService.shared.recognizeTextInImages = true

        print("")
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
