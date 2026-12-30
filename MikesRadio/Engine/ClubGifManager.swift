import CryptoKit
import Foundation
import ImageIO
import UIKit

struct GifProviderConfig {
    let providers: [String]
    let defaultProvider: String
    let liveSearchEnabled: Bool

    static let fallback = GifProviderConfig(
        providers: ["klipy", "giphy", "curated"],
        defaultProvider: "klipy",
        liveSearchEnabled: true
    )
}

struct GifItem: Identifiable, Equatable {
    let id: String
    let title: String
    let url: String
    let previewUrl: String
    let provider: String
}

struct GifSearchPage {
    let provider: String
    let hasNext: Bool
    let items: [GifItem]
}

enum GifMatchKind: Equatable {
    case direct
    case share
}

struct GifMatch: Identifiable, Equatable {
    var id: String { "\(originalUrl)|\(mediaUrl)" }
    let kind: GifMatchKind
    let mediaUrl: String
    let provider: String
    let originalUrl: String
}

struct ParsedChatMessage: Equatable {
    let displayText: String
    let gifs: [GifMatch]
    let nonGifUrls: [String]
}

actor ClubGifMediaCache {
    static let shared = ClubGifMediaCache()

    private let maxGifBytes = 12 * 1024 * 1024
    private let maxDiskBytes = 36 * 1024 * 1024
    private let trimDiskBytes = 24 * 1024 * 1024

    private var memCache: [String: Data] = [:]
    private var memBytes: Int = 0
    private var failedAt: [String: Date] = [:]

    private var cacheDir: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("gif_cache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func diskKey(for urlStr: String) -> URL {
        let digest = SHA256.hash(data: Data(urlStr.utf8))
        let hex = digest.prefix(16).map { String(format: "%02x", $0) }.joined()
        return cacheDir.appendingPathComponent(hex)
    }

    func fetchBytes(for urlStr: String) async -> Data? {
        if let cached = memCache[urlStr] { return cached }
        let fileUrl = diskKey(for: urlStr)
        if let diskData = try? Data(contentsOf: fileUrl), !diskData.isEmpty {
            storeInMemory(urlStr, data: diskData)
            return diskData
        }
        if let f = failedAt[urlStr], Date().timeIntervalSince(f) < 30.0 {
            return nil
        }
        guard let url = URL(string: urlStr) else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10.0
        req.setValue("MikesRadioApp/5.6.1 (iOS)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  !data.isEmpty,
                  data.count <= maxGifBytes else {
                failedAt[urlStr] = Date()
                return nil
            }
            try? data.write(to: fileUrl, options: .atomic)
            storeInMemory(urlStr, data: data)
            trimDiskIfNeeded()
            return data
        } catch {
            failedAt[urlStr] = Date()
            return nil
        }
    }

    private func storeInMemory(_ key: String, data: Data) {
        guard data.count <= 4 * 1024 * 1024 else { return }
        if memBytes + data.count > 16 * 1024 * 1024 {
            memCache.removeAll()
            memBytes = 0
        }
        memCache[key] = data
        memBytes += data.count
    }

    private func trimDiskIfNeeded() {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: cacheDir,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
            options: .skipsHiddenFiles
        ) else { return }

        var total = 0
        var entries: [(URL, Date, Int)] = []
        for u in urls {
            let vals = try? u.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            let sz = vals?.fileSize ?? 0
            let dt = vals?.contentModificationDate ?? .distantPast
            total += sz
            entries.append((u, dt, sz))
        }
        guard total > maxDiskBytes else { return }
        entries.sort { $0.1 < $1.1 }
        for (u, _, sz) in entries {
            try? fm.removeItem(at: u)
            total -= sz
            if total <= trimDiskBytes { break }
        }
    }
}

final class ClubGifManager {
    static let shared = ClubGifManager()

    private var cachedConfig: GifProviderConfig?
    private var resolveCache: [String: (String, String)] = [:]
    private let lock = NSLock()

    private static let tokenRegex = try! NSRegularExpression(
        pattern: #"gif\[(https?://[^\s\]<>"']+)]|(https?://[^\s<>"']+)"#,
        options: [.caseInsensitive]
    )
    private static let giphyMediaHostRegex = try! NSRegularExpression(
        pattern: #"^media[0-4]?\.giphy\.com$"#,
        options: [.caseInsensitive]
    )

    private init() {}

    // MARK: - API Calls

    func fetchConfig() async -> GifProviderConfig {
        if let existing = lock.withLock({ cachedConfig }) {
            return existing
        }
        guard let url = URL(string: "\(RadioSharedConstants.gifAPIBaseURL)/config") else {
            return .fallback
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6.0
        req.setValue("MikesRadioApp/5.6.1 (iOS)", forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return .fallback
            }
            let providers = (json["providers"] as? [String])?.filter { !$0.isEmpty } ?? GifProviderConfig.fallback.providers
            let def = JSONParseHelpers.string(json, "defaultProvider", default: providers.first ?? "klipy")
            let live = JSONParseHelpers.bool(json, "liveSearchEnabled", default: true)
            let cfg = GifProviderConfig(providers: providers, defaultProvider: def, liveSearchEnabled: live)
            lock.withLock { cachedConfig = cfg }
            return cfg
        } catch {
            return .fallback
        }
    }

    func fetchGifs(provider: String, query: String, page: Int = 1) async -> GifSearchPage {
        let clampedPage = max(1, min(20, page))
        let trimmed = String(query.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        let provEnc = provider.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? provider
        let urlStr: String
        if trimmed.isEmpty {
            urlStr = "\(RadioSharedConstants.gifAPIBaseURL)/trending?provider=\(provEnc)&page=\(clampedPage)"
        } else {
            let qEnc = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            urlStr = "\(RadioSharedConstants.gifAPIBaseURL)/search?provider=\(provEnc)&q=\(qEnc)&page=\(clampedPage)"
        }
        guard let url = URL(string: urlStr) else {
            return GifSearchPage(provider: provider, hasNext: false, items: [])
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8.0
        req.setValue("MikesRadioApp/5.6.1 (iOS)", forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return GifSearchPage(provider: provider, hasNext: false, items: [])
            }
            let outProv = JSONParseHelpers.string(json, "provider", default: provider)
            let hasNext = JSONParseHelpers.bool(json, "hasNext")
            let rawItems = json["items"] as? [[String: Any]] ?? []
            let items: [GifItem] = rawItems.compactMap { row in
                let itemUrl = JSONParseHelpers.string(row, "url")
                guard !itemUrl.isEmpty else { return nil }
                let preview = JSONParseHelpers.string(row, "previewUrl", default: itemUrl)
                let id = JSONParseHelpers.string(row, "id", default: itemUrl)
                let title = JSONParseHelpers.string(row, "title")
                let prov = JSONParseHelpers.string(row, "provider", default: outProv)
                return GifItem(id: id, title: title, url: itemUrl, previewUrl: preview, provider: prov)
            }
            return GifSearchPage(provider: outProv, hasNext: hasNext, items: items)
        } catch {
            return GifSearchPage(provider: provider, hasNext: false, items: [])
        }
    }

    func resolveShareUrl(_ shareUrl: String) async -> (mediaUrl: String, provider: String)? {
        if let hit = lock.withLock({ resolveCache[shareUrl] }) {
            return hit
        }
        let enc = shareUrl.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? shareUrl
        guard let url = URL(string: "\(RadioSharedConstants.gifAPIBaseURL)/resolve?url=\(enc)") else {
            return nil
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 7.0
        req.setValue("MikesRadioApp/5.6.1 (iOS)", forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  JSONParseHelpers.bool(json, "ok") else {
                return nil
            }
            let mediaUrl = JSONParseHelpers.string(json, "mediaUrl")
            let provider = JSONParseHelpers.string(json, "provider", default: "GIF")
            guard !mediaUrl.isEmpty else { return nil }
            lock.withLock { resolveCache[shareUrl] = (mediaUrl, provider) }
            return (mediaUrl, provider)
        } catch {
            return nil
        }
    }

    // MARK: - Message Parsing

    static func parseMessage(_ rawText: String) -> ParsedChatMessage {
        let ns = rawText as NSString
        let matches = tokenRegex.matches(in: rawText, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else {
            return ParsedChatMessage(displayText: rawText.trimmingCharacters(in: .whitespacesAndNewlines), gifs: [], nonGifUrls: [])
        }

        var gifs: [GifMatch] = []
        var nonGifUrls: [String] = []
        var output = ""
        var cursor = 0

        for m in matches {
            if m.range.location > cursor {
                output += ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
            }
            let legacyRange = m.range(at: 1)
            let plainRange = m.range(at: 2)

            if legacyRange.location != NSNotFound {
                let legacyUrl = ns.substring(with: legacyRange)
                if let classified = classifyUrl(legacyUrl) {
                    gifs.append(classified)
                } else {
                    gifs.append(GifMatch(kind: .direct, mediaUrl: legacyUrl, provider: "GIF", originalUrl: legacyUrl))
                }
            } else if plainRange.location != NSNotFound {
                let rawUrl = ns.substring(with: plainRange)
                let (cleanUrl, trailing) = stripTrailingPunctuation(rawUrl)
                if let classified = classifyUrl(cleanUrl) {
                    gifs.append(classified)
                    output += trailing
                } else {
                    nonGifUrls.append(cleanUrl)
                    output += rawUrl
                }
            }
            cursor = m.range.location + m.range.length
        }

        if cursor < ns.length {
            output += ns.substring(from: cursor)
        }

        let collapsedSpaces = output.replacingOccurrences(of: #"[ \t]{2,}"#, with: " ", options: .regularExpression)
        let collapsedNewlines = collapsedSpaces.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
        return ParsedChatMessage(
            displayText: collapsedNewlines.trimmingCharacters(in: .whitespacesAndNewlines),
            gifs: gifs,
            nonGifUrls: nonGifUrls
        )
    }

    static func formatPreviewText(_ rawText: String) -> String {
        let parsed = parseMessage(rawText)
        if parsed.gifs.isEmpty { return rawText.trimmingCharacters(in: .whitespacesAndNewlines) }
        if parsed.displayText.isEmpty { return "🎞️ Sent a GIF" }
        return "\(parsed.displayText) 🎞️"
    }

    private static func stripTrailingPunctuation(_ url: String) -> (String, String) {
        let trailingChars = CharacterSet(charactersIn: ".,;:!?'\"])}>")
        var clean = url
        var trailing = ""
        while let last = clean.unicodeScalars.last, trailingChars.contains(last) {
            if last == ")" {
                let opens = clean.filter { $0 == "(" }.count
                let closes = clean.filter { $0 == ")" }.count
                if opens >= closes { break }
            }
            trailing = String(clean.removeLast()) + trailing
        }
        return (clean, trailing)
    }

    private static func classifyUrl(_ urlStr: String) -> GifMatch? {
        guard let url = URL(string: urlStr), let host = url.host?.lowercased() else { return nil }
        let pathLower = url.path.lowercased()

        // Direct allowlist
        if host == "i.giphy.com" || giphyMediaHostRegex.firstMatch(in: host, range: NSRange(location: 0, length: host.utf16.count)) != nil {
            return GifMatch(kind: .direct, mediaUrl: urlStr, provider: "GIPHY", originalUrl: urlStr)
        }
        if host == "media.tenor.com" || host == "media1.tenor.com" || host == "c.tenor.com" {
            return GifMatch(kind: .direct, mediaUrl: urlStr, provider: "TENOR", originalUrl: urlStr)
        }
        if host == "static.klipy.com" || host == "media.klipy.com" || host == "cdn.klipy.com" {
            return GifMatch(kind: .direct, mediaUrl: urlStr, provider: "KLIPY", originalUrl: urlStr)
        }
        if host == "i.imgur.com" {
            if pathLower.hasSuffix(".gif") || pathLower.hasSuffix(".webp") {
                return GifMatch(kind: .direct, mediaUrl: urlStr, provider: "IMGUR", originalUrl: urlStr)
            }
            if pathLower.hasSuffix(".gifv") {
                let rewritten = urlStr.replacingOccurrences(of: #"\.gifv(\?.*)?$"#, with: ".gif$1", options: [.regularExpression, .caseInsensitive])
                return GifMatch(kind: .direct, mediaUrl: rewritten, provider: "IMGUR", originalUrl: urlStr)
            }
        }
        if host == "i.imgflip.com" && pathLower.hasSuffix(".gif") {
            return GifMatch(kind: .direct, mediaUrl: urlStr, provider: "IMGFLIP", originalUrl: urlStr)
        }
        if host == "i.gifer.com" && (pathLower.hasSuffix(".gif") || pathLower.hasSuffix(".webp")) {
            return GifMatch(kind: .direct, mediaUrl: urlStr, provider: "GIFER", originalUrl: urlStr)
        }

        // Share links resolved via /gif-api/resolve
        if host == "giphy.com" || host == "www.giphy.com" || host == "gph.is" {
            return GifMatch(kind: .share, mediaUrl: urlStr, provider: "GIPHY", originalUrl: urlStr)
        }
        if host == "tenor.com" || host == "www.tenor.com" {
            return GifMatch(kind: .share, mediaUrl: urlStr, provider: "TENOR", originalUrl: urlStr)
        }
        if host == "klipy.com" || host == "www.klipy.com" {
            return GifMatch(kind: .share, mediaUrl: urlStr, provider: "KLIPY", originalUrl: urlStr)
        }
        if host == "imgur.com" || host == "www.imgur.com" {
            return GifMatch(kind: .share, mediaUrl: urlStr, provider: "IMGUR", originalUrl: urlStr)
        }
        if host == "gifer.com" || host == "www.gifer.com" {
            return GifMatch(kind: .share, mediaUrl: urlStr, provider: "GIFER", originalUrl: urlStr)
        }
        return nil
    }

    // MARK: - Native Animated Image Decoding (ImageIO)

    static func decodeAnimatedImage(from data: Data, maxDimension: CGFloat = 480) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return UIImage(data: data)
        }
        let count = CGImageSourceGetCount(source)
        if count <= 1 {
            return decodeThumbnail(source: source, index: 0, maxDimension: maxDimension) ?? UIImage(data: data)
        }

        // Cap decoded frames to keep memory lean on iOS
        let maxFrames = 60
        let step = max(1, count / maxFrames)
        var frames: [UIImage] = []
        var totalDuration: Double = 0

        for idx in stride(from: 0, to: count, by: step) {
            if let img = decodeThumbnail(source: source, index: idx, maxDimension: maxDimension) {
                frames.append(img)
                totalDuration += frameDuration(source: source, index: idx) * Double(step)
            }
        }
        guard !frames.isEmpty else { return UIImage(data: data) }
        if frames.count == 1 { return frames[0] }
        return UIImage.animatedImage(with: frames, duration: max(0.1, totalDuration))
    }

    private static func decodeThumbnail(source: CGImageSource, index: Int, maxDimension: CGFloat) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimension,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cg)
    }

    private static func frameDuration(source: CGImageSource, index: Int) -> Double {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] else {
            return 0.08
        }
        if let gifProps = props[kCGImagePropertyGIFDictionary] as? [CFString: Any] {
            let unclamped = gifProps[kCGImagePropertyGIFUnclampedDelayTime] as? Double
            let clamped = gifProps[kCGImagePropertyGIFDelayTime] as? Double
            let delay = unclamped ?? clamped ?? 0.08
            return delay < 0.02 ? 0.08 : delay
        }
        if let webpProps = props[kCGImagePropertyWebPDictionary] as? [CFString: Any] {
            let unclamped = webpProps[kCGImagePropertyWebPUnclampedDelayTime] as? Double
            let clamped = webpProps[kCGImagePropertyWebPDelayTime] as? Double
            let delay = unclamped ?? clamped ?? 0.08
            return delay < 0.02 ? 0.08 : delay
        }
        return 0.08
    }
}
