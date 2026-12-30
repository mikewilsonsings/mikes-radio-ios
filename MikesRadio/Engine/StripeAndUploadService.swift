import Foundation
import UniformTypeIdentifiers
import WebKit

struct TrackUploadResponse {
    let ok: Bool
    let genre: String
    let message: String
    let studioLocked: Bool
}

enum StripeAndUploadService {
    /// Creates a Stripe Checkout session via the exact existing backend endpoint,
    /// forwarding the live WKWebView session cookies.
    static func createStripeCheckoutSession(bundleId: String) async -> Result<URL, Error> {
        guard let endpoint = URL(string: "https://club.mikesradio.com/api/profile/points-store/stripe/checkout-session") else {
            return .failure(NSError(domain: "Stripe", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid Stripe endpoint URL."]))
        }

        let cookieHeader = await ClubAvatarLoader.cookieHeader(for: endpoint)
        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.timeoutInterval = 20.0
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        if !cookieHeader.isEmpty {
            req.setValue(cookieHeader, forHTTPHeaderField: "Cookie")
        }

        let payload: [String: Any] = [
            "bundle_id": bundleId,
            "platform": "ios"
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
            if (200...299).contains(code),
               JSONParseHelpers.bool(json, "ok"),
               let urlStr = json["url"] as? String,
               urlStr.hasPrefix("https://"),
               let checkoutUrl = URL(string: urlStr) {
                return .success(checkoutUrl)
            }
            let detail = JSONParseHelpers.string(json, "detail")
            let fallback = String(data: data, encoding: .utf8) ?? "Could not start Stripe Checkout (HTTP \(code))"
            let msg = detail.isEmpty ? fallback : detail
            return .failure(NSError(domain: "Stripe", code: code, userInfo: [NSLocalizedDescriptionKey: msg]))
        } catch {
            return .failure(error)
        }
    }

    /// Uploads an original AI audio track (and optional cover art) to /api/upload-track
    /// using the exact multipart/form-data fields expected by the Mike's Radio backend.
    static func uploadTrackMultipart(
        artist: String,
        title: String,
        genre: String,
        lyrics: String,
        attestation: Bool,
        audioFileURL: URL,
        coverImageURL: URL?
    ) async -> TrackUploadResponse {
        guard let endpoint = URL(string: "https://club.mikesradio.com/api/upload-track") else {
            return TrackUploadResponse(ok: false, genre: "", message: "Invalid upload URL", studioLocked: false)
        }

        let boundary = "----MikesRadioiOS\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
        let cookieHeader = await ClubAvatarLoader.cookieHeader(for: endpoint)

        let audioAccess = audioFileURL.startAccessingSecurityScopedResource()
        defer { if audioAccess { audioFileURL.stopAccessingSecurityScopedResource() } }

        let coverAccess = coverImageURL?.startAccessingSecurityScopedResource() ?? false
        defer { if coverAccess { coverImageURL?.stopAccessingSecurityScopedResource() } }

        guard let audioData = try? Data(contentsOf: audioFileURL) else {
            return TrackUploadResponse(ok: false, genre: "", message: "Could not read selected audio file.", studioLocked: false)
        }

        var body = Data()

        func appendField(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(value)\r\n".data(using: .utf8)!)
        }

        func appendFile(_ fieldName: String, filename: String, mimeType: String, fileData: Data) {
            let safeName = filename.replacingOccurrences(of: "\"", with: "")
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(fieldName)\"; filename=\"\(safeName)\"\r\n".data(using: .utf8)!)
            body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
            body.append(fileData)
            body.append("\r\n".data(using: .utf8)!)
        }

        appendField("artist", artist)
        appendField("title", title)
        appendField("original_attestation", attestation ? "true" : "false")
        if !genre.isEmpty {
            appendField("genre", genre)
        }
        if !lyrics.isEmpty {
            appendField("lyrics", lyrics)
        }

        let audioName = audioFileURL.lastPathComponent.isEmpty ? "upload.mp3" : audioFileURL.lastPathComponent
        let audioMime = mimeType(for: audioFileURL, fallback: "audio/mpeg")
        appendFile("file", filename: audioName, mimeType: audioMime, fileData: audioData)

        if let coverURL = coverImageURL, let coverData = try? Data(contentsOf: coverURL), !coverData.isEmpty {
            let coverName = coverURL.lastPathComponent.isEmpty ? "cover.jpg" : coverURL.lastPathComponent
            let coverMime = mimeType(for: coverURL, fallback: "image/jpeg")
            appendFile("cover", filename: coverName, mimeType: coverMime, fileData: coverData)
        }

        body.append("--\(boundary)--\r\n".data(using: .utf8)!)

        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.timeoutInterval = 240.0
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        if !cookieHeader.isEmpty {
            req.setValue(cookieHeader, forHTTPHeaderField: "Cookie")
        }
        req.httpBody = body

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
            if (200...299).contains(code) {
                let g = JSONParseHelpers.string(json, "genre", default: JSONParseHelpers.string(json, "detected_genre", default: "Station Mix"))
                return TrackUploadResponse(ok: true, genre: g, message: "✅ Track uploaded to \(g)!", studioLocked: false)
            }
            let detail = JSONParseHelpers.string(json, "detail")
            let raw = String(data: data, encoding: .utf8) ?? "Upload failed (HTTP \(code))"
            let msg = detail.isEmpty ? raw : detail
            let locked = msg.localizedCaseInsensitiveContains("Studio locked")
            return TrackUploadResponse(ok: false, genre: "", message: msg, studioLocked: locked)
        } catch {
            return TrackUploadResponse(ok: false, genre: "", message: error.localizedDescription, studioLocked: false)
        }
    }

    private static func mimeType(for url: URL, fallback: String) -> String {
        if let type = UTType(filenameExtension: url.pathExtension), let mime = type.preferredMIMEType {
            return mime
        }
        return fallback
    }
}
