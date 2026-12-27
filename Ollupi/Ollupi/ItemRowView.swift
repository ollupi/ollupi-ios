import SwiftUI
import OllupiProtocol

/// Renders one item row; the store has already merged delta text into
/// `item.text`.
struct ItemRowView: View {
    let item: ItemRow
    let isAgent: Bool
    var workspaceID: String? = nil
    var environmentID: String? = nil
    var threadID: String? = nil

    var body: some View {
        Group {
            switch item.type {
            case .userMessage:
                VStack(alignment: .trailing, spacing: 6) {
                    if item.sentByThreadId != nil {
                        Label {
                            Text("Super Agent 代你发来")
                        } icon: {
                            OllupiMark(size: 18)
                        }
                        .font(.caption).foregroundStyle(Color.duskInk)
                    }
                    ForEach(item.attachments ?? [], id: \.id) { file in
                        if file.kind == "image" || file.mimeType.hasPrefix("video/") {
                            WorkspaceMediaView(alt: file.name, source: file.name, workspaceID: workspaceID,
                                               threadID: threadID, attachmentID: file.id)
                        }
                    }
                    bubble(text: item.text ?? "", isUser: true)
                }
            case .agentMessage:
                bubble(text: item.text ?? "", isUser: false)
            case .agentReport:
                AgentReportRow(item: item)
            case .reasoning, .contextCompaction, .memoryContext:
                EmptyView()
            case .toolCall:
                if let approval = item.approval, approval.decision == nil {
                    systemNotice(icon: "hand.raised", text: "等待审批", tint: .secondary)
                } else if item.input?.answered == false {
                    systemNotice(icon: "questionmark.bubble", text: "等待回答", tint: .secondary)
                } else if let client = item.client {
                    systemNotice(icon: "desktopcomputer", text: "等待设备响应 · \(client.deviceName)", tint: .secondary)
                }
            case .error:
                systemNotice(
                    icon: "exclamationmark.triangle.fill",
                    text: item.text ?? item.error ?? "执行出错",
                    tint: .red
                )
            case .notice:
                systemNotice(icon: "info.circle", text: item.text ?? "", tint: .secondary)
            }
        }
    }

    // swift-mark: blocks

    @ViewBuilder
    private func bubble(text: String, isUser: Bool) -> some View {
        if !text.isEmpty {
            if isUser {
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(Color.duskText)
                    .textSelection(.enabled)
                    .lineSpacing(3.5)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.duskBubble, in: UnevenRoundedRectangle(
                        topLeadingRadius: 18, bottomLeadingRadius: 18, bottomTrailingRadius: 6, topTrailingRadius: 18))
                    .padding(.leading, 28)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    let parts = text.components(separatedBy: String(repeating: "\u{60}", count: 3))
                    ForEach(parts.indices, id: \.self) { index in
                        if index.isMultiple(of: 2) {
                            let body = parts[index].trimmingCharacters(in: .newlines)
                            if !body.isEmpty {
                                ReplyText(text: body, workspaceID: workspaceID, environmentID: environmentID)
                            }
                        } else {
                            CodeBlock(source: parts[index])
                        }
                    }
                    HStack(spacing: 8) {
                        Text(item.startedAt, style: .time)
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(Color.duskMuted.opacity(0.8))
                        Spacer(minLength: 0)
                        CopyReply(text: text)
                    }
                    .padding(.top, -2)
                }
            }
        }
    }

    @ViewBuilder
    private func systemNotice(icon: String, text: String, tint: Color) -> some View {
        if !text.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption2)
                    .foregroundStyle(tint)
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(tint)
                    .textSelection(.enabled)
            }
        }
    }
}

struct ActivityFoldRow: View {
    let items: [ItemRow]
    @State private var expanded = false

    private var visibleSteps: [ItemRow] {
        items.filter { item in
            switch item.type {
            case .reasoning:
                item.status == .inProgress || !(item.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            case .agentMessage:
                !(item.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            case .toolCall:
                true
            default:
                false
            }
        }
    }

    private var isThinking: Bool {
        visibleSteps.contains { $0.status == .inProgress }
    }

    private var summaryTitle: String {
        let reasoningCount = visibleSteps.filter { $0.type == .reasoning }.count
        let toolCount = visibleSteps.filter { $0.type == .toolCall }.count
        if isThinking {
            if toolCount > 0 { return "正在处理 · 已执行 \(toolCount) 步" }
            return "思考中…"
        }
        var parts: [String] = []
        if reasoningCount > 0 { parts.append("思考") }
        if toolCount > 0 { parts.append("\(toolCount) 步操作") }
        if parts.isEmpty { return "推理过程" }
        return "查看\(parts.joined(separator: "与"))"
    }

    var body: some View {
        let steps = visibleSteps
        if !steps.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    withAnimation(.snappy(duration: 0.2)) { expanded.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.duskMuted.opacity(0.8))
                            .rotationEffect(.degrees(expanded ? 90 : 0))
                        if isThinking {
                            ProgressView().controlSize(.mini)
                        }
                        Text(summaryTitle)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.duskMuted)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 40)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(expanded ? "已展开" : "已折叠")

                if expanded {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(steps) { step in
                            stepRow(step)
                        }
                    }
                        .padding(.leading, 12)
                        .overlay(alignment: .leading) {
                            Rectangle()
                                .fill(Color.duskLine)
                                .frame(width: 1.5)
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }

    @ViewBuilder
    private func stepRow(_ step: ItemRow) -> some View {
        switch step.type {
        case .reasoning:
            if let text = step.text, !text.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Label(step.status == .inProgress ? "思考中" : "思考", systemImage: "lightbulb")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(Color.duskMuted.opacity(0.85))
                    Text(text)
                        .font(.caption)
                        .foregroundStyle(Color.duskMuted)
                        .lineSpacing(3)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        case .agentMessage:
            if let text = step.text, !text.isEmpty {
                Text(text)
                    .font(.caption)
                    .foregroundStyle(Color.duskMuted)
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .toolCall:
            HStack(spacing: 6) {
                Image(systemName: step.status == .failed ? "exclamationmark.triangle" : "wrench.and.screwdriver")
                    .font(.caption2)
                    .foregroundStyle(step.status == .failed ? Color.duskAccent : Color.duskMuted.opacity(0.8))
                Text(step.text?.isEmpty == false ? step.text! : "工具调用")
                    .font(.caption)
                    .foregroundStyle(step.status == .failed ? Color.duskAccent : Color.duskMuted)
                    .lineLimit(2)
            }
        default:
            EmptyView()
        }
    }
}

private struct AgentReportRow: View {
    let item: ItemRow
    @State private var expanded = false

    var body: some View {
        let failed = item.status == .failed
        let detailText = (item.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let title = failed ? "子任务失败" : "子任务报告"
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.snappy(duration: 0.2)) { expanded.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.duskMuted.opacity(0.8))
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                    Image(systemName: "cpu")
                        .font(.caption2)
                        .foregroundStyle(failed ? Color.duskAccent : Color.duskMuted)
                    Text(title)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(failed ? Color.duskAccent : Color.duskMuted)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 40)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(expanded ? "已展开" : "已折叠")

            if expanded {
                VStack(alignment: .leading, spacing: 6) {
                    if !detailText.isEmpty {
                        ReplyText(text: detailText)
                    }
                    if let error = item.error, !error.isEmpty {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(Color.duskAccent)
                            .textSelection(.enabled)
                    }
                }
                .padding(.leading, 12)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(Color.duskLine)
                        .frame(width: 1.5)
                }
            }
        }
    }
}

private struct CodeBlock: View {
    let source: String
    @State private var copied = false
    var body: some View {
        let lines = source.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        let code = lines.count == 2 ? String(lines[1]) : source
        let lang = lines.count == 2 ? String(lines[0]).trimmingCharacters(in: .whitespaces) : ""
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(spacing: 0) {
            HStack {
                Text(lang.isEmpty ? "代码" : lang)
                    .foregroundStyle(Color.duskMuted)
                    .lineLimit(1)
                Spacer()
                Button(copied ? "已复制" : "复制", systemImage: copied ? "checkmark" : "doc.on.doc") {
                    UIPasteboard.general.string = code
                    copied = true
                }
                .foregroundStyle(copied ? Color.duskInk : Color.duskMuted)
                .task(id: copied) {
                    if copied { try? await Task.sleep(for: .seconds(2)); copied = false }
                }
            }
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            Rectangle().fill(Color.duskLine).frame(height: 1)
            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(Color.duskText)
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
            }
        }
        .background(Color.duskSurface, in: shape)
        .overlay(shape.strokeBorder(Color.duskLine, lineWidth: 1))
    }
}

private struct CopyReply: View {
    let text: String
    @State private var copied = false
    var body: some View {
        Button {
            UIPasteboard.general.string = text
            copied = true
        } label: {
            Image(systemName: copied ? "checkmark" : "doc.on.doc")
                .font(.caption)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 44, height: 36)
                .contentShape(Rectangle())
        }.foregroundStyle(copied ? Color.duskInk : Color.secondary)
            .accessibilityLabel(copied ? "已复制" : "复制回答")
            .sensoryFeedback(.success, trigger: copied) { _, isCopied in isCopied }
            .task(id: copied) {
                guard copied else { return }
                try? await Task.sleep(for: .seconds(2))
                copied = false
            }
    }
}
