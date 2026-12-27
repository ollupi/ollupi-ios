import CryptoKit
import Foundation

/// One disk budget across accounts. Neither paths nor credentials are used as filenames.
public actor MediaCache {
    public static let shared = MediaCache()
    public enum Failure: Error, Equatable { case oversized, invalidResponse, offline }
    private struct Metadata: Codable {
        var fetched: Date
        var size: Int
        var etag: String?
        var modified: String?
    }
    private let folder: URL
    private let budget: Int
    private let fm = FileManager.default
    private var pending: [URL: Task<URL, Error>] = [:]
    private var generations: [String: Int] = [:]
    private let session: URLSession

    init(folder: URL = URL.cachesDirectory.appending(path: "OllupiMedia"),
         budget: Int = 500 * 1024 * 1024, session: URLSession = URLSession(configuration: .ephemeral)) {
        self.folder = folder
        self.budget = budget
        self.session = session
    }

    public func forgetAll() throws {
        for url in pending.keys { generations[String(url.lastPathComponent.prefix(64)), default: 0] += 1 }
        pending.values.forEach { $0.cancel() }
        pending.removeAll()
        if fm.fileExists(atPath: folder.path) { try fm.removeItem(at: folder) }
    }

    private func prefix(_ scope: String) -> String {
        SHA256.hash(data: Data(scope.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func files(for scope: String) throws -> [URL] {
        let key = prefix(scope) + "-"
        guard fm.fileExists(atPath: folder.path) else { return [] }
        return try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])
            .filter { $0.lastPathComponent.hasPrefix(key) }
    }

    public func bytes(scope: String) throws -> Int {
        try files(for: scope).filter { $0.pathExtension != "json" }.reduce(0) {
            $0 + (try $1.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
        }
    }

    public func clear(scope: String) throws {
        let key = prefix(scope)
        generations[key, default: 0] += 1
        for url in pending.keys.filter({ $0.lastPathComponent.hasPrefix(key + "-") }) {
            pending.removeValue(forKey: url)?.cancel()
        }
        for file in try files(for: scope) { try fm.removeItem(at: file) }
    }

    public func file(for request: URLRequest, scope: String, offline: Bool,
                     immutable: Bool = false, fileExtension: String? = nil) async throws -> URL {
        guard let url = request.url else { throw URLError(.badURL) }
        let hash = SHA256.hash(data: Data((scope + "\n" + url.absoluteString).utf8))
        let key = prefix(scope)
        let name = key + "-" + hash.map { String(format: "%02x", $0) }.joined()
        let ext = (fileExtension ?? url.pathExtension).lowercased()
        let suffix = ["mp4", "m4v", "mov", "webm"].contains(ext) ? ext : "img"
        let dest = folder.appending(path: name + "." + suffix)
        let meta = dest.appendingPathExtension("json")
        let saved = try? JSONDecoder().decode(Metadata.self, from: Data(contentsOf: meta))
        let size = try? dest.resourceValues(forKeys: [.fileSizeKey]).fileSize
        let hit = saved.flatMap { $0.size == size ? $0 : nil }
        if hit != nil {
            try? fm.setAttributes([.modificationDate: Date()], ofItemAtPath: dest.path)
            if immutable || offline { return dest }
        }
        if offline { throw Failure.offline }
        if let task = pending[dest] { return try await task.value }
        let current = generations[key]
        let task = Task {
            try await self.load(request, dest: dest, meta: meta, hit: hit)
        }
        pending[dest] = task
        defer { if current == generations[key] { pending[dest] = nil } }
        return try await task.value
    }

    private func load(_ original: URLRequest, dest: URL, meta: URL, hit: Metadata?) async throws -> URL {
        var request = original
        request.cachePolicy = .reloadIgnoringLocalCacheData
        if let tag = hit?.etag {
            request.setValue(tag, forHTTPHeaderField: "If-None-Match")
        } else if let modified = hit?.modified {
            request.setValue(modified, forHTTPHeaderField: "If-Modified-Since")
        } else if let hit, Date().timeIntervalSince(hit.fetched) < 300 {
            // Gateways without validators can still report a changed length.
            var head = request
            head.httpMethod = "HEAD"
            head.timeoutInterval = 4
            guard let (_, response) = try? await session.data(for: head, delegate: DownloadLimit(budget)),
                  let http = response as? HTTPURLResponse else { return dest }
            if [401, 403, 404, 410].contains(http.statusCode) {
                remove(dest)
                throw Failure.invalidResponse
            }
            if http.statusCode != 200 || http.expectedContentLength < 0 || http.expectedContentLength == hit.size {
                return dest
            }
        }
        try Task.checkCancellation()
        let limit = DownloadLimit(budget)
        let temp: URL
        let response: URLResponse
        do {
            (temp, response) = try await session.download(for: request, delegate: limit)
        } catch {
            try Task.checkCancellation()
            if limit.exceeded {
                remove(dest)
                throw Failure.oversized
            }
            if let network = error as? URLError, hit != nil, fm.fileExists(atPath: dest.path),
               [.notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost, .cannotConnectToHost].contains(network.code) {
                return dest
            }
            throw error
        }
        defer { try? fm.removeItem(at: temp) }
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse else { throw Failure.invalidResponse }
        if http.statusCode == 304, hit != nil, fm.fileExists(atPath: dest.path) { return dest }
        guard http.statusCode == 200 else {
            if [401, 403, 404, 410].contains(http.statusCode) { remove(dest) }
            throw Failure.invalidResponse
        }
        guard let size = try temp.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 0 else {
            throw Failure.invalidResponse
        }
        guard size <= budget else {
            remove(dest)
            throw Failure.oversized
        }
        let info = Metadata(fetched: Date(), size: size, etag: http.value(forHTTPHeaderField: "ETag"),
                            modified: http.value(forHTTPHeaderField: "Last-Modified"))
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        #if os(iOS)
        try fm.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: temp.path)
        #endif
        remove(dest)
        try trim(reserving: size)
        try fm.moveItem(at: temp, to: dest)
        try fm.setAttributes([.modificationDate: Date()], ofItemAtPath: dest.path)
        #if os(iOS)
        try JSONEncoder().encode(info).write(to: meta, options: [.atomic, .completeFileProtection])
        #else
        try JSONEncoder().encode(info).write(to: meta, options: .atomic)
        #endif
        return dest
    }

    private func remove(_ url: URL) {
        try? fm.removeItem(at: url)
        try? fm.removeItem(at: url.appendingPathExtension("json"))
    }

    private func trim(reserving size: Int) throws {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        let files = try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))
        var entries: [(url: URL, size: Int, used: Date)] = []
        var total = size
        for file in files where file.pathExtension != "json" {
            guard let values = try? file.resourceValues(forKeys: keys), let bytes = values.fileSize else { continue }
            total += bytes
            entries.append((file, bytes, values.contentModificationDate ?? .distantPast))
        }
        if total <= budget { return }
        for entry in entries.sorted(by: { $0.used < $1.used }) {
            remove(entry.url)
            total -= entry.size
            if total <= budget { break }
        }
    }
}

// Stop an oversized response even when the gateway omits Content-Length.
// AVPlayer can still stream it without keeping a second copy.
private final class DownloadLimit: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let budget: Int
    private let lock = NSLock()
    private var stopped = false
    var exceeded: Bool { lock.withLock { stopped } }
    init(_ budget: Int) { self.budget = budget }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        // Gateway credentials, including Access headers, must stay at the gateway.
        completionHandler(task.originalRequest?.value(forHTTPHeaderField: "Authorization") == nil ? request : nil)
    }
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {}
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        if max(totalBytesWritten, totalBytesExpectedToWrite) > budget {
            lock.withLock { stopped = true }
            downloadTask.cancel()
        }
    }
}
