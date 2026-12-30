//
//  FloatingHUDView.swift
//  clipplic
//

import SwiftUI

struct FloatingHUDView: View {
    static let panelWidth: CGFloat = 560
    static let expandedPanelWidth: CGFloat = 860
    static let panelHeight: CGFloat = 460

    @Environment(ClipboardManager.self) private var manager
    private let preferences = PreferencesService.shared
    private let generator = PasswordGeneratorModel.shared
    @State private var selectedItemId: UUID?
    @State private var isShowingQuickLook = false
    @State private var isExpanded = false
    @FocusState private var isSearchFieldFocused: Bool
    @State private var localKeyMonitor: Any?
    @State private var hoveredItemId: UUID?
    @State private var showingClearConfirmation = false
    /// Items queued for a paste stack, in the order they were ⌘-clicked.
    @State private var stackIds: [UUID] = []
    @State private var snippetPendingDeletion: ClipboardItem?
    /// The item being edited in the preview before pasting, and its edited text.
    @State private var editingItemId: UUID?
    @State private var editDraft = ""
    @FocusState private var isEditorFocused: Bool

    private var items: [ClipboardItem] { manager.filteredItems }

    private var selectedItem: ClipboardItem? {
        items.first(where: { $0.id == selectedItemId }) ?? items.first
    }

    var body: some View {
        ZStack {
            if generator.isPresented {
                PasswordGeneratorView(model: generator)
            } else {
                clipboardContent
            }
        }
        .frame(width: isExpanded ? Self.expandedPanelWidth : Self.panelWidth, height: Self.panelHeight)
        .hudBackground(preferences.hudBackgroundStyle)
        .confirmationDialog(
            "Clear unpinned items from history?",
            isPresented: $showingClearConfirmation,
            titleVisibility: .visible
        ) {
            Button("Clear Unpinned History", role: .destructive) {
                manager.clearHistory(includingPinned: false)
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog(
            "Delete the snippet “\(snippetPendingDeletion?.previewTitle ?? "")”?",
            isPresented: Binding(get: { snippetPendingDeletion != nil }, set: { if !$0 { snippetPendingDeletion = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete Snippet", role: .destructive) {
                if let item = snippetPendingDeletion {
                    let index = items.firstIndex(where: { $0.id == item.id }) ?? 0
                    manager.snippets.delete(id: item.id)
                    selectedItemId = items.isEmpty ? nil : items[min(index, items.count - 1)].id
                }
                snippetPendingDeletion = nil
            }
            Button("Cancel", role: .cancel) { snippetPendingDeletion = nil }
        }
        .onAppear {
            isSearchFieldFocused = true
            selectedItemId = selectedItem?.id
            startLocalKeyboardMonitoring()
        }
        .onDisappear { stopLocalKeyboardMonitoring() }
        .onChange(of: generator.isPresented) { _, presented in
            isShowingQuickLook = false
            editingItemId = nil
            isSearchFieldFocused = !presented
        }
        .onChange(of: preferences.hudBackgroundStyle) { _, style in
            FloatingPanelController.shared.applyBackgroundStyle(style)
        }
        .onChange(of: isExpanded) { _, expanded in
            FloatingPanelController.shared.setWidth(expanded ? Self.expandedPanelWidth : Self.panelWidth)
        }
        .onChange(of: manager.searchText) { _, _ in
            selectedItemId = items.first?.id
            isShowingQuickLook = false
        }
        .onChange(of: selectedItemId) { _, id in
            if editingItemId != nil && editingItemId != id { editingItemId = nil }
        }
        .onChange(of: isShowingQuickLook) { _, showing in
            if !showing && !isExpanded { editingItemId = nil }
        }
        .onChange(of: manager.showingSnippets) { _, _ in
            selectedItemId = items.first?.id
            isShowingQuickLook = false
            stackIds = []
        }
        .onChange(of: manager.selectedTypeFilter) { _, _ in
            selectedItemId = items.first?.id
            isShowingQuickLook = false
        }
        .onChange(of: items.map(\.id)) { _, ids in
            stackIds.removeAll { !ids.contains($0) }
            if let selectedItemId, ids.contains(selectedItemId) { return }
            selectedItemId = ids.first
            if ids.isEmpty { isShowingQuickLook = false }
        }
    }

    private var clipboardContent: some View {
        VStack(spacing: 0) {
            searchHeader
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 8)

            filterBar
                .padding(.horizontal, 16)
                .padding(.bottom, 12)

            Divider().opacity(0.5)

            Group {
                if isShowingQuickLook, let item = selectedItem {
                    previewPane(for: item)
                } else if items.isEmpty {
                    emptyState
                } else if isExpanded, let item = selectedItem {
                    HStack(spacing: 0) {
                        itemList
                            .frame(width: 360)
                        Divider().opacity(0.5)
                        previewPane(for: item)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    itemList
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().opacity(0.5)

            footer
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
        }
    }

    private var searchHeader: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16))
                .foregroundStyle(.secondary)

            TextField(manager.showingSnippets ? "Search snippets" : "Search — try app:Safari or date:today", text: Bindable(manager).searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 15))
                .focused($isSearchFieldFocused)
                .accessibilityLabel("Search clipboard history")

            if !manager.searchText.isEmpty {
                Button {
                    manager.searchText = ""
                    isSearchFieldFocused = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }

            Button {
                isShowingQuickLook = false
                isExpanded.toggle()
            } label: {
                Image(systemName: isExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isExpanded ? Color.accentColor : Color.secondary)
                    .frame(width: 32, height: 32)
                    .background(Color.primary.opacity(isExpanded ? 0.08 : 0.04), in: RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(.plain)
            .help(isExpanded ? "Switch to compact HUD" : "Expand HUD with automatic preview")
            .accessibilityLabel(isExpanded ? "Collapse HUD" : "Expand HUD with preview")
            .accessibilityValue(isExpanded ? "Expanded" : "Compact")

            Button {
                generator.present()
            } label: {
                Image(systemName: "key")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 32)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(.plain)
            .help("Generate a password (⌘G)")
            .accessibilityLabel("Generate a password")

            actionsMenu
        }
    }

    private var filterBar: some View {
        HStack(spacing: 6) {
            filterButton("All", systemImage: "square.grid.2x2", type: nil)
            filterButton("Images", systemImage: "photo", type: .image)
            filterButton("Files", systemImage: "folder", type: .file)
            filterButton("Text", systemImage: "doc.text", type: .text)
            filterButton("Links", systemImage: "link", type: .url)
            filterButton("Code", systemImage: "chevron.left.forwardslash.chevron.right", type: .code)
            filterButton("Rich text", systemImage: "textformat", type: .rtf)
            Spacer(minLength: 0)
            chip("Snippets", systemImage: "text.badge.star", isSelected: manager.showingSnippets,
                 help: "Saved snippets: text you paste often") {
                manager.showingSnippets = true
                manager.selectedTypeFilter = nil
            }
        }
        .animation(.easeOut(duration: 0.15), value: manager.selectedTypeFilter)
        .animation(.easeOut(duration: 0.15), value: manager.showingSnippets)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Filter clipboard history")
    }

    private func filterButton(_ title: String, systemImage: String, type: ItemContentType?) -> some View {
        chip(title, systemImage: systemImage,
             isSelected: !manager.showingSnippets && manager.selectedTypeFilter == type,
             help: type == nil ? "Show all clipboard items" : "Show \(title.lowercased())") {
            manager.showingSnippets = false
            manager.selectedTypeFilter = type
        }
    }

    /// Filter chip: the selected one shows its name, the rest only an icon (name on hover).
    private func chip(_ title: String, systemImage: String, isSelected: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if isSelected {
                    Label(title, systemImage: systemImage)
                        .padding(.horizontal, 9)
                } else {
                    Image(systemName: systemImage)
                        .frame(width: 32)
                }
            }
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(isSelected ? Color.accentColor : Color.primary.opacity(0.8))
            .frame(height: 28)
            .background(isSelected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 7))
            .overlay {
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(isSelected ? Color.accentColor.opacity(0.3) : Color.primary.opacity(0.08), lineWidth: 0.75)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .help(help)
    }

    private var actionsMenu: some View {
        Menu {
            if let item = selectedItem {
                Button(isShowingQuickLook ? "Close Preview (Space)" : "Preview (Space)") {
                    togglePreview()
                }
                if item.hasRichText {
                    Button("Paste as Plain Text (⇧↵)") { pasteItem(item, plainText: true) }
                }
                if item.isSnippet {
                    Button("Edit Snippet…") { editSnippet(item) }
                    Button("Delete Snippet… (⌘⌫)", role: .destructive) { deleteItem(item) }
                } else {
                    Button(item.isPinned ? "Unpin (⌘P)" : "Pin (⌘P)") {
                        togglePin(item)
                    }
                    if canSaveAsSnippet(item) {
                        Button("Save as Snippet") { saveAsSnippet(item) }
                    }
                    Button("Delete (⌘⌫)", role: .destructive) { deleteItem(item) }
                }
                Divider()
            }
            if manager.showingSnippets {
                Button("New Snippet…") { openSnippetSettings(nil) }
                Divider()
            }
            Button("Generate Password… (⌘G)") { generator.present() }
            Picker("Background", selection: Bindable(preferences).hudBackgroundStyle) {
                ForEach(HUDBackgroundStyle.allCases) { style in
                    Text(style.title).tag(style)
                }
            }
            Button("Settings… (⌘,)") { openSettings() }
            Button("Clear Unpinned History…", role: .destructive) {
                showingClearConfirmation = true
            }
            .disabled(!manager.items.contains(where: { !$0.isPinned }))
            Divider()
            Button("Close (Esc)") { FloatingPanelController.shared.hide() }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("More actions")
        .accessibilityLabel("More actions")
    }

    private var itemList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        if hasPinnedItems && (index == 0 || items[index - 1].isPinned != item.isPinned) {
                            sectionHeader(item.isPinned ? "Pinned" : "Recent", isFirst: index == 0)
                        }
                        HUDItemRow(
                            item: item,
                            storage: manager.storage,
                            isSelected: selectedItem?.id == item.id,
                            isHovered: hoveredItemId == item.id,
                            shortcutNumber: index < 9 ? index + 1 : nil,
                            stackPosition: stackIds.firstIndex(of: item.id).map { $0 + 1 },
                            onSelect: {
                                if NSEvent.modifierFlags.contains(.command) {
                                    toggleStack(item)
                                }
                                selectedItemId = item.id
                                isSearchFieldFocused = false
                            },
                            onToggleStack: { toggleStack(item) },
                            onSaveAsSnippet: canSaveAsSnippet(item) ? { saveAsSnippet(item) } : nil,
                            onEditSnippet: { editSnippet(item) },
                            onPaste: { pasteItem(item) },
                            onPastePlainText: { pasteItem(item, plainText: true) },
                            onQuickLook: {
                                selectedItemId = item.id
                                togglePreview()
                            },
                            onTogglePin: { togglePin(item) },
                            onDelete: { deleteItem(item) }
                        )
                        .id(item.id)
                        .onHover { hovering in
                            if hovering { hoveredItemId = item.id }
                            else if hoveredItemId == item.id { hoveredItemId = nil }
                        }
                    }
                }
                .padding(8)
            }
            .onChange(of: selectedItemId) { _, id in
                if let id { proxy.scrollTo(id) }
            }
        }
    }

    private var hasPinnedItems: Bool { items.first?.isPinned == true }

    private func sectionHeader(_ title: String, isFirst: Bool) -> some View {
        Text(title.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.top, isFirst ? 2 : 10)
            .padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }

    private var footer: some View {
        HStack(spacing: 14) {
            if editingItemId != nil {
                keyHint("⌘↵", "Paste edited")
                keyHint("⌘S", "Save")
                keyHint("esc", "Cancel")
            } else if isShowingQuickLook {
                keyHint("esc", "Back")
            } else if !stackIds.isEmpty {
                keyHint("↵", "Start paste stack")
                keyHint("⌘-click", "Add or remove")
                keyHint("esc", "Clear")
            } else {
                keyHint("↵", "Paste")
                if selectedItem?.hasRichText == true {
                    keyHint("⇧↵", "Plain text")
                }
                keyHint("space", "Preview")
                if !manager.showingSnippets {
                    keyHint("⌘P", selectedItem?.isPinned == true ? "Unpin" : "Pin")
                }
                if selectedItem != nil && items.count > 1 && !manager.showingSnippets {
                    keyHint("⌘-click", "Stack")
                }
            }

            Spacer(minLength: 8)

            if editingItemId != nil {
                Button("Save") { saveEdit() }
                    .buttonStyle(.bordered)
                    .help("Replace the history item's text (⌘S)")
            }

            Button {
                if editingItemId != nil {
                    pasteEdited()
                } else if !stackIds.isEmpty {
                    startStack()
                } else if let item = selectedItem {
                    pasteItem(item)
                }
            } label: {
                Label(stackIds.isEmpty ? "Paste" : "Paste \(stackIds.count) in order",
                      systemImage: stackIds.isEmpty ? "doc.on.clipboard" : "square.stack.3d.up")
                    .padding(.horizontal, 10)
                    .frame(height: 26)
            }
            .buttonStyle(.borderedProminent)
            .disabled(selectedItem == nil)
            .help("Paste selected item (Return) · Shift-Return pastes as plain text")
        }
        .font(.system(size: 12, weight: .medium))
    }

    private func keyHint(_ key: String, _ title: String) -> some View {
        HStack(spacing: 5) {
            KeyHint(key: key)
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func previewPane(for item: ClipboardItem) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                AppIconView(bundleID: item.sourceAppBundleID, appName: item.sourceAppName, size: 20)
                Text(item.sourceAppName ?? item.contentType.rawValue.capitalized)
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                Text(item.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                if canEdit(item) && editingItemId != item.id {
                    Button {
                        startEditing(item)
                    } label: {
                        Label("Edit", systemImage: "pencil")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Edit before pasting (⌘E)")
                }
            }

            previewContent(for: item)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(20)
    }

    @ViewBuilder
    private func previewContent(for item: ClipboardItem) -> some View {
        switch item.contentType {
        case .image:
            if let fileName = item.imageFileName, let image = manager.storage.loadImage(for: fileName) {
                VStack(spacing: 12) {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    HStack(spacing: 12) {
                        if let width = item.imageWidth, let height = item.imageHeight {
                            Text("\(Int(width)) × \(Int(height)) px")
                        }
                        if let size = item.imageByteSize {
                            Text(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
                        }
                        Spacer()
                        Button("Open in Preview") { NSWorkspace.shared.open(manager.storage.imageURL(for: fileName)) }
                            .buttonStyle(.link)
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                }
            } else {
                Text("Image unavailable").foregroundStyle(.secondary)
            }
        case .file:
            if let files = item.filePaths, !files.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 16) {
                            ForEach(files, id: \.self) { path in
                                HStack(spacing: 12) {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                                        .resizable()
                                        .frame(width: 28, height: 28)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(URL(fileURLWithPath: path).lastPathComponent)
                                            .font(.system(size: 13, weight: .medium))
                                        Text(path)
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                            .textSelection(.enabled)
                                    }
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                    }
                    Button("Reveal in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting(files.map { URL(fileURLWithPath: $0) })
                    }
                    .buttonStyle(.link)
                    .font(.system(size: 12))
                }
            } else {
                Text("Files unavailable").foregroundStyle(.secondary)
            }
        case .text, .code, .url, .rtf:
            if editingItemId == item.id {
                TextEditor(text: $editDraft)
                    .font(.system(size: 14, design: item.contentType == .code ? .monospaced : .default))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                    .focused($isEditorFocused)
            } else if !item.isSensitive, let color = ParsedColor.parse(item.textContent) {
                VStack(alignment: .leading, spacing: 14) {
                    ColorSwatchView(color: color, size: 120, cornerRadius: 14)
                        .frame(width: 120, height: 120)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(color.hexString).font(.system(size: 15, weight: .semibold, design: .monospaced))
                        Text(color.rgbString).font(.system(size: 12, design: .monospaced)).foregroundStyle(.secondary)
                    }
                    .textSelection(.enabled)
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        if item.contentType == .url, !item.isSensitive, let text = item.textContent,
                           let title = LinkMetadataStore.shared.title(for: text.trimmingCharacters(in: .whitespacesAndNewlines)) {
                            Text(title)
                                .font(.system(size: 15, weight: .semibold))
                                .textSelection(.enabled)
                        }
                        Text(previewText(for: item))
                    .font(.system(size: 14, design: item.contentType == .code ? .monospaced : .default))
                    .lineSpacing(4)
                    .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if manager.showingSnippets {
            snippetsEmptyState
        } else {
            historyEmptyState
        }
    }

    private var snippetsEmptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: manager.snippets.snippets.isEmpty ? "text.badge.star" : "magnifyingglass")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(.secondary)
            Text(manager.snippets.snippets.isEmpty ? "No snippets yet" : "No matching snippets")
                .font(.system(size: 14, weight: .medium))
            Text(manager.snippets.snippets.isEmpty
                 ? "Save text you paste often, like a signature or address.\nRight-click a history item › Save as Snippet, or:"
                 : "Try another search.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if manager.snippets.snippets.isEmpty {
                Button("New Snippet…") { openSnippetSettings(nil) }
                    .buttonStyle(.bordered)
            }
        }
    }

    private var historyEmptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: manager.items.isEmpty ? "clipboard" : "magnifyingglass")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(.secondary)
            Text(manager.items.isEmpty ? "Your clipboard starts here" : "No matching items")
                .font(.system(size: 14, weight: .medium))
            Text(manager.items.isEmpty ? "Copy something and it will appear here." : "Try another search or choose All.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    private func togglePin(_ item: ClipboardItem) {
        guard !item.isSnippet else { return }
        // Keep the toggled item selected while it moves into or out of the Pinned section.
        selectedItemId = item.id
        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
            manager.togglePin(item)
        }
    }

    private func toggleStack(_ item: ClipboardItem) {
        guard !item.isSnippet else { return }
        if let index = stackIds.firstIndex(of: item.id) {
            stackIds.remove(at: index)
        } else {
            stackIds.append(item.id)
        }
    }

    private func startStack() {
        let queued = stackIds.compactMap { id in manager.items.first { $0.id == id } }
        if PasteStackService.shared.start(queued, manager: manager) {
            stackIds = []
            PasteService.shared.returnToPreviousApp()
        }
    }

    private func togglePreview() {
        guard selectedItem != nil else { return }
        isSearchFieldFocused = false
        withAnimation(.easeOut(duration: 0.12)) { isShowingQuickLook.toggle() }
    }

    private func deleteItem(_ item: ClipboardItem) {
        if item.isSnippet {
            // Snippets don't expire or come back, so ask first.
            snippetPendingDeletion = item
            return
        }
        // Keep selection near the deleted row instead of jumping to the top.
        let index = items.firstIndex(where: { $0.id == item.id }) ?? 0
        manager.deleteItem(item)
        selectedItemId = items.isEmpty ? nil : items[min(index, items.count - 1)].id
        if items.isEmpty { isShowingQuickLook = false }
    }

    private func canEdit(_ item: ClipboardItem) -> Bool {
        !item.isSnippet && !item.isSensitive && item.textContent != nil
            && [.text, .code, .url, .rtf].contains(item.contentType)
    }

    private func startEditing(_ item: ClipboardItem) {
        guard canEdit(item) else { return }
        selectedItemId = item.id
        editDraft = item.textContent ?? ""
        editingItemId = item.id
        if !isExpanded { isShowingQuickLook = true }
        isSearchFieldFocused = false
        DispatchQueue.main.async { isEditorFocused = true }
    }

    private func cancelEditing() {
        editingItemId = nil
        isEditorFocused = false
    }

    private func saveEdit() {
        guard let id = editingItemId, let item = manager.items.first(where: { $0.id == id }) else { return }
        manager.updateText(of: item, to: editDraft)
        cancelEditing()
    }

    private func pasteEdited() {
        let text = editDraft
        cancelEditing()
        isShowingQuickLook = false
        PasteService.shared.restoreAndPaste(item: ClipboardItem(textContent: text), manager: manager, autoPaste: true)
    }

    private func canSaveAsSnippet(_ item: ClipboardItem) -> Bool {
        !item.isSnippet && !item.isSensitive && item.textContent?.isEmpty == false
            && [.text, .code, .url, .rtf].contains(item.contentType)
    }

    private func saveAsSnippet(_ item: ClipboardItem) {
        guard let snippet = manager.snippets.add(from: item) else { return }
        openSnippetSettings(snippet.id)
    }

    private func editSnippet(_ item: ClipboardItem) {
        guard item.isSnippet else { return }
        openSnippetSettings(item.id)
    }

    private func openSnippetSettings(_ id: UUID?) {
        FloatingPanelController.shared.hide()
        SettingsWindowController.shared.show(tab: .snippets, snippetId: id)
    }

    // MARK: - Helpers & Actions
    private func pasteItem(_ item: ClipboardItem, plainText: Bool = false) {
        if item.isSnippet {
            let text = SnippetExpander.expand(item.textContent ?? "")
            PasteService.shared.restoreAndPaste(item: ClipboardItem(textContent: text), manager: manager, autoPaste: true)
            return
        }
        PasteService.shared.restoreAndPaste(item: item, manager: manager, autoPaste: true, plainText: plainText)
    }

    private func openSettings() {
        FloatingPanelController.shared.hide()
        SettingsWindowController.shared.show()
    }

    private func selectNext() {
        guard !items.isEmpty else { return }
        guard let currentId = selectedItemId, let currentIndex = items.firstIndex(where: { $0.id == currentId }) else {
            selectedItemId = items.first?.id
            return
        }
        let nextIndex = min(currentIndex + 1, items.count - 1)
        selectedItemId = items[nextIndex].id
    }

    private func selectPrevious() {
        guard !items.isEmpty else { return }
        guard let currentId = selectedItemId, let currentIndex = items.firstIndex(where: { $0.id == currentId }) else {
            selectedItemId = items.first?.id
            return
        }
        let prevIndex = max(currentIndex - 1, 0)
        selectedItemId = items[prevIndex].id
    }

    private func startLocalKeyboardMonitoring() {
        stopLocalKeyboardMonitoring()
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Only handle keys belonging to the HUD, not menus or confirmation dialogs.
            guard let window = event.window,
                  window === NSApp.keyWindow,
                  window is FloatingPanel,
                  !showingClearConfirmation,
                  snippetPendingDeletion == nil else { return event }

            if generator.isPresented { return handleGeneratorKey(event) }

            // While editing, the text editor gets every key except these.
            if editingItemId != nil {
                let command = event.modifierFlags.contains(.command)
                if event.keyCode == 53 {
                    cancelEditing()
                    return nil
                }
                if command && event.keyCode == 36 {
                    pasteEdited()
                    return nil
                }
                if command && event.charactersIgnoringModifiers?.lowercased() == "s" {
                    saveEdit()
                    return nil
                }
                return event
            }

            // Command + E: edit the selected item before pasting.
            if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers?.lowercased() == "e",
               let item = selectedItem, canEdit(item) {
                startEditing(item)
                return nil
            }

            // Command + G: password generator.
            if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers?.lowercased() == "g" {
                generator.present()
                return nil
            }

            // Escape
            if event.keyCode == 53 {
                if isShowingQuickLook {
                    withAnimation(.easeOut(duration: 0.12)) {
                        isShowingQuickLook = false
                    }
                    return nil
                } else if !stackIds.isEmpty {
                    stackIds = []
                    return nil
                } else {
                    FloatingPanelController.shared.hide()
                    return nil
                }
            }

            // Spacebar (keyCode 49): Toggle Quick Look
            if event.keyCode == 49 {
                if isShowingQuickLook || !isSearchFieldFocused || manager.searchText.isEmpty {
                    if selectedItem != nil {
                        withAnimation(.easeOut(duration: 0.12)) {
                            isShowingQuickLook.toggle()
                        }
                        return nil
                    }
                }
            }

            // If Quick Look is open, Enter pastes
            // Shift + Return pastes without formatting.
            let wantsPlainText = event.modifierFlags.contains(.shift)
            if isShowingQuickLook && event.keyCode == 36 {
                if let item = selectedItem {
                    isShowingQuickLook = false
                    pasteItem(item, plainText: wantsPlainText)
                }
                return nil
            }

            // Arrow Down
            if event.keyCode == 125 {
                isSearchFieldFocused = false
                selectNext()
                return nil
            }
            // Arrow Up
            if event.keyCode == 126 {
                isSearchFieldFocused = false
                selectPrevious()
                return nil
            }
            // Enter / Return
            if event.keyCode == 36 {
                if !stackIds.isEmpty {
                    startStack()
                } else if let item = selectedItem {
                    pasteItem(item, plainText: wantsPlainText)
                }
                return nil
            }
            // Command + Number (⌘1 .. ⌘9)
            if event.modifierFlags.contains(.command), let chars = event.charactersIgnoringModifiers, let num = Int(chars), num >= 1, num <= 9 {
                let targetIndex = num - 1
                if targetIndex < items.count {
                    pasteItem(items[targetIndex])
                    return nil
                }
            }
            // Command + F returns to search.
            if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers?.lowercased() == "f" {
                isShowingQuickLook = false
                isSearchFieldFocused = true
                return nil
            }
            // Command + P (Toggle Pin)
            if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers?.lowercased() == "p" {
                if let item = selectedItem {
                    togglePin(item)
                }
                return nil
            }
            // Command + Backspace (Delete)
            if event.modifierFlags.contains(.command), event.keyCode == 51 {
                if let item = selectedItem {
                    deleteItem(item)
                }
                return nil
            }
            // Command + Comma (⌘, Open Settings)
            if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers == "," {
                openSettings()
                return nil
            }

            return event
        }
    }

    private func handleGeneratorKey(_ event: NSEvent) -> NSEvent? {
        switch event.keyCode {
        case 53: // Escape
            generator.dismiss()
            return nil
        case 36: // Return
            generator.paste()
            return nil
        default:
            break
        }
        guard event.modifierFlags.contains(.command) else { return event }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "c": generator.copy()
        case "r": generator.regenerate()
        case "g": generator.dismiss()
        case ",": openSettings()
        default: return event
        }
        return nil
    }

    /// Text shown in Quick Look: masks secrets and caps length so
    /// a multi-megabyte copy can't stall SwiftUI text layout.
    private func previewText(for item: ClipboardItem) -> String {
        if item.isSensitive && PreferencesService.shared.maskPasswordsInList {
            return "••••••••••••  (hidden — paste with ↵)"
        }
        let text = item.textContent ?? ""
        let limit = 20_000
        guard text.count > limit else { return text }
        return String(text.prefix(limit)) + "\n\n… (\(text.count - limit) more characters — paste to see all)"
    }

    private func stopLocalKeyboardMonitoring() {
        if let monitor = localKeyMonitor {
            NSEvent.removeMonitor(monitor)
            localKeyMonitor = nil
        }
    }

}

// MARK: - History Row
struct HUDItemRow: View {
    let item: ClipboardItem
    let storage: StorageService
    let isSelected: Bool
    let isHovered: Bool
    /// 1–9 for the rows ⌘1…⌘9 paste; nil for the rest.
    let shortcutNumber: Int?
    /// Position in the paste stack being built, if this row is in it.
    let stackPosition: Int?
    let onSelect: () -> Void
    let onToggleStack: () -> Void
    let onSaveAsSnippet: (() -> Void)?
    let onEditSnippet: () -> Void
    let onPaste: () -> Void
    let onPastePlainText: () -> Void
    let onQuickLook: () -> Void
    let onTogglePin: () -> Void
    let onDelete: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 12) {
                leadingVisual
                    .frame(width: 36, height: 36)
                    .overlay(alignment: .topLeading) {
                        if let stackPosition {
                            Text("\(stackPosition)")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .frame(minWidth: 16, minHeight: 16)
                                .background(Color.accentColor, in: Circle())
                                .offset(x: -6, y: -6)
                                .accessibilityLabel("Paste stack position \(stackPosition)")
                        }
                    }

                VStack(alignment: .leading, spacing: 4) {
                    Text(rowTitle)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    HStack(spacing: 5) {
                        if let host = linkHostForSubtitle {
                            Text(host + " ·")
                                .lineLimit(1)
                        }
                        if !item.isSnippet && (item.sourceAppBundleID != nil || item.sourceAppName != nil) {
                            AppIconView(bundleID: item.sourceAppBundleID, appName: item.sourceAppName, size: 14)
                                .accessibilityHidden(true)
                        }
                        Text(item.sourceAppName ?? item.contentType.rawValue.capitalized)
                            .lineLimit(1)
                        TimelineView(.everyMinute) { context in
                            Text("· " + RelativeTimeLabel.string(for: item.createdAt, now: context.date))
                                .lineLimit(1)
                                .help(item.createdAt.formatted(date: .abbreviated, time: .shortened))
                        }
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if !item.isSnippet && (item.isPinned || isHovered || isSelected) {
                    Button(action: onTogglePin) {
                        Image(systemName: item.isPinned ? "pin.fill" : "pin")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(item.isPinned ? Color.orange : Color.secondary)
                            .rotationEffect(.degrees(item.isPinned ? 0 : 45))
                            .frame(width: 26, height: 26)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(item.isPinned ? "Unpin (⌘P)" : "Pin to top (⌘P)")
                    .accessibilityLabel(item.isPinned ? "Unpin" : "Pin")
                }

                if let shortcutNumber {
                    KeyHint(key: "⌘\(shortcutNumber)")
                        .opacity(isSelected || isHovered ? 1 : 0.6)
                        .help("Press ⌘\(shortcutNumber) to paste")
                        .accessibilityHidden(true)
                }

            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.12) : (isHovered ? Color.primary.opacity(0.04) : Color.clear))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .simultaneousGesture(TapGesture(count: 2).onEnded { onPaste() })
        .onDrag { ItemDragProvider.provider(for: item, storage: storage) }
        .task(id: item.id) {
            if let link = linkString {
                await LinkMetadataStore.shared.loadIfNeeded(link)
            }
        }
        .contextMenu {
            Button("Paste (↵)", action: onPaste)
            if item.hasRichText {
                Button("Paste as Plain Text (⇧↵)", action: onPastePlainText)
            }
            Button("Preview (Space)", action: onQuickLook)
            if item.isSnippet {
                Button("Edit Snippet…", action: onEditSnippet)
            } else {
                Button(stackPosition == nil ? "Add to Paste Stack (⌘-click)" : "Remove from Paste Stack", action: onToggleStack)
                Button(item.isPinned ? "Unpin (⌘P)" : "Pin (⌘P)", action: onTogglePin)
                if let onSaveAsSnippet {
                    Button("Save as Snippet", action: onSaveAsSnippet)
                }
            }
            if item.contentType == .image, let fileName = item.imageFileName {
                Button("Open in Preview") { NSWorkspace.shared.open(storage.imageURL(for: fileName)) }
            }
            if item.contentType == .file, let files = item.filePaths, !files.isEmpty {
                Button("Reveal in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting(files.map { URL(fileURLWithPath: $0) })
                }
            }
            Divider()
            Button(item.isSnippet ? "Delete Snippet…" : "Delete (⌘⌫)", role: .destructive, action: onDelete)
        }
    }

    /// The trimmed URL of a link item (nil for other items and sensitive ones).
    private var linkString: String? {
        guard item.contentType == .url, !item.isSensitive, let text = item.textContent else { return nil }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var linkTitle: String? {
        guard let linkString, let title = LinkMetadataStore.shared.title(for: linkString), !title.isEmpty else { return nil }
        return title
    }

    private var rowTitle: String {
        linkTitle ?? item.previewTitle
    }

    /// When a link shows its page title, the subtitle keeps the site name.
    private var linkHostForSubtitle: String? {
        guard linkTitle != nil, let linkString, let host = URL(string: linkString)?.host else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    @ViewBuilder
    private var leadingVisual: some View {
        if item.isSnippet {
            Image(systemName: "text.badge.star")
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(Color.accentColor)
        } else if !item.isSensitive, let color = ParsedColor.parse(item.textContent) {
            ColorSwatchView(color: color, size: 28)
                .frame(width: 28, height: 28)
        } else if let linkString, let icon = LinkMetadataStore.shared.icon(for: linkString) {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 22, height: 22)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        } else if item.contentType == .image, let fileName = item.imageFileName, let image = storage.loadThumbnail(for: fileName) {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 36, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5)
                }
        } else if item.contentType == .file, let first = item.filePaths?.first {
            Image(nsImage: NSWorkspace.shared.icon(forFile: first))
                .resizable()
                .frame(width: 28, height: 28)
        } else {
            Image(systemName: item.systemImageName)
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(.secondary)
        }
    }
}
