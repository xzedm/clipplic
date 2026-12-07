//
//  ItemDragProvider.swift
//  clipplic
//

import AppKit
import Foundation
import UniformTypeIdentifiers

/// Builds what a history row hands to another app when it is dragged out of the HUD.
enum ItemDragProvider {
    static func provider(for item: ClipboardItem, storage: StorageService) -> NSItemProvider {
        switch item.contentType {
        case .image:
            // Hand over the stored PNG as a real file, so Finder, Mail, Slack and Figma all accept it.
            if let fileName = item.imageFileName {
                let url = storage.imageURL(for: fileName)
                if FileManager.default.fileExists(atPath: url.path), let provider = NSItemProvider(contentsOf: url) {
                    provider.suggestedName = suggestedImageName(for: item)
                    return provider
                }
            }
            if let path = item.filePaths?.first, let provider = NSItemProvider(contentsOf: URL(fileURLWithPath: path)) {
                return provider
            }
            return NSItemProvider()

        case .file:
            // A drag carries one provider; for several files the first one goes.
            if let path = item.filePaths?.first, let provider = NSItemProvider(contentsOf: URL(fileURLWithPath: path)) {
                return provider
            }
            return NSItemProvider()

        case .url:
            let text = item.textContent?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if let url = URL(string: text), url.scheme != nil {
                let provider = NSItemProvider(object: url as NSURL)
                provider.registerObject(text as NSString, visibility: .all)
                return provider
            }
            return NSItemProvider(object: text as NSString)

        case .text, .code, .rtf:
            let text = item.isSnippet ? SnippetExpander.expand(item.textContent ?? "") : (item.textContent ?? "")
            let provider = NSItemProvider(object: text as NSString)
            if let rtf = item.rtfData {
                provider.registerDataRepresentation(forTypeIdentifier: UTType.rtf.identifier, visibility: .all) { completion in
                    completion(rtf, nil)
                    return nil
                }
            }
            return provider
        }
    }

    private static func suggestedImageName(for item: ClipboardItem) -> String {
        let stamp = item.createdAt.formatted(.dateTime.year().month(.twoDigits).day(.twoDigits).hour().minute().second())
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: ".")
        return "Clipplic \(stamp)"
    }
}
