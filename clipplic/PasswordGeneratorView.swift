//
//  PasswordGeneratorView.swift
//  clipplic
//

import SwiftUI

/// The HUD's password generator screen. Keys (↵ ⌘C ⌘R esc) are handled by `FloatingHUDView`.
struct PasswordGeneratorView: View {
    @Bindable var model: PasswordGeneratorModel

    private var bits: Double { PasswordGenerator.entropyBits(model.options) }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            Divider().opacity(0.5)

            VStack(alignment: .leading, spacing: 18) {
                passwordCard
                controls
                Spacer(minLength: 0)
                saveReminder
            }
            .padding(20)
            .frame(maxWidth: 560, maxHeight: .infinity)

            Divider().opacity(0.5)
            footer
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button { model.dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 32)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(.plain)
            .help("Back to clipboard history (Esc)")
            .accessibilityLabel("Back to clipboard history")

            Text("Password Generator")
                .font(.system(size: 15, weight: .medium))
            Spacer()
            Picker("Password style", selection: $model.options.style) {
                ForEach(PasswordOptions.Style.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        }
    }

    private var passwordCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                // Not selectable: a normal copy from here would land in clipboard history.
                Text(coloredPassword)
                    .font(.system(size: 18, weight: .medium, design: .monospaced))
                    .lineLimit(4)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .accessibilityLabel("Generated password")
                    .accessibilityValue(model.password)

                Button { model.regenerate() } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Make another one (⌘R)")
                .accessibilityLabel("Make another password")
            }

            HStack(spacing: 6) {
                let strength = PasswordGenerator.Strength(bits: bits)
                Circle()
                    .fill(strength == .fair ? Color.orange : Color.green)
                    .frame(width: 7, height: 7)
                Text("\(strength.rawValue) · about \(Int(bits)) bits")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        }
        .padding(14)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
    }

    /// Digits and symbols are tinted so they are easy to tell from letters.
    private var coloredPassword: AttributedString {
        model.password.reduce(into: AttributedString()) { result, character in
            // Zero-width spaces let a long password wrap at any character.
            var piece = AttributedString(String(character) + (model.options.style == .characters ? "\u{200B}" : ""))
            if character.isNumber {
                piece.foregroundColor = .accentColor
            } else if !character.isLetter {
                piece.foregroundColor = .orange
            }
            result += piece
        }
    }

    @ViewBuilder
    private var controls: some View {
        switch model.options.style {
        case .characters:
            slider("Length", value: $model.options.length, in: PasswordOptions.lengthRange)
            VStack(alignment: .leading, spacing: 10) {
                Toggle("Numbers", isOn: $model.options.includesNumbers)
                Toggle("Symbols", isOn: $model.options.includesSymbols)
                Toggle("Avoid look-alikes (O 0 o, I l 1)", isOn: $model.options.avoidsLookAlikes)
            }
            .font(.system(size: 13))
        case .words:
            slider("Words", value: $model.options.wordCount, in: PasswordOptions.wordCountRange)
        }
    }

    private var saveReminder: some View {
        HStack(spacing: 12) {
            Text("Clipplic doesn’t save passwords. Keep this one in your password manager.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            if PasswordGeneratorModel.passwordsAppURL != nil {
                Button("Copy & Open Passwords") { model.copyAndOpenPasswords() }
                    .controlSize(.small)
                    .help("Copies the password and opens Apple Passwords, where you can paste it into a new entry")
            }
        }
    }

    private func slider(_ title: String, value: Binding<Int>, in range: ClosedRange<Int>) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 13))
                .frame(width: 52, alignment: .leading)
            Slider(
                value: Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = Int($0.rounded()) }),
                in: Double(range.lowerBound)...Double(range.upperBound)
            )
            .accessibilityLabel(title)
            .accessibilityValue("\(value.wrappedValue)")
            Text("\(value.wrappedValue)")
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .frame(width: 26, alignment: .trailing)
        }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            if model.didCopy {
                Label("Copied · leaves the clipboard in \(SecretClipboard.lifetimeSeconds) s", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            } else {
                hint("↵", "Paste")
                hint("⌘C", "Copy")
                hint("⌘R", "New")
                hint("esc", "Back")
            }
            Spacer(minLength: 8)
            Button("Copy") { model.copy() }
                .buttonStyle(.bordered)
                .help("Copy without adding it to history (⌘C)")
            Button { model.paste() } label: {
                Label("Paste", systemImage: "doc.on.clipboard")
                    .padding(.horizontal, 10)
                    .frame(height: 26)
            }
            .buttonStyle(.borderedProminent)
            .help("Paste into the app you were using (Return)")
        }
        .font(.system(size: 12, weight: .medium))
    }

    private func hint(_ key: String, _ title: String) -> some View {
        HStack(spacing: 5) {
            KeyHint(key: key)
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
