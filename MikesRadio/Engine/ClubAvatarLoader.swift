import Combine
import Foundation
import UIKit
import WebKit

@MainActor
final class ClubAvatarLoader: ObservableObject {
    static let shared = ClubAvatarLoader()

    @Published private(set) var mapVersion: Int = 0

    private var avatarUrlsByUser: [String: String] = [:]
    private var imageCache: [String: UIImage] = [:]
    private var failedUrls: [String: Date] = [:]
    private var inFlight: [String: Task<UIImage?, Never>] = [:]

    private init() {}

    static func twoLetterInitials(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "?" }
        return String(trimmed.prefix(2)).uppercased()
    }

    static func normalizeUrl(_ raw: String?) -> String {
        guard let raw else { return "" }
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return "" }
        if s.hasPrefix("http://") || s.hasPrefix("https://") { return s }
        if s.hasPrefix("/") { return RadioSharedConstants.siteOrigin + s }
        return RadioSharedConstants.siteOrigin + "/" + s
    }

    func rememberAvatar(username: String, rawUrl: String) {
        let key = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let url = Self.normalizeUrl(rawUrl)
        guard !key.isEmpty, !url.isEmpty else { return }
        if avatarUrlsByUser[key] != url {
            avatarUrlsByUser[key] = url
            mapVersion += 1
        }
    }

    @discardableResult
    func updateAvatarMapFromJson(_ rawJson: String) -> Bool {
        let parsed = JSONParseHelpers.parseDict(rawJson)
        var next: [String: String] = [:]
        for (k, v) in parsed {
            let cleanKey = k.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let cleanUrl = Self.normalizeUrl("\(v)")
            if !cleanKey.isEmpty, !cleanUrl.isEmpty {
                next[cleanKey] = cleanUrl
            }
        }
        guard next != avatarUrlsByUser else { return false }
        avatarUrlsByUser = next
        if !next.isEmpty {
            failedUrls.removeAll()
        }
        mapVersion += 1
        return true
    }

    func resolveUrl(username: String, explicitUrl: String = "") -> String {
        let normExplicit = Self.normalizeUrl(explicitUrl)
        if !normExplicit.isEmpty {
            rememberAvatar(username: username, rawUrl: normExplicit)
            return normExplicit
        }
        let key = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return avatarUrlsByUser[key] ?? ""
    }

    func cachedImage(for urlString: String) -> UIImage? {
        imageCache[urlString]
    }

    func loadAvatar(username: String, explicitUrl: String = "") async -> UIImage? {
        let urlStr = resolveUrl(username: username, explicitUrl: explicitUrl)
        guard !urlStr.isEmpty, let url = URL(string: urlStr) else { return nil }
        if let cached = imageCache[urlStr] { return cached }
        if let failedAt = failedUrls[urlStr], Date().timeIntervalSince(failedAt) < 60.0 {
            return nil
        }
        if let existing = inFlight[urlStr] {
            return await existing.value
        }

        let task = Task<UIImage?, Never> {
            let cookieHeader = await Self.cookieHeader(for: url)
            var req = URLRequest(url: url)
            req.timeoutInterval = 7.0
            req.setValue("MikesRadioApp/5.6.1 (iOS)", forHTTPHeaderField: "User-Agent")
            req.setValue("https://club.mikesradio.com/", forHTTPHeaderField: "Referer")
            if !cookieHeader.isEmpty {
                req.setValue(cookieHeader, forHTTPHeaderField: "Cookie")
            }
            do {
                let (data, response) = try await URLSession.shared.data(for: req)
                guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                      let rawImage = UIImage(data: data) else {
                    return nil
                }
                return Self.squareResize(rawImage, targetPx: 160)
            } catch {
                return nil
            }
        }

        inFlight[urlStr] = task
        let img = await task.value
        inFlight.removeValue(forKey: urlStr)

        if let img {
            if imageCache.count > 160 {
                imageCache.removeAll()
            }
            imageCache[urlStr] = img
        } else {
            failedUrls[urlStr] = Date()
        }
        return img
    }

    static func cookieHeader(for url: URL) async -> String {
        let cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        let host = (url.host ?? "club.mikesradio.com").lowercased()
        let matching = cookies.filter { cookie in
            let domain = cookie.domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
            return host == domain || host.hasSuffix("." + domain) || domain.contains("mikesradio.com")
        }
        return matching.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
    }

    private static func squareResize(_ image: UIImage, targetPx: CGFloat) -> UIImage {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image }
        let side = min(size.width, size.height)
        let origin = CGPoint(x: (size.width - side) / 2.0, y: (size.height - side) / 2.0)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: targetPx, height: targetPx), format: format)
        return renderer.image { _ in
            let scale = targetPx / side
            let drawRect = CGRect(
                x: -origin.x * scale,
                y: -origin.y * scale,
                width: size.width * scale,
                height: size.height * scale
            )
            image.draw(in: drawRect)
        }
    }
}
