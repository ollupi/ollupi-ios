import SwiftUI

struct ConnectionDiagnostics: View {
    @Environment(GatewayController.self) private var controller
    @Environment(\.dismiss) private var dismiss
    private func ms(_ value: Int?) -> String { value.map { "\($0) ms" } ?? "暂无" }
    private var measurements: [(String,String)] {
        [
            ("网络", controller.networkType),
            ("建连与初始化", ms(controller.connectionMS)),
            ("网关往返", ms(controller.probeMS)),
            ("工作区列表", ms(controller.threadList.lastWorkspaceMS)),
            ("工作区首屏", ms(controller.threadList.lastListMS)),
            ("对话详情", ms(controller.threadDetail.lastLoadMS)),
            ("Super Agent", ms(controller.agentDetail.lastLoadMS)),
            ("发送确认", ms(controller.sendMS)),
            ("本次会话重连", "\(controller.reconnects) 次")
        ]
    }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(measurements, id: \.0) { name, value in
                        LabeledContent(name, value: value).monospacedDigit()
                    }
                    Button(controller.checking ? "检测中…" : "检测并刷新") { controller.verifyConnection() }
                        .disabled(controller.checking)
                } footer: {
                    Text("网关往返包含服务器处理时间。发送确认不含模型生成时间。")
                }
                Section("本地同步") {
                    LabeledContent("工作区", value: "\(controller.threadList.workspaces.count)")
                    LabeledContent("未归档对话", value: "\(controller.threadList.threads.count)")
                    if let error = controller.drafts.error ?? controller.threadList.cacheError ?? controller.threadDetail.cacheError ?? controller.agentDetail.cacheError {
                        Text(error).foregroundStyle(.red)
                    }
                    Text(controller.threadList.allowHistory ? "优先更新最近对话，空闲时补齐历史。" : "当前网络仅优先更新近期对话，旧消息按需加载。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("近期连接事件") {
                    ForEach(Array(controller.timeline.enumerated()), id: \.offset) { event in
                        Text(event.element).font(.footnote).monospacedDigit()
                    }
                    ShareLink(item: (measurements.map { $0.0 + " " + $0.1 } + controller.timeline).joined(separator: "\n")) {
                        Label("分享诊断记录", systemImage: "square.and.arrow.up")
                    }
                }
            }
            .scrollContentBackground(.hidden).background(Color.duskCanvas)
            .navigationTitle("网络诊断").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("完成") { dismiss() } }
        }
    }
}
