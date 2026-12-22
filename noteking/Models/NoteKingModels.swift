import Foundation

nonisolated enum MarkdownViewMode: String, CaseIterable, Identifiable, Sendable {
    case preview = "Preview"
    case raw = "Raw"

    var id: String { rawValue }
}

nonisolated struct Stats: Codable, Equatable, Sendable {
    var totalNotes: Int
    var standaloneNotes: Int
    var pinnedNotes: Int
    var totalProjects: Int
    var totalAttachments: Int

    init(
        totalNotes: Int = 0,
        standaloneNotes: Int = 0,
        pinnedNotes: Int = 0,
        totalProjects: Int = 0,
        totalAttachments: Int = 0
    ) {
        self.totalNotes = totalNotes
        self.standaloneNotes = standaloneNotes
        self.pinnedNotes = pinnedNotes
        self.totalProjects = totalProjects
        self.totalAttachments = totalAttachments
    }

    enum CodingKeys: String, CodingKey {
        case totalNotes = "total_notes"
        case standaloneNotes = "standalone_notes"
        case pinnedNotes = "pinned_notes"
        case totalProjects = "total_projects"
        case totalAttachments = "total_attachments"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.totalNotes = try container.decodeIfPresent(Int.self, forKey: .totalNotes) ?? 0
        self.standaloneNotes = try container.decodeIfPresent(Int.self, forKey: .standaloneNotes) ?? 0
        self.pinnedNotes = try container.decodeIfPresent(Int.self, forKey: .pinnedNotes) ?? 0
        self.totalProjects = try container.decodeIfPresent(Int.self, forKey: .totalProjects) ?? 0
        self.totalAttachments = try container.decodeIfPresent(Int.self, forKey: .totalAttachments) ?? 0
    }
}

nonisolated struct Project: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: Int64
    var name: String
    var description: String?
    var notesCount: Int
    var createdAt: String?
    var updatedAt: String?

    init(
        id: Int64,
        name: String,
        description: String? = nil,
        notesCount: Int = 0,
        createdAt: String? = nil,
        updatedAt: String? = nil
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.notesCount = notesCount
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case description
        case notesCount = "notes_count"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int64.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.description = try container.decodeIfPresent(String.self, forKey: .description)
        self.notesCount = try container.decodeIfPresent(Int.self, forKey: .notesCount) ?? 0
        self.createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt)
        self.updatedAt = try container.decodeIfPresent(String.self, forKey: .updatedAt)
    }
}

nonisolated struct ProjectInput: Encodable, Sendable {
    var name: String
    var description: String?

    init(name: String, description: String? = nil) {
        self.name = name
        self.description = description
    }

    enum CodingKeys: String, CodingKey {
        case name
        case description
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        if let description {
            try container.encode(description, forKey: .description)
        }
    }
}

nonisolated struct ProjectEnvelope: Encodable, Sendable {
    var project: ProjectInput
}

nonisolated struct Note: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: Int64
    var projectID: Int64?
    var projectName: String?
    var title: String
    var body: String?
    var pinned: Bool
    var pinnedPosition: Int?
    var attachmentsCount: Int
    var createdAt: String?
    var updatedAt: String?

    init(
        id: Int64,
        projectID: Int64? = nil,
        projectName: String? = nil,
        title: String,
        body: String? = nil,
        pinned: Bool = false,
        pinnedPosition: Int? = nil,
        attachmentsCount: Int = 0,
        createdAt: String? = nil,
        updatedAt: String? = nil
    ) {
        self.id = id
        self.projectID = projectID
        self.projectName = projectName
        self.title = title
        self.body = body
        self.pinned = pinned
        self.pinnedPosition = pinnedPosition
        self.attachmentsCount = attachmentsCount
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id
        case projectID = "project_id"
        case projectName = "project_name"
        case title
        case body
        case pinned
        case pinnedPosition = "pinned_position"
        case attachmentsCount = "attachments_count"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int64.self, forKey: .id)
        self.projectID = try container.decodeIfPresent(Int64.self, forKey: .projectID)
        self.projectName = try container.decodeIfPresent(String.self, forKey: .projectName)
        self.title = try container.decode(String.self, forKey: .title)
        self.body = try container.decodeIfPresent(String.self, forKey: .body)
        self.pinned = try container.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        self.pinnedPosition = try container.decodeIfPresent(Int.self, forKey: .pinnedPosition)
        self.attachmentsCount = try container.decodeIfPresent(Int.self, forKey: .attachmentsCount) ?? 0
        self.createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt)
        self.updatedAt = try container.decodeIfPresent(String.self, forKey: .updatedAt)
    }
}

nonisolated struct Attachment: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: Int64
    var filename: String
    var contentType: String?
    var byteSize: Int64
    var createdAt: String?
    var url: String

    init(
        id: Int64,
        filename: String,
        contentType: String? = nil,
        byteSize: Int64 = 0,
        createdAt: String? = nil,
        url: String
    ) {
        self.id = id
        self.filename = filename
        self.contentType = contentType
        self.byteSize = byteSize
        self.createdAt = createdAt
        self.url = url
    }

    enum CodingKeys: String, CodingKey {
        case id
        case filename
        case contentType = "content_type"
        case byteSize = "byte_size"
        case createdAt = "created_at"
        case url
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int64.self, forKey: .id)
        self.filename = try container.decode(String.self, forKey: .filename)
        self.contentType = try container.decodeIfPresent(String.self, forKey: .contentType)
        self.byteSize = try container.decodeIfPresent(Int64.self, forKey: .byteSize) ?? 0
        self.createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt)
        self.url = try container.decode(String.self, forKey: .url)
    }
}

nonisolated struct AttachmentsResponse: Codable, Sendable {
    var status: String?
    var attachments: [Attachment]
}

nonisolated struct NoteDetail: Codable, Identifiable, Equatable, Sendable {
    var id: Int64
    var projectID: Int64?
    var projectName: String?
    var title: String
    var body: String?
    var pinned: Bool
    var pinnedPosition: Int?
    var attachmentsCount: Int
    var createdAt: String?
    var updatedAt: String?
    var renderedHTML: String?
    var attachments: [Attachment]

    enum CodingKeys: String, CodingKey {
        case id
        case projectID = "project_id"
        case projectName = "project_name"
        case title
        case body
        case pinned
        case pinnedPosition = "pinned_position"
        case attachmentsCount = "attachments_count"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case renderedHTML = "rendered_html"
        case attachments
    }

    init(
        id: Int64,
        projectID: Int64? = nil,
        projectName: String? = nil,
        title: String,
        body: String? = nil,
        pinned: Bool = false,
        pinnedPosition: Int? = nil,
        attachmentsCount: Int = 0,
        createdAt: String? = nil,
        updatedAt: String? = nil,
        renderedHTML: String? = nil,
        attachments: [Attachment] = []
    ) {
        self.id = id
        self.projectID = projectID
        self.projectName = projectName
        self.title = title
        self.body = body
        self.pinned = pinned
        self.pinnedPosition = pinnedPosition
        self.attachmentsCount = attachmentsCount
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.renderedHTML = renderedHTML
        self.attachments = attachments
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int64.self, forKey: .id)
        self.projectID = try container.decodeIfPresent(Int64.self, forKey: .projectID)
        self.projectName = try container.decodeIfPresent(String.self, forKey: .projectName)
        self.title = try container.decode(String.self, forKey: .title)
        self.body = try container.decodeIfPresent(String.self, forKey: .body)
        self.pinned = try container.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        self.pinnedPosition = try container.decodeIfPresent(Int.self, forKey: .pinnedPosition)
        self.attachmentsCount = try container.decodeIfPresent(Int.self, forKey: .attachmentsCount) ?? 0
        self.createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt)
        self.updatedAt = try container.decodeIfPresent(String.self, forKey: .updatedAt)
        self.renderedHTML = try container.decodeIfPresent(String.self, forKey: .renderedHTML)
        self.attachments = try container.decodeIfPresent([Attachment].self, forKey: .attachments) ?? []
    }

    var asNote: Note {
        Note(
            id: id,
            projectID: projectID,
            projectName: projectName,
            title: title,
            body: body,
            pinned: pinned,
            pinnedPosition: pinnedPosition,
            attachmentsCount: attachmentsCount,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

/// Distinguishes between omitting a JSON key, sending explicit `null`, and sending a value.
nonisolated enum NullableField<Value: Encodable & Sendable>: Sendable {
    case omit
    case null
    case value(Value)
}

nonisolated struct NoteInput: Encodable, Sendable {
    var title: String
    var body: String?
    var projectID: NullableField<Int64>
    var pinned: Bool?

    init(
        title: String,
        body: String? = nil,
        projectID: NullableField<Int64> = .omit,
        pinned: Bool? = nil
    ) {
        self.title = title
        self.body = body
        self.projectID = projectID
        self.pinned = pinned
    }

    enum CodingKeys: String, CodingKey {
        case title
        case body
        case projectID = "project_id"
        case pinned
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(title, forKey: .title)
        if let body {
            try container.encode(body, forKey: .body)
        }
        switch projectID {
        case .omit:
            break
        case .null:
            try container.encodeNil(forKey: .projectID)
        case .value(let value):
            try container.encode(value, forKey: .projectID)
        }
        if let pinned {
            try container.encode(pinned, forKey: .pinned)
        }
    }
}

nonisolated struct NoteEnvelope: Encodable, Sendable {
    var note: NoteInput
}

nonisolated struct ReorderPinnedPayload: Encodable, Sendable {
    var noteIDs: [Int64]

    enum CodingKeys: String, CodingKey {
        case noteIDs = "note_ids"
    }
}

nonisolated struct PaginationMeta: Codable, Sendable {
    var limit: Int
    var offset: Int
    var totalCount: Int

    enum CodingKeys: String, CodingKey {
        case limit
        case offset
        case totalCount = "total_count"
    }
}

nonisolated struct PaginatedProjects: Codable, Sendable {
    var projects: [Project]
    var meta: PaginationMeta
}

nonisolated struct PaginatedNotes: Codable, Sendable {
    var notes: [Note]
    var meta: PaginationMeta
}

nonisolated struct TogglePinResponse: Codable, Sendable {
    var status: String
    var pinned: Bool
    var pinnedPosition: Int?
    var note: Note

    enum CodingKeys: String, CodingKey {
        case status
        case pinned
        case pinnedPosition = "pinned_position"
        case note
    }
}

nonisolated struct StatusOkResponse: Codable, Sendable {
    var status: String
    var message: String?
}

nonisolated struct ApiErrorResponse: Codable, Sendable {
    var error: String
    var details: [String]?
}

nonisolated enum NoteSorting {
    /// Matches noteking-tui ordering: pinned items first, then case-insensitive title, then title, then id.
    static func sortedStandard(_ notes: [Note]) -> [Note] {
        notes.sorted { lhs, rhs in
            if lhs.pinned != rhs.pinned {
                return lhs.pinned && !rhs.pinned
            }
            let lhsLower = lhs.title.lowercased()
            let rhsLower = rhs.title.lowercased()
            if lhsLower != rhsLower {
                return lhsLower < rhsLower
            }
            if lhs.title != rhs.title {
                return lhs.title < rhs.title
            }
            return lhs.id < rhs.id
        }
    }

    /// Honors server `pinned_position` ordering so drag-to-reorder visually persists.
    static func sortedPinned(_ notes: [Note]) -> [Note] {
        notes.sorted { lhs, rhs in
            switch (lhs.pinnedPosition, rhs.pinnedPosition) {
            case let (l?, r?) where l != r:
                return l < r
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            default:
                let lhsLower = lhs.title.lowercased()
                let rhsLower = rhs.title.lowercased()
                if lhsLower != rhsLower {
                    return lhsLower < rhsLower
                }
                return lhs.id < rhs.id
            }
        }
    }
}
