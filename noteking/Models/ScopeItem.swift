import Foundation

nonisolated enum ScopeItem: Hashable, Identifiable, Sendable {
    case all
    case pinned
    case standalone
    case project(id: Int64)
    case pinnedNote(id: Int64)

    var id: String {
        switch self {
        case .all:
            return "scope:all"
        case .pinned:
            return "scope:pinned"
        case .standalone:
            return "scope:standalone"
        case .project(let projectID):
            return "project:\(projectID)"
        case .pinnedNote(let noteID):
            return "pinned:\(noteID)"
        }
    }

    var isPinnedScope: Bool {
        if case .pinned = self {
            return true
        }
        return false
    }

    var projectID: Int64? {
        if case .project(let id) = self {
            return id
        }
        return nil
    }
}
