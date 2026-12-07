//
//  LinkMetadataStore.swift
//  clipplic
//

import AppKit
import Foundation
import LinkPresentation
import Observation

/// Page titles and site icons for copied links, fetched once and cached on disk.
///
/// Fetching opens the page, so some links are never fetched: local or private addresses, and links
/// whose query looks like a one-time token (password resets, magic sign-in links, OAuth codes),
/// because loading those can use them up.
@Observable
@MainActor
final class LinkMetadataStore {
    static let shared = LinkMetadataStore()

    struct LinkInfo: Codable, Equatable {
        var title: String?
        /// Small PNG of the site icon.
        var iconData: Data?
        var fetchedAt: Date
    }

    private(set) var info: [String: LinkInfo] = [:]
    @ObservationIgnored private var inFlight = Set<String>()
    @ObservationIgnored private var failed = Set<String>()
    @ObservationIgnored private var icons: [String: NSImage] = [:]
    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    private static let maxEntries = 500

    init(folderName: String = "clipplic", fileName: String = "link-metadata.json") {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = appSupport.appendingPathComponent(folderName, isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        fileURL = directory.appendingPathComponent(fileName)
        if let data = try? Data(contentsOf: fileURL),
           let saved = try? JSONDecoder().decode([String: LinkInfo].self, from: data) {
            info = saved
        }
    }

    func title(for urlString: String) -> String? {
        info[urlString]?.title
    }

    func icon(for urlString: String) -> NSImage? {
        if let cached = icons[urlString] { return cached }
        guard let data = info[urlString]?.iconData, let image = NSImage(data: data) else { return nil }
        icons[urlString] = image
        return image
    }

    /// Fetches the title and icon once, if the setting is on and the link is safe to open.
    func loadIfNeeded(_ urlString: String) async {
        guard PreferencesService.shared.fetchLinkTitles,
              info[urlString] == nil, !inFlight.contains(urlString), !failed.contains(urlString),
              let url = URL(string: urlString), Self.shouldFetch(url) else { return }
        inFlight.insert(urlString)
        defer { inFlight.remove(urlString) }

        let provider = LPMetadataProvider()
        provider.timeout = 8
        provider.shouldFetchSubresources = false
        guard let metadata = try? await provider.startFetchingMetadata(for: url) else {
            failed.insert(urlString)
            return
        }
        var entry = LinkInfo(title: metadata.title?.trimmingCharacters(in: .whitespacesAndNewlines), iconData: nil, fetchedAt: Date())
        if let iconProvider = metadata.iconProvider, let image = await Self.loadImage(from: iconProvider) {
            entry.iconData = Self.smallPNG(image)
        }
        info[urlString] = entry
        trimIfNeeded()
        scheduleSave()
    }

    /// Whether a link may be opened to read its title.
    nonisolated static func shouldFetch(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host?.lowercased(), !host.isEmpty else { return false }
        if url.user != nil || url.password != nil { return false }
        if isLocalHost(host) { return false }

        // Paths of one-time or sign-in pages.
        let riskyPathWords = ["reset", "magic", "verify", "confirm", "invite", "login", "signin", "sign-in", "oauth", "callback", "unsubscribe"]
        let path = url.path.lowercased()
        if riskyPathWords.contains(where: { path.contains($0) }) { return false }
        // Query parameters that usually carry a secret.
        let riskyWords = ["token", "code", "key", "auth", "sig", "password", "passwd", "otp", "session",
                          "secret", "ticket", "nonce", "state", "reset", "magic", "invite"]
        if let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems {
            for item in items {
                let name = item.name.lowercased()
                if riskyWords.contains(where: { name.contains($0) }) { return false }
                // Long random-looking values are usually tokens.
                if let value = item.value, value.count >= 32, value.allSatisfy({ $0.isLetter || $0.isNumber || "-_.~".contains($0) }) {
                    return false
                }
            }
        }
        return true
    }

    nonisolated private static func isLocalHost(_ host: String) -> Bool {
        if host == "localhost" || host.hasSuffix(".local") || host.hasSuffix(".localhost") || host.hasSuffix(".internal")
            || host.hasSuffix(".lan") || host.hasSuffix(".home") || !host.contains(".") {
            return true
        }
        let parts = host.split(separator: ".").compactMap { Int($0) }
        if parts.count == 4 {
            switch (parts[0], parts[1]) {
            case (10, _), (127, _), (169, 254), (192, 168), (0, _): return true
            case (172, 16...31): return true
            case (100, 64...127): return true
            default: return false
            }
        }
        // IPv6 literals (loopback, link-local, unique-local)
        if host.contains(":") { return true }
        return false
    }

    private static func loadImage(from provider: NSItemProvider) async -> NSImage? {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: NSImage.self) { object, _ in
                let image = object as? NSImage
                // NSImage isn't Sendable; it is only handed back to the main actor that asked for it.
                nonisolated(unsafe) let result = image
                continuation.resume(returning: result)
            }
        }
    }

    private static func smallPNG(_ image: NSImage) -> Data? {
        let side: CGFloat = 32
        let target = NSImage(size: NSSize(width: side, height: side))
        target.lockFocus()
        image.draw(in: NSRect(x: 0, y: 0, width: side, height: side), from: .zero, operation: .copy, fraction: 1)
        target.unlockFocus()
        guard let tiff = target.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }

    private func trimIfNeeded() {
        guard info.count > Self.maxEntries else { return }
        let oldest = info.sorted { $0.value.fetchedAt < $1.value.fetchedAt }.prefix(info.count - Self.maxEntries)
        for (key, _) in oldest {
            info[key] = nil
            icons[key] = nil
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        let fileURL = fileURL
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let self, let data = try? JSONEncoder().encode(self.info) else { return }
            try? data.write(to: fileURL, options: [.atomic])
        }
    }
}
