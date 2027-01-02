//
//  UIComponents.swift
//  clipplic
//

import AppKit
import SwiftUI

// MARK: - High-Performance In-Memory App Icon Cache
final class AppIconCache: @unchecked Sendable {
    static let shared = AppIconCache()
    private let cache = NSCache<NSString, NSImage>()

    private init() {
        cache.countLimit = 120
    }

    func icon(bundleID: String?, appName: String?) -> NSImage? {
        let key = (bundleID ?? appName ?? "") as NSString
        guard key.length > 0 else { return nil }

        if let cached = cache.object(forKey: key) {
            return cached
        }

        var image: NSImage?
        if let bundleID = bundleID,
           let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            image = NSWorkspace.shared.icon(forFile: appURL.path)
        } else if let appName = appName {
            if let running = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == appName }) {
                image = running.icon
            }
        }

        if let image = image {
            cache.setObject(image, forKey: key)
        }
        return image
    }
}

// MARK: - Native macOS App Icon View
struct AppIconView: View {
    let bundleID: String?
    let appName: String?
    var size: CGFloat = 18

    var body: some View {
        if let icon = AppIconCache.shared.icon(bundleID: bundleID, appName: appName) {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                        .stroke(Color.white.opacity(0.15), lineWidth: 0.5)
                )
                .shadow(color: Color.black.opacity(0.12), radius: 1, x: 0, y: 0.5)
        } else {
            Image(systemName: "app.fill")
                .font(.system(size: size * 0.7))
                .foregroundColor(.secondary)
                .frame(width: size, height: size)
        }
    }
}

// MARK: - Apple-Style Keycap Badge
struct KeycapBadge: View {
    let text: String
    var isAccent: Bool = false

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundColor(isAccent ? .white : .primary.opacity(0.85))
            .padding(.horizontal, 5)
            .padding(.vertical, 2.5)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: isAccent
                                ? [Color.white.opacity(0.25), Color.white.opacity(0.12)]
                                : [Color.white.opacity(0.18), Color.white.opacity(0.08)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(
                        isAccent
                            ? Color.white.opacity(0.35)
                            : Color.white.opacity(0.22),
                        lineWidth: 0.75
                    )
            )
            .shadow(color: Color.black.opacity(0.15), radius: 1, x: 0, y: 1)
    }
}

// MARK: - Metadata Chip Pill
struct MetadataPill: View {
    let text: String
    var systemImage: String? = nil
    var iconColor: Color = .secondary

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage = systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(iconColor)
            }
            Text(text)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Color.secondary.opacity(0.12))
        .clipShape(Capsule())
    }
}

// MARK: - HUD Background (Glass / Frosted / Solid)
struct HUDBackgroundModifier: ViewModifier {
    let style: HUDBackgroundStyle
    var cornerRadius: CGFloat = 16

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    func body(content: Content) -> some View {
        switch style {
        case .glass:
            content
                // The tint keeps text readable over busy windows while some of the desktop still shows through.
                .background(Color(nsColor: .windowBackgroundColor).opacity(0.6))
                .background(LiquidGlassBackground(cornerRadius: cornerRadius))
                .clipShape(shape)
        case .frosted:
            content
                .background(HUDGlassBackground(cornerRadius: cornerRadius))
                .clipShape(shape)
                .overlay { shape.strokeBorder(Color.primary.opacity(0.1), lineWidth: 1) }
        case .solid:
            content
                .background(Color(nsColor: .windowBackgroundColor))
                .clipShape(shape)
                .overlay { shape.strokeBorder(Color.primary.opacity(0.1), lineWidth: 1) }
        }
    }
}

extension View {
    func hudBackground(_ style: HUDBackgroundStyle, cornerRadius: CGFloat = 16) -> some View {
        modifier(HUDBackgroundModifier(style: style, cornerRadius: cornerRadius))
    }
}

/// AppKit's Liquid Glass view. Unlike SwiftUI's `.glassEffect`, which fills the panel's whole square
/// window in a borderless panel (a faint square shows past the rounded corners), it keeps to its corner radius.
struct LiquidGlassBackground: NSViewRepresentable {
    var cornerRadius: CGFloat = 16

    func makeNSView(context: Context) -> NSGlassEffectView {
        let view = NSGlassEffectView()
        view.style = .regular
        view.cornerRadius = cornerRadius
        return view
    }

    func updateNSView(_ nsView: NSGlassEffectView, context: Context) {
        nsView.cornerRadius = cornerRadius
    }
}

// MARK: - Key Hint (footer / row shortcut labels)
/// A small, quiet keycap that reads well on glass, frosted and solid backgrounds in light and dark mode.
struct KeyHint: View {
    let key: String

    var body: some View {
        Text(key)
            .font(.system(size: 10, weight: .medium, design: .rounded))
            .foregroundStyle(Color.hudSecondary)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 4)
            .frame(minWidth: 18, minHeight: 16)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5)
            }
    }
}

/// A row of shortcut hints. When space runs out it drops hints from the end instead of cutting words.
struct KeyHintRow: View {
    let hints: [(key: String, title: String)]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach((0...hints.count).reversed(), id: \.self) { count in
                HStack(spacing: 14) {
                    ForEach(hints.prefix(count), id: \.key) { hint in
                        HStack(spacing: 5) {
                            KeyHint(key: hint.key)
                            Text(hint.title)
                                .font(.system(size: 11))
                                .foregroundStyle(Color.hudSecondary)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension Color {
    /// Secondary text in the HUD. The system's `.secondary` is too faint over glass.
    static let hudSecondary = Color.primary.opacity(0.72)
}

// MARK: - Relative Time
enum RelativeTimeLabel {
    /// Compact age for list rows: "now", "5m", "3h", "Yesterday", "4d", then a short date.
    static func string(for date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let seconds = now.timeIntervalSince(date)
        if seconds < 60 { return "now" }
        if seconds < 3600 { return "\(Int(seconds / 60))m" }
        if calendar.isDate(date, inSameDayAs: now) { return "\(Int(seconds / 3600))h" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(date, inSameDayAs: yesterday) {
            return "Yesterday"
        }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        if days < 7 { return "\(days)d" }
        let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
        return date.formatted(sameYear ? .dateTime.month(.abbreviated).day() : .dateTime.month(.abbreviated).day().year())
    }
}

// MARK: - Vibrant Frosted Glass Backgrounds with Rounded Masking
struct HUDGlassBackground: NSViewRepresentable {
    var cornerRadius: CGFloat = 16

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.wantsLayer = true
        view.layer?.cornerRadius = cornerRadius
        view.layer?.masksToBounds = true
        view.layer?.backgroundColor = NSColor.clear.cgColor
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.layer?.cornerRadius = cornerRadius
    }
}

struct PopoverGlassBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.clear.cgColor
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
