import Foundation
import OllupiProtocol

private actor Fixture: GatewayTransport {
    let (frames, writer) = AsyncStream.makeStream(of: Data.self)
    var calls: [String] = []
    var round = 1

    func nextRound() { round += 1; calls = [] }
    func send(_ data: Data) async throws {
        typealias Object = [String: Any]
        let request = try JSONSerialization.jsonObject(with: data) as! Object
        guard let id = request["id"] else { return }
        let params = request["params"] as? Object ?? [:]
        let date = "2026-12-13T00:00:00.123456789Z"
        let previous = "2025-12-13T00:00:00.123456789Z"
        let settings: Object = ["permissions": Object()]
        func thread(_ name: String) -> Object {
            ["id": name, "workspaceId": "w", "settings": settings, "title": name,
             "createdAt": previous, "updatedAt": name == "old" && round == 3 ? "2026-12-14T00:00:00Z" : name == "new" ? date : previous, "status": "idle"]
        }
        let result: Object
        switch request["method"] as! String {
        case "initialize":
            result = ["serverInfo": ["name": "fixture", "version": "1"], "protocolSha256": "test"]
        case "model/list": return // A stale connection with no response.
        case "workspace/list":
            result = ["seq": 1, "data": ["other","legacy","w"].map { name -> Object in
                ["id": name, "name": name, "kind": name == "legacy" ? "radar" : "project", "environmentId": "e", "providers": Object(),
                 "rootPath": "/", "settings": settings, "createdAt": previous, "updatedAt": name == "w" ? previous : date]
            }]
        case "thread/list":
            let workspace = params["workspaceId"] as! String
            let archive = params["archived"] as! Bool
            let after = params["after"] as? Object
            calls.append(archive ? "archive/" + workspace : after == nil ? workspace : "tail")
            if workspace == "w" && !archive {
                if round == 3 {
                    result = ["seq": 6, "hasMore": false, "data": [thread("old"), thread("new")]]
                } else if let after {
                    precondition(after["id"] as? String == "old" && after["updatedAt"] as? String == previous)
                    if round == 2 {
                        result = ["seq": 1, "hasMore": true, "data": []] // Incomplete, must retain tail.
                    } else {
                        result = ["seq": 1, "hasMore": false, "data": [thread("tail")]]
                    }
                } else {
                    precondition(params["limit"] as? Int == 20)
                    result = ["seq": 1, "hasMore": true, "data": [thread("new"), thread("old")]]
                }
            } else {
                result = ["seq": 1, "hasMore": false, "data": []]
            }
        case "thread/read":
            let name = params["threadId"] as! String
            calls.append("read/" + name)
            result = ["seq": round == 3 ? 6 : 5, "thread": thread(name), "items": [], "turns": [], "hasMore": false]
        default: fatalError("Unexpected RPC")
        }
        writer.yield(try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": id, "result": result]))
    }
    func receive() async throws -> Data {
        for await frame in frames { return frame }
        throw GatewayError.transportClosed
    }
    func close(code: CloseCode, reason: String) { writer.finish() }
}

@main struct SyncTest {
    @MainActor static func checkInboxAndStreaming() {
        let list = ThreadListStore()
        let now = Date()
        let settings = PermissionSettings(permissions: .init())
        list.upsertWorkspace(.init(createdAt: now, environmentId: "e", id: "w", kind: .project,
                                   name: "Design", providers: .init(), rootPath: "/", settings: settings, updatedAt: now))
        for (id, status, days) in [("waiting", ThreadStatus.waitingOnApproval, 5), ("active", .active, 0),
                                  ("today", .idle, 0), ("yesterday", .idle, 1), ("older", .idle, 7),
                                  ("hub", .waitingOnUserInput, 0), ("other", .waitingOnClient, 0)] {
            let date = Calendar.current.date(byAdding: .day, value: -days, to: now)!
            list.upsert(.init(createdAt: date, id: id, role: id == "hub" ? .hubMainAgent : nil,
                              settings: settings, status: status, title: id, updatedAt: date,
                              workspaceId: id == "other" ? "other" : "w"))
        }
        precondition(list.waitingCount == 2)
        let groups = list.inbox(matching: "design").sections
        precondition(ThreadListStore.Grouping.allCases.flatMap { groups[$0, default: []].map(\.id) }
                     == ["waiting", "active", "today", "yesterday", "older"])
        precondition(list.inbox(matching: " TODAY ").sections[.today]?.count == 1)
        list.select("other", client: nil)
        precondition(list.inbox(matching: "design").sections.isEmpty)
        precondition(list.inbox(matching: "").sections[.waiting]?.first?.id == "other")

        let detail = ThreadDetailStore()
        func append(_ text: String, offset: Int) {
            detail.apply(delta: .init(delta: text, itemId: "reply", offset: offset,
                                     threadId: "t", turnId: "r", type: .agentMessage))
        }
        append("你好🌙", offset: 0)
        append("🌙！", offset: 2)
        append("！", offset: 4)
        precondition(detail.items.count == 1 && detail.items.first?.text == "你好🌙！")
        print("Inbox grouping, workspace search, badges and streamed text passed")
    }

    @MainActor static func checkRequests() async throws {
        let client = GatewayClient()
        try await client.connect(transport: WebSocketTransport(url: gatewayWebSocketURL(from: "ws://127.0.0.1:49381"),
            token: "fixture-token", clientID: "fixture-id", secret: "fixture-secret"))
        _ = try await client.threadResume(threadId: "t")
        let old = PendingRequests(client: client)
        for _ in 0..<100 {
            await old.refresh()
            if old.approval(for: "t") != nil && old.input(for: "t") != nil { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        guard let approval = old.approval(for: "t"), let input = old.input(for: "t") else {
            fatalError("Expected pending approval and question")
        }
        old.stop()
        await old.respond(to: approval, decision: .decline)
        await old.respond(to: input, skipped: true)
        let live = PendingRequests(client: client)
        await live.refresh()
        precondition(live.approval(for: "t") != nil && live.input(for: "t") != nil)
        await live.respond(to: approval, decision: .decline)
        await live.respond(to: input, answers: ["q1": UserInputAnswer(answers: ["yes"])])
        await live.refresh()
        precondition(live.approval(for: "t") == nil && live.input(for: "t") == nil)
        live.stop()
        await client.close()
        print("Pending approvals and questions stop with their connection")
    }

    @MainActor static func checkDrafts(folder: URL) async throws {
        let a = ConversationDrafts.Target.new(workspace: "a")
        let b = ConversationDrafts.Target.new(workspace: "b")
        let cache = try ConversationCache(key: "drafts", folder: folder)
        try await cache.save(.init(agent: "agent", threads: ["__draft__": "before upgrade", "t": "reply"]))
        let drafts = ConversationDrafts()
        await drafts.restore(from: cache)
        precondition(drafts[.new(workspace: nil)] == "before upgrade" && drafts[a].isEmpty)
        drafts[a] = "first"
        let original = drafts.begin(a, connection: "model")!
        precondition(drafts.begin(a, connection: nil) == nil)
        drafts.finish(a, request: original, confirmed: false)
        drafts[b] = "first"
        let other = drafts.begin(b, connection: "model")!
        precondition(other.id != original.id)
        let retry = drafts.begin(a, connection: "model")!
        precondition(retry.id == original.id)
        drafts[a] = "new edit"
        drafts.finish(a, request: retry, confirmed: true)
        drafts.finish(b, request: other, confirmed: true)
        drafts.forget("t")
        await drafts.flush()
        let restored = ConversationDrafts()
        await restored.restore(from: cache)
        precondition(restored[a] == "new edit" && restored[b].isEmpty)
        precondition(restored[.thread("t")].isEmpty && restored[.agent] == "agent")
        let isolated = ConversationDrafts()
        await isolated.restore(from: try ConversationCache(key: "second", folder: folder))
        precondition(isolated[a].isEmpty && isolated[.agent].isEmpty)
        print("Workspace drafts, identity isolation, retry IDs and edits during send passed")
    }

    static func checkPages() {
        var index = ThreadIndex()
        let now = Date()
        var row = ThreadRow(createdAt: now, id: "t", settings: .init(permissions: .init()),
                            status: .idle, title: "old", updatedAt: now, workspaceId: "w")
        let original = row
        row.title = "renamed"
        precondition(index.accept(.init(seq: 5, thread: row, threadId: row.id)))
        index.upsert(row)
        index.beginScan()
        index.apply([original], seq: 4, workspace: "w", archived: false, complete: ["t"])
        precondition(index.threads.first?.title == "renamed")
        precondition(!index.accept(.init(seq: 3, threadId: row.id)))
        row.archivedAt = .string("2026-12-27T00:00:00Z")
        index.apply([row], seq: 6, workspace: "w", archived: true, complete: ["t"])
        index.apply([row], seq: 6, workspace: "w", archived: true, complete: ["t"])
        precondition(index.archived == [row] && index.threads.isEmpty)
        precondition(index.accept(.init(seq: 7, threadId: row.id)))
        index.remove(row.id)
        index.apply([row], seq: 6, workspace: "w", archived: true, complete: ["t"])
        precondition(index.archived.isEmpty)
        precondition(ReplyMarkdown.parse("![Photo](asset.png)\n\n- hello") ==
                     [.media(alt: "Photo", source: "asset.png"), .unorderedItem("hello")])
        print("Page versions, archive, deletion and Markdown media passed")
    }

    @MainActor static func main() async throws {
        checkInboxAndStreaming()
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        checkPages()
        try await checkRequests()
        try await checkDrafts(folder: folder)
        let cache = try ConversationCache(key: "test", folder: folder)
        let client = GatewayClient()
        let fixture = Fixture()
        try await client.connect(transport: fixture)
        let list = ThreadListStore()
        list.allowHistory = true
        await list.prepare(cache)
        list.select("w", client: nil)
        for round in 1...2 {
            if round == 2 { await fixture.nextRound() }
            await list.reload(client: client)
            precondition(list.workspaces.map(\.id) == ["other", "w"])
            for _ in 0..<200 {
                if await fixture.calls.contains("archive/other"), await cache.page("tail") != nil { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            let calls = await fixture.calls
            print("Workspace sync", round, calls, list.error ?? "")
            precondition(calls.first == "w" && calls.contains("archive/other"))
            precondition(list.threads.map(\.id).sorted() == ["new","old","tail"])
            let reads = calls.filter { $0.hasPrefix("read/") }
            precondition(reads == (round == 1 ? ["read/new", "read/old", "read/tail"] : []), "Unexpected reads \(reads)")
            precondition((list.error == nil) == (round == 1))
        }
        try await Task.sleep(for: .milliseconds(250))
        let mirror = try ConversationCache(key: "test", folder: folder)
        let restored = ThreadListStore()
        await restored.prepare(mirror)
        precondition(restored.selectedWorkspaceId == "w" && restored.threads.count == 3)
        let detail = ThreadDetailStore()
        detail.storage = mirror
        await detail.load(client: nil, threadId: "new")
        precondition(detail.showingCache && detail.thread?.title == "new")
        let page = await cache.page("new")!
        try await cache.save(page, before: 42)
        try await cache.save(ThreadPageResult(hasMore: false, items: [], seq: 1, thread: page.thread, turns: []))
        let current = await mirror.page("new")
        let older = await mirror.page("new", before: 42)
        precondition(current?.seq == 5 && older?.seq == 5)
        try await cache.save(.init(agent: "a", threads: ["new": "draft"]))
        let draft = await mirror.drafts()
        let isolated = try ConversationCache(key: "another", folder: folder)
        let other = await isolated.snapshot()
        precondition(draft?.threads["new"] == "draft" && other == nil)
        await fixture.nextRound()
        await list.reload(client: client)
        for _ in 0..<200 {
            if await cache.page("tail") == nil { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        let updated = await fixture.calls.filter { $0.hasPrefix("read/") }
        let deleted = await cache.page("tail")
        precondition(updated == ["read/old"] && deleted == nil && list.threads.first?.id == "old")
        try await mirror.remove("new")
        let removed = await cache.page("new", before: 42)
        precondition(removed == nil)
        do {
            try await client.probe(timeout: .milliseconds(35))
            fatalError("Silent gateway reported healthy")
        } catch let error as URLError { precondition(error.code == .timedOut) }
        await client.close()
        let session = GatewaySession { Fixture() }
        await session.start()
        var states = session.states.makeAsyncIterator()
        guard await states.next() == .connecting, case .connected = await states.next(),
              let original = await session.currentClient() else { fatalError("Handshake failed") }
        await original.close()
        guard await states.next() == .reconnecting(attempt: 1), await states.next() == .connecting,
              case .connected = await states.next(), let replacement = await session.currentClient(),
              replacement !== original else { fatalError("Reconnect failed") }
        await session.stop()
        print("Offline restore, isolation, pagination, update, deletion, probe timeout and reconnect passed")
    }
}
