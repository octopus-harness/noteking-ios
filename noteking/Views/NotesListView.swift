import SwiftUI

struct NotesListView: View {
    @Environment(NoteKingStore.self) private var store

    var body: some View {
        let searchBinding = Binding(
            get: { store.searchQuery },
            set: { store.scheduleSearch($0) }
        )

        Group {
            if case .failed(let message) = store.connectionState, store.notes.isEmpty {
                ContentUnavailableView {
                    Label("Cannot Connect", systemImage: "wifi.exclamationmark")
                } description: {
                    Text("\(message)\n\nEndpoint: \(store.baseURL)")
                } actions: {
                    Button("Open Settings") {
                        store.presentedSheet = .settings
                    }
                    .buttonStyle(.glassProminent)

                    Button("Retry") {
                        Task { await store.reloadAll() }
                    }
                    .buttonStyle(.glass)
                }
            } else if store.isLoadingNotes && store.notes.isEmpty {
                ProgressView("Loading notes…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.notes.isEmpty {
                ContentUnavailableView {
                    Label("No Notes", systemImage: "note.text")
                } description: {
                    if !store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text("No notes match “\(store.searchQuery)”.")
                    } else {
                        Text("Create a new note to get started.")
                    }
                } actions: {
                    if !store.searchQuery.isEmpty {
                        Button("Clear Search") {
                            store.scheduleSearch("")
                        }
                        .buttonStyle(.glass)
                    } else {
                        Button {
                            store.presentedSheet = .newNote(defaultProjectID: store.selectedScope?.projectID)
                        } label: {
                            Text("New Note")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        .controlSize(.large)
                        .frame(width: 240)
                    }
                }
            } else {
                List(selection: Binding(
                    get: { store.selectedNoteID },
                    set: { store.selectNote(id: $0) }
                )) {
                    ForEach(store.notes) { note in
                        NoteRow(note: note)
                            .tag(note.id)
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    Task { await store.togglePin(noteID: note.id) }
                                } label: {
                                    Label(note.pinned ? "Unpin" : "Pin", systemImage: note.pinned ? "star.slash" : "star.fill")
                                }
                                .tint(.yellow)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button {
                                    store.pendingDelete = .note(note)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                .tint(.red)

                                Button {
                                    store.presentedSheet = .editNote(note)
                                } label: {
                                    Label("Edit", systemImage: "pencil")
                                }
                                .tint(.blue)
                            }
                            .contextMenu {
                                Button {
                                    Task { await store.togglePin(noteID: note.id) }
                                } label: {
                                    Label(note.pinned ? "Unpin" : "Pin", systemImage: note.pinned ? "star.slash" : "star")
                                }

                                Button {
                                    store.presentedSheet = .editNote(note)
                                } label: {
                                    Label("Edit Note", systemImage: "pencil")
                                }

                                Button {
                                    UIPasteboard.general.string = note.body ?? ""
                                    store.showToast("Copied Markdown body", isError: false)
                                } label: {
                                    Label("Copy Markdown", systemImage: "doc.on.doc")
                                }

                                Button {
                                    store.presentedSheet = .attachments(noteID: note.id, title: note.title)
                                } label: {
                                    Label("Attachments (\(note.attachmentsCount))", systemImage: "paperclip")
                                }

                                Divider()

                                Button(role: .destructive) {
                                    store.pendingDelete = .note(note)
                                } label: {
                                    Label("Delete Note", systemImage: "trash")
                                }
                            }
                    }
                    .onMove(perform: store.canReorderCurrentList ? { source, destination in
                        Task { await store.movePinnedNotes(from: source, to: destination) }
                    } : nil)
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle(store.currentScopeTitle)
        .searchable(
            text: searchBinding,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Search notes"
        )
        .refreshable {
            await store.reloadAll()
        }
        .toolbar {
            if store.canReorderCurrentList && store.notes.count > 1 {
                ToolbarItem(placement: .topBarTrailing) {
                    EditButton()
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    store.presentedSheet = .newNote(defaultProjectID: store.selectedScope?.projectID)
                } label: {
                    Label("New Note", systemImage: "plus")
                }
                .keyboardShortcut("n", modifiers: .command)
            }
        }
    }
}

private struct NoteRow: View {
    let note: Note

    var body: some View {
        let progress = ChecklistParser.progress(note.body ?? "")

        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if note.pinned {
                    Image(systemName: "star.fill")
                        .font(.caption)
                        .foregroundStyle(.yellow)
                }
                Text(note.title)
                    .font(.headline)
                    .lineLimit(2)
            }

            HStack(spacing: 8) {
                if progress.total > 0 {
                    Text("\(progress.completed)/\(progress.total)")
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(progressTint(done: progress.completed, total: progress.total).opacity(0.16), in: .capsule)
                        .foregroundStyle(progressTint(done: progress.completed, total: progress.total))
                }

                if note.attachmentsCount > 0 {
                    Label("\(note.attachmentsCount)", systemImage: "paperclip")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(Color.accentColor)
                }

                if let projectName = note.projectName {
                    Text(projectName)
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.purple.opacity(0.14), in: .capsule)
                        .foregroundStyle(.purple)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                let updated = Formatting.dateShort(note.updatedAt)
                if !updated.isEmpty {
                    Text(updated)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 3)
    }

    private func progressTint(done: Int, total: Int) -> Color {
        if done == total { return .green }
        if done > 0 { return .orange }
        return .secondary
    }
}
