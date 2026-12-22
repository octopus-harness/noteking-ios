import SwiftUI

struct RootSplitView: View {
    @Environment(NoteKingStore.self) private var store

    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var preferredCompactColumn: NavigationSplitViewColumn = .content

    var body: some View {
        @Bindable var bindableStore = store

        ZStack {
            NavigationSplitView(
                columnVisibility: $columnVisibility,
                preferredCompactColumn: $preferredCompactColumn
            ) {
                SidebarView(preferredCompactColumn: $preferredCompactColumn)
                    .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 320)
            } content: {
                NotesListView()
                    .navigationSplitViewColumnWidth(min: 260, ideal: 320, max: 420)
            } detail: {
                NoteDetailView()
            }
            .navigationSplitViewStyle(.balanced)
            .allowsHitTesting(store.editingMarkdownDetail == nil)
            .accessibilityHidden(store.editingMarkdownDetail != nil)

            if let detail = store.editingMarkdownDetail {
                MarkdownEditorSheet(detail: detail) {
                    store.editingMarkdownDetail = nil
                }
                .id(detail.id)
                .background(Color(.systemBackground).ignoresSafeArea())
                .transition(.move(edge: .trailing))
                .zIndex(1)
            }
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.88), value: store.editingMarkdownDetail?.id)
        .sheet(item: $bindableStore.presentedSheet) { sheet in
            switch sheet {
            case .settings:
                SettingsSheet()
            case .newProject:
                ProjectFormSheet()
            case .editProject(let project):
                ProjectFormSheet(project: project)
            case .newNote(let defaultProjectID):
                NoteFormSheet(defaultProjectID: defaultProjectID)
            case .editNote(let note):
                NoteFormSheet(note: note)
            case .quickAppend(let detail):
                QuickAppendSheet(detail: detail)
            case .attachments(let noteID, let title):
                AttachmentsSheet(noteID: noteID, noteTitle: title)
            }
        }
        .alert(
            store.pendingDelete?.title ?? "Confirm Delete",
            isPresented: Binding(
                get: { store.pendingDelete != nil },
                set: { isPresented in
                    if !isPresented { store.pendingDelete = nil }
                }
            ),
            presenting: store.pendingDelete
        ) { target in
            Button("Delete", role: .destructive) {
                Task { await store.confirmDelete(target) }
            }
            Button("Cancel", role: .cancel) {
                store.pendingDelete = nil
            }
        } message: { target in
            Text(target.message)
        }
        .overlay(alignment: .bottom) {
            if let toast = store.toast {
                ToastBanner(message: toast) {
                    store.dismissToast()
                }
                .padding(.bottom, 16)
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.85), value: store.toast)
    }
}
