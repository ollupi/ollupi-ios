import Foundation
import Observation
import Network
import OllupiProtocol

/// Coordinates connection changes and dispatches gateway events to the active stores.
@Observable
@MainActor
final class GatewayController {
    static let draftThreadID = "__draft__"

    private(set) var state: GatewaySession.State = .disconnected
    private(set) var serverInfo: GatewayClient.ServerInfoView?
    var lastError: String?
    var path: [String] = [] { didSet { threadList.visibleThread = path.last } }
    private(set) var drafts = ConversationDrafts()
    var draftWorkspaceID: String? {
        didSet { if draftWorkspaceID != oldValue { threadDetail.chosenConnection = nil } }
    }
    var agentError: String?
    var startingAgent: Bool { drafts.isSending(.agent) }
    var agentRequest: (id: String, thread: ThreadRow?)?
    private var pendingSettings: ConnectionSettings?
    private(set) var models: ModelListResult?

    let threadList = ThreadListStore()
    let threadDetail = ThreadDetailStore()
    let agentDetail = ThreadDetailStore()
    var agentVersion = 0
    var activeHub: WorkspaceRow? {
        threadList.workspaces.first { $0.kind == .hub && ($0.archivedAt == nil || $0.archivedAt == .null) }
    }

    private(set) var requests = PendingRequests()
    private var session: GatewaySession?
    private(set) var client: GatewayClient? {
        didSet {
            guard oldValue !== client else { return }
            requests.stop()
            if let client {
                requests = PendingRequests(client: client) { [weak self] message in self?.lastError = message }
            }
        }
    }
    private var observerTasks: [Task<Void, Never>] = []
    private var refreshTask: Task<Void, Never>?
    private var refreshVersion = 0
    private var storage: ConversationCache?
    private var cacheTask: Task<Void,Never>?
    private var monitor: NWPathMonitor?
    private var probeTask: Task<Void,Never>?
    private var attemptStarted = ContinuousClock.now
    private var backgrounded = false
    private var cachedUI = false
    private(set) var connectionMS: Int?
    private(set) var probeMS: Int?
    var sendMS: Int?
    private(set) var networkType = "检测中"
    private(set) var timeline: [String] = []
    private(set) var checking = false
    private(set) var reconnects = 0
    private var reconnectStart: ContinuousClock.Instant?
    private var previousPath: NWPath?
    private(set) var profile: ConnectionSettings?
    private var retryTask: Task<Void,Never>?

    func cacheSizes() async throws -> (messages: Int, media: Int) {
        guard let scope = mediaScope else { throw CocoaError(.fileReadUnknown) }
        let messages = try await storage?.messageBytes() ?? 0
        let media = try await MediaCache.shared.bytes(scope: scope)
        return (messages, media)
    }

    func clearCache(messages: Bool, media: Bool) async throws {
        guard let scope = mediaScope else { throw CocoaError(.fileWriteUnknown) }
        if messages {
            threadList.stopCacheWrites()
            threadDetail.stopCacheWrites()
            agentDetail.stopCacheWrites()
            try await storage?.clearMessages()
        }
        if media { try await MediaCache.shared.clear(scope: scope) }
    }

    var mediaScope: String? { profile?.cacheKey }

    private func log(_ event: String) {
        let time = Date().formatted(date: .omitted, time: .standard)
        timeline = Array((["\(time)  \(event)"] + timeline).prefix(30))
    }

    private func prepareCache(_ settings: ConnectionSettings) {
        guard storage == nil else { return }
        do {
            let cache = try ConversationCache(key: settings.cacheKey)
            storage = cache
            threadDetail.storage = cache
            agentDetail.storage = cache
            cacheTask = Task { [weak self] in
                guard let self else { return }
                guard self.storage === cache else { return }
                await threadList.prepare(cache)
                guard self.storage === cache else { return }
                await drafts.restore(from: cache)
                guard self.storage === cache else { return }
                cachedUI = !threadList.workspaces.isEmpty
                if let hub = activeHub, let row = threadList.threads.first(where: { $0.workspaceId == hub.id }),
                   agentDetail.threadId == nil, drafts[.agent].isEmpty {
                    await agentDetail.load(client: nil, threadId: row.id)
                }
            }
        } catch { threadList.cacheError = "本地缓存不可用" }
    }

    func resumeSaved() {
        guard state == .disconnected, !UserDefaults.standard.bool(forKey: "ollupi.manuallyDisconnected") else { return }
        let saved = ConnectionSettings.load()
        guard !saved.token.isEmpty, let url = try? gatewayWebSocketURL(from: saved.address) else { return }
        connect(url: url, settings: saved)
    }

    private func observePath() {
        guard monitor == nil else { return }
        let watcher = NWPathMonitor()
        monitor = watcher
        watcher.pathUpdateHandler = { [weak self, weak watcher] network in
            Task { @MainActor in
                guard let self, let watcher, self.monitor === watcher else { return }
                let previous = self.previousPath
                self.previousPath = network
                let online = network.status == .satisfied
                self.networkType = !online ? "无网络" : network.usesInterfaceType(.wifi) ? "Wi-Fi" :
                    network.usesInterfaceType(.cellular) ? "蜂窝网络" : "其他网络"
                self.threadList.allowHistory = online && !network.isExpensive && !network.isConstrained
                guard let previous, previous != network else { return }
                self.log("网络变化 · " + self.networkType)
                if online && !self.backgrounded { self.verifyConnection() }
            }
        }
        watcher.start(queue: DispatchQueue(label: "ai.ollupi.path"))
    }

    func background() {
        backgrounded = true
        threadList.cancelLoading()
        Task { [drafts] in await drafts.flush() }
    }

    func foreground() {
        backgrounded = false
        verifyConnection()
    }

    func verifyConnection() {
        guard let current = client, isConnected else {
            if case .failed = state { retryConnection() }
            return
        }
        guard !checking else { return }
        checking = true
        probeTask = Task { [weak self] in
            guard let self else { return }
            let began = ContinuousClock.now
            do {
                try await current.probe()
                guard self.client === current, !Task.isCancelled else { return }
                checking = false
                probeMS = began.elapsedMS
                log("网关响应 \(began.elapsedMS) ms")
                cancelRefresh()
                await refresh()
            } catch {
                guard self.client === current, !Task.isCancelled else { return }
                checking = false
                probeMS = nil
                log("连接探测失败，正在重连")
                await current.close()
            }
        }
    }

    func retryConnection() {
        guard let profile, let url = try? gatewayWebSocketURL(from: profile.address) else { return }
        connect(url: url, settings: profile)
    }

    var isConnected: Bool {
        if case .connected = state { return true }
        return false
    }

    var showsMainUI: Bool { serverInfo != nil || cachedUI }

    var connectionLabel: String {
        switch state {
        case .failed(let message): message
        case .disconnected: "未连接"
        case .connecting: "正在连接…"
        case .connected(let name, let version, let mismatch):
            mismatch ? "\(name) \(version) （协议版本不同）" : "\(name) \(version)"
        case .reconnecting(let attempt): "正在重连 · 第 \(attempt) 次"
        }
    }

    // MARK: Connection lifecycle

    func connect(url: URL, settings: ConnectionSettings) {
        teardownObservers()
        if let previous = session { Task { await previous.stop() } }
        client = nil
        cancelRefresh()
        if let profile, profile.cacheKey != settings.cacheKey {
            serverInfo = nil
            Task { [drafts] in await drafts.flush() }
            clearData()
        }
        lastError = nil
        profile = settings
        attemptStarted = .now
        observePath()
        if ConnectionSettings.load().cacheKey == settings.cacheKey { prepareCache(settings) }
        pendingSettings = settings
        state = .connecting
        let session = GatewaySession {
            try WebSocketTransport(url: url, token: settings.token, clientID: settings.clientID, secret: settings.secret)
        }
        self.session = session
        observerTasks.append(Task { [weak self] in
            for await newState in session.states {
                if case .failed = newState { await self?.cacheTask?.value }
                guard self?.session === session else { return }
                self?.handleState(newState)
            }
        })
        observerTasks.append(Task { [weak self] in
            for await event in session.events {
                guard self?.session === session else { return }
                await self?.handleEvent(event)
            }
        })
        Task { if self.session === session { await session.start() } }
    }

    func disconnect() async {
        UserDefaults.standard.set(true, forKey: "ollupi.manuallyDisconnected")
        let previousDrafts = drafts
        teardownObservers()
        let session = self.session
        self.session = nil
        client = nil
        serverInfo = nil
        state = .disconnected
        lastError = nil
        clearData()
        await previousDrafts.flush()
        await session?.stop()
    }

    private func clearData() {
        retryTask?.cancel()
        monitor?.cancel()
        monitor = nil
        previousPath = nil
        profile = nil
        cacheTask?.cancel()
        cacheTask = nil
        cachedUI = false
        storage = nil
        timeline = []
        reconnects = 0
        reconnectStart = nil
        probeMS = nil
        connectionMS = nil
        sendMS = nil
        pendingSettings = nil
        path = []
        draftWorkspaceID = nil
        agentError = nil
        agentRequest = nil
        drafts = ConversationDrafts()
        models = nil
        cancelRefresh()
        agentDetail.clearSession()
        threadList.reset()
        threadDetail.clearSession()
    }

    private func teardownObservers() {
        retryTask?.cancel()
        probeTask?.cancel()
        checking = false
        observerTasks.forEach { $0.cancel() }
        observerTasks.removeAll()
    }

    private func handleState(_ newState: GatewaySession.State) {
        state = newState
        switch newState {
        case .connected:
            guard let session else { return }
            Task { await onConnected(session) }
        case .failed(let message):
            cancelRefresh()
            probeTask?.cancel()
            checking = false
            client = nil
            if let failed = session {
                session = nil
                Task { await failed.stop() }
            }
            if showsMainUI && !message.contains("Another client") {
                log("暂时离线，可继续阅读缓存")
                let cause = message.lowercased()
                if ["401", "403", "unauthorized", "forbidden"].contains(where: cause.contains) {
                    lastError = "访问被拒绝，请断开连接后检查凭据。"
                    return
                }
                retryTask?.cancel()
                retryTask = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(15)) } catch { return }
                    guard let self, !backgrounded, case .failed = state else { return }
                    retryConnection()
                }
            } else {
                serverInfo = nil
                Task { [drafts] in await drafts.flush() }
                clearData()
                lastError = message
            }
        case .disconnected, .connecting, .reconnecting:
            if case .reconnecting(let attempt) = newState, attempt == 1 {
                reconnects += 1
                reconnectStart = .now
                log("连接中断")
            }
            if case .connecting = newState { attemptStarted = .now }
            probeTask?.cancel()
            checking = false
            cancelRefresh()
            client = nil
        }
    }

    private func onConnected(_ session: GatewaySession) async {
        guard self.session === session, let current = await session.currentClient() else { return }
        guard self.session === session, isConnected else { return }
        client = current
        let info = await current.serverInfoView()
        guard current === client else { return }
        connectionMS = attemptStarted.elapsedMS
        if let start = reconnectStart { log("恢复连接 \(start.elapsedMS) ms"); reconnectStart = nil }
        else { log("连接成功 \(attemptStarted.elapsedMS) ms") }
        if let settings = pendingSettings { prepareCache(settings) }
        await cacheTask?.value
        guard current === client, self.session === session else { return }
        UserDefaults.standard.set(false, forKey: "ollupi.manuallyDisconnected")
        serverInfo = info
        lastError = nil
        if let settings = pendingSettings, !settings.save() { lastError = "无法保存连接到钥匙串。" }
        pendingSettings = nil
        Task { await reloadModels() }
        await requests.refresh()
        guard client === current else { return }
        await refresh()
    }

    private func reloadModels() async {
        guard let current = client, let list = try? await current.modelList(),
              current === client, list.seq >= (models?.seq ?? -1) else { return }
        models = list
    }

    private func cancelRefresh() {
        refreshVersion += 1
        refreshTask?.cancel()
        refreshTask = nil
        threadDetail.cancelLoad()
        agentDetail.cancelLoad()
        agentVersion += 1
        threadList.cancelLoading()
    }

    func refresh() async {
        guard let current = client, isConnected else { return }
        if let refreshTask { await refreshTask.value; return }
        refreshVersion += 1
        let version = refreshVersion
        let task = Task {
            // An existing detail needs only its thread ID. Never put it behind list paging.
            guard client === current, version == refreshVersion, !backgrounded else { return }
            let detailTask = Task {
                guard client === current, version == refreshVersion else { return }
                if let id = threadDetail.threadId, threadDetail.visible {
                    await threadDetail.load(client: current, threadId: id)
                } else if !threadDetail.visible { threadDetail.needsRefresh = true }
            }
            let hub = activeHub?.id
            let agentTask = Task {
                guard client === current, version == refreshVersion, hub != nil else { return }
                await syncAgent(refresh: true)
            }
            await threadList.reload(client: current)
            guard client === current, version == refreshVersion else { return }
            if hub == nil || hub != activeHub?.id { await syncAgent(refresh: true) }
            await detailTask.value
            await agentTask.value
            if client === current { await requests.refresh() }
        }
        refreshTask = task
        await task.value
        if version == refreshVersion { refreshTask = nil }
    }

    func reloadDetail(_ store: ThreadDetailStore) async {
        guard let client, let id = store.threadId else { return }
        await store.load(client: client, threadId: id)
    }

    // MARK: Events

    private func handleEvent(_ event: GatewayEvent) async {
        switch event {
        case .workspaceChanged(let note):
            threadList.upsertWorkspace(note.workspace)
            if note.workspace.kind == .hub { Task { await syncAgent() } }
        case .other(let method, _) where method == NotificationsName.settingsChanged:
            // Account defaults can change independently of the provider catalog.
            Task { await reloadModels() }
        case .modelChanged(let note):
            if note.seq >= (models?.seq ?? -1) {
                models = ModelListResult(data: note.data, default: note.default, seq: note.seq)
            }
        case .threadChanged(let note):
            guard threadList.receive(note) else { return }
            if let thread = note.thread {
                deliver(event, to: note.threadId)
                if isHub(thread.workspaceId) && thread.parentThreadId == nil {
                    let current = thread.hubHistory != true && (thread.archivedAt == nil || thread.archivedAt == .null)
                    if current != (agentDetail.threadId == thread.id) {
                        Task { await syncAgent() }
                    }
                }
            } else {
                drafts.forget(note.threadId)
                if threadDetail.threadId == note.threadId { path = [] }
                if agentDetail.threadId == note.threadId { agentVersion += 1 }
                agentDetail.forget(note.threadId)
                threadDetail.forget(note.threadId)
            }
        case .itemChanged(let note): deliver(event, to: note.threadId)
        case .itemDelta(let note):
            deliver(event, to: note.threadId)
            return
        case .turnChanged(let note): deliver(event, to: note.threadId)
        case .errorNotification(let note):
            lastError = note.message
        default:
            break
        }
        await requests.refresh()
    }

    private func deliver(_ event: GatewayEvent, to id: String) {
        for detail in [agentDetail, threadDetail] where detail.threadId == id {
            detail.receive(event)
        }
    }

    // MARK: Workspaces and threads

    // Resolve by workspace even when the hub is outside the global list's first page.
    // Leave a first draft visible if the other device starts while we type.
    func syncAgent(refresh: Bool = false) async {
        guard let client, !startingAgent else { return }
        agentVersion += 1
        let version = agentVersion
        guard let hub = activeHub else {
            agentError = nil
            agentDetail.reset()
            return
        }
        do {
            let row = try await client.currentHubThread(workspaceID: hub.id)
            guard self.client === client, version == agentVersion, !startingAgent else { return }
            threadList.setCurrentHub(row, workspace: hub.id)
            guard let row else {
                agentError = nil
                agentDetail.reset()
                return
            }
            if agentDetail.threadId == nil && !drafts[.agent].isEmpty { return }
            if refresh || agentDetail.threadId != row.id { await openAgent(row.id) }
        } catch {
            guard self.client === client, version == agentVersion else { return }
            agentError = "无法加载 Super Agent：\(error.localizedDescription)"
        }
    }

    func openAgent(_ id: String) async {
        guard let client else { return }
        agentError = nil
        await agentDetail.load(client: client, threadId: id)
    }

    func selectWorkspace(_ id: String?) {
        threadList.select(id, client: client)
    }

    func openThread(_ threadId: String) async {
        path = [threadId]
        await threadDetail.load(client: client, threadId: threadId)
    }

    func isHub(_ id: String) -> Bool {
        threadList.workspaces.contains { $0.id == id && $0.kind == .hub }
    }

    func newThread() {
        draftWorkspaceID = threadList.selectedWorkspaceId
        threadDetail.reset()
        path = [Self.draftThreadID]
    }

    func loadOlderItems(in detail: ThreadDetailStore) async {
        await detail.loadOlder(client: client)
    }
}
