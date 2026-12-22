import SwiftUI

struct SettingsSheet: View {
    @Environment(NoteKingStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var endpointText: String = ""
    @State private var testStatus: TestStatus = .idle
    @State private var isSaving = false

    enum TestStatus: Equatable {
        case idle
        case testing
        case success(Stats)
        case failure(String)
    }

    private var normalizedPreview: String {
        EndpointConfig.normalizeURL(endpointText)
    }

    private var isValidInput: Bool {
        EndpointConfig.isValidEndpoint(endpointText)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("http://localhost:3000", text: $endpointText)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onChange(of: endpointText) { _, _ in
                            if testStatus != .idle {
                                testStatus = .idle
                            }
                        }

                    if !endpointText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        HStack(spacing: 6) {
                            Image(systemName: isValidInput ? "link" : "exclamationmark.circle")
                                .foregroundStyle(isValidInput ? Color.secondary : Color.red)
                            Text(isValidInput ? normalizedPreview : "Enter a valid host (e.g. http://192.168.1.10:3009)")
                                .font(.caption)
                                .foregroundStyle(isValidInput ? Color.secondary : Color.red)
                                .textSelection(.enabled)
                        }
                    }

                    Button {
                        Task { await runConnectionTest() }
                    } label: {
                        HStack {
                            Label("Test Connection", systemImage: "antenna.radiowaves.left.and.right")
                            Spacer()
                            if testStatus == .testing {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(!isValidInput || testStatus == .testing)

                    testStatusRow
                } header: {
                    Text("NoteKing Server Endpoint")
                } footer: {
                    Text("Connects directly to an unauthenticated NoteKing API (`/api/v1`). Both HTTP and HTTPS hosts are supported, including local network addresses.")
                }

                Section {
                    ForEach(store.savedHosts, id: \.self) { host in
                        Button {
                            endpointText = host
                            testStatus = .idle
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(EndpointConfig.displayHost(for: host))
                                        .font(.body)
                                        .foregroundStyle(.primary)
                                    Text(host)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if EndpointConfig.normalizeURL(store.baseURL) == host {
                                    Text("Active")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.green)
                                }
                                if EndpointConfig.normalizeURL(endpointText) == host {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                        }
                        .swipeActions(edge: .trailing) {
                            if !EndpointConfig.defaultPresetHosts.contains(host) {
                                Button {
                                    store.removeHost(host)
                                } label: {
                                    Label("Remove", systemImage: "trash")
                                }
                                .tint(.red)
                            }
                        }
                    }
                } header: {
                    Text("Saved Endpoints")
                }

                Section {
                    Button("Reset to Default (localhost:3000)") {
                        endpointText = EndpointConfig.defaultHost
                        testStatus = .idle
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await saveAndReconnect() }
                    } label: {
                        if isSaving {
                            ProgressView()
                        } else {
                            Text("Save")
                        }
                    }
                    .disabled(!isValidInput || isSaving)
                }
            }
            .onAppear {
                endpointText = store.baseURL
            }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private var testStatusRow: some View {
        switch testStatus {
        case .idle, .testing:
            EmptyView()
        case .success(let stats):
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connected")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.green)
                    Text("\(stats.totalNotes) notes · \(stats.totalProjects) projects · \(stats.pinnedNotes) pinned")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        case .failure(let message):
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "xmark.octagon.fill")
                    .foregroundStyle(.red)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    private func runConnectionTest() async {
        testStatus = .testing
        let result = await store.testConnection(to: endpointText)
        switch result {
        case .success(let stats):
            testStatus = .success(stats)
        case .failure(let error):
            testStatus = .failure(error.localizedDescription)
        }
    }

    private func saveAndReconnect() async {
        isSaving = true
        defer { isSaving = false }
        await store.applyEndpoint(endpointText)
        dismiss()
    }
}
