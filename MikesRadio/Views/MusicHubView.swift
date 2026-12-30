import SwiftUI

struct MusicHubView: View {
    @ObservedObject var router: ClubActionRouter
    @State var selectedTab: String
    @State var uploadSubTab: String

    // Requests state
    @State private var reqQuery = ""
    @State private var reqTracks: [SongRequestTrack] = []
    @State private var reqLoading = false
    @State private var reqSearchTask: Task<Void, Never>?

    // On-Demand state
    @State private var odFilter = ""
    @State private var odTracks: [OnDemandTrack] = []
    @State private var odLoading = false

    // Queue & Lyrics state
    @State private var queueData = QueueLyricsPayload()
    @State private var queueLoading = false

    // Deck sliders local mirror
    @State private var volVal: Double = 100
    @State private var bassVal: Double = 0
    @State private var midVal: Double = 0
    @State private var trebleVal: Double = 0

    private let tabs: [(id: String, label: String)] = [
        ("deck", "🎧 Deck"),
        ("requests", "🎤 Requests"),
        ("ondemand", "🎛️ On Demand"),
        ("queue", "📜 Queue"),
        ("uploads", "⬆️ Uploads & Vinyl")
    ]

    var body: some View {
        VStack(spacing: 10) {
            HubSheetHeader(
                title: "🎧 Mike's Radio Music Hub",
                subtitle: "👥 \(router.clubState.listeners) listening live • 24/7 AI Radio",
                onClose: { router.activeSheet = nil }
            )

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(tabs, id: \.id) { tab in
                        NeonPillButton(title: tab.label, primary: selectedTab == tab.id, height: 36) {
                            selectedTab = tab.id
                            loadTabDataIfNeeded(tab.id)
                        }
                    }
                }
                .padding(.horizontal, 14)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    switch selectedTab {
                    case "requests": requestsTab
                    case "ondemand": onDemandTab
                    case "queue": queueTab
                    case "uploads":
                        UploadTrackPanelView(router: router, initialSubTab: uploadSubTab)
                    default: deckTab
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
        }
        .background(ClubTheme.barBg.ignoresSafeArea())
        .onAppear {
            volVal = Double(router.clubState.volumePct)
            bassVal = Double(router.clubState.eqBass)
            midVal = Double(router.clubState.eqMid)
            trebleVal = Double(router.clubState.eqTreble)
            loadTabDataIfNeeded(selectedTab)
        }
    }

    // MARK: - Tab 1: Deck

    private var deckTab: some View {
        let st = router.clubState
        return VStack(alignment: .leading, spacing: 10) {
            NeonCard(borderColor: ClubTheme.accentNeon.opacity(0.65)) {
                Text(st.isPlaying ? "● ON AIR — PLAYING NOW" : "○ STREAM STANDBY")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundColor(st.isPlaying ? ClubTheme.accentGreen : ClubTheme.accentNeon)
                Text(st.nowPlaying)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                Text("Up Next: \(st.upNext)")
                    .font(.system(size: 12))
                    .foregroundColor(ClubTheme.textSoft)
            }

            // Playback controls
            HStack(spacing: 8) {
                NeonPillButton(title: st.isPlaying ? "⏸ Pause" : "▶ Play Live", primary: true, fullWidth: true) {
                    router.togglePlay()
                }
                NeonPillButton(title: "⏹ Stop", fullWidth: true) {
                    router.stopRadio()
                }
                NeonPillButton(title: st.isMuted ? "🔇 Muted" : "🔊 Mute", accentBorder: st.isMuted ? ClubTheme.accentPink : nil, fullWidth: true) {
                    router.toggleMute()
                }
            }

            // Mode toggles
            HStack(spacing: 8) {
                NeonPillButton(title: st.lyricsOn ? "🎵 Lyrics: ON" : "🎵 Lyrics", primary: st.lyricsOn, height: 36, fullWidth: true) {
                    router.toggleLyrics()
                }
                NeonPillButton(title: st.spatialOn ? "🔊 3D: ON" : "🔊 3D PA", primary: st.spatialOn, height: 36, fullWidth: true) {
                    router.toggleSpatialAudio()
                }
                NeonPillButton(title: st.directOn ? "⚡ Direct: ON" : "⚡ Direct", primary: st.directOn, height: 36, fullWidth: true) {
                    router.toggleDirectAudio()
                }
            }

            // Widget tip card (iOS WidgetKit)
            NeonCard(borderColor: ClubTheme.accentViolet.opacity(0.5)) {
                HStack(spacing: 8) {
                    Text("📻")
                        .font(.system(size: 20))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Home Screen Radio Widget Available")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundColor(.white)
                        Text("Long-press your iPhone Home Screen → tap + → search \"Mike's Radio\".")
                            .font(.system(size: 11))
                            .foregroundColor(ClubTheme.textMuted)
                    }
                }
            }

            SectionHeaderLabel(text: "MASTER VOLUME & 3-BAND STUDIO EQ")
            NeonCard {
                sliderRow(title: "Volume", valueText: "\(Int(volVal))%", value: $volVal, range: 0...100, step: 1) {
                    router.setVolume(Float(volVal / 100.0))
                }
                sliderRow(title: "Bass", valueText: "\(Int(bassVal)) dB", value: $bassVal, range: -15...15, step: 1) {
                    router.setEq(bass: Int(bassVal), mid: Int(midVal), treble: Int(trebleVal))
                }
                sliderRow(title: "Mid", valueText: "\(Int(midVal)) dB", value: $midVal, range: -15...15, step: 1) {
                    router.setEq(bass: Int(bassVal), mid: Int(midVal), treble: Int(trebleVal))
                }
                sliderRow(title: "Treble", valueText: "\(Int(trebleVal)) dB", value: $trebleVal, range: -15...15, step: 1) {
                    router.setEq(bass: Int(bassVal), mid: Int(midVal), treble: Int(trebleVal))
                }

                HStack(spacing: 6) {
                    NeonPillButton(title: "EQ: Flat", height: 34, fullWidth: true) {
                        bassVal = 0; midVal = 0; trebleVal = 0
                        router.setEq(bass: 0, mid: 0, treble: 0)
                    }
                    NeonPillButton(title: "EQ: Bass+", height: 34, fullWidth: true) {
                        bassVal = 10; midVal = -2; trebleVal = 5
                        router.setEq(bass: 10, mid: -2, treble: 5)
                    }
                    NeonPillButton(title: "EQ: AM Radio", height: 34, fullWidth: true) {
                        bassVal = -10; midVal = 10; trebleVal = -10
                        router.setEq(bass: -10, mid: 10, treble: -10)
                    }
                }
            }

            SectionHeaderLabel(text: "3-WALL VISUALIZER & THEME")
            NeonCard {
                HStack(spacing: 6) {
                    NeonPillButton(title: st.visOn ? "🎇 Vis: ON" : "🎇 Vis: OFF", primary: st.visOn, height: 34, fullWidth: true) {
                        router.toggleVisualizer()
                    }
                    NeonPillButton(title: "⬅ Prev", height: 34) { router.cycleVisualizer(dir: -1) }
                    NeonPillButton(title: "Next ➡", height: 34) { router.cycleVisualizer(dir: 1) }
                    NeonPillButton(title: "⛶ Full", height: 34) { router.fullscreenVisualizer() }
                }

                HStack(spacing: 6) {
                    NeonPillButton(title: "🌌 Nebula", height: 34, fullWidth: true) { router.setAmbience("nebula") }
                    NeonPillButton(title: "🌆 Grid", height: 34, fullWidth: true) { router.setAmbience("grid") }
                    NeonPillButton(title: "🪐 Space", height: 34, fullWidth: true) { router.setAmbience("space") }
                }

                HStack(spacing: 6) {
                    NeonPillButton(title: "🎨 Mystic", height: 34, fullWidth: true) { router.setSkin("") }
                    NeonPillButton(title: "🌊 Ocean", height: 34, fullWidth: true) { router.setSkin("winamp-skin-ocean") }
                    NeonPillButton(title: "🍒 Cherry", height: 34, fullWidth: true) { router.setSkin("winamp-skin-cherry") }
                }
            }

            SectionHeaderLabel(text: "SHARE & EXTERNAL PLAYER EXPORTS")
            HStack(spacing: 8) {
                NeonPillButton(title: "📤 Share Track", primary: true, fullWidth: true) { router.shareTrack() }
                NeonPillButton(title: "💾 .M3U", fullWidth: true) { router.downloadPlaylist("m3u") }
                NeonPillButton(title: "💾 .PLS", fullWidth: true) { router.downloadPlaylist("pls") }
            }
        }
    }

    private func sliderRow(title: String, valueText: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double, onChanged: @escaping () -> Void) -> some View {
        VStack(spacing: 2) {
            HStack {
                Text(title).font(.system(size: 12, weight: .bold)).foregroundColor(ClubTheme.textSoft)
                Spacer()
                Text(valueText).font(.system(size: 12, weight: .bold)).foregroundColor(ClubTheme.accentNeon)
            }
            Slider(value: value, in: range, step: step)
                .tint(ClubTheme.accentNeon)
                .onChange(of: value.wrappedValue) { _ in onChanged() }
        }
    }

    // MARK: - Tab 2: Song Requests

    private var requestsTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("🔍 Search artist or track title to request...", text: $reqQuery)
                .font(.system(size: 13.5))
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(ClubTheme.surfaceCard)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(ClubTheme.accentNeon.opacity(0.6), lineWidth: 1))
                .onChange(of: reqQuery) { _ in
                    reqSearchTask?.cancel()
                    reqSearchTask = Task {
                        try? await Task.sleep(nanoseconds: 350_000_000)
                        guard !Task.isCancelled else { return }
                        await MainActor.run { fetchRequests() }
                    }
                }

            if reqLoading {
                ProgressView().tint(ClubTheme.accentNeon).frame(maxWidth: .infinity).padding(20)
            } else if reqTracks.isEmpty {
                Text("No requestable tracks matched your search.")
                    .font(.system(size: 12.5))
                    .foregroundColor(ClubTheme.textMuted)
                    .padding(.top, 12)
            } else {
                ForEach(reqTracks) { track in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.title)
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text(track.artist.isEmpty ? "Mike's Radio" : track.artist)
                                .font(.system(size: 11.5))
                                .foregroundColor(ClubTheme.textMuted)
                                .lineLimit(1)
                        }
                        Spacer()
                        NeonPillButton(title: "+ Request", primary: true, height: 34) {
                            router.submitSongRequest(requestId: track.id, requestUrl: track.requestUrl, artist: track.artist, title: track.title)
                        }
                    }
                    .padding(10)
                    .background(ClubTheme.surfaceCard)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
    }

    // MARK: - Tab 3: On-Demand Jukebox

    private var onDemandTab: some View {
        let filtered = odTracks.filter { t in
            let q = odFilter.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !q.isEmpty else { return true }
            return t.title.lowercased().contains(q) || t.artist.lowercased().contains(q)
        }.prefix(60)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                NeonPillButton(title: "📻 Return to Live Radio", primary: true, fullWidth: true) {
                    router.onDemandReturnLive()
                }
                NeonPillButton(title: "⏹ Stop") {
                    router.onDemandStop()
                }
            }

            TextField("🔍 Filter on-demand library...", text: $odFilter)
                .font(.system(size: 13.5))
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(ClubTheme.surfaceCard)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(ClubTheme.accentViolet.opacity(0.6), lineWidth: 1))

            if odLoading {
                ProgressView().tint(ClubTheme.accentNeon).frame(maxWidth: .infinity).padding(20)
            } else if filtered.isEmpty {
                Text("No on-demand tracks loaded.")
                    .font(.system(size: 12.5))
                    .foregroundColor(ClubTheme.textMuted)
                    .padding(.top, 12)
            } else {
                ForEach(Array(filtered)) { track in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.title)
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text(track.artist)
                                .font(.system(size: 11.5))
                                .foregroundColor(ClubTheme.textMuted)
                                .lineLimit(1)
                        }
                        Spacer()
                        NeonPillButton(title: "▶ Play", primary: true, height: 34) {
                            router.onDemandPlay(trackId: track.id)
                        }
                    }
                    .padding(10)
                    .background(ClubTheme.surfaceCard)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
    }

    // MARK: - Tab 4: Queue, History & Lyrics

    private var queueTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            if queueLoading {
                ProgressView().tint(ClubTheme.accentNeon).frame(maxWidth: .infinity).padding(20)
            } else {
                NeonCard(borderColor: ClubTheme.accentNeon.opacity(0.7)) {
                    Text("UP NEXT IN MIX")
                        .font(.system(size: 10.5, weight: .heavy))
                        .foregroundColor(ClubTheme.accentNeon)
                    Text(queueData.upNext)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                }

                if !queueData.lyrics.isEmpty {
                    NeonCard {
                        Text("📝 CURRENT TRACK LYRICS")
                            .font(.system(size: 11, weight: .heavy))
                            .foregroundColor(ClubTheme.accentGold)
                        Text(queueData.lyrics)
                            .font(.system(size: 12.5))
                            .foregroundColor(ClubTheme.textMain)
                    }
                }

                SectionHeaderLabel(text: "RECENTLY PLAYED")
                ForEach(queueData.history) { row in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.title)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                        Text(row.artist)
                            .font(.system(size: 11.5))
                            .foregroundColor(ClubTheme.textMuted)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(ClubTheme.surfaceCard)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
    }

    // MARK: - Data Loaders

    private func loadTabDataIfNeeded(_ tab: String) {
        switch tab {
        case "requests": fetchRequests()
        case "ondemand":
            if odTracks.isEmpty { fetchOnDemand() }
        case "queue": fetchQueueLyrics()
        default: break
        }
    }

    private func fetchRequests() {
        reqLoading = true
        router.fetchClubData("requests:\(reqQuery)") { json in
            reqLoading = false
            let rows = json["tracks"] as? [[String: Any]] ?? []
            reqTracks = rows.map {
                SongRequestTrack(
                    id: JSONParseHelpers.string($0, "request_id"),
                    requestUrl: JSONParseHelpers.string($0, "request_url"),
                    title: JSONParseHelpers.string($0, "title"),
                    artist: JSONParseHelpers.string($0, "artist")
                )
            }
        }
    }

    private func fetchOnDemand() {
        odLoading = true
        router.fetchClubData("ondemand") { json in
            odLoading = false
            let rows = json["tracks"] as? [[String: Any]] ?? []
            odTracks = rows.map {
                OnDemandTrack(
                    id: JSONParseHelpers.string($0, "id"),
                    title: JSONParseHelpers.string($0, "title"),
                    artist: JSONParseHelpers.string($0, "artist")
                )
            }
        }
    }

    private func fetchQueueLyrics() {
        queueLoading = true
        router.fetchClubData("queue_lyrics") { json in
            queueLoading = false
            var p = QueueLyricsPayload()
            p.upNext = JSONParseHelpers.string(json, "upNext", default: "--")
            p.lyrics = JSONParseHelpers.string(json, "lyrics")
            let rows = json["history"] as? [[String: Any]] ?? []
            p.history = rows.map {
                QueueHistoryTrack(
                    title: JSONParseHelpers.string($0, "title"),
                    artist: JSONParseHelpers.string($0, "artist")
                )
            }
            queueData = p
        }
    }
}
