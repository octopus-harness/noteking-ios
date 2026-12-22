import Foundation
import Testing
@testable import noteking

struct EndpointConfigTests {
    @Test func normalizesURLs() {
        #expect(EndpointConfig.normalizeURL("http://localhost:3000/") == "http://localhost:3000")
        #expect(EndpointConfig.normalizeURL("http://localhost:3009/api/v1/") == "http://localhost:3009")
        #expect(EndpointConfig.normalizeURL("192.168.1.50:3009") == "http://192.168.1.50:3009")
        #expect(EndpointConfig.normalizeURL("https://notes.example.com/api/v1") == "https://notes.example.com")
        #expect(EndpointConfig.normalizeURL("   ") == "")
    }

    @Test func validatesEndpoints() {
        #expect(EndpointConfig.isValidEndpoint("http://localhost:3000"))
        #expect(EndpointConfig.isValidEndpoint("localhost:3009"))
        #expect(EndpointConfig.isValidEndpoint("https://notes.example.com"))
        #expect(!EndpointConfig.isValidEndpoint(""))
        #expect(!EndpointConfig.isValidEndpoint("ftp://localhost:3000"))
    }

    @Test func resolvesRelativeAndAbsoluteURLs() {
        let relative = EndpointConfig.resolveURL("/rails/active_storage/blobs/123", baseURL: "http://localhost:3009/")
        #expect(relative?.absoluteString == "http://localhost:3009/rails/active_storage/blobs/123")

        let absolute = EndpointConfig.resolveURL("https://cdn.example.com/file.png", baseURL: "http://localhost:3000")
        #expect(absolute?.absoluteString == "https://cdn.example.com/file.png")
    }

    @Test func persistsBaseURLAndSavedHosts() {
        let suiteName = "EndpointConfigTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        #expect(EndpointConfig.loadBaseURL(userDefaults: defaults) == "http://localhost:3000")
        let initialHosts = EndpointConfig.loadSavedHosts(userDefaults: defaults)
        #expect(initialHosts.contains("http://localhost:3000"))
        #expect(initialHosts.contains("http://localhost:3009"))

        EndpointConfig.saveBaseURL("http://192.168.1.42:3009/api/v1/", userDefaults: defaults)
        #expect(EndpointConfig.loadBaseURL(userDefaults: defaults) == "http://192.168.1.42:3009")

        let afterAdd = EndpointConfig.addSavedHost("192.168.1.42:3009/", userDefaults: defaults)
        #expect(afterAdd.first == "http://192.168.1.42:3009")

        let afterRemove = EndpointConfig.removeSavedHost("http://192.168.1.42:3009", userDefaults: defaults)
        #expect(!afterRemove.contains("http://192.168.1.42:3009"))
    }
}

struct ChecklistParserTests {
    @Test func parsesChecklistIgnoringCodeBlocks() {
        let md = """
        # Architecture Notes
        - [ ] Review ADR 001
        - [x] Benchmark pgvector
        * [ ] Finalize API schema
        ```markdown
        - [ ] Should be ignored
        ```
          - [X] Nested item
        """
        let items = ChecklistParser.parseItems(md)
        #expect(items.count == 4)
        #expect(items[0].text == "Review ADR 001")
        #expect(!items[0].completed)
        #expect(items[1].completed)
        #expect(items[2].bullet == "* ")
        #expect(items[3].indent == "  ")
        #expect(items[3].completed)

        let progress = ChecklistParser.progress(md)
        #expect(progress.completed == 2)
        #expect(progress.total == 4)
    }

    @Test func togglesItemPreservingBulletIndentAndTrailingNewline() {
        let md = "  * [ ] Nested task\n- [x] Done task\n"
        let first = ChecklistParser.toggleItem(in: md, at: 0)
        #expect(first != nil)
        #expect(first?.item.completed == true)
        #expect(first?.markdown == "  * [x] Nested task\n- [x] Done task\n")

        let second = ChecklistParser.toggleItem(in: first!.markdown, at: 0)
        #expect(second?.item.completed == false)
        #expect(second?.markdown == md)
    }

    @Test func appendsProseAndTasksWithAndWithoutSectionHeader() {
        let base = "# ADR 001\n\nInitial context.\n"
        let withProse = ChecklistParser.appendToNote(
            base,
            content: "We decided to use PostgreSQL 16.",
            sectionHeader: "Decision",
            asTask: false
        )
        #expect(withProse == "# ADR 001\n\nInitial context.\n\n## Decision\nWe decided to use PostgreSQL 16.\n")

        let withTask = ChecklistParser.appendToNote(
            withProse,
            content: "Write migration script",
            sectionHeader: "Action Items",
            asTask: true
        )
        #expect(withTask.contains("## Action Items\n- [ ] Write migration script\n"))

        let appendExisting = ChecklistParser.appendToNote(
            withTask,
            content: "Verify rollback",
            sectionHeader: "action items",
            asTask: true
        )
        #expect(appendExisting.contains("## Action Items\n- [ ] Write migration script\n- [ ] Verify rollback\n"))

        let plainAppend = ChecklistParser.appendToNote(
            "# Notes\nLine 1\n",
            content: "Paragraph 2",
            sectionHeader: nil,
            asTask: false
        )
        #expect(plainAppend == "# Notes\nLine 1\n\nParagraph 2\n")
    }

    @Test func extractsUniqueHeadingsIgnoringCodeBlocks() {
        let md = """
        # Top
        ## Tasks
        ```bash
        # Not a heading
        ```
        ## tasks
        ### Details
        """
        let headings = ChecklistParser.extractHeadings(md)
        #expect(headings == ["Top", "Tasks", "Details"])
    }
}

struct MarkdownBlockParserTests {
    @Test func parsesRichNoteKingMarkdownBlocks() {
        let md = """
        # H1
        #### H4
        - [ ] Check item
        - Bullet item
        > Quote line
        ---
        | Col A | Col B |
        | --- | --- |
        | 1 | 2 |
        ```swift
        let x = 1
        ```
        """
        let checklist = ChecklistParser.parseItems(md)
        let blocks = MarkdownBlockParser.parse(md, checklistItems: checklist)

        #expect(blocks.contains { if case .heading(_, 1, "H1") = $0 { return true }; return false })
        #expect(blocks.contains { if case .heading(_, 4, "H4") = $0 { return true }; return false })
        #expect(blocks.contains { if case .checklist = $0 { return true }; return false })
        #expect(blocks.contains { if case .bullet(_, "", "Bullet item") = $0 { return true }; return false })
        #expect(blocks.contains { if case .blockquote(_, "Quote line") = $0 { return true }; return false })
        #expect(blocks.contains { if case .horizontalRule = $0 { return true }; return false })
        #expect(blocks.contains { if case .tableRow(_, ["Col A", "Col B"], false, true) = $0 { return true }; return false })
        #expect(blocks.contains { if case .tableRow(_, ["---", "---"], true, false) = $0 { return true }; return false })
        #expect(blocks.contains { if case .tableRow(_, ["1", "2"], false, false) = $0 { return true }; return false })
        #expect(blocks.contains { if case .codeBlock(_, "swift", "let x = 1") = $0 { return true }; return false })
    }
}

struct FormattingTests {
    @Test func countsWordsAndLines() {
        #expect(Formatting.wordAndLineCount("").words == 0)
        #expect(Formatting.wordAndLineCount("").lines == 0)
        let counts = Formatting.wordAndLineCount("# Hello World\nSecond line")
        #expect(counts.words == 5)
        #expect(counts.lines == 2)
    }

    @Test func formatsByteSizes() {
        #expect(!Formatting.byteSize(1024).isEmpty)
    }
}

struct NoteKingModelsTests {
    @Test func encodesNoteInputProjectIDModes() throws {
        let encoder = JSONEncoder()

        let omitted = try JSONSerialization.jsonObject(
            with: encoder.encode(NoteInput(title: "A", body: "body", projectID: .omit))
        ) as! [String: Any]
        #expect(omitted["project_id"] == nil)

        let nulled = try JSONSerialization.jsonObject(
            with: encoder.encode(NoteInput(title: "A", projectID: .null))
        ) as! [String: Any]
        #expect(nulled["project_id"] is NSNull)

        let valued = try JSONSerialization.jsonObject(
            with: encoder.encode(NoteInput(title: "A", projectID: .value(7)))
        ) as! [String: Any]
        #expect(valued["project_id"] as? Int == 7)
    }

    @Test func sortsStandardAndPinnedNotesDifferently() {
        let notes = [
            Note(id: 1, title: "beta", pinned: false),
            Note(id: 2, title: "Charlie", pinned: true, pinnedPosition: 2),
            Note(id: 3, title: "Alpha", pinned: true, pinnedPosition: 1)
        ]

        let standard = NoteSorting.sortedStandard(notes)
        #expect(standard.map(\.id) == [3, 2, 1])

        let pinnedOnly = notes.filter(\.pinned)
        let byPos = NoteSorting.sortedPinned(pinnedOnly)
        #expect(byPos.map(\.id) == [3, 2])
    }
}

private final class MockURLProtocol: URLProtocol, @unchecked Sendable {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

@Suite(.serialized)
struct NoteKingAPIClientTests {
    private func makeClient() -> NoteKingAPIClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return NoteKingAPIClient(baseURL: "http://localhost:3009", session: URLSession(configuration: config))
    }

    @Test func sendsUnauthenticatedRequestsAndPaginatesNotes() async throws {
        var callCount = 0
        MockURLProtocol.handler = { request in
            #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
            callCount += 1
            let body: String
            if callCount == 1 {
                body = """
                {"notes":[{"id":1,"title":"One","pinned":false,"attachments_count":0}],"meta":{"limit":100,"offset":0,"total_count":2}}
                """
            } else {
                body = """
                {"notes":[{"id":2,"title":"Two","pinned":true,"attachments_count":1}],"meta":{"limit":100,"offset":1,"total_count":2}}
                """
            }
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(body.utf8))
        }

        let notes = try await makeClient().listNotes()
        #expect(notes.map(\.id) == [1, 2])
        #expect(callCount == 2)
    }

    @Test func parsesAPIErrorDetails() async {
        MockURLProtocol.handler = { request in
            let body = #"{"error":"Validation failed","details":["Title can't be blank"]}"#
            let response = HTTPURLResponse(url: request.url!, statusCode: 422, httpVersion: nil, headerFields: nil)!
            return (response, Data(body.utf8))
        }

        await #expect(throws: NoteKingAPIError.self) {
            _ = try await makeClient().getStats()
        }
    }

    @Test func uploadsMultipartFilesUsingFilesArrayField() async throws {
        var capturedBody = ""
        MockURLProtocol.handler = { request in
            #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
            let streamData = readBody(from: request)
            capturedBody = String(data: streamData, encoding: .utf8) ?? ""
            let body = #"{"status":"ok","attachments":[{"id":9,"filename":"note.txt","byte_size":5,"url":"/files/9"}]}"#
            let response = HTTPURLResponse(url: request.url!, statusCode: 201, httpVersion: nil, headerFields: nil)!
            return (response, Data(body.utf8))
        }

        let uploads = [UploadFile(filename: "note.txt", contentType: "text/plain", data: Data("hello".utf8))]
        let attachments = try await makeClient().uploadAttachments(noteID: 42, files: uploads)
        #expect(attachments.count == 1)
        #expect(capturedBody.contains("name=\"files[]\"; filename=\"note.txt\""))
    }

    private func readBody(from request: URLRequest) -> Data {
        if let body = request.httpBody {
            return body
        }
        guard let stream = request.httpBodyStream else {
            return Data()
        }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 1024)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let count = stream.read(buffer, maxLength: 1024)
            if count > 0 {
                data.append(buffer, count: count)
            } else {
                break
            }
        }
        return data
    }
}
