# Ollupi iOS

Continue your [Ollupi Desktop](https://github.com/ollupi/ollupi-desktop) conversations on iPhone. Check active work across workspaces, read streaming replies optimized for small screens, and handle approvals while away from your desk.

[Install on iPhone](#install-on-iphone) · [中文安装指南](#iphone-自签安装) · [Try the simulator](#try-the-simulator) · [Connect](#connect-to-your-gateway) · [Development](#development)

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/home-dark.jpg">
    <img src="docs/screenshots/home-light.jpg" width="31%" alt="Super Agent home screen">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/inbox-dark.jpg">
    <img src="docs/screenshots/inbox-light.jpg" width="31%" alt="Conversation inbox">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/chat-dark.jpg">
    <img src="docs/screenshots/chat-light.jpg" width="31%" alt="Streaming chat screen">
  </picture>
</p>

## Install on iPhone

You need **iOS 27+** and a reachable [Ollupi gateway](https://github.com/0xfakeSpike/ollupi). The IPA is unsigned. You need a computer and your own Apple Account to install it. A free account works.

1. Download the **`-unsigned.ipa`** asset and `SHA256SUMS` from the [latest release](https://github.com/ollupi/ollupi-ios/releases/latest). Leave the IPA intact. [Verify the download](#verify-a-download) before signing.
2. Get [Sideloadly](https://sideloadly.io/) on macOS or Windows. This is a third-party tool that requires Apple sign-in. If you prefer to use only Apple tools, [build from source](#build-from-source).
3. Connect your unlocked iPhone by USB and trust the computer. Select your device in Sideloadly, drag in the IPA, enter your Apple Account and start installation.
4. If prompted, trust your own developer profile in **Settings → General → VPN & Device Management**. Enable **Settings → Privacy & Security → Developer Mode** and follow the restart prompts.
5. Open Ollupi and [connect to your gateway](#connect-to-your-gateway). For updates, sign the new IPA with the same account and bundle ID.

[Free profiles expire after seven days](https://developer.apple.com/help/account/basics/about-your-developer-account/). Refresh the signature before expiry or reinstall with the same account if the app stops opening.

### iPhone 自签安装

需要 **iOS 27 或更高版本**、一台 Mac 或 Windows 电脑和自己的 Apple 账户。免费账户即可，下载后需要签名才能安装。

1. 在电脑上打开[最新发布页](https://github.com/ollupi/ollupi-ios/releases/latest)，展开 **Assets**，下载文件名以 **`-unsigned.ipa`** 结尾的真机包和 `SHA256SUMS`。[校验文件](#verify-a-download)后保留 IPA 原文件，无需解压。
2. 从官网下载第三方工具 [Sideloadly](https://sideloadly.io/)。如果不想在第三方工具中登录 Apple 账户，可用 Mac 和 [Xcode 从源码安装](#build-from-source)。
3. 用数据线连接已解锁的 iPhone，按提示信任电脑。在 Sideloadly 中选择手机，拖入 IPA，填写自己的 Apple 账户，点击 **Start**，按提示完成验证。
4. 如系统提示，在「设置 → 通用 → VPN 与设备管理」中信任自己的开发者账户。进入「设置 → 隐私与安全性 → 开发者模式」，开启后按提示重启并确认。
5. 打开 Ollupi，填写[服务器地址和用户令牌](#connect-to-your-gateway)。**免费签名有效期为 7 天**，到期前请续签。过期打不开时，用同一账户和相同的应用标识重新签名安装。升级时用新版 IPA 重复安装步骤。

### Verify a download

Compare the SHA-256 hash with the line for the exact filename in `SHA256SUMS`. Run the command in your downloads folder, replacing the example filename as needed.

- macOS — `shasum -a 256 Ollupi-iOS-1.0.23-unsigned.ipa`
- Windows PowerShell — `Get-FileHash Ollupi-iOS-1.0.23-unsigned.ipa -Algorithm SHA256`

### Build from source

Requires Xcode with the **iOS 27 SDK**.

1. Clone this repository or download the [latest release source](https://github.com/ollupi/ollupi-ios/releases/latest).
2. Open `Ollupi/Ollupi.xcodeproj` in Xcode. The local `OllupiProtocol` Swift package resolves automatically.
3. Select the **Ollupi** target → **Signing & Capabilities** and choose your development team.
4. Connect your iPhone, select it as the run destination, and press **⌘R**.

## Try the simulator

Download the `arm64` iOS Simulator ZIP and `SHA256SUMS` from the [latest release](https://github.com/ollupi/ollupi-ios/releases/latest). Run these commands on Apple silicon with an iOS 27+ simulator booted. Adjust the version to match the download.

```sh
grep '  Ollupi-iOS-1\.0\.23-arm64-simulator\.zip$' SHA256SUMS | shasum -a 256 -c - &&
unzip Ollupi-iOS-1.0.23-arm64-simulator.zip &&
xcrun simctl install booted Ollupi.app &&
xcrun simctl launch booted ai.ollupi.ios
```

## Connect to your gateway

Choose how to reach your server from Mac and iPhone.

- At home without a public domain, [deploy Ollupi on your LAN](https://ollupi.app/operate/access) · [局域网部署指南](https://ollupi.app/zh/operate/access)
- At home and away, [secure your domain with Cloudflare Tunnel and Access](https://ollupi.app/operate/cloudflare-tunnel) · [Cloudflare Tunnel 安全配置](https://ollupi.app/zh/operate/cloudflare-tunnel)

1. Enter the same **gateway address (`服务器地址`)** and **user token (`用户令牌`)** used on Desktop (tap **粘贴** to paste from the clipboard).
2. If your gateway sits behind **Cloudflare Access**, enable the toggle and fill in both **Client ID** and **Client Secret**.
3. Tap **连接服务器**. Credentials are stored in the device Keychain.

Hostnames such as `gateway.example.com` default to `wss://`, and `https://` converts to `wss://`. Plain `ws://` is allowed only on loopback. On an iPhone, use a hostname the phone can reach rather than `localhost`.

## Features

- **Floating glass shell** — Three tabs (**对话** · **Super Agent** · **设置**), floating workspace pill with live connection status dot, a separate search button, top fade wash to prevent scroll overlap, and a detached bottom-right compose button.
- **Live Dusk Wolf** — The Super Agent tab draws the wolf from its 3D rig on-device. Tap to greet it, or drag over the wolf in Settings to turn its head. Settings also controls appearance and motion.
- **Draft-first new conversations** — Tapping compose opens a local draft immediately with workspace and model selectors above the composer. The thread is created on the gateway only after you send the first message.
- **Mobile-first reading & Markdown** — Compact Dusk typography (`15pt` body, Dynamic Type scaling), hanging-indent lists, styled blockquotes, dividers, horizontally scrollable tables, inline code pills, and compact code blocks.
- **Collapsed reasoning & activity** — Reasoning streams, tool calls, and subagent reports (`agentReport`) fold into single-line disclosures by default. Approvals and questions stay visible above the composer and never fold away.
- **Focused inbox** — Workspace labels appear only under **全部对话**. Inside a single workspace, idle threads collapse into crisp single-line rows with inline timestamps.
- **Offline cache & diagnostics** — Per-profile SQLite cache keeps conversations and drafts readable offline. **设置 → 网络诊断** reports connection, request, and send-ack latency without leaking message text or credentials.

## Development

The app uses **Swift 6**, **SwiftUI**, and the local [OllupiProtocol](OllupiProtocol/) package for WebSocket JSON-RPC.

| Area | Entry points |
| --- | --- |
| Design system & glass chrome | [DesignSystem.swift](Ollupi/Ollupi/DesignSystem.swift) |
| App shell & tabs | [OllupiApp.swift](Ollupi/Ollupi/OllupiApp.swift), [AppTabs.swift](Ollupi/Ollupi/AppTabs.swift), [DuskWolf.swift](Ollupi/Ollupi/DuskWolf.swift) |
| Connection & session | [ConnectionView.swift](Ollupi/Ollupi/ConnectionView.swift), [GatewayController.swift](Ollupi/Ollupi/GatewayController.swift) |
| Inbox, workspaces & settings | [ThreadListView.swift](Ollupi/Ollupi/ThreadListView.swift), [ThreadListStore.swift](Ollupi/Ollupi/ThreadListStore.swift), [SettingsTab.swift](Ollupi/Ollupi/SettingsTab.swift) |
| Chat, composer & Markdown | [ThreadDetailView.swift](Ollupi/Ollupi/ThreadDetailView.swift), [ItemRowView.swift](Ollupi/Ollupi/ItemRowView.swift), [ThreadDetailStore.swift](Ollupi/Ollupi/ThreadDetailStore.swift) |
| Approvals & questions | [ApprovalSheet.swift](Ollupi/Ollupi/ApprovalSheet.swift), [UserInputSheet.swift](Ollupi/Ollupi/UserInputSheet.swift) |

### Verify & build

```sh
# Fast typecheck (protocol + app)
bash Ollupi/verify-ios.sh

# Build simulator app bundle (outputs Ollupi/.build/Ollupi.app)
bash Ollupi/build-app-sim.sh

# Run Swift package tests & loopback integration tests
(cd OllupiProtocol && swift test)
bash Tests/run.sh
```

`Tests/run.sh` requires Go and a sibling `../ollupi` checkout. It uses synthetic credentials against a temporary loopback server.

### GitHub Releases

Run `scripts/build-release.sh` on a Mac with Xcode 27 to build the unsigned device IPA, arm64 simulator ZIP and `SHA256SUMS` in `.build/releases/v<version>/`. No Apple signing credentials are required.

To publish, update the marketing version and build number in both Xcode configurations, commit, then push a matching `vX.Y.Z` tag. [GitHub Actions](.github/workflows/release.yml) tests the protocol, checks the tag against the app version, builds both downloads and creates the release.

### Update the protocol

```sh
cp ../ollupi/gateway/protocol.schema.json contract/
cd OllupiProtocol
swift run OllupiProtocolCodegen ../contract/protocol.schema.json Sources/OllupiProtocol/Generated/Generated.swift
```

Update `protocolSHA256` in [Contract.swift](OllupiProtocol/Sources/OllupiProtocol/Contract.swift) to the digest printed by the generator.
