import SwiftUI

struct MarkdownEditorSheet: View {
    @Environment(NoteKingStore.self) private var store

    let detail: NoteDetail
    let onDismiss: () -> Void

    @State private var draftBody: String = ""
    @State private var mode: EditorMode = .edit
    @State private var isSaving = false
    @State private var showDiscardConfirmation = false

    enum EditorMode: String, CaseIterable, Identifiable {
        case edit = "Edit"
        case preview = "Preview"
        var id: String { rawValue }
    }

    private var hasUnsavedChanges: Bool {
        draftBody != (detail.body ?? "")
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Editor Mode", selection: $mode) {
                    ForEach(EditorMode.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 8)

                Divider()

                switch mode {
                case .edit:
                    TextEditor(text: $draftBody)
                        .font(.system(.body, design: .monospaced))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .scrollContentBackground(.hidden)
                        .background(Color(.systemBackground))

                case .preview:
                    let items = ChecklistParser.parseItems(draftBody)
                    let blocks = MarkdownBlockParser.parse(draftBody, checklistItems: items)
                    ScrollView {
                        MarkdownContentView(
                            blocks: blocks,
                            onToggleChecklist: nil,
                            onCopyTask: nil
                        )
                        .padding()
                    }
                }
            }
            .background(Color(.systemBackground))
            .navigationTitle(detail.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if hasUnsavedChanges {
                            showDiscardConfirmation = true
                        } else {
                            closeEditor()
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await save() }
                    } label: {
                        if isSaving {
                            ProgressView()
                        } else {
                            Text("Save")
                        }
                    }
                    .disabled(isSaving || !hasUnsavedChanges)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Button("- [ ]") { insertSnippet("- [ ] ") }
                    Button("##") { insertSnippet("## ") }
                    Button("```") { insertSnippet("```\n\n```") }
                    Button(">") { insertSnippet("> ") }
                    Spacer()
                    Button("Done") {
                        resignKeyboard()
                    }
                }
            }
            .confirmationDialog(
                "Discard unsaved changes?",
                isPresented: $showDiscardConfirmation,
                titleVisibility: .visible
            ) {
                Button("Discard Changes", role: .destructive) {
                    closeEditor()
                }
                Button("Keep Editing", role: .cancel) {}
            }
            .onAppear {
                draftBody = detail.body ?? ""
            }
        }
    }

    private func insertSnippet(_ snippet: String) {
        if !draftBody.isEmpty && !draftBody.hasSuffix("\n") {
            draftBody.append("\n")
        }
        draftBody.append(snippet)
    }

    private func resignKeyboard() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
    }

    private func closeEditor() {
        resignKeyboard()
        onDismiss()
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        let success = await store.updateMarkdownBody(draftBody, for: detail)
        if success {
            closeEditor()
        }
    }
}
