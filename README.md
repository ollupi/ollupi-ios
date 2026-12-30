<img src="Ollupi/Ollupi/Assets.xcassets/AppIcon.appiconset/AppIcon.png" alt="Ollupi" width="88">

# Ollupi for iPhone

[中文说明](README.zh-CN.md) · [Download the latest IPA](https://github.com/ollupi/ollupi-ios/releases/latest) · [Installation guide](https://ollupi.app/iphone/) · [Development](docs/development.md)

Start a task on [Ollupi Desktop](https://github.com/ollupi/ollupi-desktop), then follow the reply, inspect an image or video, and approve the next action from your phone. You can also start a conversation on iPhone. Both clients use the same [Ollupi gateway](https://github.com/ollupi/ollupi) and profile to share history.

**Requires iOS 27 or later.** Sign the IPA on a Mac or Windows PC using your own Apple Account. A free account works for seven days at a time. The app also needs a reachable gateway and a user token.

## Install on iPhone

1. On your computer, open the [latest release](https://github.com/ollupi/ollupi-ios/releases/latest). Under **Assets**, download **`Ollupi-iOS-…-unsigned.ipa`** and **`SHA256SUMS`**. [Verify the file](#verify-a-download) and leave the IPA intact.
2. Install [Sideloadly](https://sideloadly.io/) for Mac or Windows. This third-party tool requires Apple sign-in. To use only Apple tools, [build from source](#build-from-source) on a Mac.
3. Connect your unlocked iPhone by USB and trust the computer. Select the phone in Sideloadly, drag in the IPA, enter your Apple Account and click **Start**.
4. If prompted, trust your own developer profile under **Settings → General → VPN & Device Management**. Enable **Settings → Privacy & Security → Developer Mode**, restart and confirm.
5. Launch Ollupi and [connect to your gateway](#connect-to-your-gateway).

**Renewals and updates.** [Free profiles expire after seven days](https://developer.apple.com/help/account/basics/about-your-developer-account/). Sign again before expiry, or reinstall if the app stops opening. Use the same account and bundle ID. To upgrade, repeat with the latest IPA. Save important drafts before uninstalling, as removing the app can erase local data.

### iPhone 自签安装

在 Mac 或 Windows 电脑上下载[最新版](https://github.com/ollupi/ollupi-ios/releases/latest)的 **`-unsigned.ipa`**，用自己的 Apple 账户签名安装。需要 iOS 27 或更高版本，免费签名有效期为 7 天。[中文安装与连接步骤](README.zh-CN.md#安装到-iphone) · [在线指南](https://ollupi.app/zh/iphone/)

### Verify a download

In the folder containing your download and `SHA256SUMS`, compare the SHA-256 hash with the entry for the same filename. Ignore letter case. If they differ, download again before signing.

- macOS Terminal — `shasum -a 256 Ollupi-iOS-*-unsigned.ipa`
- Windows PowerShell — `Get-FileHash .\Ollupi-iOS-*-unsigned.ipa -Algorithm SHA256`

## Connect to your gateway

Desktop’s **这台 Mac** (This Mac) runs locally by default. For cross-device conversations, connect both devices to a gateway the phone can reach. To keep tasks running when the Mac sleeps, the server, working files and execution environment must remain available elsewhere.

| Where you work | Setup |
| --- | --- |
| Home Wi-Fi | [Set up a LAN gateway and trust its certificate](https://ollupi.app/operate/access). Allow Local Network access on iPhone. |
| Wi-Fi and cellular | [Set up Cloudflare Tunnel and Access](https://ollupi.app/operate/cloudflare-tunnel) with a domain you control. |

1. Enter **服务器地址** (server address) and **用户令牌** (full user token, including the profile suffix). A hostname defaults to `wss://`. On your phone, `localhost` means the phone itself. Plain `ws://` works only on loopback.
2. If the gateway uses **Cloudflare Access**, turn it on and enter the phone’s **Client ID** and **Client Secret**. Tap **连接服务器**. The app saves credentials in Keychain.
3. In **对话** (Conversations), tap the workspace name at the top, choose the same workspace as on Mac and check the last reply. [Troubleshoot missing history](https://ollupi.app/app/clients).

## Using Ollupi

| Task | On your phone |
| --- | --- |
| Find a conversation | Search by title or workspace. Pending requests appear first. Pull down to refresh. |
| Start a task | Close search, tap the pencil at the bottom right, then choose a workspace and model. The first send creates the conversation on the server. |
| Review a reply | Read streaming Markdown, preview images and video, or expand tool calls and subagent reports. |
| Make a decision | Tap **查看审批** or **回答问题** above the composer. [Check the request and its target](https://ollupi.app/iphone/approvals) before approving. |
| Check several projects | Open **Super Agent** and ask which workspaces need a decision. |
| Recover after losing signal | Read cached conversations and edit drafts offline. Reconnect and check the last message before resending. **设置 → 网络诊断** shows connection and send times. [Offline guide](https://ollupi.app/iphone/offline) |

## Build from source

Open `Ollupi/Ollupi.xcodeproj` in Xcode with the iOS 27 SDK. The local [OllupiProtocol](OllupiProtocol/) package resolves automatically. Choose **Ollupi → Signing & Capabilities → Team** and select your team. If the bundle ID is taken, use a unique one. Select your connected iPhone and press **⌘R**.

## Try the simulator

On an Apple silicon Mac, boot an iOS 27+ simulator. Download **`-arm64-simulator.zip`** and **`SHA256SUMS`** from the [same release](https://github.com/ollupi/ollupi-ios/releases/latest) into an empty directory. Run these commands there. The simulator ZIP works only in Simulator.

```sh
grep -- '-arm64-simulator.zip$' SHA256SUMS | shasum -a 256 -c - &&
unzip Ollupi-iOS-*-arm64-simulator.zip &&
xcrun simctl install booted Ollupi.app &&
xcrun simctl launch booted ai.ollupi.ios
```

## Development

[Build, test and publish](docs/development.md) · [SwiftUI source](Ollupi/Ollupi/) · [Gateway protocol](OllupiProtocol/) · [Release workflow](.github/workflows/release.yml)

## License

Ollupi's iOS code and local `OllupiProtocol` package use the [MIT License](LICENSE). The [protocol schema](contract/protocol.schema.json) comes from the [engine](https://github.com/ollupi/ollupi/blob/main/LICENSE) and the Dusk artwork from [Ollupi Desktop](https://github.com/ollupi/ollupi-desktop/blob/main/LICENSE).

Apple frameworks and SDKs retain Apple's terms. The [test gateway](Tests/gateway.go) uses [coder/websocket](https://github.com/coder/websocket/blob/v1.8.15/LICENSE.txt) under the ISC license. The iOS app does not bundle the test gateway.
