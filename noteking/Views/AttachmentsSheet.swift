import PhotosUI
import QuickLook
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct AttachmentsSheet: View {
    @Environment(NoteKingStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let noteID: Int64
    let noteTitle: String

    @State private var attachments: [Attachment] = []
    @State private var isLoading = false
    @State private var isUploading = false
    @State private var showFileImporter = false
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var previewURL: URL?
    @State private var shareURL: URL?
    @State private var downloadingID: Int64?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                            .font(.subheadline)
                    }
                }

                Section {
                    if isLoading && attachments.isEmpty {
                        HStack {
                            Spacer()
                            ProgressView("Loading attachments…")
                            Spacer()
                        }
                        .padding(.vertical, 20)
                    } else if attachments.isEmpty {
                        ContentUnavailableView(
                            "No Attachments",
                            systemImage: "paperclip",
                            description: Text("Upload files or photos to attach them to this note.")
                        )
                        .listRowBackground(Color.clear)
                    } else {
                        ForEach(attachments) { attachment in
                            attachmentRow(attachment)
                        }
                    }
                } header: {
                    Text("\(attachments.count) file\(attachments.count == 1 ? "" : "s")")
                }

                Section {
                    Button {
                        showFileImporter = true
                    } label: {
                        Label("Upload Files", systemImage: "doc.badge.plus")
                    }
                    .disabled(isUploading)

                    PhotosPicker(
                        selection: $selectedPhotos,
                        maxSelectionCount: 10,
                        matching: .any(of: [.images, .videos])
                    ) {
                        Label("Upload Photos or Videos", systemImage: "photo.on.rectangle.angled")
                    }
                    .disabled(isUploading)
                } header: {
                    Text("Add Attachments")
                } footer: {
                    if isUploading {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Uploading…")
                        }
                    }
                }
            }
            .navigationTitle("Attachments")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await load() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(isLoading)
                }
            }
            .task {
                await load()
            }
            .refreshable {
                await load()
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.item],
                allowsMultipleSelection: true
            ) { result in
                Task { await handleImportedFiles(result) }
            }
            .onChange(of: selectedPhotos) { _, items in
                guard !items.isEmpty else { return }
                Task { await handleSelectedPhotos(items) }
            }
            .quickLookPreview($previewURL)
            .sheet(item: Binding(
                get: { shareURL.map { ShareItem(url: $0) } },
                set: { shareURL = $0?.url }
            )) { item in
                ActivityView(items: [item.url])
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func attachmentRow(_ attachment: Attachment) -> some View {
        Button {
            Task { await preview(attachment) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbolName(for: attachment.contentType))
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 3) {
                    Text(attachment.filename)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Text(Formatting.byteSize(attachment.byteSize))
                        if let date = attachment.createdAt {
                            Text("·")
                            Text(Formatting.dateShort(date))
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                Spacer()

                if downloadingID == attachment.id {
                    ProgressView()
                }
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                Task { await delete(attachment) }
            } label: {
                Label("Delete", systemImage: "trash")
            }
            .tint(.red)

            if let url = store.resolvedAttachmentURL(attachment.url) {
                Button {
                    UIPasteboard.general.string = url.absoluteString
                    store.showToast("Copied attachment URL", isError: false)
                } label: {
                    Label("Copy URL", systemImage: "doc.on.doc")
                }
                .tint(.blue)
            }
        }
        .contextMenu {
            Button {
                Task { await preview(attachment) }
            } label: {
                Label("Preview", systemImage: "eye")
            }

            Button {
                Task { await downloadAndShare(attachment) }
            } label: {
                Label("Download & Share", systemImage: "square.and.arrow.up")
            }

            if let url = store.resolvedAttachmentURL(attachment.url) {
                Button {
                    UIPasteboard.general.string = url.absoluteString
                    store.showToast("Copied attachment URL", isError: false)
                } label: {
                    Label("Copy URL", systemImage: "link")
                }
            }

            Divider()

            Button(role: .destructive) {
                Task { await delete(attachment) }
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    private func symbolName(for contentType: String?) -> String {
        guard let contentType = contentType?.lowercased() else { return "doc" }
        if contentType.hasPrefix("image/") { return "photo" }
        if contentType.hasPrefix("video/") { return "film" }
        if contentType.hasPrefix("audio/") { return "waveform" }
        if contentType.contains("pdf") { return "doc.richtext" }
        if contentType.contains("zip") || contentType.contains("tar") || contentType.contains("gzip") {
            return "doc.zipper"
        }
        if contentType.hasPrefix("text/") || contentType.contains("json") { return "doc.text" }
        return "doc"
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            attachments = try await store.listAttachments(noteID: noteID)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func preview(_ attachment: Attachment) async {
        downloadingID = attachment.id
        defer { downloadingID = nil }
        do {
            previewURL = try await store.downloadAttachment(attachment)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func downloadAndShare(_ attachment: Attachment) async {
        downloadingID = attachment.id
        defer { downloadingID = nil }
        do {
            shareURL = try await store.downloadAttachment(attachment)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete(_ attachment: Attachment) async {
        do {
            try await store.deleteAttachment(noteID: noteID, attachmentID: attachment.id)
            attachments.removeAll { $0.id == attachment.id }
            store.showToast("Deleted “\(attachment.filename)”", isError: false)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func handleImportedFiles(_ result: Result<[URL], Error>) async {
        switch result {
        case .failure(let error):
            errorMessage = error.localizedDescription
        case .success(let urls):
            guard !urls.isEmpty else { return }
            isUploading = true
            errorMessage = nil
            defer { isUploading = false }

            var uploads: [UploadFile] = []
            for url in urls {
                let accessed = url.startAccessingSecurityScopedResource()
                defer {
                    if accessed { url.stopAccessingSecurityScopedResource() }
                }
                do {
                    let data = try Data(contentsOf: url)
                    let contentType = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
                    uploads.append(UploadFile(filename: url.lastPathComponent, contentType: contentType, data: data))
                } catch {
                    errorMessage = "Could not read \(url.lastPathComponent): \(error.localizedDescription)"
                    return
                }
            }

            await upload(uploads)
        }
    }

    private func handleSelectedPhotos(_ items: [PhotosPickerItem]) async {
        isUploading = true
        errorMessage = nil
        defer {
            isUploading = false
            selectedPhotos = []
        }

        var uploads: [UploadFile] = []
        for (index, item) in items.enumerated() {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else { continue }
                let type = item.supportedContentTypes.first
                let ext = type?.preferredFilenameExtension ?? "bin"
                let mime = type?.preferredMIMEType ?? "application/octet-stream"
                let filename = "attachment-\(index + 1).\(ext)"
                uploads.append(UploadFile(filename: filename, contentType: mime, data: data))
            } catch {
                errorMessage = "Failed to load selected media: \(error.localizedDescription)"
                return
            }
        }

        if !uploads.isEmpty {
            await upload(uploads)
        }
    }

    private func upload(_ files: [UploadFile]) async {
        do {
            let created = try await store.uploadAttachments(noteID: noteID, files: files)
            if created.isEmpty {
                attachments = try await store.listAttachments(noteID: noteID)
            } else {
                attachments.append(contentsOf: created)
            }
            store.showToast("Uploaded \(files.count) file\(files.count == 1 ? "" : "s")", isError: false)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

private struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
