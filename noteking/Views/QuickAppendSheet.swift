import SwiftUI

struct QuickAppendSheet: View {
    @Environment(NoteKingStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let detail: NoteDetail

    @State private var contentText: String = ""
    @State private var sectionHeader: String = ""
    @State private var asTask: Bool = false
    @State private var isSaving = false
    @FocusState private var contentFocused: Bool

    private var existingHeadings: [String] {
        ChecklistParser.extractHeadings(detail.body ?? "")
    }

    private var canSave: Bool {
        !contentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSaving
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(asTask ? "Checklist Item" : "Markdown Content") {
                    TextField(
                        asTask ? "Task description (e.g. Write migration)" : "Paragraph, log entry, or Markdown…",
                        text: $contentText,
                        axis: .vertical
                    )
                    .lineLimit(2...6)
                    .focused($contentFocused)

                    Toggle(isOn: $asTask) {
                        Label("Add as Checklist Item (- [ ])", systemImage: "checklist")
                    }
                }

                Section {
                    TextField("Section heading (optional)", text: $sectionHeader)
                        .textInputAutocapitalization(.sentences)

                    if !existingHeadings.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(existingHeadings, id: \.self) { heading in
                                    Button(heading) {
                                        sectionHeader = heading
                                    }
                                    .font(.caption.weight(.medium))
                                    .buttonStyle(.bordered)
                                    .tint(sectionHeader.caseInsensitiveCompare(heading) == .orderedSame ? .accentColor : .secondary)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                } header: {
                    Text("Section")
                } footer: {
                    Text(
                        asTask
                            ? "Appends `- [ ] <item>` under the matching heading, or creates a new `## <Section>` heading at the bottom."
                            : "Appends your Markdown content under the matching heading, or creates a new `## <Section>` heading at the bottom."
                    )
                }
            }
            .navigationTitle("Quick Append")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await appendContent() }
                    } label: {
                        if isSaving {
                            ProgressView()
                        } else {
                            Text("Append")
                        }
                    }
                    .disabled(!canSave)
                }
            }
            .onAppear {
                contentFocused = true
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func appendContent() async {
        isSaving = true
        defer { isSaving = false }
        let section = sectionHeader.trimmingCharacters(in: .whitespacesAndNewlines)
        let success = await store.appendToNote(
            content: contentText,
            sectionHeader: section.isEmpty ? nil : section,
            asTask: asTask,
            to: detail
        )
        if success {
            dismiss()
        }
    }
}
