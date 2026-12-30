import UIKit
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let info = response.notification.request.content.userInfo
        let isPrivate = (info["is_private"] as? Bool) ?? true
        let targetId = (info["dm_target_id"] as? String) ?? ""
        let targetName = (info["dm_target_name"] as? String) ?? "Clubber"
        let openChat = (info["open_chat"] as? Bool) ?? false

        if response.actionIdentifier == ClubNotificationManager.actionQuickReply,
           let textResp = response as? UNTextInputNotificationResponse {
            let replyText = textResp.userText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !replyText.isEmpty {
                Task { @MainActor in
                    if isPrivate {
                        let thread = ChatHeadStore.shared.getOrCreateThread(participantId: targetId, displayName: targetName)
                        _ = ChatHeadStore.shared.sendDmFromHead(threadKey: thread.key, text: replyText)
                    } else {
                        ChatHeadStore.shared.onSendRoomChatBridge?(replyText)
                    }
                }
            }
        } else if openChat {
            Task { @MainActor in
                ClubActionRouter.shared.handleNotificationTap(
                    openChat: true,
                    isPrivate: isPrivate,
                    targetId: targetId,
                    targetName: targetName
                )
            }
        }
        completionHandler()
    }
}
