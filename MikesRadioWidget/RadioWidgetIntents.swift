import AppIntents
import Foundation
import WidgetKit

@available(iOS 17.0, *)
struct ToggleRadioPlayIntent: AppIntent {
    static var title: LocalizedStringResource = "Play or Pause Mike's Radio"
    static var description = IntentDescription("Toggles live playback of Mike's Radio.")

    func perform() async throws -> some IntentResult {
        var state = RadioSharedStore.shared.loadState()
        state.isPlaying.toggle()
        state.isBuffering = state.isPlaying
        state.updatedAt = Date().timeIntervalSince1970
        RadioSharedStore.shared.saveState(state)
        DarwinNotificationBridge.post(RadioSharedConstants.darwinPlayPauseNotification)
        WidgetCenter.shared.reloadTimelines(ofKind: RadioSharedConstants.widgetKind)
        return .result()
    }
}

@available(iOS 17.0, *)
struct ToggleRadioMuteIntent: AppIntent {
    static var title: LocalizedStringResource = "Mute or Unmute Mike's Radio"
    static var description = IntentDescription("Toggles audio mute for Mike's Radio.")

    func perform() async throws -> some IntentResult {
        var state = RadioSharedStore.shared.loadState()
        state.isMuted.toggle()
        state.updatedAt = Date().timeIntervalSince1970
        RadioSharedStore.shared.saveState(state)
        DarwinNotificationBridge.post(RadioSharedConstants.darwinMuteNotification)
        WidgetCenter.shared.reloadTimelines(ofKind: RadioSharedConstants.widgetKind)
        return .result()
    }
}

@available(iOS 17.0, *)
struct RefreshRadioNowPlayingIntent: AppIntent {
    static var title: LocalizedStringResource = "Refresh Now Playing"
    static var description = IntentDescription("Refreshes live track info from Mike's Radio.")

    func perform() async throws -> some IntentResult {
        _ = await RadioNowPlayingService.shared.fetchNowPlaying(force: true)
        DarwinNotificationBridge.post(RadioSharedConstants.darwinRefreshNotification)
        WidgetCenter.shared.reloadTimelines(ofKind: RadioSharedConstants.widgetKind)
        return .result()
    }
}
