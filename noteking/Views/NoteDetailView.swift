import SwiftUI
import UIKit

struct NoteDetailView: View {
    @Environment(NoteKingStore.self) private var store
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var loadedDetail: NoteDetail? {
        guard let selectedID = store.selectedNoteID,
              let detail = store.currentDetail,
              detail.id == selectedID else {
            return nil
        }
        return detail
    }

    private var activeSummary: Note? {
        loadedDetail?.asNote ?? store.selectedNoteSummary
    }

    var body: some View {
        let detail = loadedDetail
        let summary = activeSummary

        Group {
            if let summary {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        headerView(for: summary, detail: detail)

                        Divider()

                        if let detail {
                            detailBodyView(for: detail)
                        } else {
                            ProgressView("Loading note…")
                                .frame(maxWidth: .infinity)
                                .padding(.top, 36)
                        }
                    }
                    .padding()
                    .frame(maxWidth: 820, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .center)
                }
                .refreshable {
                    await store.loadDetail(id: summary.id)
                }
            } else if store.isLoadingDetail {
                ProgressView("Loading note…")
            } else {
                ContentUnavailableView(
                    "Select a Note",
                    systemImage: "sidebar.left",
                    description: Text("Choose a note from the list to view, append content, or toggle checklist items.")
                )
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let summary {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        store.toggleViewMode()
                    } label: {
                        Label(
                            store.viewMode == .preview ? "Raw" : "Preview",
                            systemImage: store.viewMode == .preview ? "chevron.left.forwardslash.chevron.right" : "doc.richtext"
                        )
                    }
                    .accessibilityLabel(store.viewMode == .preview ? "Switch to Raw Markdown" : "Switch to Preview")
                    .keyboardShortcut("m", modifiers: [.command, .shift])

                    Button {
                        if let detail {
                            store.presentedSheet = .quickAppend(detail)
                        }
                    } label: {
                        Label("Quick Append", systemImage: "plus.circle")
                    }
                    .disabled(detail == nil)
                    .keyboardShortcut("a", modifiers: [.command, .shift])

                    Button {
                        if let detail {
                            store.editingMarkdownDetail = detail
                        }
                    } label: {
                        Label("Edit Body", systemImage: "square.and.pencil")
                    }
                    .disabled(detail == nil)
                    .keyboardShortcut("e", modifiers: .command)
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        Task { await store.togglePin(noteID: summary.id) }
                    } label: {
                        Label(summary.pinned ? "Unpin" : "Pin", systemImage: summary.pinned ? "star.fill" : "star")
                    }
                    .tint(summary.pinned ? .yellow : nil)
                    .accessibilityLabel(summary.pinned ? "Unpin note" : "Pin note")
                    .keyboardShortcut("p", modifiers: .command)

                    Button {
                        store.presentedSheet = .attachments(noteID: summary.id, title: summary.title)
                    } label: {
                        Label("Attachments", systemImage: "paperclip")
                    }

                    Menu {
                        Picker("View Mode", selection: Binding(
                            get: { store.viewMode },
                            set: { store.viewMode = $0 }
                        )) {
                            ForEach(MarkdownViewMode.allCases) { mode in
                                Label(
                                    mode.rawValue,
                                    systemImage: mode == .preview ? "doc.richtext" : "chevron.left.forwardslash.chevron.right"
                                )
                                .tag(mode)
                            }
                        }

                        Divider()

                        Button {
                            store.presentedSheet = .editNote(summary)
                        } label: {
                            Label("Edit Title & Project", systemImage: "slider.horizontal.3")
                        }

                        Button {
                            Task { await store.reloadAll() }
                        } label: {
                            Label("Refresh", systemImage: "arrow.clockwise")
                        }
                        .keyboardShortcut("r", modifiers: .command)

                        Divider()

                        Button {
                            UIPasteboard.general.string = summary.title
                            store.showToast("Copied title", isError: false)
                        } label: {
                            Label("Copy Title", systemImage: "doc.on.doc")
                        }

                        Button {
                            if let detail {
                                UIPasteboard.general.string = detail.body ?? ""
                                store.showToast("Copied Markdown body", isError: false)
                            }
                        } label: {
                            Label("Copy Markdown", systemImage: "text.alignleft")
                        }
                        .disabled(detail == nil)

                        Divider()

                        Button(role: .destructive) {
                            store.pendingDelete = .note(summary)
                        } label: {
                            Label("Delete Note", systemImage: "trash")
                        }
                    } label: {
                        Label("More", systemImage: "ellipsis.circle")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func detailBodyView(for detail: NoteDetail) -> some View {
        let bodyText = detail.body ?? ""
        if bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            ContentUnavailableView {
                Label("Empty Note", systemImage: "note.text")
            } description: {
                Text("Quick append prose or a checklist item, or open the Markdown editor.")
            } actions: {
                VStack(spacing: 12) {
                    Button {
                        store.presentedSheet = .quickAppend(detail)
                    } label: {
                        Text("Quick Append")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)

                    Button {
                        store.editingMarkdownDetail = detail
                    } label: {
                        Text("Edit Markdown")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                }
                .controlSize(.large)
                .frame(width: 240)
            }
            .padding(.top, 24)
        } else {
            switch store.viewMode {
            case .preview:
                MarkdownContentView(
                    blocks: store.markdownBlocks,
                    onToggleChecklist: { index in
                        Task { await store.toggleChecklistItem(at: index) }
                    },
                    onCopyTask: { text in
                        UIPasteboard.general.string = text
                        store.showToast("Copied task", isError: false)
                    }
                )
            case .raw:
                RawMarkdownView(text: bodyText)
            }
        }
    }

    private func headerView(for summary: Note, detail: NoteDetail?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if horizontalSizeClass == .compact {
                VStack(alignment: .leading, spacing: 10) {
                    noteTitleView(summary)
                    metadataBadgesScrollView(for: summary, detail: detail)
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    noteTitleView(summary)
                        .frame(maxWidth: 360, alignment: .leading)
                    metadataBadgesScrollView(for: summary, detail: detail)
                }
            }
        }
    }

    private func noteTitleView(_ summary: Note) -> some View {
        HStack(spacing: 6) {
            if summary.pinned {
                Image(systemName: "star.fill")
                    .font(.subheadline)
                    .foregroundStyle(.yellow)
            }
            Text(summary.title)
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    private func metadataBadgesScrollView(for summary: Note, detail: NoteDetail?) -> some View {
        let bodyText = detail?.body ?? summary.body ?? ""
        let progress = ChecklistParser.progress(bodyText)
        let counts = Formatting.wordAndLineCount(bodyText)

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Label(summary.projectName ?? "Standalone", systemImage: summary.projectName == nil ? "doc.text" : "folder")
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.purple.opacity(0.14), in: .capsule)
                    .foregroundStyle(.purple)

                Label("\(counts.words)w / \(counts.lines)L", systemImage: "text.word.spacing")
                    .font(.caption.monospacedDigit().weight(.medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.cyan.opacity(0.14), in: .capsule)
                    .foregroundStyle(.cyan)

                if progress.total > 0 {
                    let doneColor: Color = progress.completed == progress.total ? .green : (progress.completed > 0 ? .orange : .secondary)
                    Label("\(progress.completed)/\(progress.total) done", systemImage: progress.completed == progress.total ? "checkmark.circle.fill" : "circle.dashed")
                        .font(.caption.monospacedDigit().weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(doneColor.opacity(0.14), in: .capsule)
                        .foregroundStyle(doneColor)
                }

                Button {
                    store.presentedSheet = .attachments(noteID: summary.id, title: summary.title)
                } label: {
                    Label("\(summary.attachmentsCount) file\(summary.attachmentsCount == 1 ? "" : "s")", systemImage: "paperclip")
                        .font(.caption.monospacedDigit().weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.accentColor.opacity(0.14), in: .capsule)
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)

                Label(store.viewMode.rawValue, systemImage: store.viewMode == .preview ? "doc.richtext" : "chevron.left.forwardslash.chevron.right")
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.secondary.opacity(0.14), in: .capsule)
                    .foregroundStyle(.secondary)

                Label(Formatting.dateTimeCompact(summary.updatedAt), systemImage: "clock")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
        }
    }
}

struct RawMarkdownView: View {
    let text: String

    var body: some View {
        let lines = ChecklistParser.splitLines(text)
        ScrollView(.horizontal, showsIndicators: true) {
            LazyVStack(alignment: .leading, spacing: 2) {
                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text(String(format: "%4d │ ", index + 1))
                            .font(.system(.callout, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Text(line.isEmpty ? " " : line)
                            .font(.system(.callout, design: .monospaced))
                            .foregroundStyle(.primary)
                            .textSelection(.enabled)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 10))
    }
}

struct MarkdownContentView: View {
    let blocks: [MarkdownBlock]
    let onToggleChecklist: ((Int) -> Void)?
    let onCopyTask: ((String) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(blocks) { block in
                switch block {
                case .heading(_, let level, let text):
                    inlineMarkdownText(text)
                        .font(headingFont(for: level))
                        .fontWeight(.bold)
                        .foregroundStyle(headingColor(for: level))
                        .padding(.top, level == 1 ? 10 : 6)

                case .checklist(_, let item):
                    checklistRow(item)

                case .codeBlock(_, let language, let code):
                    VStack(alignment: .leading, spacing: 4) {
                        if let language {
                            Text(language.uppercased())
                                .font(.caption2.monospaced().weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            Text(code)
                                .font(.system(.callout, design: .monospaced))
                                .foregroundStyle(.primary)
                                .textSelection(.enabled)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 10))
                    .padding(.vertical, 4)

                case .blockquote(_, let text):
                    HStack(alignment: .top, spacing: 10) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.purple.opacity(0.6))
                            .frame(width: 3)
                        inlineMarkdownText(text)
                            .font(.body)
                            .italic()
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)

                case .horizontalRule:
                    Divider()
                        .padding(.vertical, 6)

                case .tableRow(_, let cells, let isSeparator, let isHeader):
                    if isSeparator {
                        Divider()
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 16) {
                                ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                                    inlineMarkdownText(cell)
                                        .font(isHeader ? .system(.callout, design: .monospaced).weight(.bold) : .system(.callout, design: .monospaced))
                                        .foregroundStyle(isHeader ? Color.cyan : Color.primary)
                                        .frame(minWidth: 80, alignment: .leading)
                                }
                            }
                            .padding(.vertical, 3)
                            .padding(.horizontal, 8)
                        }
                        .background(isHeader ? Color.cyan.opacity(0.08) : Color.clear, in: .rect(cornerRadius: 6))
                    }

                case .bullet(_, let indent, let text):
                    let indentLevel = min(indent.count / 2, 5)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if indentLevel > 0 {
                            Spacer()
                                .frame(width: CGFloat(indentLevel) * 16)
                        }
                        Text("•")
                            .font(.body.weight(.bold))
                            .foregroundStyle(.orange)
                        inlineMarkdownText(text)
                            .font(.body)
                            .textSelection(.enabled)
                    }

                case .text(_, let text):
                    inlineMarkdownText(text)
                        .font(.body)
                        .textSelection(.enabled)

                case .spacer:
                    Color.clear.frame(height: 6)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func checklistRow(_ item: ChecklistItem) -> some View {
        let indentLevel = min(item.indent.count / 2, 5)

        return HStack(alignment: .top, spacing: 10) {
            if indentLevel > 0 {
                Spacer()
                    .frame(width: CGFloat(indentLevel) * 18)
            }

            Button {
                onToggleChecklist?(item.index)
            } label: {
                Image(systemName: item.completed ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.completed ? Color.green : Color.accentColor)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .disabled(onToggleChecklist == nil)
            .accessibilityLabel(item.completed ? "Mark incomplete: \(item.text)" : "Mark complete: \(item.text)")

            inlineMarkdownText(item.text)
                .font(.body)
                .strikethrough(item.completed)
                .foregroundStyle(item.completed ? .secondary : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 2)
                .contentShape(Rectangle())
                .onTapGesture {
                    onToggleChecklist?(item.index)
                }
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 6)
        .background(Color(.secondarySystemBackground).opacity(0.45), in: .rect(cornerRadius: 8))
        .contextMenu {
            if let onToggleChecklist {
                Button {
                    onToggleChecklist(item.index)
                } label: {
                    Label(item.completed ? "Mark Incomplete" : "Mark Complete", systemImage: item.completed ? "circle" : "checkmark.circle")
                }
            }
            if let onCopyTask {
                Button {
                    onCopyTask(item.text)
                } label: {
                    Label("Copy Task", systemImage: "doc.on.doc")
                }
            }
        }
    }

    private func headingFont(for level: Int) -> Font {
        switch level {
        case 1: return .title2
        case 2: return .title3
        case 3: return .headline
        default: return .subheadline
        }
    }

    private func headingColor(for level: Int) -> Color {
        switch level {
        case 1: return Color.accentColor
        case 2: return Color.purple
        case 3: return Color.cyan
        default: return Color.primary
        }
    }

    private func inlineMarkdownText(_ raw: String) -> Text {
        if let attributed = try? AttributedString(
            markdown: raw,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return Text(attributed)
        }
        return Text(raw)
    }
}
