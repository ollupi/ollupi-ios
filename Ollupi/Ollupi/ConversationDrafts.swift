import Foundation
import Observation
import OllupiProtocol

/// One instance per visit to a server and account. Network retries keep it alive.
@Observable @MainActor
final class ConversationDrafts {
    enum Target: Hashable {
        case new(workspace: String?)
        case thread(String)
        case agent

        var key: String {
            switch self {
            case .new(let workspace): workspace.map { "__draft__:" + $0 } ?? "__draft__"
            case .thread(let id): id
            case .agent: "__agent__"
            }
        }
    }

    struct Submission {
        let id: String
        let text: String
        let connection: String?
    }

    private var texts: [String: String] = [:]
    private var pending: [Target: Submission] = [:]
    private var sending: Set<Target> = []
    private var cache: ConversationCache?
    private var saveTask: Task<Void, Never>?
    private var revision = 0
    private var savedRevision = 0
    private(set) var error: String?

    subscript(_ target: Target) -> String {
        get { texts[target.key] ?? "" }
        set {
            texts[target.key] = newValue
            revision += 1
            saveTask?.cancel()
            saveTask = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
                await self?.flush()
            }
        }
    }

    func isSending(_ target: Target) -> Bool { sending.contains(target) }

    func begin(_ target: Target, connection: String?) -> Submission? {
        let text = self[target].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, sending.insert(target).inserted else { return nil }
        if let previous = pending[target], previous.text == text, previous.connection == connection {
            return previous
        }
        let request = Submission(id: UUID().uuidString.lowercased(), text: text, connection: connection)
        pending[target] = request
        return request
    }

    func finish(_ target: Target, request: Submission, confirmed: Bool) {
        guard pending[target]?.id == request.id else { return }
        sending.remove(target)
        guard confirmed else { return }
        pending[target] = nil
        if self[target].trimmingCharacters(in: .whitespacesAndNewlines) == request.text {
            self[target] = ""
        }
    }

    func forget(_ id: String) {
        let target = Target.thread(id)
        pending[target] = nil
        sending.remove(target)
        self[target] = ""
    }

    func restore(from cache: ConversationCache) async {
        let saved = await cache.drafts()
        guard !Task.isCancelled else { return }
        if let saved {
            texts.merge(saved.threads) { local, _ in local }
            if texts[Target.agent.key] == nil { texts[Target.agent.key] = saved.agent }
        }
        self.cache = cache
        await flush()
    }

    func flush() async {
        guard let cache, revision > savedRevision else { return }
        let version = revision
        let threads = texts.filter { $0.key != Target.agent.key && !$0.value.isEmpty }
        do {
            try await cache.save(.init(agent: self[.agent], threads: threads))
            savedRevision = max(savedRevision, version)
            error = nil
        } catch { self.error = "草稿写入失败" }
    }
}
