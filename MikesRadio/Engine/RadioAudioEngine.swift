import AVFoundation
import Combine
import Foundation
import MediaPlayer
import Network
import UIKit
import WidgetKit

/// Native 24/7 iOS Radio Audio Engine powered by AVPlayer + AVAudioSession.
/// Mirrors Android's RadioPlaybackService:
/// - Plays HLS (primary) and Direct MP3 (toggle / automatic failover) completely independently of WKWebView
/// - Background playback via UIBackgroundModes: audio
/// - Lock Screen & Control Center via MPNowPlayingInfoCenter & MPRemoteCommandCenter
/// - Stall watchdog + exponential backoff reconnect + NWPathMonitor Wi-Fi/5G handoff recovery
/// - Volume, Mute, 25% Ducking, 3-band EQ state sync, AzuraCast metadata polling & WidgetKit sync
@MainActor
final class RadioAudioEngine: ObservableObject {
    static let shared = RadioAudioEngine()

    @Published private(set) var isPlaying: Bool = false
    @Published private(set) var isBuffering: Bool = false
    @Published private(set) var isMuted: Bool = false
    @Published private(set) var isDirectMp3: Bool = false
    @Published private(set) var isDucked: Bool = false
    @Published private(set) var volume01: Float = 1.0
    @Published private(set) var eqBass: Int = 0
    @Published private(set) var eqMid: Int = 0
    @Published private(set) var eqTreble: Int = 0
    @Published private(set) var nowPlaying: NowPlayingSnapshot = RadioSharedStore.shared.loadState().snapshot
    @Published private(set) var albumArtImage: UIImage?

    var onPlaybackStateChanged: (() -> Void)?
    var onNetworkChanged: (() -> Void)?

    private var player: AVPlayer?
    private var itemStatusObs: NSKeyValueObservation?
    private var timeControlObs: NSKeyValueObservation?
    private var itemEndObserver: NSObjectProtocol?
    private var itemErrorObserver: NSObjectProtocol?
    private var routeChangeObserver: NSObjectProtocol?
    private var interruptionObserver: NSObjectProtocol?

    private var shouldBePlaying = false
    private var fallbackToMp3 = false
    private var consecutiveErrors = 0
    private var bufferingStartedAt: Date?
    private var reconnectTask: Task<Void, Never>?
    private var watchdogTask: Task<Void, Never>?
    private var metadataTask: Task<Void, Never>?

    private let pathMonitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "com.mikesradio.network.monitor")
    private var lastPathStatus: NWPath.Status = .satisfied

    private init() {
        if let artData = RadioSharedStore.shared.loadAlbumArtData() {
            albumArtImage = UIImage(data: artData)
        }
        setupAudioSessionObservers()
        setupRemoteCommandCenter()
        setupNetworkMonitor()
        registerWidgetDarwinObservers()
        startMetadataLoop()
    }

    // MARK: - Public Controls

    func play() {
        shouldBePlaying = true
        consecutiveErrors = 0
        configureAudioSession(active: true)
        prepareAndStartStream()
        startWatchdog()
        notifyStateChanged()
    }

    func pause() {
        shouldBePlaying = false
        reconnectTask?.cancel()
        watchdogTask?.cancel()
        player?.pause()
        isPlaying = false
        isBuffering = false
        bufferingStartedAt = nil
        updateNowPlayingInfoCenter()
        syncSharedWidgetState(reloadTimeline: true)
        notifyStateChanged()
    }

    func stop() {
        shouldBePlaying = false
        reconnectTask?.cancel()
        watchdogTask?.cancel()
        teardownPlayer()
        isPlaying = false
        isBuffering = false
        bufferingStartedAt = nil
        configureAudioSession(active: false)
        updateNowPlayingInfoCenter()
        syncSharedWidgetState(reloadTimeline: true)
        notifyStateChanged()
    }

    func togglePlay() {
        if shouldBePlaying || isPlaying || isBuffering {
            pause()
        } else {
            play()
        }
    }

    func setMuted(_ muted: Bool) {
        isMuted = muted
        applyEffectiveVolume()
        syncSharedWidgetState(reloadTimeline: true)
        notifyStateChanged()
    }

    func toggleMute() {
        setMuted(!isMuted)
    }

    func setVolume(_ vol: Float) {
        let clamped = max(0, min(1, vol))
        volume01 = clamped
        if clamped > 0.01 && isMuted {
            isMuted = false
        }
        applyEffectiveVolume()
        notifyStateChanged()
    }

    func setDucked(_ ducked: Bool) {
        isDucked = ducked
        applyEffectiveVolume()
    }

    func setEq(bass: Int, mid: Int, treble: Int) {
        eqBass = max(-15, min(15, bass))
        eqMid = max(-15, min(15, mid))
        eqTreble = max(-15, min(15, treble))
        notifyStateChanged()
    }

    func toggleDirectMp3() {
        isDirectMp3.toggle()
        fallbackToMp3 = false
        consecutiveErrors = 0
        if shouldBePlaying {
            prepareAndStartStream()
        }
        syncSharedWidgetState(reloadTimeline: true)
        notifyStateChanged()
    }

    func forceRefreshMetadata() {
        Task {
            await pollMetadata(force: true)
        }
    }

    // MARK: - Stream Setup & Failover

    private func currentStreamURL() -> URL {
        if isDirectMp3 || fallbackToMp3 {
            let cb = Int(Date().timeIntervalSince1970 * 1000)
            return URL(string: "\(RadioSharedConstants.mp3StreamBaseURL)?cb=\(cb)") ?? RadioSharedConstants.hlsStreamURL
        }
        return RadioSharedConstants.hlsStreamURL
    }

    private func prepareAndStartStream() {
        teardownPlayer()
        let url = currentStreamURL()
        let headers = ["User-Agent": "MikesRadioApp/5.6.1 (iOS)"]
        let asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 15.0

        let avPlayer = AVPlayer(playerItem: item)
        avPlayer.automaticallyWaitsToMinimizeStalling = true
        self.player = avPlayer

        isBuffering = true
        bufferingStartedAt = Date()
        applyEffectiveVolume()

        itemStatusObs = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch item.status {
                case .failed:
                    self.handleStreamError()
                case .readyToPlay:
                    self.consecutiveErrors = 0
                default:
                    break
                }
            }
        }

        timeControlObs = avPlayer.observe(\.timeControlStatus, options: [.new]) { [weak self] p, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch p.timeControlStatus {
                case .playing:
                    self.isPlaying = true
                    self.isBuffering = false
                    self.bufferingStartedAt = nil
                    self.consecutiveErrors = 0
                case .waitingToPlayAtSpecifiedRate:
                    self.isBuffering = self.shouldBePlaying
                    if self.bufferingStartedAt == nil {
                        self.bufferingStartedAt = Date()
                    }
                case .paused:
                    self.isPlaying = false
                    if !self.shouldBePlaying {
                        self.isBuffering = false
                        self.bufferingStartedAt = nil
                    }
                @unknown default:
                    break
                }
                self.updateNowPlayingInfoCenter()
                self.syncSharedWidgetState(reloadTimeline: true)
                self.notifyStateChanged()
            }
        }

        itemEndObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.shouldBePlaying else { return }
                self.scheduleReconnect(delaySeconds: 1.2)
            }
        }

        itemErrorObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleStreamError()
            }
        }

        avPlayer.play()
        updateNowPlayingInfoCenter()
        syncSharedWidgetState(reloadTimeline: true)
    }

    private func teardownPlayer() {
        itemStatusObs?.invalidate()
        itemStatusObs = nil
        timeControlObs?.invalidate()
        timeControlObs = nil
        if let obs = itemEndObserver {
            NotificationCenter.default.removeObserver(obs)
            itemEndObserver = nil
        }
        if let obs = itemErrorObserver {
            NotificationCenter.default.removeObserver(obs)
            itemErrorObserver = nil
        }
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
    }

    private func handleStreamError() {
        guard shouldBePlaying else { return }
        consecutiveErrors += 1
        if !isDirectMp3 && consecutiveErrors >= 2 {
            fallbackToMp3.toggle()
        }
        let delay: Double
        switch consecutiveErrors {
        case 1: delay = 1.2
        case 2: delay = 2.5
        case 3: delay = 4.5
        default: delay = 7.0
        }
        scheduleReconnect(delaySeconds: delay)
    }

    private func scheduleReconnect(delaySeconds: Double) {
        reconnectTask?.cancel()
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delaySeconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self, self.shouldBePlaying else { return }
                self.prepareAndStartStream()
            }
        }
    }

    private func startWatchdog() {
        watchdogTask?.cancel()
        watchdogTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                guard !Task.isCancelled else { break }
                await MainActor.run {
                    guard let self, self.shouldBePlaying else { return }
                    guard let p = self.player else {
                        self.prepareAndStartStream()
                        return
                    }
                    if p.timeControlStatus == .waitingToPlayAtSpecifiedRate,
                       let started = self.bufferingStartedAt,
                       Date().timeIntervalSince(started) > 16.0 {
                        self.handleStreamError()
                    } else if p.timeControlStatus == .paused && p.currentItem?.status == .readyToPlay {
                        p.play()
                    }
                }
            }
        }
    }

    private func applyEffectiveVolume() {
        let effective: Float
        if isMuted {
            effective = 0.0
        } else if isDucked {
            effective = volume01 * 0.25
        } else {
            effective = volume01
        }
        player?.volume = effective
    }

    // MARK: - Audio Session & Remote Controls

    private func configureAudioSession(active: Bool) {
        let session = AVAudioSession.sharedInstance()
        do {
            if active {
                try session.setCategory(.playback, mode: .default, options: [])
                try session.setActive(true)
            } else {
                try session.setActive(false, options: .notifyOthersOnDeactivation)
            }
        } catch {
            // Keep resilient if another audio route temporarily holds session
        }
    }

    private func setupAudioSessionObservers() {
        routeChangeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let reasonVal = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: reasonVal),
                  reason == .oldDeviceUnavailable else { return }
            Task { @MainActor [weak self] in
                // Headphone unplugged -> pause playback like Android ACTION_AUDIO_BECOMING_NOISY
                if self?.shouldBePlaying == true {
                    self?.pause()
                }
            }
        }

        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let typeVal = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: typeVal) else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch type {
                case .began:
                    self.player?.pause()
                case .ended:
                    if self.shouldBePlaying {
                        self.configureAudioSession(active: true)
                        self.player?.play()
                    }
                @unknown default:
                    break
                }
            }
        }
    }

    private func setupRemoteCommandCenter() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.play() }
            return .success
        }
        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.togglePlay() }
            return .success
        }
        center.stopCommand.isEnabled = true
        center.stopCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.stop() }
            return .success
        }
    }

    private func updateNowPlayingInfoCenter() {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: nowPlaying.title,
            MPMediaItemPropertyArtist: nowPlaying.subtitleLine,
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if nowPlaying.durationSec > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = TimeInterval(nowPlaying.durationSec)
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = TimeInterval(nowPlaying.currentElapsedSec())
        }
        if let img = albumArtImage ?? UIImage(named: "SplashLogo") {
            let artwork = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
            info[MPMediaItemPropertyArtwork] = artwork
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    // MARK: - Network Monitor

    private func setupNetworkMonitor() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let changed = (path.status == .satisfied && self.lastPathStatus != .satisfied) || path.status == .satisfied
                self.lastPathStatus = path.status
                if path.status == .satisfied {
                    if self.shouldBePlaying {
                        let stalledLong = self.bufferingStartedAt.map { Date().timeIntervalSince($0) > 3.5 } ?? false
                        if !self.isPlaying || stalledLong {
                            self.prepareAndStartStream()
                        }
                    }
                    if changed {
                        self.onNetworkChanged?()
                    }
                }
            }
        }
        pathMonitor.start(queue: monitorQueue)
    }

    // MARK: - Metadata & Widget Sync

    private func startMetadataLoop() {
        metadataTask?.cancel()
        metadataTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { break }
                let forceNow = self.nowPlaying.durationSec > 0 && self.nowPlaying.remainingSec() <= 1
                await self.pollMetadata(force: forceNow)
                let sleepSec: UInt64 = forceNow ? 4 : 14
                try? await Task.sleep(nanoseconds: sleepSec * 1_000_000_000)
            }
        }
    }

    private func pollMetadata(force: Bool) async {
        let (snap, artData) = await RadioNowPlayingService.shared.fetchNowPlaying(force: force)
        nowPlaying = snap
        if let artData, let img = UIImage(data: artData) {
            albumArtImage = img
        }
        updateNowPlayingInfoCenter()
        syncSharedWidgetState(reloadTimeline: true)
    }

    private func syncSharedWidgetState(reloadTimeline: Bool) {
        let state = RadioWidgetSharedState(
            isPlaying: isPlaying,
            isBuffering: isBuffering,
            isMuted: isMuted,
            isDirectMp3: isDirectMp3,
            snapshot: nowPlaying,
            updatedAt: Date().timeIntervalSince1970
        )
        RadioSharedStore.shared.saveState(state)
        if reloadTimeline {
            WidgetCenter.shared.reloadTimelines(ofKind: RadioSharedConstants.widgetKind)
        }
    }

    private func registerWidgetDarwinObservers() {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let observer = Unmanaged.passUnretained(self).toOpaque()

        let register: (String, CFNotificationCallback) -> Void = { name, callback in
            CFNotificationCenterAddObserver(
                center,
                observer,
                callback,
                name as CFString,
                nil,
                .deliverImmediately
            )
        }

        register(RadioSharedConstants.darwinPlayPauseNotification) { _, _, _, _, _ in
            Task { @MainActor in RadioAudioEngine.shared.togglePlay() }
        }
        register(RadioSharedConstants.darwinMuteNotification) { _, _, _, _, _ in
            Task { @MainActor in RadioAudioEngine.shared.toggleMute() }
        }
        register(RadioSharedConstants.darwinRefreshNotification) { _, _, _, _, _ in
            Task { @MainActor in RadioAudioEngine.shared.forceRefreshMetadata() }
        }
    }

    private func notifyStateChanged() {
        onPlaybackStateChanged?()
    }
}
