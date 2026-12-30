import Combine
import Foundation

@MainActor
final class ChatHeadStore: ObservableObject {
    static let shared = ChatHeadStore()

    static let maxOpenHeads = 5
    static let maxMessagesPerThread = 80

    @Published private(set) var threadsByKey: [String: DmThread] = [:]
    @Published private(set) var activeHeadKeys: [String] = []
    @Published var isChatHeadsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isChatHeadsEnabled, forKey: enabledKey)
        }
    }
    @Published var previewBanner: (threadKey: String, sender: String, text: String)?

    var onSendDmBridge: ((_ targetId: String, _ targetName: String, _ text: String) -> Void)?
    var onSendRoomChatBridge: ((_ text: String) -> Void)?
    var onFetchOnlineUsersBridge: ((@escaping ([OnlineParticipant]) -> Void) -> Void)?
    var onIncomingDmCallback: ((_ thread: DmThread, _ message: ChatMessageItem) -> Void)?

    private let enabledKey = "mikes_radio_chat_heads_enabled"
    private var previewHideTask: Task<Void, Never>?

    private init() {
        UserDefaults.standard.register(defaults: [enabledKey: true])
        self.isChatHeadsEnabled = UserDefaults.standard.bool(forKey: enabledKey)
    }

    static func normalizeKey(name: String, fallbackId: String = "") -> String {
        let a = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !a.isEmpty { return a }
        let b = fallbackId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return b.isEmpty ? "clubber" : b
    }

    @discardableResult
    func getOrCreateThread(participantId: String, displayName: String, isMod: Bool = false, avatarUrl: String = "") -> DmThread {
        let cleanName = displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Clubber" : displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = Self.normalizeKey(name: cleanName, fallbackId: participantId)
        if var existing = threadsByKey[key] {
            if !participantId.isEmpty { existing.participantId = participantId }
            if existing.displayName == "Clubber" && cleanName != "Clubber" { existing.displayName = cleanName }
            if isMod { existing.isMod = true }
            if !avatarUrl.isEmpty {
                existing.avatarUrl = avatarUrl
            } else if existing.avatarUrl.isEmpty {
                existing.avatarUrl = ClubAvatarLoader.shared.resolveUrl(username: existing.displayName)
            }
            threadsByKey[key] = existing
            return existing
        }
        let resolvedAvatar = avatarUrl.isEmpty ? ClubAvatarLoader.shared.resolveUrl(username: cleanName) : avatarUrl
        let thread = DmThread(
            key: key,
            participantId: participantId,
            displayName: cleanName,
            isMod: isMod,
            avatarUrl: resolvedAvatar,
            unreadCount: 0,
            lastTimestamp: Date().timeIntervalSince1970,
            messages: []
        )
        threadsByKey[key] = thread
        return thread
    }

    @discardableResult
    func recordDmMessage(_ item: ChatMessageItem, isHistory: Bool, markAsUnread: Bool) -> DmThread {
        let peerName = item.isSelf
            ? (item.targetName.isEmpty ? "Clubber" : item.targetName)
            : (item.sender.isEmpty ? "Clubber" : item.sender)
        let peerId = item.isSelf ? item.targetId : item.senderId
        let incomingAvatar = item.isSelf ? "" : item.avatarUrl
        if !incomingAvatar.isEmpty {
            ClubAvatarLoader.shared.rememberAvatar(username: peerName, rawUrl: incomingAvatar)
        }

        var thread = getOrCreateThread(
            participantId: peerId,
            displayName: peerName,
            isMod: !item.isSelf && item.isMod,
            avatarUrl: incomingAvatar
        )

        let now = Date().timeIntervalSince1970
        if let last = thread.messages.last,
           last.isSelf == item.isSelf,
           last.text == item.text,
           (now - thread.lastTimestamp) < 4.0 {
            return thread
        }

        thread.messages.append(item)
        if thread.messages.count > Self.maxMessagesPerThread {
            thread.messages.removeFirst(thread.messages.count - Self.maxMessagesPerThread)
        }
        thread.lastTimestamp = now

        if !item.isSelf && !isHistory && markAsUnread {
            thread.unreadCount += 1
        }
        threadsByKey[thread.key] = thread

        if !isHistory {
            promoteActiveHead(thread.key)
        }
        if !item.isSelf && !isHistory {
            showPreviewToast(threadKey: thread.key, sender: thread.displayName, text: item.text)
            onIncomingDmCallback?(thread, item)
        }
        return thread
    }

    @discardableResult
    func sendDmFromHead(threadKey: String, text: String) -> Bool {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let thread = threadsByKey[threadKey], let bridge = onSendDmBridge else {
            return false
        }
        bridge(thread.participantId, thread.displayName, clean)
        let fmt = DateFormatter()
        fmt.dateFormat = "h:mm a"
        let optimistic = ChatMessageItem(
            sender: "You",
            text: clean,
            time: fmt.string(from: Date()),
            isSelf: true,
            isPrivate: true,
            isMod: false,
            targetName: thread.displayName,
            senderId: "",
            targetId: thread.participantId
        )
        _ = recordDmMessage(optimistic, isHistory: false, markAsUnread: false)
        return true
    }

    @discardableResult
    func openHeadFor(participantId: String, displayName: String, showToast: Bool = false) -> DmThread {
        let thread = getOrCreateThread(participantId: participantId, displayName: displayName)
        promoteActiveHead(thread.key)
        if showToast {
            showPreviewToast(threadKey: thread.key, sender: thread.displayName, text: "Tap to chat anytime!")
        }
        return thread
    }

    func dismissHead(_ key: String) {
        activeHeadKeys.removeAll { $0 == key }
        if var t = threadsByKey[key] {
            t.unreadCount = 0
            threadsByKey[key] = t
        }
    }

    func dismissAllHeads() {
        for key in activeHeadKeys {
            if var t = threadsByKey[key] {
                t.unreadCount = 0
                threadsByKey[key] = t
            }
        }
        activeHeadKeys.removeAll()
        previewBanner = nil
    }

    func clearAll() {
        threadsByKey.removeAll()
        activeHeadKeys.removeAll()
        previewBanner = nil
    }

    func markThreadRead(_ key: String) {
        if var t = threadsByKey[key], t.unreadCount != 0 {
            t.unreadCount = 0
            threadsByKey[key] = t
        }
    }

    func getActiveHeads() -> [DmThread] {
        activeHeadKeys.compactMap { threadsByKey[$0] }
    }

    func getAllThreads() -> [DmThread] {
        threadsByKey.values.sorted { $0.lastTimestamp > $1.lastTimestamp }
    }

    func getThread(_ key: String) -> DmThread? {
        threadsByKey[key]
    }

    var totalActiveHeadsUnread: Int {
        activeHeadKeys.compactMap { threadsByKey[$0]?.unreadCount }.reduce(0, +)
    }

    var allThreadsUnread: Int {
        threadsByKey.values.map(\.unreadCount).reduce(0, +)
    }

    func showPreviewToast(threadKey: String, sender: String, text: String) {
        previewBanner = (threadKey, sender, ClubGifManager.formatPreviewText(text))
        previewHideTask?.cancel()
        previewHideTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_800_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self?.previewBanner = nil
            }
        }
    }

    func hidePreviewToast() {
        previewHideTask?.cancel()
        previewBanner = nil
    }

    private func promoteActiveHead(_ key: String) {
        activeHeadKeys.removeAll { $0 == key }
        activeHeadKeys.insert(key, at: 0)
        if activeHeadKeys.count > Self.maxOpenHeads {
            activeHeadKeys = Array(activeHeadKeys.prefix(Self.maxOpenHeads))
        }
    }
}
