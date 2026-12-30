import Combine
import Foundation
import UIKit
import WebKit

/// Central SwiftUI/UIKit coordinator mirroring Android's MainActivity + ClubActions (99 actions).
@MainActor
final class ClubActionRouter: ObservableObject {
    static let shared = ClubActionRouter()

    // MARK: - Live State & UI Overlays
    @Published var clubState = ClubLiveState()
    @Published var radarEnabled: Bool = true
    @Published var joystickEnabled: Bool = true
    @Published var thirdPersonZoom: Float = 1.0

    // Splash & Offline
    @Published var splashVisible: Bool = true
    @Published var splashProgress: Int = 10
    @Published var splashStatus: String = "Connecting to Mike's Radio 3D Club..."
    @Published var offlineVisible: Bool = false
    @Published var offlineDetail: String = "Could not reach club.mikesradio.com. Check your internet connection and tap Retry."

    // Active Hub / Standalone Popup Sheet
    @Published var activeSheet: ActiveHubSheet?

    // Native Chat & Dedicated 1-on-1 DM Window
    @Published var isChatOverlayOpen: Bool = false
    @Published var chatIsDmTab: Bool = false
    @Published var roomMessages: [ChatMessageItem] = []
    @Published var unreadChatCount: Int = 0
    @Published var onlineParticipants: [OnlineParticipant] = []

    @Published var isDmWindowOpen: Bool = false
    @Published var dmWindowOpenedFromChat: Bool = false
    @Published var dmWindowThreadKey: String = ""
    @Published var dmWindowTargetId: String = ""
    @Published var dmWindowTargetName: String = ""
    @Published var dmWindowTargetIsMod: Bool = false
    @Published var dmWindowOtherAlert: (threadKey: String, targetId: String, sender: String, preview: String)?

    // Fullscreen In-App Game Overlay
    @Published var isInAppGameOpen: Bool = false
    @Published var inAppGameTitle: String = "Club Game"
    @Published var inAppGameURL: URL?

    // Live Events & ModBot Video Feed
    @Published var liveTriviaPayload = TriviaLivePayload()
    @Published var liveIcebreakerPayload = IcebreakerLivePayload()
    @Published var cachedSaleCatalog = PointsStorePayload()
    @Published var modBotVideoFrame: UIImage?
    @Published var modBotVideoLabel: String = "ModBot"
    @Published var modBotVideoStatus: String = "Connecting ModBot video..."
    @Published var latestGameFeedMessage: ChatMessageItem?
    @Published var quickChatCommands: [String] = OtaAndUpdateManager.shared.quickChatCommands
    @Published var otaVersion: Int = OtaAndUpdateManager.shared.currentOtaVersion

    // Toast & Share Sheet & File Export
    @Published var toastMessage: String?
    @Published var sharePayload: [Any]?
    @Published var pendingURLToOpen: URL?

    // WebView reference & Reload Trigger
    weak var webView: WKWebView?
    @Published var webViewInstanceId = UUID()
    var initialLoadURL: URL = RadioSharedConstants.siteURL

    // Internal tracking
    private var reqCounter: Int = 1
    private var pendingAsyncCallbacks: [Int: ([String: Any]) -> Void] = [:]
    private var recentChatDedupe: [(key: String, at: TimeInterval)] = []
    private var lastAutoOpenedTriviaId: String = ""
    private var lastAutoOpenedIceId: String = ""
    private var salePopupCheckedForUser: String = ""
    private var salePopupCheckInFlight: Bool = false
    private var splashFailsafeTask: Task<Void, Never>?
    private var toastHideTask: Task<Void, Never>?
    private var dmOtherAlertTask: Task<Void, Never>?
    private var lastOtaCheckDate: Date = .distantPast
    private var lastCrashRecoveryDate: Date = .distantPast
    private var isAppInForeground: Bool = true
    private var pendingOpenChatOnReady: Bool = false
    private var pendingOpenDmTargetId: String = ""
    private var pendingOpenDmTargetName: String = ""
    private var joyW = false, joyS = false, joyA = false, joyD = false
    private var modBotDecodeBusy = false

    let radio = RadioAudioEngine.shared
    let chatHeads = ChatHeadStore.shared

    private init() {
        wireCallbacks()
        startSplashFailsafe()
        Task { await syncOtaOnStartup() }
    }

    private func wireCallbacks() {
        radio.onPlaybackStateChanged = { [weak self] in
            self?.syncNativeRadioStateToClubStateAndWeb()
        }
        radio.onNetworkChanged = { [weak self] in
            self?.evalJS("if(window.__mrBackgroundHeartbeat)window.__mrBackgroundHeartbeat(true);")
        }
        chatHeads.onSendDmBridge = { [weak self] targetId, targetName, text in
            self?.sendClubChat(text: text, isPrivate: true, targetId: targetId, targetName: targetName)
        }
        chatHeads.onSendRoomChatBridge = { [weak self] text in
            self?.sendClubChat(text: text, isPrivate: false, targetId: "", targetName: "")
        }
        chatHeads.onFetchOnlineUsersBridge = { [weak self] completion in
            self?.fetchOnlineParticipants(completion: completion)
        }
    }

    var totalUnreadBadgeCount: Int {
        unreadChatCount + chatHeads.allThreadsUnread
    }

    var showClubBars: Bool {
        clubState.inClub && !clubState.loungeOpen
    }

    // MARK: - App Lifecycle & Deep Links

    func handleScenePhaseChanged(active: Bool) {
        isAppInForeground = active
        if active {
            evalJS("window.__mrAppBackground=false;if(window.__mrSetAppBackground)window.__mrSetAppBackground(false);if(window.__mrBackgroundHeartbeat)window.__mrBackgroundHeartbeat(false);")
            if Date().timeIntervalSince(lastOtaCheckDate) > 600 {
                Task { await syncOtaOnStartup() }
            }
        } else {
            resetJoystick()
            evalJS("window.__mrAppBackground=true;if(window.__mrSetAppBackground)window.__mrSetAppBackground(true);")
        }
    }

    func handleIncomingURL(_ url: URL) {
        let host = (url.host ?? "").lowercased()
        if host == "club.mikesradio.com" || host == "about.mikesradio.com" {
            if let doc = legalDocType(from: url) {
                openLegalDocument(doc)
                return
            }
            if let wv = webView {
                wv.load(URLRequest(url: url))
            } else {
                initialLoadURL = url
            }
        } else if url.scheme == "mikesradio" {
            if host == "passkey-auth" {
                handlePasskeyAuthCallback(url: url)
            } else if host == "passkey-register" {
                handlePasskeyRegisterCallback(url: url)
            } else if host == "chat" {
                openLiveChat()
            } else if host == "play" {
                radio.togglePlay()
            } else if host == "mute" {
                radio.toggleMute()
            }
        }
    }

    private func jsQuoted(_ str: String) -> String {
        if let data = try? JSONSerialization.data(withJSONObject: [str]),
           let arr = String(data: data, encoding: .utf8),
           arr.count >= 2 {
            return String(arr.dropFirst().dropLast())
        }
        let escaped = str
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
        return "\"\(escaped)\""
    }

    private func handlePasskeyAuthCallback(url: URL) {
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let items = comps?.queryItems ?? []
        let token = items.first(where: { $0.name == "token" })?.value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let rawNext = items.first(where: { $0.name == "next" })?.value ?? "/"
        let safeNext = (rawNext.hasPrefix("/") && !rawNext.hasPrefix("//") && !rawNext.hasPrefix("/login")) ? rawNext : "/"
        let errMsg = items.first(where: { $0.name == "error" })?.value ?? ""

        if !token.isEmpty {
            var destComps = URLComponents(string: "https://club.mikesradio.com/api/auth/app-handoff/consume")
            destComps?.queryItems = [
                URLQueryItem(name: "token", value: token),
                URLQueryItem(name: "next", value: safeNext)
            ]
            if let destURL = destComps?.url {
                if let wv = webView {
                    wv.load(URLRequest(url: destURL))
                } else {
                    initialLoadURL = destURL
                }
            }
        } else {
            let qErr = jsQuoted(errMsg)
            evalJS("if(typeof window.__mrOnAppPasskeyLoginResult==='function') window.__mrOnAppPasskeyLoginResult(true, \(qErr));")
        }
    }

    private func handlePasskeyRegisterCallback(url: URL) {
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let items = comps?.queryItems ?? []
        let okVal = (items.first(where: { $0.name == "ok" })?.value ?? "").lowercased()
        let ok = (okVal == "1" || okVal == "true")
        let cancelled = (items.first(where: { $0.name == "cancelled" })?.value == "1")
        let rawMsg = items.first(where: { $0.name == "message" })?.value ?? ""
        let msg = rawMsg.isEmpty
            ? (ok ? "Passkey added!" : (cancelled ? "Passkey setup was cancelled." : "Passkey setup failed."))
            : rawMsg
        let qMsg = jsQuoted(msg)
        evalJS("if(typeof window.__mrOnAppPasskeyRegisterResult==='function') window.__mrOnAppPasskeyRegisterResult(\(ok ? "true" : "false"), \(qMsg));")
    }

    func handleNotificationTap(openChat: Bool, isPrivate: Bool, targetId: String, targetName: String) {
        guard openChat else { return }
        if clubState.inClub {
            if isPrivate && !targetName.isEmpty {
                openDirectMessage(targetId: targetId, targetName: targetName)
            } else {
                openLiveChat()
            }
        } else {
            pendingOpenChatOnReady = true
            pendingOpenDmTargetId = targetId
            pendingOpenDmTargetName = targetName
        }
    }

    // MARK: - Splash & Toast

    private func startSplashFailsafe() {
        splashFailsafeTask?.cancel()
        splashFailsafeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 120_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self?.dismissSplash()
            }
        }
    }

    func updateWebLoadProgress(_ fraction: Double) {
        guard splashVisible else { return }
        let mapped = min(28, max(10, Int(10 + fraction * 18)))
        if mapped > splashProgress {
            splashProgress = mapped
        }
    }

    func dismissSplash() {
        guard splashVisible else { return }
        splashFailsafeTask?.cancel()
        splashProgress = 100
        splashVisible = false
        ClubNotificationManager.shared.registerCategoriesAndRequestPermission()
        scheduleSaleLoginPopupCheck()
    }

    func showToast(_ message: String) {
        guard !message.isEmpty else { return }
        toastMessage = message
        toastHideTask?.cancel()
        toastHideTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self?.toastMessage = nil
            }
        }
    }

    // MARK: - JS Execution Helper

    func evalJS(_ script: String) {
        webView?.evaluateJavaScript(script, completionHandler: nil)
    }

    static func jsString(_ value: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: [value]),
              let arr = String(data: data, encoding: .utf8),
              arr.count >= 2 else {
            return "\"\""
        }
        return String(arr.dropFirst().dropLast())
    }

    // MARK: - Incoming JS Bridge Dispatcher (window.MikesRadioAndroid.*)

    func handleBridgeMessage(method: String, args: [Any]) {
        switch method {
        case "onPreloaderProgress":
            let pct = (args.indices.contains(0) ? (args[0] as? Int ?? Int("\(args[0])") ?? 0) : 0)
            let status = args.indices.contains(1) ? "\(args[1])" : ""
            let ready = args.indices.contains(2) ? (args[2] as? Bool ?? false) : false
            if ready {
                splashStatus = status.isEmpty ? "Entering Mike's Radio 3D Club..." : status
                dismissSplash()
            } else {
                let mapped = min(99, max(28, 28 + Int(Double(max(0, min(100, pct))) * 0.71)))
                splashProgress = max(splashProgress, mapped)
                if !status.isEmpty { splashStatus = status }
            }

        case "nativeRadioControl":
            let cmd = (args.indices.contains(0) ? "\(args[0])" : "").lowercased()
            let arg1 = args.indices.contains(1) ? "\(args[1])" : ""
            handleNativeRadioControl(cmd: cmd, arg1: arg1)

        case "onModBotVideoFrame":
            guard !modBotDecodeBusy, args.indices.contains(0), let b64 = args[0] as? String else { return }
            let label = args.indices.contains(1) ? "\(args[1])" : "ModBot"
            modBotDecodeBusy = true
            Task { [weak self] in
                let img = await Task.detached(priority: .userInitiated) {
                    Data(base64Encoded: b64).flatMap { UIImage(data: $0) }
                }.value
                guard let self else { return }
                self.modBotDecodeBusy = false
                if let img {
                    self.modBotVideoFrame = img
                    self.modBotVideoLabel = label.isEmpty ? "ModBot" : label
                    self.modBotVideoStatus = "LIVE"
                }
            }

        case "onModBotVideoStatus":
            if let status = args.first as? String, !status.isEmpty {
                modBotVideoStatus = status
            }

        case "onClubStateJson":
            if let raw = args.first as? String {
                applyClubStateJson(raw)
            }

        case "onAsyncData":
            let reqId = (args.indices.contains(0) ? (args[0] as? Int ?? Int("\(args[0])") ?? 0) : 0)
            let jsonStr = args.indices.contains(1) ? "\(args[1])" : "{}"
            if let cb = pendingAsyncCallbacks.removeValue(forKey: reqId) {
                cb(JSONParseHelpers.parseDict(jsonStr))
            }

        case "onAvatarMapJson":
            if let raw = args.first as? String {
                ClubAvatarLoader.shared.updateAvatarMapFromJson(raw)
            }

        case "onChatMessage":
            if let raw = args.first as? String {
                handleIncomingChatMessageJson(raw)
            }

        case "onUserSignedOn":
            let user = args.indices.contains(0) ? "\(args[0])" : ""
            let whereStr = args.indices.contains(1) ? "\(args[1])" : "club"
            if !user.isEmpty && !isAppInForeground {
                ClubNotificationManager.shared.notifyUserSignedOn(username: user, whereJoined: whereStr)
            }

        case "onLiveEventPopup":
            let kind = (args.indices.contains(0) ? "\(args[0])" : "").lowercased()
            let raw = args.indices.contains(1) ? "\(args[1])" : "{}"
            handleLiveEventPopup(kind: kind, rawJson: raw)

        case "onNativeRoute":
            if let route = args.first as? String {
                handleNativeRoute(route)
            }

        case "onNpcDialogue":
            let name = args.indices.contains(0) ? "\(args[0])" : "NPC"
            let role = args.indices.contains(1) ? "\(args[1])" : ""
            let text = args.indices.contains(2) ? "\(args[2])" : ""
            let btn = args.indices.contains(3) ? "\(args[3])" : ""
            activeSheet = .npcDialogue(name: name, role: role, text: text, stationBtnLabel: btn)

        case "onSessionEnded":
            let replaced = args.indices.contains(0) ? (args[0] as? Bool ?? false) : false
            let reason = args.indices.contains(1) ? "\(args[1])" : ""
            performFullNativeSessionTeardown(navigateToLogin: reason != "logged_out", replaced: replaced)

        case "onWebGLFatalCrash":
            if isAppInForeground {
                recoverWebViewFromCrash(reason: "WebGL context lost")
            }

        case "launchGooglePayBundle":
            // On iOS, route web bundle purchase directly to Stripe Checkout
            if let bundleId = args.first as? String, !bundleId.isEmpty {
                purchasePointsWithStripeCheckout(bundleId: bundleId) { [weak self] ok, msg in
                    if !ok { self?.showToast(msg) }
                }
            }

        case "openExternalUrl":
            if let s = args.first as? String, (s.hasPrefix("http://") || s.hasPrefix("https://")), let u = URL(string: s) {
                openExternalUrl(u)
            }

        case "openLegalDoc":
            let doc = args.first as? String ?? "privacy"
            openLegalDocument(doc)

        case "showNativeToast":
            if let msg = args.first as? String { showToast(msg) }

        case "shareText":
            let title = args.indices.contains(0) ? "\(args[0])" : "Mike's Radio"
            let text = args.indices.contains(1) ? "\(args[1])" : ""
            let urlStr = args.indices.contains(2) ? "\(args[2])" : ""
            var items: [Any] = []
            let combined = [title, text].filter { !$0.isEmpty }.joined(separator: "\n")
            if !combined.isEmpty { items.append(combined) }
            if let u = URL(string: urlStr), !urlStr.isEmpty { items.append(u) }
            if !items.isEmpty { sharePayload = items }

        case "saveTextFile":
            let filename = args.indices.contains(0) ? "\(args[0])" : "mikes-radio.m3u"
            let content = args.indices.contains(1) ? "\(args[1])" : ""
            saveAndShareTextFile(filename: filename, content: content)

        case "startAppPasskeyLogin":
            let identifier = args.indices.contains(0) ? "\(args[0])" : ""
            let nextPath = args.indices.contains(1) ? "\(args[1])" : "/"
            PasskeyAuthManager.shared.startPasskeyLogin(identifier: identifier, nextPath: nextPath) { [weak self] result in
                guard let self else { return }
                switch result {
                case .success(let callbackURL):
                    self.handlePasskeyAuthCallback(url: callbackURL)
                case .failure(let error):
                    let isCancelled = PasskeyAuthManager.isCancelled(error)
                    let msg = isCancelled ? "" : error.localizedDescription
                    let qMsg = self.jsQuoted(msg)
                    self.evalJS("if(typeof window.__mrOnAppPasskeyLoginResult==='function') window.__mrOnAppPasskeyLoginResult(\(isCancelled ? "true" : "false"), \(qMsg));")
                }
            }

        case "startAppPasskeyRegister":
            let ticket = args.indices.contains(0) ? "\(args[0])" : ""
            let passkeyName = args.indices.contains(1) ? "\(args[1])" : ""
            PasskeyAuthManager.shared.startPasskeyRegister(ticket: ticket, passkeyName: passkeyName) { [weak self] result in
                guard let self else { return }
                switch result {
                case .success(let callbackURL):
                    self.handlePasskeyRegisterCallback(url: callbackURL)
                case .failure(let error):
                    let isCancelled = PasskeyAuthManager.isCancelled(error)
                    let msg = isCancelled ? "Passkey setup was cancelled." : error.localizedDescription
                    let qMsg = self.jsQuoted(msg)
                    self.evalJS("if(typeof window.__mrOnAppPasskeyRegisterResult==='function') window.__mrOnAppPasskeyRegisterResult(false, \(qMsg));")
                }
            }

        default:
            break
        }
    }

    private func handleNativeRadioControl(cmd: String, arg1: String) {
        switch cmd {
        case "play":
            stopWebAudio()
            radio.play()
        case "pause":
            radio.pause()
        case "toggle":
            togglePlay()
        case "stop":
            stopRadio()
        case "mute":
            if arg1.lowercased() == "true" { radio.setMuted(true) }
            else if arg1.lowercased() == "false" { radio.setMuted(false) }
            else { radio.toggleMute() }
        case "volume":
            if let v = Float(arg1) { radio.setVolume(v) }
        case "eq":
            let parts = arg1.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            if parts.count == 3 {
                radio.setEq(bass: parts[0], mid: parts[1], treble: parts[2])
            }
        case "direct":
            radio.toggleDirectMp3()
        case "duck":
            radio.setDucked(arg1.lowercased() == "true")
        default:
            break
        }
    }

    private func applyClubStateJson(_ raw: String) {
        let j = JSONParseHelpers.parseDict(raw)
        var next = clubState
        next.inClub = JSONParseHelpers.bool(j, "inClub", default: next.inClub)
        let webPlaying = JSONParseHelpers.bool(j, "isPlaying", default: false)
        next.isPlaying = radio.isPlaying || radio.isBuffering || webPlaying
        next.isMuted = radio.isMuted
        next.nowPlaying = JSONParseHelpers.string(j, "nowPlaying", default: next.nowPlaying)
        next.upNext = JSONParseHelpers.string(j, "upNext", default: next.upNext)
        next.listeners = JSONParseHelpers.string(j, "listeners", default: next.listeners)
        next.floorLabel = JSONParseHelpers.string(j, "floorLabel", default: next.floorLabel)
        next.hypePct = JSONParseHelpers.string(j, "hypePct", default: next.hypePct)
        next.camLabel = JSONParseHelpers.string(j, "camLabel", default: next.camLabel)
        next.thirdPerson = JSONParseHelpers.bool(j, "thirdPerson", default: next.thirdPerson)
        next.camZoom = Float(JSONParseHelpers.double(j, "camZoom", default: Double(next.camZoom)))
        next.qualityLabel = JSONParseHelpers.string(j, "qualityLabel", default: next.qualityLabel)
        next.lyricsOn = JSONParseHelpers.bool(j, "lyricsOn", default: next.lyricsOn)
        next.spatialOn = JSONParseHelpers.bool(j, "spatialOn", default: next.spatialOn)
        next.directOn = radio.isDirectMp3
        next.visOn = JSONParseHelpers.bool(j, "visOn", default: next.visOn)
        next.volumePct = Int(round(radio.volume01 * 100))
        next.eqBass = radio.eqBass
        next.eqMid = radio.eqMid
        next.eqTreble = radio.eqTreble
        next.username = JSONParseHelpers.string(j, "username", default: next.username)
        next.clubAlias = JSONParseHelpers.string(j, "clubAlias", default: next.clubAlias)
        next.loungeOnlineCount = JSONParseHelpers.int(j, "loungeOnlineCount", default: next.loungeOnlineCount)
        next.loungeConnected = JSONParseHelpers.bool(j, "loungeConnected", default: next.loungeConnected)
        next.loungeOpen = JSONParseHelpers.bool(j, "loungeOpen", default: next.loungeOpen)
        next.loungeMicOn = JSONParseHelpers.bool(j, "loungeMicOn", default: next.loungeMicOn)
        next.loungeCamOn = JSONParseHelpers.bool(j, "loungeCamOn", default: next.loungeCamOn)
        next.loungeVoicesMuted = JSONParseHelpers.bool(j, "loungeVoicesMuted", default: next.loungeVoicesMuted)
        next.loungeHandRaised = JSONParseHelpers.bool(j, "loungeHandRaised", default: next.loungeHandRaised)
        next.loungeQuality = JSONParseHelpers.int(j, "loungeQuality", default: next.loungeQuality)
        next.interactLabel = JSONParseHelpers.string(j, "interactLabel", default: "")
        next.popupOpen = JSONParseHelpers.bool(j, "popupOpen", default: false)

        let justEnteredClub = !clubState.inClub && next.inClub
        clubState = next
        thirdPersonZoom = max(0.45, min(2.40, next.camZoom))
        UIApplication.shared.isIdleTimerDisabled = isAppInForeground && next.loungeOpen

        if justEnteredClub {
            if pendingOpenChatOnReady {
                pendingOpenChatOnReady = false
                if !pendingOpenDmTargetName.isEmpty {
                    let tid = pendingOpenDmTargetId
                    let tname = pendingOpenDmTargetName
                    pendingOpenDmTargetId = ""
                    pendingOpenDmTargetName = ""
                    openDirectMessage(targetId: tid, targetName: tname)
                } else {
                    openLiveChat()
                }
            }
            scheduleSaleLoginPopupCheck()
        }
    }

    private func syncNativeRadioStateToClubStateAndWeb() {
        clubState.isPlaying = radio.isPlaying || radio.isBuffering
        clubState.isMuted = radio.isMuted
        clubState.directOn = radio.isDirectMp3
        clubState.volumePct = Int(round(radio.volume01 * 100))
        clubState.eqBass = radio.eqBass
        clubState.eqMid = radio.eqMid
        clubState.eqTreble = radio.eqTreble

        let playing = radio.isPlaying ? "true" : "false"
        let buffering = radio.isBuffering ? "true" : "false"
        let muted = radio.isMuted ? "true" : "false"
        let direct = radio.isDirectMp3 ? "true" : "false"
        let vol = String(format: "%.3f", radio.volume01)
        evalJS("""
        window.__mrNativeRadioPlaying=\(playing);
        window.__mrNativeRadioBuffering=\(buffering);
        window.__mrNativeRadioMuted=\(muted);
        window.__mrNativeRadioVolume=\(vol);
        window.__mrNativeRadioDirect=\(direct);
        if(window.__mrOnNativeRadioState){window.__mrOnNativeRadioState(\(playing),\(muted),\(vol),\(direct),\(buffering));}
        """)
    }

    private func handleIncomingChatMessageJson(_ raw: String) {
        let j = JSONParseHelpers.parseDict(raw)
        let isHistory = JSONParseHelpers.bool(j, "isHistory")
        let item = ChatMessageItem(
            sender: JSONParseHelpers.string(j, "sender", default: "Clubber"),
            text: JSONParseHelpers.string(j, "text"),
            time: JSONParseHelpers.string(j, "time"),
            isSelf: JSONParseHelpers.bool(j, "isSelf"),
            isPrivate: JSONParseHelpers.bool(j, "isPrivate"),
            isMod: JSONParseHelpers.bool(j, "isMod"),
            targetName: JSONParseHelpers.string(j, "targetName"),
            senderId: JSONParseHelpers.string(j, "senderId"),
            targetId: JSONParseHelpers.string(j, "targetId"),
            avatarUrl: JSONParseHelpers.string(j, "avatarUrl")
        )
        guard !item.text.isEmpty else { return }

        let now = Date().timeIntervalSince1970
        recentChatDedupe.removeAll { now - $0.at > 5.0 }
        let dedupeKey = "\(item.isSelf)|\(item.isPrivate)|\(item.targetName)|\(item.text)"
        if item.isSelf && recentChatDedupe.contains(where: { $0.key == dedupeKey }) {
            return
        }
        recentChatDedupe.append((dedupeKey, now))

        if !item.avatarUrl.isEmpty && !item.isSelf {
            ClubAvatarLoader.shared.rememberAvatar(username: item.sender, rawUrl: item.avatarUrl)
        }

        if item.isPrivate {
            let viewingThisThread = isDmWindowOpen && dmWindowThreadKey == ChatHeadStore.normalizeKey(name: item.isSelf ? item.targetName : item.sender, fallbackId: item.isSelf ? item.targetId : item.senderId)
            let thread = chatHeads.recordDmMessage(item, isHistory: isHistory, markAsUnread: !viewingThisThread)
            if !item.isSelf && !isHistory {
                if isDmWindowOpen && dmWindowThreadKey != thread.key {
                    dmWindowOtherAlert = (thread.key, thread.participantId, thread.displayName, ClubGifManager.formatPreviewText(item.text))
                    dmOtherAlertTask?.cancel()
                    dmOtherAlertTask = Task { [weak self] in
                        try? await Task.sleep(nanoseconds: 9_000_000_000)
                        await MainActor.run { self?.dmWindowOtherAlert = nil }
                    }
                }
                if !isAppInForeground {
                    ClubNotificationManager.shared.notifyNewChat(sender: item.sender, message: item.text, isPrivate: true, senderId: item.senderId)
                }
            }
        } else {
            roomMessages.insert(item, at: 0)
            if roomMessages.count > 90 {
                roomMessages = Array(roomMessages.prefix(90))
            }
            if !item.isSelf && !isHistory && !isChatOverlayOpen {
                unreadChatCount += 1
            }
            if !item.isSelf && !isHistory && !isAppInForeground {
                ClubNotificationManager.shared.notifyNewChat(sender: item.sender, message: item.text, isPrivate: false, senderId: item.senderId)
            }
        }

        if !isHistory {
            latestGameFeedMessage = item
        }
    }

    private func handleLiveEventPopup(kind: String, rawJson: String) {
        let j = JSONParseHelpers.parseDict(rawJson)
        if kind == "trivia" {
            let parsed = JSONParseHelpers.parseTrivia(j)
            liveTriviaPayload = parsed
            if let active = parsed.active, !active.id.isEmpty, active.id != lastAutoOpenedTriviaId,
               clubState.inClub, !isInAppGameOpen, !isChatOverlayOpen, !isDmWindowOpen {
                lastAutoOpenedTriviaId = active.id
                activeSheet = .liveTrivia
            }
        } else if kind == "icebreaker" {
            let parsed = JSONParseHelpers.parseIcebreaker(j)
            liveIcebreakerPayload = parsed
            if let active = parsed.active, !active.id.isEmpty, active.id != lastAutoOpenedIceId,
               clubState.inClub, !isInAppGameOpen, !isChatOverlayOpen, !isDmWindowOpen {
                lastAutoOpenedIceId = active.id
                activeSheet = .liveIcebreaker
            }
        }
    }

    private func handleNativeRoute(_ route: String) {
        if route == "chat" {
            openLiveChat()
        } else if route == "dance" {
            openDancePicker()
        } else if route == "alias" {
            openAliasEditor()
        } else if route == "books" {
            activeSheet = .club(tab: "books", barKey: "disco")
        } else if route.hasPrefix("station:") {
            openStation(String(route.dropFirst("station:".count)))
        } else if route.hasPrefix("bar:") {
            let barKey = String(route.dropFirst("bar:".count))
            activeSheet = .club(tab: "bars", barKey: barKey.isEmpty ? "disco" : barKey)
        }
    }

    private func scheduleSaleLoginPopupCheck() {
        let user = clubState.username
        guard !splashVisible, !user.isEmpty, salePopupCheckedForUser != user, !salePopupCheckInFlight else { return }
        salePopupCheckInFlight = true
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            await MainActor.run {
                guard let self else { return }
                self.salePopupCheckInFlight = false
                guard !self.isInAppGameOpen, !self.isChatOverlayOpen, !self.isDmWindowOpen,
                      !self.clubState.loungeOpen, self.activeSheet == nil else { return }
                self.salePopupCheckedForUser = user
                self.fetchClubData("points_store") { json in
                    let catalog = JSONParseHelpers.parsePointsStore(json)
                    if let sale = catalog.activeSale, sale.discountPct > 0 {
                        self.cachedSaleCatalog = catalog
                        if self.activeSheet == nil {
                            self.activeSheet = .salePromo
                        }
                    }
                }
            }
        }
    }

    // MARK: - Complete ClubActions (99 Methods Parity)

    func toggleRadar() {
        radarEnabled.toggle()
        evalJS("document.body.classList.toggle('mr-radar-hidden', \(!radarEnabled ? "true" : "false"));")
    }

    func toggleJoystick() {
        joystickEnabled.toggle()
        if !joystickEnabled { resetJoystick() }
    }

    func updateJoystick(dx: Float, dy: Float) {
        let w = dy < -0.24
        let s = dy > 0.24
        let a = dx < -0.24
        let d = dx > 0.24
        guard w != joyW || s != joyS || a != joyA || d != joyD else { return }
        joyW = w; joyS = s; joyA = a; joyD = d
        let anyHeld = w || s || a || d
        evalJS("""
        if(window.__mrMarkUserActive)window.__mrMarkUserActive();
        if(window.Room3D&&window.Room3D.keys){
          window.Room3D.keys.KeyW=\(w ? "true" : "false");
          window.Room3D.keys.KeyS=\(s ? "true" : "false");
          window.Room3D.keys.KeyA=\(a ? "true" : "false");
          window.Room3D.keys.KeyD=\(d ? "true" : "false");
          \((anyHeld ? "window.Room3D.autoWalk=null;" : ""))
        }
        """)
    }

    func resetJoystick() {
        updateJoystick(dx: 0, dy: 0)
    }

    func triggerClubInteract() {
        evalJS("""
        var b=document.getElementById('mobile-interact-btn');
        if(b){b.click();}else{
          document.dispatchEvent(new KeyboardEvent('keydown',{code:'KeyE',key:'e',bubbles:true}));
          setTimeout(function(){document.dispatchEvent(new KeyboardEvent('keyup',{code:'KeyE',key:'e',bubbles:true}));},90);
        }
        """)
    }

    func triggerHypeDrop() {
        evalJS("var b=document.querySelector('#club-hype-hud button');if(b){b.click();}else if(window.ClubHypeSync&&ClubHypeSync.trigger3DHypeDrop){ClubHypeSync.trigger3DHypeDrop();}")
    }

    func walkTo(stationId: String, openPopup: Bool = false) {
        let sid = Self.jsString(stationId)
        evalJS("if(typeof walkToAndOpen==='function'){walkToAndOpen(\(sid),\(openPopup ? "true" : "false"));}")
    }

    func openStation(_ stationId: String) {
        switch stationId {
        case "player", "vj", "info":
            activeSheet = .music(tab: "deck", uploadSubTab: "upload")
        case "requests":
            activeSheet = .music(tab: "requests", uploadSubTab: "upload")
        case "ondemand":
            activeSheet = .music(tab: "ondemand", uploadSubTab: "upload")
        case "arcade":
            activeSheet = .play(tab: "arcade", gameSubTab: "casino", shopSubTab: "buy_points")
        case "bar":
            activeSheet = .club(tab: "bars", barKey: "disco")
        case "cryptbar":
            activeSheet = .club(tab: "bars", barKey: "crypt")
        case "commands":
            activeSheet = .play(tab: "games", gameSubTab: "casino", shopSubTab: "buy_points")
        case "lounge":
            openVideoLoungeWeb()
        default:
            let sid = Self.jsString(stationId)
            evalJS("if(window.__origOpenStationPopup){window.__origOpenStationPopup(\(sid));}else if(typeof openStationPopup==='function'){openStationPopup(\(sid));}")
        }
    }

    // Video Lounge
    func openVideoLoungeWeb() {
        isChatOverlayOpen = false
        isDmWindowOpen = false
        activeSheet = nil
        evalJS("if(window.__origOpenStationPopup){window.__origOpenStationPopup('lounge');}else if(typeof openStationPopup==='function'){openStationPopup('lounge');}")
    }
    func closeVideoLounge() { evalJS("if(typeof closeAllPopups==='function')closeAllPopups();") }
    func toggleLoungeMic() { evalJS("if(window.LoungeJitsi)LoungeJitsi.toggleMic();") }
    func toggleLoungeCam() { evalJS("if(window.LoungeJitsi)LoungeJitsi.toggleCam();") }
    func flipLoungeCamera() {
        evalJS("""
        (async function(){
          try{
            if(!navigator.mediaDevices||!navigator.mediaDevices.enumerateDevices)return;
            var devs=(await navigator.mediaDevices.enumerateDevices()).filter(function(d){return d.kind==='videoinput';});
            if(devs.length<2){window.MikesRadioAndroid.showNativeToast('Only 1 camera found');return;}
            var cur=window.LoungeJitsi&&LoungeJitsi._selectedCamId;
            var idx=devs.findIndex(function(d){return d.deviceId===cur;});
            var next=devs[(idx+1)%devs.length];
            if(window.LoungeJitsi){
              LoungeJitsi._selectedCamId=next.deviceId;
              if(LoungeJitsi._localVideoTrack&&!LoungeJitsi._videoMuted){LoungeJitsi.toggleCam(true);}
              window.MikesRadioAndroid.showNativeToast('🔄 Switched camera');
            }
          }catch(e){}
        })();
        """)
    }
    func toggleLoungeVoices() { evalJS("if(window.LoungeJitsi)LoungeJitsi.toggleRemoteAudioMute();") }
    func toggleLoungeMovieMode() { evalJS("if(window.LoungeJitsi)LoungeJitsi.toggleMovieMode();") }
    func toggleLoungeHand() { evalJS("if(window.LoungeJitsi)LoungeJitsi.toggleRaiseHand();") }
    func sendLoungeReaction(_ emoji: String) {
        evalJS("if(window.LoungeJitsi)LoungeJitsi.sendReaction(\(Self.jsString(emoji)));")
    }
    func setLoungeQuality(_ quality: Int) {
        evalJS("""
        var sel=document.getElementById('hl-set-qual');
        if(sel){sel.value='\(quality)';sel.dispatchEvent(new Event('change',{bubbles:true}));}
        else if(window.LoungeJitsi){LoungeJitsi._videoQuality=\(quality);}
        """)
    }
    func setLoungeVoicesVolume(_ pct: Int) {
        let clamped = max(0, min(100, pct))
        evalJS("var el=document.getElementById('hl-set-vol');if(el){el.value='\(clamped)';el.dispatchEvent(new Event('input',{bubbles:true}));}")
    }
    func reconnectLounge() { evalJS("if(window.LoungeJitsi)LoungeJitsi.reconnect();") }

    // OTA & Alerts
    func syncOtaOnStartup() async {
        lastOtaCheckDate = Date()
        let res = await OtaAndUpdateManager.shared.syncOta(force: false)
        otaVersion = res.otaVersion
        quickChatCommands = OtaAndUpdateManager.shared.quickChatCommands
    }

    func syncOtaLive() {
        Task {
            let res = await OtaAndUpdateManager.shared.syncOta(force: true)
            otaVersion = res.otaVersion
            quickChatCommands = OtaAndUpdateManager.shared.quickChatCommands
            if let ver = await OtaAndUpdateManager.shared.checkLatestVersion() {
                showToast("⚡ Synced OTA #\(res.otaVersion) • Latest release: v\(ver.versionName)")
            } else {
                showToast("⚡ Synced OTA #\(res.otaVersion) live from club.mikesradio.com")
            }
            if !clubState.loungeOpen {
                webView?.reloadFromOrigin()
            }
        }
    }

    // Chat, DM & Alias
    func openLiveChat() {
        activeSheet = nil
        isDmWindowOpen = false
        isChatOverlayOpen = true
        unreadChatCount = 0
        ensureLoungeMountedForChat()
        fetchOnlineParticipants { _ in }
    }

    func openDirectMessage(targetId: String, targetName: String, fromChat: Bool = false) {
        let cleanName = targetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Clubber" : targetName.trimmingCharacters(in: .whitespacesAndNewlines)
        let thread = chatHeads.getOrCreateThread(participantId: targetId, displayName: cleanName)
        chatHeads.markThreadRead(thread.key)
        activeSheet = nil
        dmWindowOpenedFromChat = fromChat
        dmWindowThreadKey = thread.key
        dmWindowTargetId = thread.participantId
        dmWindowTargetName = thread.displayName
        dmWindowTargetIsMod = thread.isMod
        dmWindowOtherAlert = nil
        isDmWindowOpen = true
        ensureLoungeMountedForChat()
    }

    func closeDmWindow(returnToChat: Bool) {
        isDmWindowOpen = false
        dmWindowOtherAlert = nil
        if !returnToChat {
            isChatOverlayOpen = false
        }
    }

    private func ensureLoungeMountedForChat() {
        evalJS("""
        if(window.LoungeJitsi&&!window.__clubSessionEnded){
          try{
            if(!LoungeJitsi._joined&&!LoungeJitsi._connecting){
              if(!LoungeJitsi._aliasConfirmed&&LoungeJitsi.getAutoAlias){
                LoungeJitsi._confirmedAlias=LoungeJitsi.getAutoAlias();
                LoungeJitsi._aliasConfirmed=true;
              }
              if(LoungeJitsi.mount)LoungeJitsi.mount(false);
            }
            if(LoungeJitsi.refreshAvatarMap){
              Promise.resolve(LoungeJitsi.refreshAvatarMap(true)).then(function(){
                if(window.__mrPushAvatarMap)window.__mrPushAvatarMap();
              }).catch(function(){});
            }
          }catch(e){}
        }
        """)
    }

    func sendClubChat(text: String, isPrivate: Bool, targetId: String, targetName: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let jsText = Self.jsString(clean)
        if isPrivate {
            let jsTid = Self.jsString(targetId)
            let jsTname = Self.jsString(targetName)
            evalJS("""
            (function(){
              var lj=window.LoungeJitsi;
              if(!lj||!lj.room){window.MikesRadioAndroid.showNativeToast('Connecting to Lounge Chat...');return;}
              var resolvedId=\(jsTid);
              var tname=\(jsTname);
              if(!resolvedId&&lj._participants){
                for(var k in lj._participants){
                  var p=lj._participants[k];
                  var pn=(p&&(p.displayName||p.name||p))||'';
                  if(String(pn).toLowerCase()===tname.toLowerCase()){resolvedId=k;break;}
                }
              }
              if(!resolvedId){window.MikesRadioAndroid.showNativeToast(tname+' is not currently in Lounge');return;}
              lj._dmTargetId=resolvedId;
              try{
                if(typeof lj.room.sendPrivateTextMessage==='function'){lj.room.sendPrivateTextMessage(resolvedId,\(jsText));}
                else if(typeof lj.room.sendMessage==='function'){lj.room.sendMessage(\(jsText),resolvedId);}
                if(typeof lj.appendChatMessage==='function'){
                  var myAlias=(typeof lj.getClubAlias==='function')?lj.getClubAlias():'You';
                  lj.appendChatMessage(myAlias,\(jsText),true,true,null,tname);
                }
              }catch(e){}
            })();
            """)
        } else {
            evalJS("""
            (function(){
              var lj=window.LoungeJitsi;
              if(!lj){window.MikesRadioAndroid.showNativeToast('Connecting to Club Chat...');return;}
              if(typeof lj.sendToRoomChat==='function'){lj.sendToRoomChat(\(jsText));}
              else if(typeof lj.sendFromExternalChat==='function'){lj.sendFromExternalChat(\(jsText));}
            })();
            """)
        }
    }

    func setClubAlias(_ alias: String) {
        let clean = alias.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        evalJS("if(window.LoungeJitsi&&LoungeJitsi.confirmLoginAlias){LoungeJitsi.confirmLoginAlias(\(Self.jsString(clean)));}")
        showToast("✓ Alias saved: \(clean)")
    }

    func openAliasEditor() { activeSheet = .aliasEditor }

    // Radio, Audio, EQ & Visuals
    func togglePlay() {
        if radio.isPlaying || radio.isBuffering {
            radio.pause()
        } else {
            stopWebAudio()
            radio.play()
        }
    }

    func stopRadio() {
        radio.stop()
        stopWebAudio()
    }

    func stopWebAudio() {
        evalJS("""
        if(window.OnDemandApp&&OnDemandApp.isOnDemandActive&&OnDemandApp.stopTrack){OnDemandApp.stopTrack();}
        ['radio-stream','radio-stream-direct','p1-vinyl-audio'].forEach(function(id){
          var a=document.getElementById(id);if(a&&!a.paused){try{a.pause();}catch(e){}}
        });
        """)
    }

    func toggleMute() {
        radio.toggleMute()
        let m = radio.isMuted ? "true" : "false"
        evalJS("""
        ['radio-stream','radio-stream-direct'].forEach(function(id){var a=document.getElementById(id);if(a)a.muted=\(m);});
        """)
    }

    func toggleDirectAudio() {
        radio.toggleDirectMp3()
        showToast(radio.isDirectMp3 ? "⚡ Direct 128kbps MP3 Stream" : "📡 Adaptive HLS Live Stream")
    }

    func toggleSpatialAudio() {
        showToast("🎧 Native Dropout-Free iOS Radio Engine active")
    }

    func toggleLyrics() { evalJS("var b=document.getElementById('p1-btn-lyrics');if(b)b.click();") }

    func setVolume(_ vol01: Float) {
        radio.setVolume(vol01)
        let v = String(format: "%.2f", max(0, min(1, vol01)))
        evalJS("var el=document.getElementById('radio-volume');if(el){el.value='\(v)';el.dispatchEvent(new Event('input',{bubbles:true}));}")
    }

    func setEq(bass: Int, mid: Int, treble: Int) {
        let b = max(-15, min(15, bass))
        let m = max(-15, min(15, mid))
        let t = max(-15, min(15, treble))
        radio.setEq(bass: b, mid: m, treble: t)
        evalJS("if(typeof setEQ==='function')setEQ(\(b),\(m),\(t));")
    }

    func toggleVisualizer() { evalJS("var b=document.getElementById('vis-toggle-btn');if(b)b.click();") }
    func cycleVisualizer(dir: Int) {
        let id = dir < 0 ? "vj-prev-btn" : "vj-next-btn"
        evalJS("var b=document.getElementById('\(id)');if(b)b.click();")
    }
    func fullscreenVisualizer() {
        activeSheet = nil
        evalJS("if(window.__origOpenStationPopup){window.__origOpenStationPopup('vj');}setTimeout(function(){var b=document.getElementById('vj-fullscreen-btn');if(b)b.click();},180);")
    }
    func setAmbience(_ theme: String) {
        evalJS("var b=document.querySelector('.bg-theme-btn[data-theme='+\(Self.jsString(theme))+']');if(b)b.click();")
    }
    func setSkin(_ skin: String) {
        evalJS("var b=document.querySelector('.wa-theme-btn[data-skin='+\(Self.jsString(skin))+']');if(b)b.click();")
    }
    func shareTrack() { evalJS("if(typeof shareCurrentTrack==='function')shareCurrentTrack();") }
    func downloadPlaylist(_ type: String) { evalJS("if(typeof downloadPlaylist==='function')downloadPlaylist(\(Self.jsString(type)));") }

    // Stage FX, Bars & VIP
    func triggerStageFx(_ fxMethod: String) {
        evalJS("if(window.Room3D&&typeof Room3D[\(Self.jsString(fxMethod))]==='function')Room3D[\(Self.jsString(fxMethod))]();")
    }
    func serveBarDrink(name: String, hexColor: String) {
        evalJS("if(window.Room3D&&Room3D.serveBarDrink)Room3D.serveBarDrink(\(Self.jsString(name)),\(Self.jsString(hexColor)));")
        showToast("Served \(name)!")
    }
    func openVipSuites() {
        activeSheet = nil
        evalJS("var b=document.getElementById('vip-room-menu-btn')||document.getElementById('dock-vip-room-btn');if(b)b.click();")
    }
    func openVipPerks() {
        activeSheet = nil
        evalJS("var b=document.getElementById('p3-btn-vip');if(b)b.click();")
    }

    // Quests, Cosmetics & Points Store
    func claimDailyCheckIn(onDone: @escaping () -> Void) {
        runAsyncJS("""
        fetch('/api/profile/phase3/checkin',{method:'POST',credentials:'include',headers:{'Content-Type':'application/json'},body:'{}'})
          .then(function(r){return r.json();})
        """) { [weak self] res in
            let msg = JSONParseHelpers.string(res, "message", default: JSONParseHelpers.string(res, "detail", default: "Daily Check-In updated!"))
            self?.showToast(msg)
            onDone()
        }
    }

    func buyOrEquipCosmetic(itemId: String, slot: String, isOwned: Bool, isEquipped: Bool, onDone: @escaping () -> Void) {
        let endpoint = isOwned ? "/api/profile/cosmetics/equip" : "/api/profile/cosmetics/buy"
        let body: String
        if isOwned {
            let targetId = isEquipped ? "" : itemId
            body = "{\"item_id\":\(Self.jsString(targetId)),\"slot\":\(Self.jsString(slot))}"
        } else {
            body = "{\"item_id\":\(Self.jsString(itemId))}"
        }
        runAsyncJS("""
        fetch('\(endpoint)',{method:'POST',credentials:'include',headers:{'Content-Type':'application/json'},body:'\(body.replacingOccurrences(of: "'", with: "\\'"))'})
          .then(function(r){return r.json();})
          .then(function(d){
            if(window.ClubPhase2&&ClubPhase2.loadCosmetics)ClubPhase2.loadCosmetics();
            if(window.ClubHypeSync&&ClubHypeSync.syncMyCosmetics)ClubHypeSync.syncMyCosmetics();
            return d;
          })
        """) { [weak self] res in
            let msg = JSONParseHelpers.string(res, "message", default: JSONParseHelpers.string(res, "detail", default: isOwned ? "Updated loadout!" : "Purchased!"))
            self?.showToast(msg)
            onDone()
        }
    }

    func equipCosmeticCombo(comboId: String, onDone: @escaping () -> Void) {
        let body = "{\"combo_id\":\(Self.jsString(comboId))}"
        runAsyncJS("""
        fetch('/api/profile/cosmetics/equip-combo',{method:'POST',credentials:'include',headers:{'Content-Type':'application/json'},body:'\(body.replacingOccurrences(of: "'", with: "\\'"))'})
          .then(function(r){return r.json();})
          .then(function(d){
            if(window.ClubPhase2&&ClubPhase2.loadCosmetics)ClubPhase2.loadCosmetics();
            if(window.ClubHypeSync&&ClubHypeSync.syncMyCosmetics)ClubHypeSync.syncMyCosmetics();
            return d;
          })
        """) { [weak self] res in
            let msg = JSONParseHelpers.string(res, "message", default: JSONParseHelpers.string(res, "detail", default: "Combo equipped!"))
            self?.showToast(msg)
            onDone()
        }
    }

    func openWebCosmeticsPreview() {
        activeSheet = nil
        evalJS("if(window.ClubPhase2&&ClubPhase2.openShop)ClubPhase2.openShop();")
    }

    func openPointsStore() {
        activeSheet = .play(tab: "shop", gameSubTab: "casino", shopSubTab: "buy_points")
    }

    func openCosmeticsShop() {
        activeSheet = .play(tab: "shop", gameSubTab: "casino", shopSubTab: "cosmetics")
    }

    func purchasePointsWithStripeCheckout(bundleId: String, onDone: @escaping (Bool, String) -> Void) {
        Task {
            let result = await StripeAndUploadService.createStripeCheckoutSession(bundleId: bundleId)
            switch result {
            case .success(let checkoutURL):
                activeSheet = .safariCheckout(url: checkoutURL)
                onDone(true, "Opening secure Stripe Checkout...")
            case .failure(let err):
                onDone(false, err.localizedDescription)
            }
        }
    }

    // Live Events (Trivia & Icebreaker)
    func startTrivia(onDone: @escaping () -> Void) {
        evalJS("""
        if(window.ClubTriviaNight&&ClubTriviaNight.startClubTrivia){ClubTriviaNight.startClubTrivia();}
        else{fetch('/api/profile/trivia/start',{method:'POST',credentials:'include'});}
        """)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { onDone() }
    }
    func triggerModbotTrivia() {
        evalJS("if(window.ClubTriviaNight&&ClubTriviaNight.triggerModbotTrivia){ClubTriviaNight.triggerModbotTrivia();}else if(window.LoungeJitsi&&LoungeJitsi.sendToRoomChat){LoungeJitsi.sendToRoomChat('!trivia');}")
    }
    func answerTrivia(_ letter: String, onDone: @escaping () -> Void) {
        evalJS("if(window.ClubTriviaNight&&ClubTriviaNight.submitAnswer){ClubTriviaNight.submitAnswer(\(Self.jsString(letter)));}")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onDone() }
    }
    func triggerModbotIcebreaker() {
        evalJS("if(window.ClubTriviaNight&&ClubTriviaNight.triggerModbotIcebreaker){ClubTriviaNight.triggerModbotIcebreaker();}else if(window.LoungeJitsi&&LoungeJitsi.sendToRoomChat){LoungeJitsi.sendToRoomChat('!icebreaker');}")
    }
    func replyIcebreaker(_ reply: String, onDone: @escaping () -> Void) {
        evalJS("if(window.ClubTriviaNight&&ClubTriviaNight.submitIcebreakerVote){ClubTriviaNight.submitIcebreakerVote(\(Self.jsString(reply)));}")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onDone() }
    }

    // Camera, Dance, NPC & 3D World
    func setThirdPersonZoom(_ zoom: Float) {
        let clamped = max(0.45, min(2.40, zoom))
        thirdPersonZoom = clamped
        evalJS("if(window.Room3D){Room3D._thirdPersonZoom=\(String(format: "%.3f", clamped));}")
    }
    func toggleCameraView() { evalJS("var b=document.getElementById('amp-cam-btn');if(b)b.click();") }
    func openDancePicker() { activeSheet = .dancePicker }
    func selectDance(_ idx: Int) { evalJS("if(window.Room3D&&Room3D.selectLocalDance)Room3D.selectLocalDance(\(idx),false);") }
    func cycleDance() { evalJS("if(window.Room3D&&Room3D.cycleLocalDance)Room3D.cycleLocalDance();") }
    func cycleQuality() { evalJS("var b=document.getElementById('quality-toggle-btn');if(b)b.click();") }
    func togglePhotoCam() {
        activeSheet = nil
        evalJS("if(typeof togglePhotoCam==='function')togglePhotoCam();")
    }
    func startGuidedTour() {
        activeSheet = nil
        evalJS("var b=document.getElementById('replay-tour-icon');if(b)b.click();")
    }
    func npcNextLine() { evalJS("if(typeof nextNPCLine==='function')nextNPCLine();if(window.__pushNpcToNative)window.__pushNpcToNative();") }
    func npcDance() { evalJS("if(typeof triggerNPCDance==='function')triggerNPCDance();") }
    func npcOpenStation() {
        activeSheet = nil
        evalJS("var b=document.getElementById('npc-station-btn');if(b)b.click();")
    }

    // Books, Vinyls, Uploads & Secret Studio
    func openBookInGrimoire(asin: String) {
        activeSheet = nil
        let a = Self.jsString(asin)
        evalJS("""
        (async function(){
          var list=(window.Room3D&&Room3D._b1AmazonBooks)||null;
          if(!list){try{var r=await fetch('/assets/b1-books/books.json');list=await r.json();}catch(e){list=[];}}
          var bk=(list||[]).find(function(x){return String(x.asin)===String(\(a));});
          if(bk){
            if(typeof window.openGrimoireReader==='function'){window.openGrimoireReader(bk,list);}
            else if(bk.url){window.MikesRadioAndroid.openExternalUrl(bk.url);}
          }
        })();
        """)
    }

    func unlockSecretStudio(password: String, onResult: @escaping (Bool, String) -> Void) {
        let body = "{\"door\":\"offices\",\"password\":\(Self.jsString(password))}"
        runAsyncJS("""
        fetch('/api/club/unlock',{method:'POST',credentials:'include',headers:{'Content-Type':'application/json'},body:'\(body.replacingOccurrences(of: "'", with: "\\'"))'})
          .then(async function(r){var d=await r.json().catch(function(){return {};});return {ok:r.ok&&!!d.ok,detail:d.detail||d.message||(r.ok?'Unlocked!':'Incorrect password')};})
        """) { res in
            let ok = JSONParseHelpers.bool(res, "ok")
            let msg = JSONParseHelpers.string(res, "detail", default: ok ? "Studio unlocked!" : "Wrong password")
            onResult(ok, msg)
        }
    }

    func logUploadedTrack(title: String, artist: String) {
        evalJS("if(typeof window.logClubActivity==='function')window.logClubActivity('upload',\(Self.jsString(title)),'By '+\(Self.jsString(artist)));")
    }

    func deleteMyUpload(activityId: String, onDone: @escaping () -> Void) {
        let encoded = activityId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? activityId
        runAsyncJS("""
        fetch('/api/profile/activity/\(encoded)',{method:'DELETE',credentials:'same-origin'})
          .then(function(r){return r.json().catch(function(){return {ok:r.ok};});})
        """) { [weak self] res in
            let msg = JSONParseHelpers.string(res, "message", default: JSONParseHelpers.string(res, "detail", default: "Track deleted"))
            self?.showToast(msg)
            onDone()
        }
    }

    func spinCommunityVinyl(url: String, title: String) {
        radio.pause()
        evalJS("""
        ['radio-stream','radio-stream-direct'].forEach(function(id){var a=document.getElementById(id);if(a)a.pause();});
        var v=document.getElementById('p1-vinyl-audio');
        if(v){v.src=\(Self.jsString(url));v.play().catch(function(){});}
        """)
        showToast("💿 Spinning: \(title)")
    }

    func stopCommunityVinyl() {
        evalJS("var v=document.getElementById('p1-vinyl-audio');if(v){v.pause();v.removeAttribute('src');v.load();}")
        showToast("⏹ Vinyl stopped")
    }

    // Song Requests, On-Demand & Arcade
    func submitSongRequest(requestId: String, requestUrl: String, artist: String, title: String) {
        let encodedId = requestId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? requestId
        let finalUrl = requestUrl.isEmpty ? "https://mikesradio.com/api/station/radio/request/\(encodedId)" : requestUrl
        let label = "\(artist) - \(title)"
        evalJS("""
        fetch(\(Self.jsString(finalUrl)),{method:'POST'})
          .then(function(r){return r.json().catch(function(){return {success:r.ok};});})
          .then(function(d){
            var ok=!!(d&&(d.success||d.ok||d.message));
            if(ok&&typeof window.logClubActivity==='function'){window.logClubActivity('request',\(Self.jsString(label)),'Requested via iOS App');}
            if(typeof fetchStationStatus==='function'){fetchStationStatus();}
            window.MikesRadioAndroid.showNativeToast((d&&d.message)||(ok?'🎤 Song requested!':'Request could not be queued'));
          })
          .catch(function(){window.MikesRadioAndroid.showNativeToast('Request failed');});
        """)
    }

    func onDemandPlay(trackId: String) {
        radio.pause()
        let tid = Self.jsString(trackId)
        evalJS("""
        (async function(){
          if(!window.OnDemandApp)return;
          if(!OnDemandApp.loaded&&OnDemandApp.ensureLoaded)await OnDemandApp.ensureLoaded();
          var t=(OnDemandApp.tracks||[]).find(function(x){return String(x.id)===String(\(tid));});
          if(t&&OnDemandApp.playTrack)OnDemandApp.playTrack(t);
        })();
        """)
    }

    func onDemandStop() { evalJS("if(window.OnDemandApp&&OnDemandApp.stopTrack)OnDemandApp.stopTrack();") }

    func onDemandReturnLive() {
        onDemandStop()
        radio.play()
    }

    func openInAppGameUrl(title: String, urlString: String) {
        guard let url = URL(string: urlString) else { return }
        activeSheet = nil
        isChatOverlayOpen = false
        isDmWindowOpen = false
        inAppGameTitle = title
        inAppGameURL = url
        isInAppGameOpen = true
    }

    func closeInAppGame() {
        isInAppGameOpen = false
        inAppGameURL = nil
        evalJS("if(window.ArcadeApp){ArcadeApp.currentGame=null;}")
    }

    func launchArcadeGame(gameId: String, title: String, url: String) {
        let gid = Self.jsString(gameId)
        evalJS("if(window.ArcadeApp&&ArcadeApp.allGames){ArcadeApp.currentGame=ArcadeApp.allGames.find(function(g){return String(g.id)===String(\(gid));})||null;}")
        openInAppGameUrl(title: title, urlString: url)
    }

    // Account, Legal & External
    func openProfile() {
        activeSheet = nil
        evalJS("if(window.openClubProfileCard&&window.ClubAuthUser&&ClubAuthUser.username){window.openClubProfileCard(ClubAuthUser.username);}else if(window.openClubAccountSettings){window.openClubAccountSettings();}")
    }
    func openAccountSettings() {
        activeSheet = nil
        evalJS("if(window.openClubAccountSettings){window.openClubAccountSettings();}else{var b=document.getElementById('hud-auth-account-btn');if(b)b.click();}")
    }
    func signOut() {
        activeSheet = nil
        evalJS("""
        if(window.__clubHardTeardownSession){window.__clubHardTeardownSession(false,'logged_out');}
        var b=document.getElementById('hud-auth-signout-btn');
        if(b){b.click();}
        else{fetch('/api/auth/logout',{method:'POST',credentials:'same-origin'}).finally(function(){location.replace('/login');});}
        """)
        performFullNativeSessionTeardown(navigateToLogin: false, replaced: false)
    }

    func openExternalUrl(_ url: URL) {
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }

    func openLegalDocument(_ docType: String) {
        activeSheet = .legal(docType: docType)
    }

    nonisolated static func legalDocType(from url: URL) -> String? {
        let host = (url.host ?? "").lowercased()
        guard host == "club.mikesradio.com" || host == "about.mikesradio.com" || host == "mikesradio.com" else {
            return nil
        }
        switch url.path.lowercased() {
        case "/privacy", "/privacy.html": return "privacy"
        case "/terms", "/terms.html": return "terms"
        case "/legal", "/legal.html": return "legal"
        default: return nil
        }
    }

    func legalDocType(from url: URL) -> String? {
        Self.legalDocType(from: url)
    }

    // ModBot Video Feed
    func setModBotVideoFeedActive(_ active: Bool) {
        if !active {
            modBotVideoFrame = nil
        }
        let flag = active ? "true" : "false"
        evalJS("""
        if(typeof window.__mrSetModBotVideoFeedActive==='function'){
          window.__mrSetModBotVideoFeedActive(\(flag));
        }
        """)
    }

    // MARK: - Async Data Router (All 15 fetchClubData Keys)

    func fetchClubData(_ key: String, onResult: @escaping ([String: Any]) -> Void) {
        if key == "dances" {
            runAsyncJS("Promise.resolve({clips:(window.Room3D&&Room3D.USER_DANCE_CLIPS)||[],activeIdx:(window.Room3D&&typeof Room3D._localDanceIdx==='number')?Room3D._localDanceIdx:-1})", onResult: onResult)
        } else if key == "lounge_participants" {
            runAsyncJS("""
            (function(){
              var out=[];
              var p=(window.LoungeJitsi&&LoungeJitsi._participants)||{};
              for(var k in p){
                var row=p[k]||{};
                var name=String(row.displayName||row.name||row||'').trim();
                if(name)out.push({id:String(k),name:name,avatarUrl:String(row.avatarUrl||'')});
              }
              return Promise.resolve({participants:out});
            })()
            """, onResult: onResult)
        } else if key.hasPrefix("requests:") {
            let q = String(key.dropFirst("requests:".count)).trimmingCharacters(in: .whitespacesAndNewlines)
            let qEnc = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            let url = "https://mikesradio.com/api/station/radio/requests?rowCount=40" + (qEnc.isEmpty ? "" : "&searchPhrase=\(qEnc)")
            runAsyncJS("""
            fetch(\(Self.jsString(url))).then(function(r){return r.json();}).then(function(d){
              var rows=Array.isArray(d)?d:(d&&d.rows)||[];
              return {tracks:rows.slice(0,45).map(function(x){
                var s=x.song||x;
                var ru=String(x.request_url||'');
                if(ru.indexOf('/')===0)ru='https://mikesradio.com'+ru;
                return {request_id:String(x.request_id||''),request_url:ru,title:String(s.title||s.text||''),artist:String(s.artist||'')};
              })};
            })
            """, onResult: onResult)
        } else if key == "ondemand" {
            runAsyncJS("""
            (async function(){
              if(!window.OnDemandApp)return {tracks:[]};
              if(!OnDemandApp.loaded&&OnDemandApp.ensureLoaded)await OnDemandApp.ensureLoaded();
              return {tracks:(OnDemandApp.tracks||[]).map(function(t){return {id:String(t.id||''),title:String(t.title||''),artist:String(t.artist||'')};})};
            })()
            """, onResult: onResult)
        } else if key == "queue_lyrics" {
            runAsyncJS("""
            fetch('https://mikesradio.com/api/nowplaying/radio',{cache:'no-store'}).then(function(r){return r.json();}).then(function(d){
              var nxt=(d&&d.playing_next&&d.playing_next.song&&(d.playing_next.song.text||d.playing_next.song.title))||'--';
              var hist=((d&&d.song_history)||[]).slice(0,15).map(function(h){var s=h.song||h;return {title:String(s.title||s.text||''),artist:String(s.artist||'')};});
              var lyrEl=document.getElementById('lyrics-modal-body');
              var lyr=lyrEl?String(lyrEl.textContent||'').trim():'';
              return {upNext:String(nxt),history:hist,lyrics:lyr};
            })
            """, onResult: onResult)
        } else if key.hasPrefix("arcade:") {
            let parts = String(key.dropFirst("arcade:".count)).split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            let genre = parts.indices.contains(0) ? parts[0] : "All"
            let page = max(1, Int(parts.indices.contains(1) ? parts[1] : "1") ?? 1)
            let query = parts.indices.contains(2) ? parts[2] : ""
            runAsyncJS("""
            (async function(){
              if(!window.ArcadeApp)return {total:0,totalPages:1,genres:[],games:[]};
              if(!ArcadeApp.loaded&&ArcadeApp.ensureLoaded)await ArcadeApp.ensureLoaded();
              var all=ArcadeApp.allGames||[];
              var gCounts={};
              all.forEach(function(g){(g.genres||[]).forEach(function(gn){gCounts[gn]=(gCounts[gn]||0)+1;});});
              var topGenres=Object.keys(gCounts).sort(function(a,b){return gCounts[b]-gCounts[a];}).slice(0,14);
              var q=\(Self.jsString(query.lowercased()));
              var gf=\(Self.jsString(genre));
              var filtered=all.filter(function(g){
                if(gf&&gf!=='All'&&!(g.genres||[]).includes(gf))return false;
                if(q){var hay=String(g._hay||(g.title+' '+(g.genres||[]).join(' '))).toLowerCase();if(hay.indexOf(q)<0)return false;}
                return true;
              });
              var perPage=20;
              var totalPages=Math.max(1,Math.ceil(filtered.length/perPage));
              var p=Math.min(totalPages,Math.max(1,\(page)));
              var slice=filtered.slice((p-1)*perPage,p*perPage).map(function(g){
                return {id:String(g.id||''),title:String(g.title||''),genre:String((g.genres&&g.genres[0])||''),img:String(g.img||g.thumb||''),url:String(g.url||'')};
              });
              return {total:filtered.length,totalPages:totalPages,genres:topGenres,games:slice};
            })()
            """, onResult: onResult)
        } else if key == "quests" {
            runAsyncJS("fetch('/api/profile/phase3/status',{credentials:'include'}).then(function(r){return r.json();})", onResult: onResult)
        } else if key == "shop" {
            runAsyncJS("fetch('/api/profile/cosmetics',{credentials:'include'}).then(function(r){return r.json();})", onResult: onResult)
        } else if key == "points_store" {
            runAsyncJS("fetch('/api/profile/points-store/catalog',{credentials:'include',cache:'no-store'}).then(function(r){return r.json();})", onResult: onResult)
        } else if key == "trivia_live" || key == "trivia" {
            runAsyncJS("""
            (async function(){
              if(window.ClubTriviaNight&&typeof ClubTriviaNight.getState==='function'){
                var st=ClubTriviaNight.getState();
                if(st&&st.trivia)return st.trivia;
              }
              var r=await fetch('/api/profile/trivia/status',{credentials:'include',cache:'no-store'});
              return await r.json();
            })()
            """, onResult: onResult)
        } else if key == "icebreaker_live" || key == "icebreaker" {
            runAsyncJS("""
            (async function(){
              if(window.ClubTriviaNight&&typeof ClubTriviaNight.getState==='function'){
                var st=ClubTriviaNight.getState();
                if(st&&st.icebreaker)return st.icebreaker;
              }
              var r=await fetch('/api/profile/icebreaker/status',{credentials:'include',cache:'no-store'});
              return await r.json();
            })()
            """, onResult: onResult)
        } else if key == "books" {
            runAsyncJS("""
            (async function(){
              if(window.Room3D&&Array.isArray(Room3D._b1AmazonBooks)&&Room3D._b1AmazonBooks.length){
                return {books:Room3D._b1AmazonBooks};
              }
              var r=await fetch('/assets/b1-books/books.json');
              var arr=await r.json();
              return {books:Array.isArray(arr)?arr:[]};
            })()
            """, onResult: onResult)
        } else if key == "vinyls" {
            runAsyncJS("""
            fetch('/api/profile/public/uploads?limit=40').then(function(r){return r.json();}).then(function(d){
              var arr=Array.isArray(d)?d:(d.tracks||d.uploads||d.items||[]);
              return {uploads:arr};
            })
            """, onResult: onResult)
        } else if key == "my_uploads" {
            runAsyncJS("fetch('/api/profile/activity',{credentials:'same-origin',cache:'no-store'}).then(function(r){return r.json();}).then(function(d){return {uploads:(d&&d.uploads)||[]};})", onResult: onResult)
        } else if key == "studio_status" {
            runAsyncJS("""
            fetch('/api/club/status',{credentials:'include',cache:'no-store'}).then(function(r){return r.json();}).then(function(sd){
              var unlocked=!!(sd&&(sd.offices||(sd.unlocked&&sd.unlocked.offices)||(Array.isArray(sd.doors)&&sd.doors.includes('offices'))));
              return {locked:!unlocked};
            })
            """, onResult: onResult)
        } else {
            onResult([:])
        }
    }

    func fetchOnlineParticipants(completion: @escaping ([OnlineParticipant]) -> Void) {
        fetchClubData("lounge_participants") { [weak self] json in
            let rows = json["participants"] as? [[String: Any]] ?? []
            let list = rows.compactMap { row -> OnlineParticipant? in
                let id = JSONParseHelpers.string(row, "id")
                let name = JSONParseHelpers.string(row, "name")
                let av = JSONParseHelpers.string(row, "avatarUrl")
                guard !name.isEmpty else { return nil }
                if !av.isEmpty { ClubAvatarLoader.shared.rememberAvatar(username: name, rawUrl: av) }
                return OnlineParticipant(id: id, name: name, avatarUrl: av)
            }
            self?.onlineParticipants = list
            completion(list)
        }
    }

    private func runAsyncJS(_ promiseExpr: String, onResult: @escaping ([String: Any]) -> Void) {
        let reqId = reqCounter
        reqCounter += 1
        pendingAsyncCallbacks[reqId] = onResult

        // Failsafe timeout so UI spinners never hang forever
        DispatchQueue.main.asyncAfter(deadline: .now() + 18.0) { [weak self] in
            if let cb = self?.pendingAsyncCallbacks.removeValue(forKey: reqId) {
                cb([:])
            }
        }

        evalJS("""
        Promise.resolve().then(function(){return \(promiseExpr);})
          .then(function(res){window.MikesRadioAndroid.onAsyncData(\(reqId),JSON.stringify(res||{}));})
          .catch(function(){window.MikesRadioAndroid.onAsyncData(\(reqId),'{}');});
        """)
    }

    // MARK: - Crash Recovery, Session Teardown & File Export

    func recoverWebViewFromCrash(reason: String) {
        let now = Date()
        guard now.timeIntervalSince(lastCrashRecoveryDate) > 4.0 else { return }
        lastCrashRecoveryDate = now
        let wasPlaying = radio.isPlaying
        let restoreURL = webView?.url ?? RadioSharedConstants.siteURL
        initialLoadURL = restoreURL
        webViewInstanceId = UUID()
        showToast("🔄 Recovering 3D Club (\(reason))...")
        if wasPlaying {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
                self?.radio.play()
            }
        }
    }

    func performFullNativeSessionTeardown(navigateToLogin: Bool, replaced: Bool) {
        radio.stop()
        isChatOverlayOpen = false
        isDmWindowOpen = false
        isInAppGameOpen = false
        activeSheet = nil
        roomMessages.removeAll()
        unreadChatCount = 0
        chatHeads.clearAll()
        clubState = ClubLiveState()
        salePopupCheckedForUser = ""

        if navigateToLogin {
            let urlStr = replaced ? "https://club.mikesradio.com/login?reason=session_replaced" : "https://club.mikesradio.com/login"
            if let url = URL(string: urlStr) {
                webView?.load(URLRequest(url: url))
            }
        }
    }

    private func saveAndShareTextFile(filename: String, content: String) {
        let safe = filename.replacingOccurrences(of: #"[^A-Za-z0-9._-]"#, with: "_", options: .regularExpression)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(safe.isEmpty ? "mikes-radio.m3u" : safe)
        do {
            try content.write(to: url, atomically: true, encoding: .utf8)
            sharePayload = [url]
        } catch {
            showToast("Could not export \(safe)")
        }
    }
}
