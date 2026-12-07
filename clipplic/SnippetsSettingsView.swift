//
//  SnippetsSettingsView.swift
//  clipplic
//

import SwiftUI

/// Settings › Snippets: create, edit and delete snippets.
struct SnippetsSettingsView: View {
    @State private var store = SnippetStore.shared
    @State private var router = SettingsRouter.shared
    @State private var pendingDeletion: Snippet?

    private var selected: Snippet? {
        router.selectedSnippetId.flatMap { store.snippet(id: $0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            GroupBox(label: Label("Snippets", systemImage: "text.badge.star")) {
                VStack(alignment: .leading, spacing: 8) {
                    if store.snippets.isEmpty {
                        Text("No snippets yet. Add one with +, or right-click a history item in the clipboard window › Save as Snippet.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                    } else {
                        List(selection: Bindable(router).selectedSnippetId) {
                            ForEach(store.snippets) { snippet in
                                HStack {
                                    Text(snippet.title.isEmpty ? "Untitled snippet" : snippet.title)
                                        .lineLimit(1)
                                    Spacer()
                                    if !snippet.keyword.isEmpty {
                                        KeyHint(key: snippet.keyword)
                                    }
                                }
                                .tag(snippet.id)
                            }
                        }
                        .listStyle(.bordered(alternatesRowBackgrounds: true))
                        .frame(height: 130)
                    }
                    HStack(spacing: 6) {
                        Button {
                            let snippet = store.add(title: "New snippet", text: "")
                            router.selectedSnippetId = snippet.id
                        } label: {
                            Image(systemName: "plus").frame(width: 14)
                        }
                        .help("Add a snippet")
                        Button {
                            pendingDeletion = selected
                        } label: {
                            Image(systemName: "minus").frame(width: 14)
                        }
                        .disabled(selected == nil)
                        .help("Delete the selected snippet")
                        Spacer()
                    }
                }
                .padding(6)
            }

            if let snippet = selected {
                SnippetEditor(snippet: snippet) { store.update($0) }
                    .id(snippet.id)
            }
        }
        .confirmationDialog(
            "Delete the snippet “\(pendingDeletion?.title ?? "")”?",
            isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete Snippet", role: .destructive) {
                if let snippet = pendingDeletion {
                    store.delete(id: snippet.id)
                    router.selectedSnippetId = store.snippets.first?.id
                }
                pendingDeletion = nil
            }
            Button("Cancel", role: .cancel) { pendingDeletion = nil }
        }
    }
}

private struct SnippetEditor: View {
    @State var snippet: Snippet
    let onChange: (Snippet) -> Void

    var body: some View {
        GroupBox(label: Label("Edit", systemImage: "pencil")) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    TextField("Title", text: $snippet.title)
                    TextField("Keyword", text: $snippet.keyword)
                        .frame(width: 110)
                        .help("Type this in the clipboard window's search to find the snippet fast")
                }
                .textFieldStyle(.roundedBorder)

                TextEditor(text: $snippet.text)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(height: 90)
                    .overlay {
                        RoundedRectangle(cornerRadius: 5).strokeBorder(Color.primary.opacity(0.15))
                    }

                Text("Placeholders: " + SnippetExpander.placeholders.map { "\($0.token) \($0.meaning)" }.joined(separator: " · "))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            .padding(6)
        }
        .onChange(of: snippet) { _, updated in onChange(updated) }
    }
}
