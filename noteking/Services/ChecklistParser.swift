import Foundation

nonisolated struct ChecklistItem: Identifiable, Hashable, Sendable {
    var id: Int { index }
    let index: Int
    let lineNumber: Int
    let completed: Bool
    let text: String
    let indent: String
    let bullet: String
    let raw: String
}

nonisolated enum ChecklistParser {
    /// Splits markdown into lines without losing trailing empty line semantics via `hasSuffix("\n")`.
    static func splitLines(_ markdown: String) -> [String] {
        guard !markdown.isEmpty else { return [] }
        var lines = markdown.components(separatedBy: "\n")
        if markdown.hasSuffix("\n"), lines.last == "" {
            lines.removeLast()
        }
        return lines
    }

    private static func parseChecklistLine(_ line: String) -> (indent: String, bullet: String, completed: Bool, text: String)? {
        guard let firstNonSpaceIdx = line.firstIndex(where: { !$0.isWhitespace }) else {
            return nil
        }

        let indent = String(line[..<firstNonSpaceIdx])
        let trimmedStart = line[firstNonSpaceIdx...]

        let bullet: String
        let afterBullet: Substring
        if trimmedStart.hasPrefix("- ") {
            bullet = "- "
            afterBullet = trimmedStart.dropFirst(2)
        } else if trimmedStart.hasPrefix("* ") {
            bullet = "* "
            afterBullet = trimmedStart.dropFirst(2)
        } else {
            return nil
        }

        guard afterBullet.count >= 3, afterBullet.hasPrefix("[") else {
            return nil
        }

        let markIndex = afterBullet.index(after: afterBullet.startIndex)
        let closeIndex = afterBullet.index(after: markIndex)
        let mark = afterBullet[markIndex]
        guard afterBullet[closeIndex] == "]" else {
            return nil
        }

        let completed: Bool
        switch mark {
        case "x", "X":
            completed = true
        case " ":
            completed = false
        default:
            return nil
        }

        let remainderStart = afterBullet.index(after: closeIndex)
        let remainder = afterBullet[remainderStart...]
        let taskText = remainder.hasPrefix(" ") ? String(remainder.dropFirst()) : String(remainder)

        return (indent, bullet, completed, taskText)
    }

    static func parseItems(_ markdown: String) -> [ChecklistItem] {
        let lines = splitLines(markdown)
        var items: [ChecklistItem] = []
        var nextIndex = 0
        var inCodeBlock = false

        for (lineIdx, rawLine) in lines.enumerated() {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                inCodeBlock.toggle()
                continue
            }
            if inCodeBlock {
                continue
            }

            if let parsed = parseChecklistLine(rawLine) {
                items.append(
                    ChecklistItem(
                        index: nextIndex,
                        lineNumber: lineIdx + 1,
                        completed: parsed.completed,
                        text: parsed.text,
                        indent: parsed.indent,
                        bullet: parsed.bullet,
                        raw: rawLine
                    )
                )
                nextIndex += 1
            }
        }

        return items
    }

    static func progress(_ markdown: String) -> (completed: Int, total: Int) {
        let items = parseItems(markdown)
        let completed = items.filter(\.completed).count
        return (completed, items.count)
    }

    static func toggleItem(in markdown: String, at targetIndex: Int) -> (markdown: String, item: ChecklistItem)? {
        let items = parseItems(markdown)
        guard let target = items.first(where: { $0.index == targetIndex }) else {
            return nil
        }

        var lines = splitLines(markdown)
        let lineIndex = target.lineNumber - 1
        guard lines.indices.contains(lineIndex) else {
            return nil
        }

        let currentLine = lines[lineIndex]
        guard let firstNonSpaceIdx = currentLine.firstIndex(where: { !$0.isWhitespace }) else {
            return nil
        }

        let indent = String(currentLine[..<firstNonSpaceIdx])
        let trimmedStart = currentLine[firstNonSpaceIdx...]
        let bullet = trimmedStart.hasPrefix("- ") ? "- " : "* "
        let afterBullet = trimmedStart.dropFirst(bullet.count)
        guard afterBullet.count >= 3, afterBullet.hasPrefix("[") else {
            return nil
        }

        let markIndex = afterBullet.index(after: afterBullet.startIndex)
        let closeIndex = afterBullet.index(after: markIndex)
        guard afterBullet[closeIndex] == "]" else {
            return nil
        }

        let newCompleted = !target.completed
        let newMark = newCompleted ? "x" : " "
        let remainder = afterBullet[afterBullet.index(after: closeIndex)...]
        let replacedLine = "\(indent)\(bullet)[\(newMark)]\(remainder)"
        lines[lineIndex] = replacedLine

        var updatedMarkdown = lines.joined(separator: "\n")
        if markdown.hasSuffix("\n") {
            updatedMarkdown.append("\n")
        }

        let updatedItem = ChecklistItem(
            index: target.index,
            lineNumber: target.lineNumber,
            completed: newCompleted,
            text: target.text,
            indent: target.indent,
            bullet: target.bullet,
            raw: replacedLine
        )

        return (updatedMarkdown, updatedItem)
    }

    static func normalizeTaskLine(_ taskText: String) -> String {
        let trimmed = taskText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("- [ ]") || trimmed.hasPrefix("- [x]") || trimmed.hasPrefix("- [X]") {
            return trimmed
        }
        if trimmed.hasPrefix("[ ]") || trimmed.hasPrefix("[x]") || trimmed.hasPrefix("[X]") {
            return "- \(trimmed)"
        }
        return "- [ ] \(trimmed)"
    }

    /// Mirrors `noteking-tui/src/checklist.rs::append_to_note`.
    /// Appends arbitrary Markdown prose or a normalized checklist item (`asTask == true`),
    /// optionally under a matching or newly created `## Section` heading.
    static func appendToNote(
        _ currentMarkdown: String,
        content: String,
        sectionHeader: String?,
        asTask: Bool
    ) -> String {
        let trimmedContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedContent.isEmpty else {
            return currentMarkdown
        }

        let formattedContent = asTask ? normalizeTaskLine(trimmedContent) : trimmedContent
        var lines = splitLines(currentMarkdown)

        if let rawHeader = sectionHeader?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawHeader.isEmpty {
            let headerClean = rawHeader.lowercased()
            let headerWithHashes = headerClean.hasPrefix("#") ? headerClean : "## \(headerClean)"

            var inCodeBlock = false
            var matchedIndex: Int?
            for (idx, line) in lines.enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                    inCodeBlock.toggle()
                    continue
                }
                if inCodeBlock { continue }

                let candidate = trimmed.lowercased()
                if candidate == headerClean
                    || candidate == headerWithHashes
                    || candidate == "# \(headerClean)"
                    || candidate == "### \(headerClean)" {
                    matchedIndex = idx
                    break
                }
            }

            if let headerIndex = matchedIndex {
                var insertIndex = lines.count
                var scanCodeBlock = false
                for idx in (headerIndex + 1)..<lines.count {
                    let trimmed = lines[idx].trimmingCharacters(in: .whitespaces)
                    if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                        scanCodeBlock.toggle()
                        continue
                    }
                    if !scanCodeBlock && trimmed.hasPrefix("#") {
                        insertIndex = idx
                        break
                    }
                }

                while insertIndex > headerIndex + 1
                    && lines[insertIndex - 1].trimmingCharacters(in: .whitespaces).isEmpty {
                    insertIndex -= 1
                }

                let newLines = splitLines(formattedContent)
                for (offset, newLine) in newLines.enumerated() {
                    lines.insert(newLine, at: insertIndex + offset)
                }

                var result = lines.joined(separator: "\n")
                if currentMarkdown.hasSuffix("\n") {
                    result.append("\n")
                }
                return result
            }

            let formattedHeader = rawHeader.hasPrefix("#") ? rawHeader : "## \(rawHeader)"
            let base = trimTrailingWhitespaceAndNewlines(currentMarkdown)
            if base.isEmpty {
                return "\(formattedHeader)\n\(formattedContent)\n"
            }
            return "\(base)\n\n\(formattedHeader)\n\(formattedContent)\n"
        }

        let base = trimTrailingWhitespaceAndNewlines(currentMarkdown)
        if base.isEmpty {
            return "\(formattedContent)\n"
        } else if asTask {
            return "\(base)\n\(formattedContent)\n"
        } else {
            return "\(base)\n\n\(formattedContent)\n"
        }
    }

    static func extractHeadings(_ markdown: String) -> [String] {
        var headings: [String] = []
        var seen = Set<String>()
        var inCodeBlock = false

        for rawLine in splitLines(markdown) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                inCodeBlock.toggle()
                continue
            }
            if inCodeBlock || !trimmed.hasPrefix("#") {
                continue
            }

            let title = trimmed.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)
            guard !title.isEmpty else { continue }
            let key = title.lowercased()
            if seen.insert(key).inserted {
                headings.append(title)
            }
        }

        return headings
    }

    private static func trimTrailingWhitespaceAndNewlines(_ value: String) -> String {
        var end = value.endIndex
        while end > value.startIndex {
            let prev = value.index(before: end)
            if value[prev].isWhitespace || value[prev].isNewline {
                end = prev
            } else {
                break
            }
        }
        return String(value[..<end])
    }
}
