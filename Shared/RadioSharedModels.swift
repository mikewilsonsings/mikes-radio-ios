import Foundation
import SwiftUI

public enum RadioSharedConstants {
    public static let appGroupId = "group.com.mikesradio.club"
    public static let siteURL = URL(string: "https://club.mikesradio.com/")!
    public static let siteOrigin = "https://club.mikesradio.com"
    public static let hlsStreamURL = URL(string: "https://mikesradio.com/hls/radio/live.m3u8")!
    public static let mp3StreamBaseURL = "https://mikesradio.com/listen/radio/radio.mp3"
    public static let nowPlayingAPIURL = URL(string: "https://mikesradio.com/api/nowplaying/radio")!
    public static let otaJSONURL = "https://club.mikesradio.com/app/ota.json"
    public static let versionJSONURL = "https://club.mikesradio.com/app/version.json"
    public static let bridgeJSFallbackURL = "https://club.mikesradio.com/app/android-bridge.js"
    public static let gifAPIBaseURL = "https://chat.mikesradio.com/gif-api"
    public static let widgetKind = "MikesRadioPlayerWidget"

    public static let darwinPlayPauseNotification = "com.mikesradio.club.widget.playPause"
    public static let darwinMuteNotification = "com.mikesradio.club.widget.mute"
    public static let darwinRefreshNotification = "com.mikesradio.club.widget.refresh"
}

public struct NowPlayingSnapshot: Codable, Equatable {
    public var songId: String
    public var title: String
    public var artist: String
    public var genre: String
    public var artUrl: String
    public var durationSec: Int
    public var elapsedSec: Int
    public var listeners: Int
    public var fetchedAtEpoch: TimeInterval

    public static let placeholder = NowPlayingSnapshot(
        songId: "",
        title: "Mike's Radio — 24/7 Live",
        artist: "24/7 AI Radio & 3D Club",
        genre: "AI Radio",
        artUrl: "",
        durationSec: 0,
        elapsedSec: 0,
        listeners: 0,
        fetchedAtEpoch: Date().timeIntervalSince1970
    )

    public init(
        songId: String,
        title: String,
        artist: String,
        genre: String,
        artUrl: String,
        durationSec: Int,
        elapsedSec: Int,
        listeners: Int,
        fetchedAtEpoch: TimeInterval = Date().timeIntervalSince1970
    ) {
        self.songId = songId
        self.title = title
        self.artist = artist
        self.genre = genre
        self.artUrl = artUrl
        self.durationSec = durationSec
        self.elapsedSec = elapsedSec
        self.listeners = listeners
        self.fetchedAtEpoch = fetchedAtEpoch
    }

    public func currentElapsedSec(at date: Date = Date()) -> Int {
        guard durationSec > 0 else { return 0 }
        let delta = max(0, Int(date.timeIntervalSince1970 - fetchedAtEpoch))
        return min(durationSec, max(0, elapsedSec + delta))
    }

    public func remainingSec(at date: Date = Date()) -> Int {
        guard durationSec > 0 else { return 0 }
        return max(0, durationSec - currentElapsedSec(at: date))
    }

    public func progressFraction(at date: Date = Date()) -> Double {
        guard durationSec > 0 else { return 0 }
        return min(1.0, max(0.0, Double(currentElapsedSec(at: date)) / Double(durationSec)))
    }

    public var subtitleLine: String {
        if !artist.isEmpty && !genre.isEmpty {
            return "\(artist) • \(genre)"
        }
        return artist.isEmpty ? "24/7 AI Radio & 3D Club" : artist
    }

    public var displayTrackLine: String {
        if !artist.isEmpty && !title.isEmpty && !title.localizedCaseInsensitiveContains(artist) {
            return "\(artist) — \(title)"
        }
        return title.isEmpty ? "Mike's Radio — 24/7 Live" : title
    }

    public static func formatMMSS(_ seconds: Int) -> String {
        guard seconds >= 0 else { return "--:--" }
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%d:%02d", m, s)
    }
}

public struct RadioWidgetSharedState: Codable, Equatable {
    public var isPlaying: Bool
    public var isBuffering: Bool
    public var isMuted: Bool
    public var isDirectMp3: Bool
    public var snapshot: NowPlayingSnapshot
    public var updatedAt: TimeInterval

    public static let initial = RadioWidgetSharedState(
        isPlaying: false,
        isBuffering: false,
        isMuted: false,
        isDirectMp3: false,
        snapshot: .placeholder,
        updatedAt: Date().timeIntervalSince1970
    )
}

public final class RadioSharedStore {
    public static let shared = RadioSharedStore()

    private let stateKey = "mikes_radio_shared_widget_state_v1"
    private let artFilename = "cached_album_art.jpg"

    public var defaults: UserDefaults {
        UserDefaults(suiteName: RadioSharedConstants.appGroupId) ?? .standard
    }

    private var sharedContainerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: RadioSharedConstants.appGroupId)
            ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
    }

    public func loadState() -> RadioWidgetSharedState {
        guard let data = defaults.data(forKey: stateKey),
              let decoded = try? JSONDecoder().decode(RadioWidgetSharedState.self, from: data) else {
            return .initial
        }
        return decoded
    }

    public func saveState(_ state: RadioWidgetSharedState) {
        if let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: stateKey)
        }
    }

    public func saveAlbumArtData(_ data: Data) {
        guard let url = sharedContainerURL?.appendingPathComponent(artFilename) else { return }
        try? data.write(to: url, options: .atomic)
    }

    public func loadAlbumArtData() -> Data? {
        guard let url = sharedContainerURL?.appendingPathComponent(artFilename) else { return nil }
        return try? Data(contentsOf: url)
    }
}

public enum DarwinNotificationBridge {
    public static func post(_ name: String) {
        let cfName = CFNotificationName(name as CFString)
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            cfName,
            nil,
            nil,
            true
        )
    }
}
