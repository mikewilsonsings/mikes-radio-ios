import Foundation

struct OtaSyncResult {
    let updated: Bool
    let otaVersion: Int
    let notes: String
}

struct AppVersionInfo {
    let versionCode: Int
    let versionName: String
    let releaseNotes: String
}

final class OtaAndUpdateManager {
    static let shared = OtaAndUpdateManager()

    private let prefs = UserDefaults.standard
    private let otaVersionKey = "mikes_radio_ota_version"
    private let otaNotesKey = "mikes_radio_ota_notes"
    private let quickCmdsKey = "mikes_radio_ota_quick_cmds"

    static let fallbackQuickCommands: [String] = [
        "!np", "!next", "!trivia", "!icebreaker", "!slots 5",
        "!hype", "!scores", "!bonus", "!fps", "!quest", "!help"
    ]

    private var bridgeFileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("club-bridge.js")
    }

    var currentOtaVersion: Int {
        prefs.integer(forKey: otaVersionKey)
    }

    var currentOtaNotes: String {
        prefs.string(forKey: otaNotesKey) ?? ""
    }

    var quickChatCommands: [String] {
        if let saved = prefs.stringArray(forKey: quickCmdsKey), !saved.isEmpty {
            return saved
        }
        return Self.fallbackQuickCommands
    }

    func cachedBridgeJS() -> String? {
        guard let str = try? String(contentsOf: bridgeFileURL, encoding: .utf8), !str.isEmpty else {
            return nil
        }
        return str
    }

    func syncOta(force: Bool = false) async -> OtaSyncResult {
        let ts = Int(Date().timeIntervalSince1970 * 1000)
        guard let url = URL(string: "\(RadioSharedConstants.otaJSONURL)?t=\(ts)") else {
            return OtaSyncResult(updated: false, otaVersion: currentOtaVersion, notes: currentOtaNotes)
        }
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        req.timeoutInterval = 8.0

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return OtaSyncResult(updated: false, otaVersion: currentOtaVersion, notes: currentOtaNotes)
            }

            let remoteVer = JSONParseHelpers.int(json, "otaVersion")
            let notes = JSONParseHelpers.string(json, "notes")
            let bridgeUrlStr = JSONParseHelpers.string(json, "bridgeJsUrl", default: RadioSharedConstants.bridgeJSFallbackURL)
            if let cmds = json["quickChatCommands"] as? [String], !cmds.isEmpty {
                prefs.set(cmds, forKey: quickCmdsKey)
            }

            let needsDownload = force || remoteVer > currentOtaVersion || cachedBridgeJS() == nil
            if needsDownload, bridgeUrlStr.hasPrefix("https://"),
               let jsUrl = URL(string: "\(bridgeUrlStr)?t=\(ts)") {
                var jsReq = URLRequest(url: jsUrl)
                jsReq.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
                jsReq.timeoutInterval = 10.0
                if let (jsData, jsResp) = try? await URLSession.shared.data(for: jsReq),
                   let jsHttp = jsResp as? HTTPURLResponse, (200...299).contains(jsHttp.statusCode),
                   let jsStr = String(data: jsData, encoding: .utf8), !jsStr.isEmpty {
                    try? jsStr.write(to: bridgeFileURL, atomically: true, encoding: .utf8)
                }
            }

            let didUpdate = remoteVer > currentOtaVersion
            if remoteVer > 0 {
                prefs.set(remoteVer, forKey: otaVersionKey)
            }
            if !notes.isEmpty {
                prefs.set(notes, forKey: otaNotesKey)
            }
            return OtaSyncResult(updated: didUpdate || force, otaVersion: max(remoteVer, currentOtaVersion), notes: notes)
        } catch {
            return OtaSyncResult(updated: false, otaVersion: currentOtaVersion, notes: currentOtaNotes)
        }
    }

    func checkLatestVersion() async -> AppVersionInfo? {
        guard let url = URL(string: RadioSharedConstants.versionJSONURL) else { return nil }
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        req.timeoutInterval = 8.0
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return nil
            }
            let code = JSONParseHelpers.int(json, "versionCode")
            let name = JSONParseHelpers.string(json, "versionName")
            let notes = JSONParseHelpers.string(json, "releaseNotes")
            guard code > 0, !name.isEmpty else { return nil }
            return AppVersionInfo(versionCode: code, versionName: name, releaseNotes: notes)
        } catch {
            return nil
        }
    }
}
