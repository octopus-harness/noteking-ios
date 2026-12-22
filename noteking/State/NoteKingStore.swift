import Foundation
import Observation
import SwiftUI
import UIKit

enum ConnectionState: Equatable {
    case unknown
    case connecting
    case connected
    case failed(String)

    var isFailed: Bool {
        if case .failed = self { return true }
        return false
    }
}

struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let isError: Bool
}

enum DeleteTarget: Identifiable {
    case project(Project)
    case note(Note)
    case attachment(noteID: Int64, attachment: Attachment)

    var id: String {
        switch self {
        case .project(let project): return "project:\(project.id)"
        case .note(let note): return "note:\(note.id)"
        case .attachment(let noteID, let attachment): return "attachment:\(noteID):\(attachment.id)"
        }
    }

    var title: String {
        switch self {
        case .project(let project): return "Delete Project “\(project.name)”?"
        case .note(let note): return "Delete Note “\(note.title)”?"
        case .attachment(_, let attachment): return "Delete “\(attachment.filename)”?"
        }
    }

    var message: String {
        switch self {
        case .project:
            return "This permanently removes the project. Its notes are preserved as standalone scratchpads."
        case .note:
            return "This permanently deletes the note and all its attachments."
        case .attachment:
            return "This permanently deletes the attached file from the server."
        }
    }
}

enum ActiveSheet: Identifiable {
    case settings
    case newProject
    case editProject(Project)
    case newNote(defaultProjectID: Int64?)
    case editNote(Note)
    case quickAppend(NoteDetail)
    case attachments(noteID: Int64, title: String)

    var id: String {
        switch self {
        case .settings: return "settings"
        case .newProject: return "newProject"
        case .editProject(let p): return "editProject:\(p.id)"
        case .newNote(let pid): return "newNote:\(pid ?? -1)"
        case .editNote(let note): return "editNote:\(note.id)"
        case .quickAppend(let detail): return "quickAppend:\(detail.id)"
        case .attachments(let id, _): return "attachments:\(id)"
        }
    }
}

@MainActor
@Observable
final class NoteKingStore {
    // Endpoint Configuration (unauthenticated only)
    var baseURL: String
    var savedHosts: [String]
    var connectionState: ConnectionState = .unknown

    // Server Data
    var stats = Stats()
    var projects: [Project] = []
    var pinnedNotes: [Note] = []
    var notes: [Note] = []
    var currentDetail: NoteDetail?
    var checklistItems: [ChecklistItem] = []
    var markdownBlocks: [MarkdownBlock] = []

    // Selection, View Mode & Search
    var selectedScope: ScopeItem? = .all
    var selectedNoteID: Int64?
    var searchQuery: String = ""
    var viewMode: MarkdownViewMode = .preview

    // UI State
    var isBootstrapping = true
    var isRefreshing = false
    var isLoadingNotes = false
    var isLoadingDetail = false
    var isMutating = false
    var toast: ToastMessage?
    var presentedSheet: ActiveSheet?
    var editingMarkdownDetail: NoteDetail?
    var pendingDelete: DeleteTarget?

    private let client: NoteKingAPIClient
    private var searchTask: Task<Void, Never>?
    private var detailTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var hasBootstrapped = false

    init() {
        let initialURL = EndpointConfig.loadBaseURL()
        self.baseURL = initialURL
        self.savedHosts = EndpointConfig.loadSavedHosts()
        self.client = NoteKingAPIClient(baseURL: initialURL)
    }

    // MARK: - Derived State

    var currentScopeTitle: String {
        switch selectedScope {
        case .all, .none:
            return "All Notes"
        case .pinned:
            return "Pinned"
        case .standalone:
            return "Standalone"
        case .project(let id):
            return projects.first(where: { $0.id == id })?.name ?? "Project"
        case .pinnedNote(let id):
            return pinnedNotes.first(where: { $0.id == id })?.title ?? "Pinned Note"
        }
    }

    var selectedNoteSummary: Note? {
        guard let selectedNoteID else { return nil }
        return notes.first(where: { $0.id == selectedNoteID })
            ?? pinnedNotes.first(where: { $0.id == selectedNoteID })
    }

    var canReorderCurrentList: Bool {
        selectedScope == .pinned && searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - Lifecycle & Endpoint

    func bootstrapIfNeeded() async {
        guard !hasBootstrapped else { return }
        hasBootstrapped = true
        isBootstrapping = true
        defer { isBootstrapping = false }
        await reloadAll()
    }

    func testConnection(to rawURL: String) async -> Result<Stats, Error> {
        let normalized = EndpointConfig.normalizeURL(rawURL)
        guard EndpointConfig.isValidEndpoint(normalized) else {
            return .failure(NoteKingAPIError.invalidEndpoint(rawURL))
        }
        do {
            let stats = try await client.getStats(against: normalized)
            return .success(stats)
        } catch {
            return .failure(error)
        }
    }

    func applyEndpoint(_ rawURL: String) async {
        let normalized = EndpointConfig.normalizeURL(rawURL)
        guard EndpointConfig.isValidEndpoint(normalized) else {
            showToast("Invalid endpoint URL", isError: true)
            return
        }
        baseURL = normalized
        EndpointConfig.saveBaseURL(normalized)
        savedHosts = EndpointConfig.addSavedHost(normalized)
        await client.setBaseURL(normalized)

        selectedScope = .all
        selectedNoteID = nil
        currentDetail = nil
        checklistItems = []
        markdownBlocks = []
        searchQuery = ""

        showToast("Switched to \(EndpointConfig.displayHost(for: normalized))", isError: false)
        await reloadAll()
    }

    func removeHost(_ rawURL: String) {
        savedHosts = EndpointConfig.removeSavedHost(rawURL)
    }

    // MARK: - Loading

    func reloadAll() async {
        isRefreshing = true
        connectionState = .connecting
        defer { isRefreshing = false }

        do {
            async let statsTask = client.getStats()
            async let projectsTask = client.listProjects()
            async let pinnedTask = client.listNotes(pinned: true)

            let (fetchedStats, fetchedProjects, fetchedPinned) = try await (statsTask, projectsTask, pinnedTask)
            stats = fetchedStats
            projects = fetchedProjects.sorted {
                $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
            pinnedNotes = NoteSorting.sortedPinned(fetchedPinned)
            connectionState = .connected

            if case .project(let projectID) = selectedScope,
               !projects.contains(where: { $0.id == projectID }) {
                selectedScope = .all
            }

            await loadNotes()
        } catch {
            connectionState = .failed(error.localizedDescription)
            showToast("Connection failed: \(error.localizedDescription)", isError: true)
        }
    }

    func selectScope(_ scope: ScopeItem) async {
        selectedScope = scope
        if case .pinnedNote(let noteID) = scope {
            await loadNotes()
            selectNote(id: noteID)
        } else {
            await loadNotes()
        }
    }

    func scheduleSearch(_ query: String) {
        searchQuery = query
        searchTask?.cancel()
        searchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            await self?.loadNotes()
        }
    }

    func loadNotes() async {
        isLoadingNotes = true
        defer { isLoadingNotes = false }

        let trimmedQuery = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let queryParam: String? = trimmedQuery.isEmpty ? nil : trimmedQuery

        do {
            let fetched: [Note]
            switch selectedScope {
            case .all, .none:
                fetched = try await client.listNotes(query: queryParam)
                notes = NoteSorting.sortedStandard(fetched)
            case .pinned:
                fetched = try await client.listNotes(pinned: true, query: queryParam)
                notes = NoteSorting.sortedPinned(fetched)
            case .standalone:
                fetched = try await client.listNotes(scope: "standalone", query: queryParam)
                notes = NoteSorting.sortedStandard(fetched)
            case .project(let projectID):
                fetched = try await client.listNotes(projectID: projectID, query: queryParam)
                notes = NoteSorting.sortedStandard(fetched)
            case .pinnedNote(let noteID):
                let allPinned = try await client.listNotes(pinned: true)
                pinnedNotes = NoteSorting.sortedPinned(allPinned)
                notes = pinnedNotes
                selectedNoteID = noteID
            }

            if let currentID = selectedNoteID, notes.contains(where: { $0.id == currentID }) {
                await loadDetail(id: currentID)
            } else if case .pinnedNote(let pinnedID) = selectedScope {
                selectedNoteID = pinnedID
                await loadDetail(id: pinnedID)
            } else {
                selectedNoteID = nil
                currentDetail = nil
                checklistItems = []
                markdownBlocks = []
            }
        } catch {
            if !(error is CancellationError) {
                showToast("Failed to load notes: \(error.localizedDescription)", isError: true)
            }
        }
    }

    func selectNote(id: Int64?) {
        guard selectedNoteID != id || currentDetail?.id != id else { return }
        selectedNoteID = id
        detailTask?.cancel()

        guard let id else {
            currentDetail = nil
            checklistItems = []
            markdownBlocks = []
            isLoadingDetail = false
            return
        }

        detailTask = Task { [weak self] in
            await self?.loadDetail(id: id)
        }
    }

    func loadDetail(id: Int64) async {
        isLoadingDetail = true
        defer { isLoadingDetail = false }

        do {
            let detail = try await client.getNote(id: id)
            guard !Task.isCancelled, selectedNoteID == id else { return }
            applyDetail(detail)
        } catch {
            if !(error is CancellationError) {
                showToast("Failed to load note: \(error.localizedDescription)", isError: true)
            }
        }
    }

    func toggleViewMode() {
        viewMode = (viewMode == .preview) ? .raw : .preview
    }

    // MARK: - Checklist & Quick Append

    func toggleChecklistItem(at index: Int) async {
        guard let detail = currentDetail else { return }
        let body = detail.body ?? ""
        guard let (updatedBody, toggledItem) = ChecklistParser.toggleItem(in: body, at: index) else {
            return
        }

        // Optimistic UI update
        var optimistic = detail
        optimistic.body = updatedBody
        applyDetail(optimistic)

        do {
            let input = NoteInput(title: detail.title, body: updatedBody)
            let saved = try await client.updateNote(id: detail.id, input: input)
            if selectedNoteID == detail.id {
                applyDetail(saved)
            }
            updateSummary(from: saved)
            showToast(toggledItem.completed ? "Task marked done" : "Task marked pending", isError: false)
        } catch {
            if selectedNoteID == detail.id {
                applyDetail(detail)
            }
            showToast("Failed to update checklist: \(error.localizedDescription)", isError: true)
        }
    }

    func appendToNote(
        content: String,
        sectionHeader: String?,
        asTask: Bool,
        to detail: NoteDetail
    ) async -> Bool {
        let updatedBody = ChecklistParser.appendToNote(
            detail.body ?? "",
            content: content,
            sectionHeader: sectionHeader,
            asTask: asTask
        )
        let saved = await saveNoteBody(updatedBody, for: detail, successMessage: asTask ? "Task appended" : "Content appended")
        return saved
    }

    func updateMarkdownBody(_ newBody: String, for detail: NoteDetail) async -> Bool {
        await saveNoteBody(newBody, for: detail, successMessage: "Saved note")
    }

    private func saveNoteBody(_ newBody: String, for detail: NoteDetail, successMessage: String) async -> Bool {
        isMutating = true
        defer { isMutating = false }

        do {
            let input = NoteInput(title: detail.title, body: newBody)
            let saved = try await client.updateNote(id: detail.id, input: input)
            if selectedNoteID == detail.id {
                applyDetail(saved)
            }
            updateSummary(from: saved)
            showToast(successMessage, isError: false)
            return true
        } catch {
            showToast("Failed to save note: \(error.localizedDescription)", isError: true)
            return false
        }
    }

    // MARK: - Projects CRUD

    func createProject(name: String, description: String) async -> Bool {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return false }
        let trimmedDesc = description.trimmingCharacters(in: .whitespacesAndNewlines)

        isMutating = true
        defer { isMutating = false }

        do {
            let input = ProjectInput(
                name: trimmedName,
                description: trimmedDesc.isEmpty ? nil : trimmedDesc
            )
            let created = try await client.createProject(input)
            showToast("Created project “\(created.name)”", isError: false)
            await reloadAll()
            return true
        } catch {
            showToast("Create project failed: \(error.localizedDescription)", isError: true)
            return false
        }
    }

    func updateProject(id: Int64, name: String, description: String) async -> Bool {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return false }
        let trimmedDesc = description.trimmingCharacters(in: .whitespacesAndNewlines)

        isMutating = true
        defer { isMutating = false }

        do {
            let input = ProjectInput(
                name: trimmedName,
                description: trimmedDesc.isEmpty ? nil : trimmedDesc
            )
            let updated = try await client.updateProject(id: id, input: input)
            showToast("Updated project “\(updated.name)”", isError: false)
            await reloadAll()
            return true
        } catch {
            showToast("Update project failed: \(error.localizedDescription)", isError: true)
            return false
        }
    }

    // MARK: - Notes CRUD, Pin & Reorder

    func createNote(title: String, projectID: Int64?, pinned: Bool) async -> Bool {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return false }

        isMutating = true
        defer { isMutating = false }

        do {
            let input = NoteInput(
                title: trimmedTitle,
                body: "",
                projectID: projectID.map { .value($0) } ?? .null,
                pinned: pinned
            )
            let created = try await client.createNote(input)
            selectedNoteID = created.id
            applyDetail(created)
            showToast("Created “\(created.title)”", isError: false)
            await reloadAll()
            return true
        } catch {
            showToast("Create note failed: \(error.localizedDescription)", isError: true)
            return false
        }
    }

    func updateNoteMetadata(id: Int64, title: String, projectID: Int64?, pinned: Bool) async -> Bool {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return false }

        isMutating = true
        defer { isMutating = false }

        do {
            let input = NoteInput(
                title: trimmedTitle,
                projectID: projectID.map { .value($0) } ?? .null,
                pinned: pinned
            )
            let updated = try await client.updateNote(id: id, input: input)
            if selectedNoteID == id {
                applyDetail(updated)
            }
            showToast("Updated “\(updated.title)”", isError: false)
            await reloadAll()
            return true
        } catch {
            showToast("Update note failed: \(error.localizedDescription)", isError: true)
            return false
        }
    }

    func togglePin(noteID: Int64) async {
        do {
            let response = try await client.togglePin(id: noteID)
            showToast(response.pinned ? "Pinned note" : "Unpinned note", isError: false)
            await reloadAll()
        } catch {
            showToast("Toggle pin failed: \(error.localizedDescription)", isError: true)
        }
    }

    func movePinnedNotes(from source: IndexSet, to destination: Int) async {
        guard canReorderCurrentList else { return }
        let previous = notes
        notes.move(fromOffsets: source, toOffset: destination)
        let ids = notes.map(\.id)

        do {
            try await client.reorderPinned(ids: ids)
            pinnedNotes = notes
            showToast("Reordered pinned notes", isError: false)
        } catch {
            notes = previous
            showToast("Reorder failed: \(error.localizedDescription)", isError: true)
        }
    }

    // MARK: - Deletion

    func confirmDelete(_ target: DeleteTarget) async {
        pendingDelete = nil
        isMutating = true
        defer { isMutating = false }

        do {
            switch target {
            case .project(let project):
                try await client.deleteProject(id: project.id)
                if selectedScope == .project(id: project.id) {
                    selectedScope = .all
                }
                showToast("Deleted project “\(project.name)”", isError: false)
                await reloadAll()
            case .note(let note):
                try await client.deleteNote(id: note.id)
                if selectedNoteID == note.id {
                    selectedNoteID = nil
                    currentDetail = nil
                    checklistItems = []
                    markdownBlocks = []
                }
                showToast("Deleted note “\(note.title)”", isError: false)
                await reloadAll()
            case .attachment(let noteID, let attachment):
                try await client.deleteAttachment(noteID: noteID, attachmentID: attachment.id)
                showToast("Deleted “\(attachment.filename)”", isError: false)
                await refreshStatsAndDetail(noteID: noteID)
            }
        } catch {
            showToast("Delete failed: \(error.localizedDescription)", isError: true)
        }
    }

    // MARK: - Attachments

    func resolvedAttachmentURL(_ rawURL: String) -> URL? {
        EndpointConfig.resolveURL(rawURL, baseURL: baseURL)
    }

    func listAttachments(noteID: Int64) async throws -> [Attachment] {
        try await client.listAttachments(noteID: noteID)
    }

    func uploadAttachments(noteID: Int64, files: [UploadFile]) async throws -> [Attachment] {
        let uploaded = try await client.uploadAttachments(noteID: noteID, files: files)
        await refreshStatsAndDetail(noteID: noteID)
        return uploaded
    }

    func deleteAttachment(noteID: Int64, attachmentID: Int64) async throws {
        try await client.deleteAttachment(noteID: noteID, attachmentID: attachmentID)
        await refreshStatsAndDetail(noteID: noteID)
    }

    func downloadAttachment(_ attachment: Attachment) async throws -> URL {
        try await client.downloadAttachment(urlString: attachment.url, suggestedFilename: attachment.filename)
    }

    private func refreshStatsAndDetail(noteID: Int64) async {
        do {
            stats = try await client.getStats()
            let updatedAttachments = try await client.listAttachments(noteID: noteID)
            if var detail = currentDetail, detail.id == noteID {
                detail.attachments = updatedAttachments
                detail.attachmentsCount = updatedAttachments.count
                applyDetail(detail)
            }
            if let idx = notes.firstIndex(where: { $0.id == noteID }) {
                notes[idx].attachmentsCount = updatedAttachments.count
            }
            if let idx = pinnedNotes.firstIndex(where: { $0.id == noteID }) {
                pinnedNotes[idx].attachmentsCount = updatedAttachments.count
            }
        } catch {
            // Non-fatal background count refresh
        }
    }

    // MARK: - Helpers

    private func applyDetail(_ detail: NoteDetail) {
        let body = detail.body ?? ""
        currentDetail = detail
        checklistItems = ChecklistParser.parseItems(body)
        markdownBlocks = MarkdownBlockParser.parse(body, checklistItems: checklistItems)
    }

    private func updateSummary(from detail: NoteDetail) {
        let summary = detail.asNote
        if let idx = notes.firstIndex(where: { $0.id == detail.id }) {
            notes[idx] = summary
        }
        if let idx = pinnedNotes.firstIndex(where: { $0.id == detail.id }) {
            pinnedNotes[idx] = summary
        }
    }

    func showToast(_ text: String, isError: Bool) {
        toast = ToastMessage(text: text, isError: isError)
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(isError ? 4 : 2.5))
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    func dismissToast() {
        toastTask?.cancel()
        toast = nil
    }
}
