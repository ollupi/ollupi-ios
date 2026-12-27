import SwiftUI
import OllupiProtocol

struct ConnectionView: View {
    @Environment(GatewayController.self) private var controller
    @State private var form: ConnectionSettings
    @State private var savedAddress: String
    @State private var validation = ""

    @State private var access: Bool
    @State private var confirmForget = false
    @State private var forgetting = false
    @FocusState private var focused: Field?
    private enum Field { case address, token, id, secret }
    private var busy: Bool { controller.state == .connecting }

    init() {
        let saved = ConnectionSettings.load()
        _form = State(initialValue: saved)
        _savedAddress = State(initialValue: saved.address)
        _access = State(initialValue: !saved.clientID.isEmpty)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    VStack(spacing: 12) {
                        HStack(spacing: 6) {
                            OllupiMark(size: 58)
                            OllupiWordmark(width: 122)
                        }
                        Text("连接你的服务器，继续桌面端的对话")
                            .font(.subheadline).foregroundStyle(Color.duskMuted)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.bottom, 6)

                    VStack(alignment: .leading, spacing: 0) {
                        field(.address, "服务器地址", icon: "globe") {
                            TextField("gateway.example.com", text: $form.address)
                                .keyboardType(.URL)
                                .textContentType(.URL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .focused($focused, equals: .address)
                                .submitLabel(.next).onSubmit { focused = .token }
                                .onChange(of: form.address) { _, new in
                                    if !savedAddress.isEmpty && new != savedAddress {
                                        form.token = ""
                                        form.clientID = ""
                                        form.secret = ""
                                        savedAddress = ""
                                    }
                                }
                        }
                        Divider().padding(.leading, 36)
                        field(.token, "用户令牌", icon: "key") {
                            HStack(spacing: 8) {
                                SecureField("输入网关令牌，包含身份后缀", text: $form.token)
                                    .textContentType(.password)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .focused($focused, equals: .token)
                                    .submitLabel(access ? .next : .done).onSubmit { focused = access ? .id : nil }
                                Button {
                                    if let pasted = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
                                       !pasted.isEmpty {
                                        form.token = pasted
                                    }
                                } label: {
                                    Text("粘贴")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Color.duskInk)
                                        .padding(.horizontal, 10)
                                        .frame(minHeight: 28)
                                        .background(Color.duskSurface, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        Divider().padding(.leading, 36)
                        Toggle(isOn: $access) {
                            HStack(spacing: 12) {
                                Image(systemName: "shield")
                                    .foregroundStyle(Color.duskMuted).frame(width: 24)
                                Text("Cloudflare Access").font(.subheadline.weight(.medium))
                            }
                        }
                        .tint(.duskInk)
                        .padding(.vertical, 13)
                        .accessibilityHint("仅在服务器启用 Access 时打开")
                        if access {
                            Divider().padding(.leading, 36)
                            field(.id, "Client ID", icon: "person.text.rectangle") {
                                TextField("输入 Client ID", text: $form.clientID)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .focused($focused, equals: .id).submitLabel(.next).onSubmit { focused = .secret }
                            }
                            Divider().padding(.leading, 36)
                            field(.secret, "Client Secret", icon: "lock") {
                                SecureField("输入 Client Secret", text: $form.secret)
                                    .textContentType(.password)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .focused($focused, equals: .secret).submitLabel(.done)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .foregroundStyle(Color.duskText)
                    .background(Color.duskCard, in: RoundedRectangle(cornerRadius: 24))
                    .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.duskInk.opacity(0.08)))
                    .disabled(busy)

                    if let message = validation.isEmpty ? controller.lastError : validation {
                        Label(message, systemImage: "exclamationmark.circle").font(.subheadline).foregroundStyle(.red)
                    }
                    VStack(spacing: 12) {
                        let ready = busy || (!form.address.isEmpty && !form.token.isEmpty)
                        Button {
                            focused = nil
                            if busy { Task { await controller.disconnect() } } else { connect() }
                        } label: {
                            HStack {
                                if busy { ProgressView().tint(.duskOnInk) }
                                Text(busy ? "正在连接 · 点击取消" : "连接服务器")
                                if !busy { Image(systemName: "arrow.right") }
                            }
                            .font(.headline)
                            .foregroundStyle(ready ? Color.duskOnInk : Color.duskMuted)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(ready ? Color.duskInk : Color.duskSurface, in: Capsule())
                            .overlay(Capsule().strokeBorder(ready ? Color.clear : Color.duskLine))
                        }
                        .buttonStyle(.plain)
                        .disabled(!ready)
                        Label("连接后，凭据会存入本机钥匙串", systemImage: "lock")
                            .font(.caption).foregroundStyle(Color.duskMuted)
                        if !savedAddress.isEmpty {
                            Button("忘记此服务器") { confirmForget = true }
                                .font(.subheadline).frame(minHeight: 44).disabled(busy)
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("连接步骤")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.duskMuted)
                            .padding(.bottom, 2)
                        guideStep(1, "在家可用局域网地址。有域名时，可用 Cloudflare Tunnel 在外面连接。")
                        guideStep(2, "填写服务器的 wss:// 地址和用户令牌。手机上的 localhost 指向手机自己。")
                        guideStep(3, "用和 Mac 相同的身份登录，打开同一工作区继续对话。")
                        Text("[局域网部署指南](https://ollupi.app/zh/operate/access) · [Cloudflare Tunnel 安全配置](https://ollupi.app/zh/operate/cloudflare-tunnel)")
                            .font(.subheadline)
                            .tint(.duskInk)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 8)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 20)
                .frame(maxWidth: 500)
                .frame(maxWidth: .infinity)
            }
            .toolbar(.hidden, for: .navigationBar)
            .defaultScrollAnchor(.center, for: .alignment)
            .scrollBounceBehavior(.basedOnSize)
            .background { DuskGround() }
            .scrollDismissesKeyboard(.interactively)
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { focused = nil }
                }
            }
            .disabled(forgetting)
            .confirmationDialog("删除当前连接的凭据、离线对话、媒体缓存和草稿？其他连接的数据会保留。", isPresented: $confirmForget, titleVisibility: .visible) {
                Button("忘记此服务器", role: .destructive) {
                    forgetting = true
                    Task {
                        defer { forgetting = false }
                        do {
                            try await ConnectionSettings.forget()
                            form = ConnectionSettings()
                            savedAddress = ""
                            access = false
                            validation = ""
                            controller.lastError = nil
                        } catch {
                            validation = "未能完全清除本机数据，请重试。"
                        }
                    }
                }
                Button("取消", role: .cancel) {}
            }
        }
    }

    private func guideStep(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            StepBadge(number: number)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Color.duskMuted)
                .lineSpacing(2.5)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func field<Content: View>(_ field: Field, _ title: String, icon: String,
                                      @ViewBuilder content: () -> Content) -> some View {
        let tint = focused == field ? Color.duskInk : Color.duskMuted
        return HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(tint).frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(tint)
                    .accessibilityHidden(true)
                content().accessibilityLabel(title).frame(minHeight: 24)
            }
        }
        .padding(.vertical, 13)
        .contentShape(Rectangle())
        .onTapGesture { focused = field }
    }

    private func connect() {
        validation = ""
        guard let url = try? gatewayWebSocketURL(from: form.address) else {
            validation = "请输入有效的 wss:// 或 https:// 地址。仅本机允许 ws://。"
            return
        }
        let trim: (String) -> String = { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let settings = ConnectionSettings(address: url.absoluteString, token: trim(form.token),
                                          clientID: access ? trim(form.clientID) : "", secret: access ? trim(form.secret) : "")
        guard !access || (!settings.clientID.isEmpty && !settings.secret.isEmpty) else {
            validation = "Access Client ID 和 Secret 需要成对填写。"
            return
        }
        controller.connect(url: url, settings: settings)
    }
}
