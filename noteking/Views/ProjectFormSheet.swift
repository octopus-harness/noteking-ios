import SwiftUI

struct ProjectFormSheet: View {
    @Environment(NoteKingStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let existingProject: Project?

    @State private var name: String = ""
    @State private var descriptionText: String = ""
    @State private var isSaving = false
    @FocusState private var nameFocused: Bool

    init(project: Project? = nil) {
        self.existingProject = project
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSaving
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Project Details") {
                    TextField("Name", text: $name)
                        .focused($nameFocused)
                    TextField("Description (optional)", text: $descriptionText, axis: .vertical)
                        .lineLimit(3...6)
                }
            }
            .navigationTitle(existingProject == nil ? "New Project" : "Edit Project")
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
                            Text(existingProject == nil ? "Create" : "Save")
                        }
                    }
                    .disabled(!canSave)
                }
            }
            .onAppear {
                if let existingProject {
                    name = existingProject.name
                    descriptionText = existingProject.description ?? ""
                }
                nameFocused = true
            }
        }
        .presentationDetents([.medium])
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }

        let success: Bool
        if let existingProject {
            success = await store.updateProject(
                id: existingProject.id,
                name: name,
                description: descriptionText
            )
        } else {
            success = await store.createProject(
                name: name,
                description: descriptionText
            )
        }
        if success {
            dismiss()
        }
    }
}
