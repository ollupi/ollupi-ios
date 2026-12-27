import Foundation
import OllupiProtocol

/// The sidebar owns one version for each thread, including deleted threads.
/// A live update may be newer than one list page and older than the next.
struct ThreadIndex {
    private(set) var threads: [ThreadRow] = []
    private(set) var archived: [ThreadRow] = []
    private(set) var changed = Set<String>()
    private var versions: [String: Int] = [:]

    mutating func restore(_ rows: [ThreadRow]) {
        let saved = rows.filter { versions[$0.id] == nil && !changed.contains($0.id) }
        threads += saved.filter { !$0.isArchived }
        archived += saved.filter(\.isArchived)
        sortThreads()
    }

    mutating func beginScan() { changed.removeAll(keepingCapacity: true) }

    func hasVersion(_ id: String) -> Bool { versions[id] != nil }

    mutating func accept(_ change: ThreadChangedNotification) -> Bool {
        guard change.seq > (versions[change.threadId] ?? -1) else { return false }
        versions[change.threadId] = change.seq
        return true
    }

    mutating func apply(_ rows: [ThreadRow], seq: Int, workspace: String, archived isArchive: Bool,
                        complete seen: Set<String>?) {
        let fresh = rows.filter { seq >= (versions[$0.id] ?? -1) }
        let replaced = Set(fresh.map(\.id))
        for row in fresh { versions[row.id] = seq }
        let live = changed
        let known = versions
        func drop(_ row: ThreadRow) -> Bool {
            if replaced.contains(row.id) { return true }
            guard let seen, row.workspaceId == workspace, row.isArchived == isArchive else { return false }
            return !seen.contains(row.id) && !live.contains(row.id) && (known[row.id] ?? -1) <= seq
        }
        threads.removeAll(where: drop)
        archived.removeAll(where: drop)
        for row in fresh { append(row) }
        sortThreads()
    }

    mutating func upsert(_ row: ThreadRow) {
        remove(row.id)
        append(row)
        sortThreads()
    }

    private mutating func append(_ row: ThreadRow) {
        guard row.hubHistory != true, row.parentThreadId == nil else { return }
        if row.isArchived { archived.append(row) } else { threads.append(row) }
    }

    mutating func remove(_ id: String) {
        changed.insert(id)
        threads.removeAll { $0.id == id }
        archived.removeAll { $0.id == id }
    }

    mutating func removeWorkspace(_ id: String) {
        threads.removeAll { $0.workspaceId == id }
        archived.removeAll { $0.workspaceId == id }
    }

    private mutating func sortThreads() {
        func priority(_ status: ThreadStatus) -> Int {
            switch status {
            case .waitingOnApproval, .waitingOnUserInput, .waitingOnClient: 0
            case .active: 1
            case .idle: 2
            }
        }
        threads.sort { lhs, rhs in
            let a = priority(lhs.status), b = priority(rhs.status)
            if a != b { return a < b }
            if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt > rhs.updatedAt }
            if lhs.createdAt != rhs.createdAt { return lhs.createdAt > rhs.createdAt }
            return lhs.id > rhs.id
        }
    }
}

extension ThreadRow {
    var isArchived: Bool { archivedAt != nil && archivedAt != .null }
}
