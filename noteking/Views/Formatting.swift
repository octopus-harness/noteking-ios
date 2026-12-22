import Foundation

enum Formatting {
    private static let isoWithFractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let isoBasic: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static let shortDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter
    }()

    private static let compactDateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    static func parseISO(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        return isoWithFractional.date(from: raw) ?? isoBasic.date(from: raw)
    }

    static func dateShort(_ raw: String?) -> String {
        guard let date = parseISO(raw) else { return "" }
        return shortDateFormatter.string(from: date)
    }

    static func dateTimeCompact(_ raw: String?) -> String {
        guard let date = parseISO(raw) else { return "Unknown" }
        return compactDateTimeFormatter.string(from: date)
    }

    static func byteSize(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    /// Mirrors `noteking-tui/src/format.rs::word_and_line_count`.
    static func wordAndLineCount(_ text: String) -> (words: Int, lines: Int) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return (0, 0)
        }
        let words = trimmed.split(whereSeparator: { $0.isWhitespace }).count
        let lines = ChecklistParser.splitLines(text).count
        return (words, lines)
    }
}
