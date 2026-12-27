import Foundation
import OllupiProtocol

extension GatewayController {
    func send(to target: ConversationDrafts.Target, in detail: ThreadDetailStore) async {
        let drafts = self.drafts
        guard let client, isConnected, let request = drafts.begin(target, connection: detail.chosenConnection) else { return }
        var confirmed = false
        defer { drafts.finish(target, request: request, confirmed: confirmed) }
        let start = ContinuousClock.now
        do {
            switch target {
            case .new(let workspace):
                let row = try await client.startConversation(workspaceID: workspace, id: request.id,
                                                             text: request.text, connection: request.connection)
                guard self.client === client else { return }
                confirmed = true
                sendMS = start.elapsedMS
                threadList.insertStarted(row)
                guard path.last == Self.draftThreadID, draftWorkspaceID == workspace else { return }
                path = [row.id]
                await detail.load(client: client, threadId: row.id)
            case .thread(let id):
                guard detail.threadId == id else { return }
                _ = try await client.turnStart(threadId: id, input: [UserInput(text: request.text, type: "text")],
                                               connection: request.connection, clientRequestId: request.id)
                guard self.client === client else { return }
                confirmed = true
                sendMS = start.elapsedMS
                if detail.threadId == id, detail.chosenConnection == request.connection { detail.chosenConnection = nil }
            case .agent:
                return
            }
        } catch {
            guard self.client === client else { return }
            lastError = "发送失败，草稿已保留：\(error.localizedDescription)"
        }
    }

    func sendToAgent() async -> Bool {
        let drafts = self.drafts
        guard let client, isConnected, let submission = drafts.begin(.agent, connection: nil) else { return false }
        let text = submission.text
        agentVersion += 1
        agentError = nil
        var confirmed = false
        defer { drafts.finish(.agent, request: submission, confirmed: confirmed) }
        do {
            let hub: WorkspaceRow
            if let existing = activeHub {
                hub = existing
            } else {
                hub = try await client.startHub()
                guard self.client === client else { return false }
                threadList.upsertWorkspace(hub)
            }
            guard hub.kind == .hub else { throw GatewayError.protocolError("服务器未提供 Super Agent 工作区") }
            // Retry the original operation even when an interrupted start has
            // since appeared in thread/list. Its UUID is the idempotency key.
            if agentRequest?.id != submission.id {
                let current = try await client.currentHubThread(workspaceID: hub.id)
                guard self.client === client else { return false }
                agentRequest = (submission.id, current)
            }
            guard let request = agentRequest else { return false }
            let row: ThreadRow
            if let current = request.thread {
                _ = try await client.turnStart(threadId: current.id, input: [UserInput(text: text, type: "text")],
                                               clientRequestId: request.id)
                row = current
            } else {
                row = try await client.startConversation(workspaceID: hub.id, id: request.id, text: text)
            }
            guard self.client === client else { return false }
            confirmed = true
            agentRequest = nil
            if row.hubHistory == true || (row.archivedAt != nil && row.archivedAt != .null) {
                agentDetail.reset()
                Task { await syncAgent() }
            } else {
                await openAgent(row.id)
            }
            return true
        } catch {
            guard self.client === client else { return false }
            agentError = "未能确认发送，草稿已保留。\(error.localizedDescription)"
            return false
        }
    }

    func interrupt(in threadDetail: ThreadDetailStore) async {
        guard let client, let threadId = threadDetail.threadId,
            let turn = threadDetail.activeTurn else { return }
        do {
            try await client.turnInterrupt(threadId: threadId, turnId: turn.id)
        } catch {
            guard self.client === client else { return }
            lastError = "Interrupt failed: \(error.localizedDescription)"
        }
    }
}
