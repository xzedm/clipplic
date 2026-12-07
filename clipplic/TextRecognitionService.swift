//
//  TextRecognitionService.swift
//  clipplic
//

import Foundation
import Vision

/// Reads text in images with Apple's Vision framework. Runs entirely on this Mac.
public enum TextRecognitionService {
    /// Text found in the image, one line per recognized line, or "" when there is none.
    /// Returns nil only when the image can't be read, so the caller can try again later.
    @concurrent
    public nonisolated static func recognizeText(in imageURL: URL) async -> String? {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        do {
            let observations = try await request.perform(on: imageURL)
            return observations
                .compactMap { $0.topCandidates(1).first?.string }
                .joined(separator: "\n")
        } catch {
            print("[TextRecognitionService] Failed to read \(imageURL.lastPathComponent): \(error.localizedDescription)")
            return nil
        }
    }
}
