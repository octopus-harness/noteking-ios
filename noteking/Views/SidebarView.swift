import SwiftUI

struct SidebarView: View {
    @Environment(NoteKingStore.self) private var store
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Binding var preferredCompactColumn: NavigationSplitViewColumn

    var body: some View {
        List(selection: selectionBinding) {
            Section {
                scopeRow(title: "All Notes", systemImage: "tray.full", count: store.stats.totalNotes)
                    .tag(ScopeItem.all)
                scopeRow(title: "Pinned", systemImage: "star.fill", count: store.stats.pinnedNotes, iconColor: .yellow)
                    .tag(ScopeItem.pinned)
                scopeRow(title: "Standalone", systemImage: "doc.text", count: store.stats.standaloneNotes)
                    .tag(ScopeItem.standalone)
            }

            Section("Projects") {
                if store.projects.isEmpty {
                    Text("No projects")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.projects) { project in
                        scopeRow(
                            title: project.name,
                            systemImage: "folder",
                            count: project.notesCount
                        )
                        .tag(ScopeItem.project(id: project.id))
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button {
                                store.pendingDelete = .project(project)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            .tint(.red)
                            Button {
                                store.presentedSheet = .editProject(project)
                            } label: {
                                Label("Edit", systemImage: "pencil")
                            }
                            .tint(.blue)
                        }
                        .contextMenu {
                            Button {
                                store.presentedSheet = .newNote(defaultProjectID: project.id)
                            } label: {
                                Label("New Note in Project", systemImage: "plus")
                            }
                            Button {
                                store.presentedSheet = .editProject(project)
                            } label: {
                                Label("Edit Project", systemImage: "pencil")
                            }
                            Divider()
                            Button(role: .destructive) {
                                store.pendingDelete = .project(project)
                            } label: {
                                Label("Delete Project", systemImage: "trash")
                            }
                        }
                    }
                }
            }

            Section("Pinned") {
                if store.pinnedNotes.isEmpty {
                    Text("No pinned notes")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.pinnedNotes) { note in
                        Label {
                            Text(note.title)
                                .lineLimit(1)
                        } icon: {
                            Image(systemName: "star.fill")
                                .foregroundStyle(.yellow)
                        }
                        .tag(ScopeItem.pinnedNote(id: note.id))
                        .contextMenu {
                            Button {
                                Task { await store.togglePin(noteID: note.id) }
                            } label: {
                                Label("Unpin", systemImage: "star.slash")
                            }
                            Button {
                                store.presentedSheet = .editNote(note)
                            } label: {
                                Label("Edit Note", systemImage: "pencil")
                            }
                        }
                    }
                }
            }

            Section("Server") {
                Button {
                    store.presentedSheet = .settings
                } label: {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(statusColor)
                            .frame(width: 8, height: 8)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(EndpointConfig.displayHost(for: store.baseURL))
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(statusCaption)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
                .accessibilityLabel("Server endpoint settings")
            }
        }
        .listStyle(.sidebar)
        .contentMargins(.top, 12, for: .scrollContent)
        .refreshable {
            await store.reloadAll()
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    store.presentedSheet = .settings
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
                .keyboardShortcut(",", modifiers: .command)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    store.presentedSheet = .newProject
                } label: {
                    Label("New Project", systemImage: "folder.badge.plus")
                }
            }
        }
    }

    private var selectionBinding: Binding<ScopeItem?> {
        Binding(
            get: {
                // On compact width, clear visual selection when returning to the sidebar
                // so tapping the already-selected scope still triggers navigation to content.
                if horizontalSizeClass == .compact && preferredCompactColumn == .sidebar {
                    return nil
                }
                return store.selectedScope
            },
            set: { newScope in
                guard let newScope else { return }
                let isSameScope = newScope == store.selectedScope
                if !isSameScope {
                    store.selectedScope = newScope
                }
                if horizontalSizeClass == .compact {
                    preferredCompactColumn = .content
                }
                if !isSameScope {
                    Task { await store.selectScope(newScope) }
                }
            }
        )
    }

    private func scopeRow(title: String, systemImage: String, count: Int, iconColor: Color? = nil) -> some View {
        HStack {
            Label {
                Text(title)
                    .lineLimit(1)
            } icon: {
                if let iconColor {
                    Image(systemName: systemImage)
                        .foregroundStyle(iconColor)
                } else {
                    Image(systemName: systemImage)
                }
            }
            Spacer()
            Text("\(count)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    private var statusColor: Color {
        switch store.connectionState {
        case .connected: return .green
        case .connecting: return .orange
        case .failed: return .red
        case .unknown: return .gray
        }
    }

    private var statusCaption: String {
        switch store.connectionState {
        case .connected:
            return "\(store.stats.totalNotes) notes · \(store.stats.totalProjects) projects · \(store.stats.totalAttachments) files"
        case .connecting:
            return "Connecting…"
        case .failed:
            return "Unreachable — tap to configure"
        case .unknown:
            return "Tap to configure endpoint"
        }
    }
}
