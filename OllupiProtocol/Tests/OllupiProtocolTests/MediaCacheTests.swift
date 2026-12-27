import Foundation
import Testing
@testable import OllupiProtocol

private final class MediaFixture: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let version = request.value(forHTTPHeaderField: "X-Version") ?? "1"
        let tag = "\"\(version)\""
        let status = version == "gone" ? 404 : request.value(forHTTPHeaderField: "If-None-Match") == tag ? 304 : 200
        let body = Data(("file" + version).utf8)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1",
                                       headerFields: ["ETag": tag, "Content-Length": String(status == 200 ? body.count : 0)])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if status == 200 { client?.urlProtocol(self, didLoad: body) }
        client?.urlProtocolDidFinishLoading(self)
    }
}

private func mediaCache(_ folder: URL) -> MediaCache {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [MediaFixture.self]
    return MediaCache(folder: folder, budget: 10, session: URLSession(configuration: config))
}

@Test func mediaRestoresOfflineAndRevalidates() async throws {
    let dir = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    var req = URLRequest(url: URL(string: "https://fixture.test/workspaces/one/files/out.mp4")!)
    let first = try await mediaCache(dir).file(for: req, scope: "a", offline: false)
    #expect(first.pathExtension == "mp4")
    let restarted = mediaCache(dir)
    #expect(try await restarted.file(for: req, scope: "a", offline: true) == first)
    await #expect(throws: MediaCache.Failure.offline) {
        try await restarted.file(for: req, scope: "b", offline: true)
    }
    #expect(try await restarted.file(for: req, scope: "a", offline: false) == first)
    req.setValue("2", forHTTPHeaderField: "X-Version")
    let replaced = try await restarted.file(for: req, scope: "a", offline: false)
    #expect(try Data(contentsOf: replaced) == Data("file2".utf8))
    req.setValue("gone", forHTTPHeaderField: "X-Version")
    await #expect(throws: MediaCache.Failure.invalidResponse) {
        try await restarted.file(for: req, scope: "a", offline: false)
    }
    #expect(!FileManager.default.fileExists(atPath: first.path))
}

@Test func mediaEvictsLeastRecentlyUsedAndForgets() async throws {
    let dir = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let cache = mediaCache(dir)
    let req = URLRequest(url: URL(string: "https://fixture.test/picture.png")!)
    let first = try await cache.file(for: req, scope: "a", offline: false)
    let second = try await cache.file(for: req, scope: "b", offline: false)
    try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1)], ofItemAtPath: second.path)
    _ = try await cache.file(for: req, scope: "a", offline: true)
    _ = try await cache.file(for: req, scope: "c", offline: false)
    #expect(FileManager.default.fileExists(atPath: first.path))
    #expect(!FileManager.default.fileExists(atPath: second.path))
    var large = req
    large.setValue("toolarge", forHTTPHeaderField: "X-Version")
    await #expect(throws: MediaCache.Failure.oversized) {
        try await cache.file(for: large, scope: "d", offline: false)
    }
    try await cache.clear(scope: "a")
    #expect(!FileManager.default.fileExists(atPath: first.path))
    #expect(try await cache.bytes(scope: "c") > 0)
}

@Test func clearingLocalCopiesPreservesDraftsAndOtherProfiles() async throws {
    let dir = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let cache = mediaCache(dir.appending(path: "media"))
    let req = URLRequest(url: URL(string: "https://fixture.test/photo.png")!)
    _ = try await cache.file(for: req, scope: "one", offline: false)
    _ = try await cache.file(for: req, scope: "two", offline: false)
    #expect(try await cache.bytes(scope: "one") == 5)
    try await cache.clear(scope: "one")
    #expect(try await cache.bytes(scope: "one") == 0)
    #expect(try await cache.bytes(scope: "two") == 5)

    let db = try ConversationCache(key: "one", folder: dir)
    try await db.save(ConversationCache.Drafts(agent: "draft", threads: [:]))
    try await db.save(ConversationCache.Snapshot(workspaces: [], threads: [], selected: "selected"))
    #expect(try await db.messageBytes() > 0)
    try await db.clearMessages()
    #expect(try await db.messageBytes() == 0)
    #expect(await db.snapshot() == nil)
    #expect(await db.drafts()?.agent == "draft")
}

@Test func forgettingOneConnectionPreservesOtherDrafts() async throws {
    let dir = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    for key in ["one", "two"] {
        let cache = try ConversationCache(key: key, folder: dir)
        try await cache.save(ConversationCache.Drafts(agent: key, threads: [:]))
    }
    try ConversationCache.forget(key: "one", folder: dir)
    try ConversationCache.forget(key: "one", folder: dir)
    let forgotten = try ConversationCache(key: "one", folder: dir)
    let kept = try ConversationCache(key: "two", folder: dir)
    #expect(await forgotten.drafts() == nil)
    #expect(await kept.drafts()?.agent == "two")
}
