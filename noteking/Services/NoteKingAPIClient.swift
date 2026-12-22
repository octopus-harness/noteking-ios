import Foundation

nonisolated struct UploadFile: Sendable {
    let filename: String
    let contentType: String
    let data: Data
}

nonisolated enum NoteKingAPIError: LocalizedError, Sendable {
    case invalidEndpoint(String)
    case http(statusCode: Int, message: String)
    case network(String)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .invalidEndpoint(let raw):
            return "Invalid endpoint URL: \(raw)"
        case .http(let statusCode, let message):
            return "HTTP \(statusCode): \(message)"
        case .network(let message):
            return message
        case .decoding(let message):
            return "Failed to decode server response: \(message)"
        }
    }
}

actor NoteKingAPIClient {
    private(set) var baseURL: String
    private let session: URLSession
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    init(baseURL: String, session: URLSession? = nil) {
        self.baseURL = EndpointConfig.normalizeURL(baseURL)
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.default
            configuration.timeoutIntervalForRequest = 10
            configuration.timeoutIntervalForResource = 30
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            self.session = URLSession(configuration: configuration)
        }
    }

    func setBaseURL(_ newURL: String) {
        baseURL = EndpointConfig.normalizeURL(newURL)
    }

    func currentBaseURL() -> String {
        baseURL
    }

    // MARK: - Stats

    func getStats(against overrideBaseURL: String? = nil) async throws -> Stats {
        let targetBase = overrideBaseURL.map(EndpointConfig.normalizeURL) ?? baseURL
        let url = try makeURL(path: "/api/v1/stats", baseURL: targetBase)
        let data = try await send(makeJSONRequest(url: url, method: "GET"))
        return try decode(Stats.self, from: data)
    }

    // MARK: - Projects

    func listProjects(query: String? = nil) async throws -> [Project] {
        var collected: [Project] = []
        var offset = 0
        let pageLimit = 100

        while true {
            var items = [
                URLQueryItem(name: "limit", value: String(pageLimit)),
                URLQueryItem(name: "offset", value: String(offset))
            ]
            if let query = query?.trimmingCharacters(in: .whitespacesAndNewlines), !query.isEmpty {
                items.append(URLQueryItem(name: "q", value: query))
            }

            let url = try makeURL(path: "/api/v1/projects", queryItems: items)
            let data = try await send(makeJSONRequest(url: url, method: "GET"))
            let page = try decode(PaginatedProjects.self, from: data)
            collected.append(contentsOf: page.projects)

            if page.projects.isEmpty || collected.count >= page.meta.totalCount {
                break
            }
            offset += page.projects.count
        }

        return collected
    }

    func createProject(_ input: ProjectInput) async throws -> Project {
        let url = try makeURL(path: "/api/v1/projects")
        let body = try encode(ProjectEnvelope(project: input))
        let data = try await send(makeJSONRequest(url: url, method: "POST", body: body))
        return try decode(Project.self, from: data)
    }

    func updateProject(id: Int64, input: ProjectInput) async throws -> Project {
        let url = try makeURL(path: "/api/v1/projects/\(id)")
        let body = try encode(ProjectEnvelope(project: input))
        let data = try await send(makeJSONRequest(url: url, method: "PATCH", body: body))
        return try decode(Project.self, from: data)
    }

    func deleteProject(id: Int64) async throws {
        let url = try makeURL(path: "/api/v1/projects/\(id)")
        _ = try await send(makeJSONRequest(url: url, method: "DELETE"))
    }

    // MARK: - Notes

    func listNotes(
        projectID: Int64? = nil,
        scope: String? = nil,
        pinned: Bool? = nil,
        query: String? = nil
    ) async throws -> [Note] {
        var collected: [Note] = []
        var offset = 0
        let pageLimit = 100

        while true {
            var items = [
                URLQueryItem(name: "limit", value: String(pageLimit)),
                URLQueryItem(name: "offset", value: String(offset))
            ]
            if let projectID {
                items.append(URLQueryItem(name: "project_id", value: String(projectID)))
            }
            if let scope {
                items.append(URLQueryItem(name: "scope", value: scope))
            }
            if let pinned {
                items.append(URLQueryItem(name: "pinned", value: pinned ? "true" : "false"))
            }
            if let query = query?.trimmingCharacters(in: .whitespacesAndNewlines), !query.isEmpty {
                items.append(URLQueryItem(name: "q", value: query))
            }

            let url = try makeURL(path: "/api/v1/notes", queryItems: items)
            let data = try await send(makeJSONRequest(url: url, method: "GET"))
            let page = try decode(PaginatedNotes.self, from: data)
            collected.append(contentsOf: page.notes)

            if page.notes.isEmpty || collected.count >= page.meta.totalCount {
                break
            }
            offset += page.notes.count
        }

        return collected
    }

    func getNote(id: Int64) async throws -> NoteDetail {
        let url = try makeURL(
            path: "/api/v1/notes/\(id)",
            queryItems: [URLQueryItem(name: "render_markdown", value: "true")]
        )
        let data = try await send(makeJSONRequest(url: url, method: "GET"))
        return try decode(NoteDetail.self, from: data)
    }

    func createNote(_ input: NoteInput) async throws -> NoteDetail {
        let url = try makeURL(path: "/api/v1/notes")
        let body = try encode(NoteEnvelope(note: input))
        let data = try await send(makeJSONRequest(url: url, method: "POST", body: body))
        return try decode(NoteDetail.self, from: data)
    }

    func updateNote(id: Int64, input: NoteInput) async throws -> NoteDetail {
        let url = try makeURL(path: "/api/v1/notes/\(id)")
        let body = try encode(NoteEnvelope(note: input))
        let data = try await send(makeJSONRequest(url: url, method: "PATCH", body: body))
        return try decode(NoteDetail.self, from: data)
    }

    func deleteNote(id: Int64) async throws {
        let url = try makeURL(path: "/api/v1/notes/\(id)")
        _ = try await send(makeJSONRequest(url: url, method: "DELETE"))
    }

    func togglePin(id: Int64) async throws -> TogglePinResponse {
        let url = try makeURL(path: "/api/v1/notes/\(id)/toggle_pin")
        let data = try await send(makeJSONRequest(url: url, method: "PATCH"))
        return try decode(TogglePinResponse.self, from: data)
    }

    func reorderPinned(ids: [Int64]) async throws {
        let url = try makeURL(path: "/api/v1/notes/reorder_pinned")
        let body = try encode(ReorderPinnedPayload(noteIDs: ids))
        _ = try await send(makeJSONRequest(url: url, method: "PATCH", body: body))
    }

    // MARK: - Attachments

    func listAttachments(noteID: Int64) async throws -> [Attachment] {
        let url = try makeURL(path: "/api/v1/notes/\(noteID)/attachments")
        let data = try await send(makeJSONRequest(url: url, method: "GET"))
        let response = try decode(AttachmentsResponse.self, from: data)
        return response.attachments
    }

    func uploadAttachments(noteID: Int64, files: [UploadFile]) async throws -> [Attachment] {
        let url = try makeURL(path: "/api/v1/notes/\(noteID)/attachments")
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()

        for file in files {
            let safeName = file.filename.replacingOccurrences(of: "\"", with: "_")
            body.appendString("--\(boundary)\r\n")
            body.appendString("Content-Disposition: form-data; name=\"files[]\"; filename=\"\(safeName)\"\r\n")
            body.appendString("Content-Type: \(file.contentType)\r\n\r\n")
            body.append(file.data)
            body.appendString("\r\n")
        }
        body.appendString("--\(boundary)--\r\n")

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body

        let data = try await send(request)
        let response = try decode(AttachmentsResponse.self, from: data)
        return response.attachments
    }

    func deleteAttachment(noteID: Int64, attachmentID: Int64) async throws {
        let url = try makeURL(path: "/api/v1/notes/\(noteID)/attachments/\(attachmentID)")
        _ = try await send(makeJSONRequest(url: url, method: "DELETE"))
    }

    func downloadAttachment(urlString: String, suggestedFilename: String) async throws -> URL {
        guard let resolvedURL = EndpointConfig.resolveURL(urlString, baseURL: baseURL) else {
            throw NoteKingAPIError.invalidEndpoint(urlString)
        }
        var request = URLRequest(url: resolvedURL)
        request.httpMethod = "GET"
        let data = try await send(request)

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("NoteKingAttachments", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let cleanName = suggestedFilename.isEmpty ? "attachment" : suggestedFilename
        let fileURL = directory.appendingPathComponent("\(UUID().uuidString.prefix(8))-\(cleanName)")
        try data.write(to: fileURL, options: .atomic)
        return fileURL
    }

    // MARK: - Helpers

    private func makeURL(path: String, queryItems: [URLQueryItem] = [], baseURL overrideBase: String? = nil) throws -> URL {
        let base = overrideBase ?? self.baseURL
        guard EndpointConfig.isValidEndpoint(base),
              var components = URLComponents(string: base) else {
            throw NoteKingAPIError.invalidEndpoint(base)
        }
        let existingPath = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
        components.path = existingPath + path
        if !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        guard let url = components.url else {
            throw NoteKingAPIError.invalidEndpoint("\(base)\(path)")
        }
        return url
    }

    private func makeJSONRequest(url: URL, method: String, body: Data? = nil) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }
        return request
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            throw NoteKingAPIError.network(error.localizedDescription)
        } catch {
            throw NoteKingAPIError.network("Failed to connect to server: \(error.localizedDescription)")
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw NoteKingAPIError.network("Invalid server response.")
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            if let apiError = try? decoder.decode(ApiErrorResponse.self, from: data) {
                let details = (apiError.details ?? []).joined(separator: ", ")
                let message = details.isEmpty ? apiError.error : "\(apiError.error) (\(details))"
                throw NoteKingAPIError.http(statusCode: httpResponse.statusCode, message: message)
            }
            let fallback = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? "Request failed"
            throw NoteKingAPIError.http(statusCode: httpResponse.statusCode, message: fallback.isEmpty ? "Request failed" : fallback)
        }

        return data
    }

    private func encode<T: Encodable>(_ value: T) throws -> Data {
        try encoder.encode(value)
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw NoteKingAPIError.decoding(error.localizedDescription)
        }
    }
}

nonisolated private extension Data {
    mutating func appendString(_ string: String) {
        if let data = string.data(using: .utf8) {
            append(data)
        }
    }
}
