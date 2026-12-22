import Foundation

nonisolated enum MarkdownBlock: Identifiable, Hashable, Sendable {
    case heading(lineNumber: Int, level: Int, text: String)
    case checklist(lineNumber: Int, item: ChecklistItem)
    case codeBlock(startLine: Int, language: String?, code: String)
    case blockquote(lineNumber: Int, text: String)
    case horizontalRule(lineNumber: Int)
    case tableRow(lineNumber: Int, cells: [String], isSeparator: Bool, isHeader: Bool)
    case bullet(lineNumber: Int, indent: String, text: String)
    case text(lineNumber: Int, text: String)
    case spacer(lineNumber: Int)

    var id: String {
        switch self {
        case .heading(let line, _, _): return "h:\(line)"
        case .checklist(let line, _): return "c:\(line)"
        case .codeBlock(let line, _, _): return "code:\(line)"
        case .blockquote(let line, _): return "q:\(line)"
        case .horizontalRule(let line): return "hr:\(line)"
        case .tableRow(let line, _, _, _): return "tr:\(line)"
        case .bullet(let line, _, _): return "b:\(line)"
        case .text(let line, _): return "t:\(line)"
        case .spacer(let line): return "s:\(line)"
        }
    }
}

nonisolated enum MarkdownBlockParser {
    static func parse(_ markdown: String, checklistItems: [ChecklistItem]) -> [MarkdownBlock] {
        let lines = ChecklistParser.splitLines(markdown)
        guard !lines.isEmpty else { return [] }

        let itemsByLine = Dictionary(uniqueKeysWithValues: checklistItems.map { ($0.lineNumber, $0) })
        var blocks: [MarkdownBlock] = []
        var codeFenceStart: Int?
        var codeLanguage: String?
        var codeLines: [String] = []
        var inTable = false

        for (index, rawLine) in lines.enumerated() {
            let lineNumber = index + 1
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                inTable = false
                if let start = codeFenceStart {
                    blocks.append(.codeBlock(startLine: start, language: codeLanguage, code: codeLines.joined(separator: "\n")))
                    codeFenceStart = nil
                    codeLanguage = nil
                    codeLines = []
                } else {
                    codeFenceStart = lineNumber
                    let fenceChars = trimmed.prefix(3)
                    let lang = trimmed.dropFirst(fenceChars.count).trimmingCharacters(in: .whitespaces)
                    codeLanguage = lang.isEmpty ? nil : lang
                }
                continue
            }

            if codeFenceStart != nil {
                codeLines.append(rawLine)
                continue
            }

            if let item = itemsByLine[lineNumber] {
                inTable = false
                blocks.append(.checklist(lineNumber: lineNumber, item: item))
            } else if trimmed.hasPrefix("#### ") {
                inTable = false
                blocks.append(.heading(lineNumber: lineNumber, level: 4, text: String(trimmed.dropFirst(5))))
            } else if trimmed.hasPrefix("### ") {
                inTable = false
                blocks.append(.heading(lineNumber: lineNumber, level: 3, text: String(trimmed.dropFirst(4))))
            } else if trimmed.hasPrefix("## ") {
                inTable = false
                blocks.append(.heading(lineNumber: lineNumber, level: 2, text: String(trimmed.dropFirst(3))))
            } else if trimmed.hasPrefix("# ") {
                inTable = false
                blocks.append(.heading(lineNumber: lineNumber, level: 1, text: String(trimmed.dropFirst(2))))
            } else if isHorizontalRule(trimmed) {
                inTable = false
                blocks.append(.horizontalRule(lineNumber: lineNumber))
            } else if trimmed.hasPrefix(">") {
                inTable = false
                let quote = trimmed.dropFirst().trimmingCharacters(in: .whitespaces)
                blocks.append(.blockquote(lineNumber: lineNumber, text: quote))
            } else if trimmed.hasPrefix("|") && trimmed.hasSuffix("|") && trimmed.count >= 2 {
                let cells = parseTableCells(trimmed)
                let isSeparator = isTableSeparator(cells)
                let isHeader = !inTable && !isSeparator
                if isHeader || isSeparator {
                    inTable = true
                }
                blocks.append(.tableRow(lineNumber: lineNumber, cells: cells, isSeparator: isSeparator, isHeader: isHeader))
            } else if let bullet = parseBullet(rawLine) {
                inTable = false
                blocks.append(.bullet(lineNumber: lineNumber, indent: bullet.indent, text: bullet.text))
            } else if trimmed.isEmpty {
                inTable = false
                blocks.append(.spacer(lineNumber: lineNumber))
            } else {
                inTable = false
                blocks.append(.text(lineNumber: lineNumber, text: rawLine))
            }
        }

        if let start = codeFenceStart {
            blocks.append(.codeBlock(startLine: start, language: codeLanguage, code: codeLines.joined(separator: "\n")))
        }

        return blocks
    }

    private static func isHorizontalRule(_ trimmed: String) -> Bool {
        let stripped = trimmed.replacingOccurrences(of: " ", with: "")
        guard stripped.count >= 3 else { return false }
        let uniqueChars = Set(stripped)
        return uniqueChars.count == 1 && (uniqueChars.contains("-") || uniqueChars.contains("*") || uniqueChars.contains("_"))
    }

    private static func parseTableCells(_ trimmed: String) -> [String] {
        var inner = trimmed
        if inner.hasPrefix("|") { inner.removeFirst() }
        if inner.hasSuffix("|") { inner.removeLast() }
        return inner.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func isTableSeparator(_ cells: [String]) -> Bool {
        guard !cells.isEmpty else { return false }
        return cells.allSatisfy { cell in
            let cleaned = cell.trimmingCharacters(in: .whitespaces)
            guard !cleaned.isEmpty else { return false }
            return cleaned.allSatisfy { $0 == "-" || $0 == ":" }
        }
    }

    private static func parseBullet(_ rawLine: String) -> (indent: String, text: String)? {
        guard let firstNonSpaceIdx = rawLine.firstIndex(where: { !$0.isWhitespace }) else {
            return nil
        }
        let indent = String(rawLine[..<firstNonSpaceIdx])
        let trimmedStart = rawLine[firstNonSpaceIdx...]
        if trimmedStart.hasPrefix("- ") || trimmedStart.hasPrefix("* ") {
            return (indent, String(trimmedStart.dropFirst(2)))
        }
        return nil
    }
}
