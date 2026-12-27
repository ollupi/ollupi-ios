# Developing Ollupi for iOS

The app uses **Swift 6**, **SwiftUI**, and the local [OllupiProtocol](../OllupiProtocol/) package for WebSocket JSON-RPC.

| Area | Entry points |
| --- | --- |
| Design system & glass chrome | [DesignSystem.swift](../Ollupi/Ollupi/DesignSystem.swift) |
| App shell & tabs | [OllupiApp.swift](../Ollupi/Ollupi/OllupiApp.swift), [AppTabs.swift](../Ollupi/Ollupi/AppTabs.swift), [DuskWolf.swift](../Ollupi/Ollupi/DuskWolf.swift) |
| Connection & session | [ConnectionView.swift](../Ollupi/Ollupi/ConnectionView.swift), [GatewayController.swift](../Ollupi/Ollupi/GatewayController.swift) |
| Inbox, workspaces & settings | [ThreadListView.swift](../Ollupi/Ollupi/ThreadListView.swift), [ThreadListStore.swift](../Ollupi/Ollupi/ThreadListStore.swift), [SettingsTab.swift](../Ollupi/Ollupi/SettingsTab.swift) |
| Chat, composer & Markdown | [ThreadDetailView.swift](../Ollupi/Ollupi/ThreadDetailView.swift), [ItemRowView.swift](../Ollupi/Ollupi/ItemRowView.swift), [ThreadDetailStore.swift](../Ollupi/Ollupi/ThreadDetailStore.swift) |
| Drafts & sends | [ConversationDrafts.swift](../Ollupi/Ollupi/ConversationDrafts.swift), [ConversationActions.swift](../Ollupi/Ollupi/ConversationActions.swift) |
| List reconciliation | [ThreadIndex.swift](../Ollupi/Ollupi/ThreadIndex.swift) |
| Reply formatting & media | [ReplyMarkdown.swift](../Ollupi/Ollupi/ReplyMarkdown.swift), [ReplyText.swift](../Ollupi/Ollupi/ReplyText.swift), [WorkspaceMediaView.swift](../Ollupi/Ollupi/WorkspaceMediaView.swift) |
| Approvals & questions | [PendingRequests.swift](../Ollupi/Ollupi/PendingRequests.swift), [ApprovalSheet.swift](../Ollupi/Ollupi/ApprovalSheet.swift), [UserInputSheet.swift](../Ollupi/Ollupi/UserInputSheet.swift) |

## State ownership

A reconnect keeps drafts and retry IDs. Switching connections creates a fresh draft store and resets navigation. Each WebSocket has its own approvals and input requests. The inbox reconciles every page with the latest sequence for each thread, including deletions. The detail store checks its load generation before adding older messages.

## Build and test

Run these commands from the repository root on a Mac with Xcode 27 and the iOS 27 SDK. The Swift package uses Swift tools 6.4.

```sh
swift test --package-path OllupiProtocol
scripts/build-release.sh
```

The package tests run locally. For the separate gateway integration suite, install Go, check out [the engine](https://github.com/ollupi/ollupi) at `../ollupi`, then run `bash Tests/run.sh`. The suite uses synthetic credentials against a temporary loopback server.

The standalone scripts `bash Ollupi/verify-ios.sh` and `bash Ollupi/build-app-sim.sh` use the Xcode 27.2 SDK paths directly. The latter writes `Ollupi/.build/Ollupi.app`.

## GitHub Releases

Run `scripts/build-release.sh` on a Mac with Xcode 27 to build the unsigned device IPA, arm64 simulator ZIP and `SHA256SUMS` in `.build/releases/v<version>/`. No Apple signing credentials are required.

To publish, update the marketing version and build number in both Xcode configurations, commit, then push a matching `vX.Y.Z` tag. [GitHub Actions](../.github/workflows/release.yml) tests the protocol, checks the tag against the app version, builds both downloads and creates the release.

## Update the protocol

```sh
cp ../ollupi/gateway/protocol.schema.json contract/
cd OllupiProtocol
swift run OllupiProtocolCodegen ../contract/protocol.schema.json Sources/OllupiProtocol/Generated/Generated.swift
```

Update `protocolSHA256` in [Contract.swift](../OllupiProtocol/Sources/OllupiProtocol/Contract.swift) to the digest printed by the generator.
