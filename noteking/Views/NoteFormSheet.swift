import SwiftUI

struct NoteFormSheet: View {
    @Environment(NoteKingStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let existingNote: Note?
    let defaultProjectID: Int64?

    @State private var title: String = ""
    @State private var selectedProjectID: Int64?
    @State private var isPinned: Bool = false
    @State private var isSaving = false
    @FocusState private var titleFocused: Bool

    init(note: Note? = nil, defaultProjectID: Int64? = nil) {
        self.existingNote = note
        self.defaultProjectID = defaultProjectID
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSaving
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Note") {
                    TextField("Title", text: $title)
                        .focused($titleFocused)

                    Picker("Project", selection: $selectedProjectID) {
                        Text("Standalone (Scratchpad)").tag(Int64?.none)
                        ForEach(store.projects) { project in
                            Text(project.name).tag(Int64?.some(project.id))
                        }
                    }

                    Toggle(isOn: $isPinned) {
                        Label("Pinned", systemImage: "star")
                    }
                }
            }
            .navigationTitle(existingNote == nil ? "New Note" : "Edit Note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await save() }
                    } label: {
                        if isSaving {
                            ProgressView()
                        } else {
                            Text(existingNote == nil ? "Create" : "Save")
                        }
                    }
                    .disabled(!canSave)
                }
            }
            .onAppear {
                if let existingNote {
                    title = existingNote.title
                    selectedProjectID = existingNote.projectID
                    isPinned = existingNote.pinned
                } else {
                    selectedProjectID = defaultProjectID
                }
                titleFocused = true
            }
        }
        .presentationDetents([.medium])
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }

        let success: Bool
        if let existingNote {
            success = await store.updateNoteMetadata(
                id: existingNote.id,
                title: title,
                projectID: selectedProjectID,
                pinned: isPinned
            )
        } else {
            success = await store.createNote(
                title: title,
                projectID: selectedProjectID,
                pinned: isPinned
            )
        }
        if success {
            dismiss()
        }
    }
}
