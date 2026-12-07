//
//  ColorSwatch.swift
//  clipplic
//

import AppKit
import SwiftUI

/// Recognises a copied colour value: `#RGB`, `#RRGGBB`, `#RRGGBBAA`, `rgb(…)` or `rgba(…)`.
public struct ParsedColor: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double
    public let alpha: Double

    public static func parse(_ raw: String?) -> ParsedColor? {
        guard let raw else { return nil }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !text.isEmpty, text.count <= 40 else { return nil }
        if text.hasPrefix("#") { return parseHex(String(text.dropFirst())) }
        if text.hasPrefix("rgb") { return parseRGB(text) }
        return nil
    }

    private static func parseHex(_ hex: String) -> ParsedColor? {
        guard [3, 6, 8].contains(hex.count), hex.allSatisfy(\.isHexDigit) else { return nil }
        let expanded = hex.count == 3 ? hex.map { "\($0)\($0)" }.joined() : hex
        guard let value = UInt64(expanded, radix: 16) else { return nil }
        if expanded.count == 8 {
            return ParsedColor(red: Double((value >> 24) & 0xFF) / 255, green: Double((value >> 16) & 0xFF) / 255,
                               blue: Double((value >> 8) & 0xFF) / 255, alpha: Double(value & 0xFF) / 255)
        }
        return ParsedColor(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255,
                           blue: Double(value & 0xFF) / 255, alpha: 1)
    }

    private static func parseRGB(_ text: String) -> ParsedColor? {
        guard let open = text.firstIndex(of: "("), text.hasSuffix(")") else { return nil }
        let name = text[..<open].trimmingCharacters(in: .whitespaces)
        guard name == "rgb" || name == "rgba" else { return nil }
        let inner = text[text.index(after: open)..<text.index(before: text.endIndex)]
        let parts = inner.split(whereSeparator: { $0 == "," || $0 == " " || $0 == "/" }).map(String.init)
        guard parts.count == 3 || parts.count == 4 else { return nil }
        let channels = parts.prefix(3).compactMap { Double($0) }
        guard channels.count == 3, channels.allSatisfy({ (0...255).contains($0) }) else { return nil }
        var alpha = 1.0
        if parts.count == 4 {
            let rawAlpha = parts[3]
            if rawAlpha.hasSuffix("%"), let percent = Double(rawAlpha.dropLast()) {
                alpha = percent / 100
            } else if let value = Double(rawAlpha) {
                alpha = value
            } else {
                return nil
            }
            guard (0...1).contains(alpha) else { return nil }
        }
        return ParsedColor(red: channels[0] / 255, green: channels[1] / 255, blue: channels[2] / 255, alpha: alpha)
    }

    public var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha) }

    public var hexString: String {
        let r = Int((red * 255).rounded()), g = Int((green * 255).rounded()), b = Int((blue * 255).rounded())
        let base = String(format: "#%02X%02X%02X", r, g, b)
        return alpha < 1 ? base + String(format: "%02X", Int((alpha * 255).rounded())) : base
    }

    public var rgbString: String {
        let r = Int((red * 255).rounded()), g = Int((green * 255).rounded()), b = Int((blue * 255).rounded())
        return alpha < 1 ? "rgba(\(r), \(g), \(b), \(String(format: "%.2g", alpha)))" : "rgb(\(r), \(g), \(b))"
    }
}

/// A rounded colour chip with a checkerboard behind it so transparent colours are visible.
struct ColorSwatchView: View {
    let color: ParsedColor
    var size: CGFloat = 28
    var cornerRadius: CGFloat = 7

    var body: some View {
        ZStack {
            Canvas { context, canvasSize in
                let cell = max(4, size / 6)
                var y: CGFloat = 0
                var row = 0
                while y < canvasSize.height {
                    var x: CGFloat = row.isMultiple(of: 2) ? 0 : cell
                    while x < canvasSize.width {
                        context.fill(Path(CGRect(x: x, y: y, width: cell, height: cell)), with: .color(.gray.opacity(0.25)))
                        x += cell * 2
                    }
                    y += cell
                    row += 1
                }
            }
            color.color
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.5)
        }
        .accessibilityLabel("Colour \(color.hexString)")
    }
}
