<img src="Ollupi/Ollupi/Assets.xcassets/AppIcon.appiconset/AppIcon.png" alt="Ollupi" width="88">

# Ollupi iPhone 版

[English](README.md) · [下载最新版](https://github.com/ollupi/ollupi-ios/releases/latest) · [安装指南](https://ollupi.app/zh/iphone/) · [开发与构建](docs/development.md)

在 [Ollupi Desktop](https://github.com/ollupi/ollupi-desktop) 上发起任务，出门后用 iPhone 看进度、预览图片和视频、审批下一步操作。也可以直接在手机上发起对话。两端连接同一台 [Ollupi 网关](https://github.com/ollupi/ollupi)并使用同一身份，即可看到相同的会话。

需要 **iOS 27 或更高版本**、一台 Mac 或 Windows 电脑和自己的 Apple 账户。**免费账户即可安装，每 7 天需要续签**。打开 App 后还需要服务器地址和用户令牌。

## 安装到 iPhone

1. 在电脑上打开[最新发布页](https://github.com/ollupi/ollupi-ios/releases/latest)，展开 **Assets**。下载文件名以 **`-unsigned.ipa`** 结尾的真机包和 **`SHA256SUMS`**。[核对文件](#校验下载文件)后保留 IPA 原文件，无需解压。
2. 从 [Sideloadly 官网](https://sideloadly.io/)下载 Mac 或 Windows 版。这个第三方工具需要登录 Apple 账户。只想用 Apple 工具时，可以[在 Mac 上用 Xcode 编译](#其他安装方式)。
3. 用数据线连接已解锁的 iPhone，按提示信任电脑。打开 Sideloadly，选中手机，拖入 IPA，输入自己的 Apple 账户，点 **Start** 并完成验证。
4. 如果提示开发者未受信任，进入「设置 → 通用 → VPN 与设备管理」，只信任自己的开发者账户。在「设置 → 隐私与安全性 → 开发者模式」开启开发者模式，按提示重启并确认。
5. 打开 Ollupi，[连接服务器](#连接服务器)。

**续签和升级**　[免费签名](https://developer.apple.com/help/account/basics/about-your-developer-account/)到期后，App 会打不开。到期前重新签名安装即可。已经过期也可以使用同一 Apple 账户和相同的应用标识重新安装。升级时换用新的 IPA。卸载可能清除本地数据，请先备份重要草稿。

### 校验下载文件

在下载目录运行下面的命令。将结果与 `SHA256SUMS` 里同名文件的哈希值逐位比对，忽略大小写。结果不同请停止安装并重新下载。

- macOS 终端 — `shasum -a 256 Ollupi-iOS-*-unsigned.ipa`
- Windows PowerShell — `Get-FileHash .\Ollupi-iOS-*-unsigned.ipa -Algorithm SHA256`

## 连接服务器

Desktop 的「这台 Mac」默认只供本机使用。要跨设备接着聊，需要两端都能访问的网关。若合盖后还想继续运行任务，服务器、工作文件和执行环境都要在其他常开的机器上可用。

- **只在家用**　[配置局域网网关和证书](https://ollupi.app/zh/operate/access)，按提示允许 Ollupi 访问本地网络。
- **外出也用**　用自己的域名[配置 Cloudflare Tunnel 和 Access](https://ollupi.app/zh/operate/cloudflare-tunnel)，在家和外出时使用同一地址。

1. 输入**服务器地址**和完整的**用户令牌**，保留身份后缀。域名默认使用 `wss://`。手机上的 `localhost` 指手机自己，明文 `ws://` 仅允许回环地址。
2. 如果服务器启用了 **Cloudflare Access**，打开开关，填写这台设备的 **Client ID** 和 **Client Secret**。点**连接服务器**，凭据会保存在本机钥匙串中。
3. 打开**对话**，点顶部工作区名称，切到 Mac 上使用的工作区，核对最近一条回复。[找不到原会话时如何排查](https://ollupi.app/zh/app/clients)

## 在手机上处理任务

| 要做什么 | 怎么操作 |
| --- | --- |
| 找到会话 | 按标题或工作区搜索，下拉刷新。待处理的会话排在最上面。 |
| 新建对话 | 收起搜索，点右下角的写字按钮，先选工作区和模型。发出第一条消息后，服务器才会创建会话。 |
| 查看结果 | 阅读流式回复，预览图片和视频，展开工具调用或子任务报告。 |
| 处理请求 | 点输入框上方的**查看审批**或**回答问题**。[核对操作和目标位置](https://ollupi.app/zh/iphone/approvals)后再决定。 |
| 跟进多个项目 | 打开 **Super Agent**，询问哪些工作区还有待决定的事项。 |
| 网络中断 | 离线阅读已缓存的消息、继续写草稿。重连后先核对最后一条消息，再决定是否重发。在**设置 → 网络诊断**查看耗时。[断线排查](https://ollupi.app/zh/iphone/offline) |

## 其他安装方式

- **Xcode 真机编译**　用带 iOS 27 SDK 的 Xcode 打开 `Ollupi/Ollupi.xcodeproj`。在 **Ollupi → Signing & Capabilities → Team** 选择自己的团队，若应用标识被占用，改用自己的唯一标识。连接 iPhone，选为运行目标，按 **⌘R**。
- **Mac 模拟器**　使用搭载 Apple 芯片的 Mac 和 iOS 27 或更高版本的模拟器，下载 `-arm64-simulator.zip` 并[按步骤安装](README.md#try-the-simulator)。此包仅适用于模拟器。
- **参与开发**　查看[源码结构、测试和发布流程](docs/development.md)。

## 许可证

Ollupi 的 iOS 自有代码和本地 `OllupiProtocol` 包采用 [MIT 许可证](LICENSE)。[协议定义](contract/protocol.schema.json)来自[引擎](https://github.com/ollupi/ollupi/blob/main/LICENSE)，Dusk 图标和字标来自[桌面端](https://github.com/ollupi/ollupi-desktop/blob/main/LICENSE)。

Apple 框架和 SDK 沿用 Apple 的条款。[测试网关](Tests/gateway.go)使用 ISC 许可的 [coder/websocket](https://github.com/coder/websocket/blob/v1.8.15/LICENSE.txt)，不随 iOS 应用分发。
