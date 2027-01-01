import Foundation
#if canImport(UIKit)
import UIKit
#endif

public final class RadioNowPlayingService {
    public static let shared = RadioNowPlayingService()

    private let lock = NSLock()
    private var lastFetchDate: Date = .distantPast
    private var inFlight = false
    private var cachedArtUrl: String = ""
    private var cachedArtData: Data?

    public private(set) var latestSnapshot: NowPlayingSnapshot = RadioSharedStore.shared.loadState().snapshot

    private init() {
        cachedArtData = RadioSharedStore.shared.loadAlbumArtData()
        cachedArtUrl = latestSnapshot.artUrl
    }

    public func fetchNowPlaying(force: Bool = false) async -> (NowPlayingSnapshot, Data?) {
        let shouldSkip: Bool = lock.withLock {
            if inFlight { return true }
            if !force && Date().timeIntervalSince(lastFetchDate) < 5.0 {
                return true
            }
            inFlight = true
            return false
        }

        if shouldSkip {
            return (latestSnapshot, cachedArtData)
        }

        defer {
            lock.withLock {
                inFlight = false
                lastFetchDate = Date()
            }
        }

        var req = URLRequest(url: RadioSharedConstants.nowPlayingAPIURL)
        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        req.timeoutInterval = 8.0
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        req.setValue("MikesRadioApp/5.6.5 (iOS)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return (latestSnapshot, cachedArtData)
            }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return (latestSnapshot, cachedArtData)
            }

            let np = json["now_playing"] as? [String: Any]
            let song = np?["song"] as? [String: Any]
            let listenersObj = json["listeners"] as? [String: Any]

            let songId = (song?["id"] as? String) ?? ""
            let rawTitle = (song?["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let rawText = (song?["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let title = rawTitle.isEmpty ? (rawText.isEmpty ? "Mike's Radio — 24/7 Live" : rawText) : rawTitle
            let artist = (song?["artist"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let genre = (song?["genre"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let artUrl = (song?["art"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            let durationSec = Int((np?["duration"] as? Double) ?? Double((np?["duration"] as? Int) ?? 0))
            let elapsedSec = Int((np?["elapsed"] as? Double) ?? Double((np?["elapsed"] as? Int) ?? 0))
            let listeners = (listenersObj?["current"] as? Int) ?? (listenersObj?["total"] as? Int) ?? 0

            let snap = NowPlayingSnapshot(
                songId: songId,
                title: title,
                artist: artist,
                genre: genre,
                artUrl: artUrl,
                durationSec: max(0, durationSec),
                elapsedSec: max(0, elapsedSec),
                listeners: max(0, listeners),
                fetchedAtEpoch: Date().timeIntervalSince1970
            )
            latestSnapshot = snap

            var artData = cachedArtData
            if !artUrl.isEmpty, artUrl != cachedArtUrl, let url = URL(string: artUrl) {
                if let downloaded = await downloadArtwork(from: url) {
                    cachedArtUrl = artUrl
                    cachedArtData = downloaded
                    artData = downloaded
                    RadioSharedStore.shared.saveAlbumArtData(downloaded)
                }
            }

            var sharedState = RadioSharedStore.shared.loadState()
            sharedState.snapshot = snap
            sharedState.updatedAt = Date().timeIntervalSince1970
            RadioSharedStore.shared.saveState(sharedState)

            return (snap, artData)
        } catch {
            return (latestSnapshot, cachedArtData)
        }
    }

    private func downloadArtwork(from url: URL) async -> Data? {
        var req = URLRequest(url: url)
        req.timeoutInterval = 8.0
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode), !data.isEmpty else {
                return nil
            }
            #if canImport(UIKit)
            if let img = UIImage(data: data) {
                let maxDim: CGFloat = 512
                let scale = min(1.0, maxDim / max(img.size.width, img.size.height))
                if scale < 1.0 {
                    let target = CGSize(width: img.size.width * scale, height: img.size.height * scale)
                    let renderer = UIGraphicsImageRenderer(size: target)
                    let resized = renderer.image { _ in
                        img.draw(in: CGRect(origin: .zero, size: target))
                    }
                    return resized.jpegData(compressionQuality: 0.85) ?? data
                }
                return img.jpegData(compressionQuality: 0.88) ?? data
            }
            #endif
            return data
        } catch {
            return nil
        }
    }
}
