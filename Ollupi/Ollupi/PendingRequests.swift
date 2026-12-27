import Foundation
import Observation
import OllupiProtocol

/// Request IDs are local to one socket. A sheet from an old socket cannot
/// answer an equally numbered request after reconnecting.
@MainActor @Observable
final class PendingRequests {
    private var approvals: [PendingApproval] = []
    private var inputs: [PendingUserInput] = []
    private var client: GatewayClient?
    private var poll: Task<Void, Never>?
    private var revision = 0
    private let report: (String) -> Void

    init(client: GatewayClient? = nil, report: @escaping (String) -> Void = { _ in }) {
        self.report = report
        self.client = client
        guard client != nil else { return }
        poll = Task { [weak self] in
            while !Task.isCancelled, self != nil {
                do { try await Task.sleep(for: .seconds(2)) } catch { break }
                await self?.refresh()
            }
        }
    }

    func stop() {
        poll?.cancel()
        poll = nil
        client = nil
        approvals = []
        inputs = []
    }

    func refresh() async {
        guard let client else { return }
        revision += 1
        let request = revision
        let (pending, questions) = await client.pendingRequests()
        guard self.client === client, revision == request else { return }
        approvals = pending
        inputs = questions
    }

    func approval(for id: String) -> PendingApproval? { approvals.first { $0.request.threadId == id } }
    func input(for id: String) -> PendingUserInput? { inputs.first { $0.request.threadId == id } }

    func respond(to approval: PendingApproval, decision: Decision) async {
        guard let client, approvals.contains(where: { $0.approvalId == approval.approvalId && $0.id == approval.id }) else { return }
        do {
            try await client.resolveApproval(approvalId: approval.approvalId, decision: decision)
            guard self.client === client else { return }
            revision += 1
            approvals.removeAll { $0.id == approval.id }
        } catch {
            if self.client === client { report("审批失败：\(error.localizedDescription)") }
        }
    }

    func respond(to input: PendingUserInput, answers: UserInputAnswers = [:], skipped: Bool = false) async {
        guard let client, inputs.contains(where: { $0.itemId == input.itemId && $0.id == input.id }) else { return }
        do {
            try await client.resolveUserInput(itemId: input.itemId, answers: answers, skipped: skipped)
            guard self.client === client else { return }
            revision += 1
            inputs.removeAll { $0.id == input.id }
        } catch {
            if self.client === client { report("提交回答失败：\(error.localizedDescription)") }
        }
    }
}

private extension GatewayClient {
    func pendingRequests() -> ([PendingApproval], [PendingUserInput]) {
        (currentApprovals(), currentUserInputs())
    }
}
