import SwiftUI

struct AgentHome: View {
    @Environment(GatewayController.self) private var controller
    @FocusState private var focused: Bool

    var body: some View {
        Group {
            if let id = controller.agentDetail.threadId {
                ThreadDetailView(threadID: id, detail: controller.agentDetail).id(id)
            } else {
                welcome
            }
        }
        .onChange(of: controller.drafts[.agent]) { _, text in
            if text.isEmpty && !controller.startingAgent && controller.agentDetail.threadId == nil {
                Task { await controller.syncAgent() }
            }
        }
    }

    private var welcome: some View {
        let drafts = controller.drafts
        return VStack(spacing: 0) {
            Spacer(minLength: 12)
            VStack(spacing: 16) {
                VStack(spacing: 6) {
                    if !focused { PlayfulWolf(size: 94) }
                    Text("今天想做点什么？")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Color.duskText)
                    Text("我可以帮你跟进各个工作区的任务。")
                        .font(.subheadline)
                        .foregroundStyle(Color.duskMuted)
                }
                .multilineTextAlignment(.center)
                VStack(spacing: 6) {
                    suggestion("汇总各项目的最新进展", "chart.bar")
                    suggestion("整理需要我确认的事项", "checklist")
                    suggestion("安排接下来的工作", "calendar")
                }
                .padding(.horizontal, 14)
            }
            .frame(maxWidth: 500)
            Spacer(minLength: 12)
            if let phase = controller.threadList.phase, phase == .workspaces {
                SyncHint(phase.rawValue).padding(.horizontal, 20)
            } else if let error = controller.threadList.error {
                HStack {
                    Text(error).font(.footnote).foregroundStyle(.red)
                    Button("重试") { Task { await controller.refresh() } }
                }.padding(.horizontal)
            }
            if let error = controller.agentError {
                Text(error).font(.footnote).foregroundStyle(.red).padding(.horizontal)
            }
            Composer(isAgent: true, focus: $focused, text: Binding(get: { drafts[.agent] }, set: { drafts[.agent] = $0 }), sending: controller.startingAgent, ready: controller.isConnected) {
                Task { _ = await controller.sendToAgent() }
            }
            .disabled(controller.startingAgent)
            .padding(.bottom, 10)
        }
        .background(Color.duskCanvas.ignoresSafeArea())
    }

    private func suggestion(_ title: String, _ icon: String) -> some View {
        Button {
            controller.drafts[.agent] = title
            focused = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.subheadline)
                    .foregroundStyle(Color.duskMuted)
                    .frame(width: 24)
                Text(title)
                    .foregroundStyle(Color.duskText)
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: "arrow.up.left")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.duskMuted.opacity(0.65))
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 42)
            .background(Color.duskSurface.opacity(0.75), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(controller.startingAgent || !controller.drafts[.agent].isEmpty)
    }
}
