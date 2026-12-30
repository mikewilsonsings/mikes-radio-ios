import Foundation
import UserNotifications

final class ClubNotificationManager {
    static let shared = ClubNotificationManager()

    static let categoryDM = "MIKES_RADIO_DM"
    static let categoryRoom = "MIKES_RADIO_ROOM"
    static let actionQuickReply = "MIKES_RADIO_QUICK_REPLY"

    private let prefs = UserDefaults.standard
    private let chatNotifKey = "mikes_radio_notif_chat_enabled"
    private let joinNotifKey = "mikes_radio_notif_join_enabled"

    private init() {
        prefs.register(defaults: [
            chatNotifKey: true,
            joinNotifKey: true
        ])
    }

    var isChatNotificationsEnabled: Bool {
        get { prefs.bool(forKey: chatNotifKey) }
        set { prefs.set(newValue, forKey: chatNotifKey) }
    }

    var isJoinNotificationsEnabled: Bool {
        get { prefs.bool(forKey: joinNotifKey) }
        set { prefs.set(newValue, forKey: joinNotifKey) }
    }

    func registerCategoriesAndRequestPermission() {
        let dmReplyAction = UNTextInputNotificationAction(
            identifier: Self.actionQuickReply,
            title: "Reply DM",
            options: [],
            textInputButtonTitle: "Send",
            textInputPlaceholder: "Reply privately..."
        )
        let roomReplyAction = UNTextInputNotificationAction(
            identifier: Self.actionQuickReply,
            title: "Reply",
            options: [],
            textInputButtonTitle: "Send",
            textInputPlaceholder: "Reply to Club Chat..."
        )

        let dmCat = UNNotificationCategory(
            identifier: Self.categoryDM,
            actions: [dmReplyAction],
            intentIdentifiers: [],
            options: []
        )
        let roomCat = UNNotificationCategory(
            identifier: Self.categoryRoom,
            actions: [roomReplyAction],
            intentIdentifiers: [],
            options: []
        )

        let center = UNUserNotificationCenter.current()
        center.setNotificationCategories([dmCat, roomCat])
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func notifyNewChat(sender: String, message: String, isPrivate: Bool, senderId: String) {
        guard isChatNotificationsEnabled else { return }
        let content = UNMutableNotificationContent()
        content.title = isPrivate ? "✉️ DM from \(sender)" : "💬 \(sender) in Club Chat"
        content.body = ClubGifManager.formatPreviewText(message)
        content.sound = .default
        content.categoryIdentifier = isPrivate ? Self.categoryDM : Self.categoryRoom
        content.userInfo = [
            "open_chat": true,
            "is_private": isPrivate,
            "dm_target_id": senderId,
            "dm_target_name": sender
        ]

        let req = UNNotificationRequest(
            identifier: "chat-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(req)
    }

    func notifyUserSignedOn(username: String, whereJoined: String) {
        guard isJoinNotificationsEnabled else { return }
        let content = UNMutableNotificationContent()
        content.title = "👋 \(username) is online"
        if whereJoined.lowercased() == "lounge" {
            content.body = "\(username) just joined the Live Video Lounge"
        } else {
            content.body = "\(username) just signed into Mike's Radio 3D Club"
        }
        content.sound = .default
        let req = UNNotificationRequest(
            identifier: "join-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(req)
    }
}
