import SwiftUI
import UniformTypeIdentifiers

struct UploadTrackPanelView: View {
    @ObservedObject var router: ClubActionRouter
    @State var subTab: String

    // Studio lock
    @State private var studioLocked = false
    @State private var studioPassword = ""
    @State private var unlockStatus = ""

    // Upload form
    @State private var artist = ""
    @State private var title = ""
    @State private var selectedGenre = "Auto-Detect Genre (AI)"
    @State private var lyrics = ""
    @State private var attestation = true
    @State private var audioURL: URL?
    @State private var coverURL: URL?
    @State private var pickingAudio = false
    @State private var pickingCover = false
    @State private var uploading = false
    @State private var uploadBanner = ""

    // My Uploads & Vinyls
    @State private var myUploads: [MyUploadItem] = []
    @State private var myUploadsLoading = false
    @State private var pendingDeleteUpload: MyUploadItem?
    @State private var vinyls: [CommunityVinylItem] = []
    @State private var vinylsLoading = false

    private static let allowedGenres: [String] = [
        "Auto-Detect Genre (AI)",
        "Rock", "Country", "Pop", "Oldies", "Dance", "Psychedelic Rock", "Indie",
        "Female Vocalists", "Electronic", "80s", "Jazz", "Folk", "Hip-Hop",
        "Latin Pop", "Funk", "Ska", "Folk Punk", "Dark Pop", "Soul", "French Pop",
        "Disco", "Swing", "Reggae", "Punk", "Metal", "R&B", "Instrumental", "Chillout"
    ]

    init(router: ClubActionRouter, initialSubTab: String = "upload") {
        self.router = router
        self._subTab = State(initialValue: initialSubTab)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                NeonPillButton(title: "⬆️ Upload", primary: subTab == "upload", height: 36, fullWidth: true) {
                    subTab = "upload"
                    checkStudioStatus()
                }
                NeonPillButton(title: "📁 My Tracks", primary: subTab == "mine", height: 36, fullWidth: true) {
                    subTab = "mine"
                    loadMyUploads()
                }
                NeonPillButton(title: "💿 Vinyl Deck", primary: subTab == "community", height: 36, fullWidth: true) {
                    subTab = "community"
                    loadVinyls()
                }
            }

            switch subTab {
            case "mine": myTracksView
            case "community": vinylDeckView
            default: uploadFormView
            }
        }
        .onAppear {
            if artist.isEmpty { artist = router.clubState.username }
            if subTab == "upload" { checkStudioStatus() }
            if subTab == "mine" { loadMyUploads() }
            if subTab == "community" { loadVinyls() }
        }
        .fileImporter(isPresented: $pickingAudio, allowedContentTypes: [.audio, .mp3, .wav, .mpeg4Audio, .data]) { result in
            if case .success(let url) = result { audioURL = url }
        }
        .fileImporter(isPresented: $pickingCover, allowedContentTypes: [.image]) { result in
            if case .success(let url) = result { coverURL = url }
        }
        .alert("Delete Track?", isPresented: Binding(get: { pendingDeleteUpload != nil }, set: { if !$0 { pendingDeleteUpload = nil } })) {
            Button("Cancel", role: .cancel) { pendingDeleteUpload = nil }
            Button("Delete", role: .destructive) {
                if let item = pendingDeleteUpload {
                    pendingDeleteUpload = nil
                    router.deleteMyUpload(activityId: item.id) { loadMyUploads() }
                }
            }
        } message: {
            Text("Permanently remove \"\(pendingDeleteUpload?.title ?? "")\" from your radio uploads?")
        }
    }

    // MARK: - Sub-tab 1: Upload Form

    private var uploadFormView: some View {
        VStack(alignment: .leading, spacing: 10) {
            if studioLocked {
                NeonCard(borderColor: ClubTheme.accentGold.opacity(0.8)) {
                    Text("🔒 B1 Secret Studio Locked")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(ClubTheme.accentGold)
                    Text("Enter the B1 Offices password to unlock AI track uploads.")
                        .font(.system(size: 12))
                        .foregroundColor(ClubTheme.textSoft)

                    SecureField("Studio Password", text: $studioPassword)
                        .font(.system(size: 13.5))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 38)
                        .background(ClubTheme.bgDark)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    HStack(spacing: 8) {
                        NeonPillButton(title: "🔓 Unlock Studio", primary: true, fullWidth: true) {
                            router.unlockSecretStudio(password: studioPassword) { ok, msg in
                                unlockStatus = msg
                                if ok {
                                    studioLocked = false
                                    studioPassword = ""
                                }
                            }
                        }
                        NeonPillButton(title: "📚 Go to B1") {
                            router.activeSheet = nil
                            router.walkTo(stationId: "b1", openPopup: false)
                        }
                    }

                    if !unlockStatus.isEmpty {
                        Text(unlockStatus)
                            .font(.system(size: 11.5))
                            .foregroundColor(ClubTheme.accentNeon)
                    }
                }
            }

            NeonCard {
                Text("UPLOAD ORIGINAL AI TRACK")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundColor(ClubTheme.accentNeon)

                NeonPillButton(
                    title: audioURL == nil ? "🎵 Choose Audio File (MP3 / WAV / FLAC)" : "🎵 \(audioURL!.lastPathComponent)",
                    primary: audioURL != nil,
                    fullWidth: true
                ) {
                    pickingAudio = true
                }
                Text("MP3, WAV, OGG, FLAC, M4A • max 20 MB")
                    .font(.system(size: 10.5))
                    .foregroundColor(ClubTheme.textMuted)

                NeonPillButton(
                    title: coverURL == nil ? "🖼️ Choose Cover Art (Optional)" : "🖼️ \(coverURL!.lastPathComponent)",
                    fullWidth: true
                ) {
                    pickingCover = true
                }
                Text("JPG, PNG, or WebP • max 4 MB")
                    .font(.system(size: 10.5))
                    .foregroundColor(ClubTheme.textMuted)

                TextField("Artist / Creator Name (required)", text: $artist)
                    .font(.system(size: 13.5))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(ClubTheme.bgDark)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                TextField("Track Title (required)", text: $title)
                    .font(.system(size: 13.5))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(ClubTheme.bgDark)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                HStack {
                    Text("Station Genre")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(ClubTheme.textSoft)
                    Spacer()
                    Picker("Genre", selection: $selectedGenre) {
                        ForEach(Self.allowedGenres, id: \.self) { g in
                            Text(g).tag(g)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(ClubTheme.accentNeon)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(ClubTheme.bgDark)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                TextField("Lyrics (optional — blank triggers AI Whisper transcription)", text: $lyrics, axis: .vertical)
                    .lineLimit(3...6)
                    .font(.system(size: 13))
                    .foregroundColor(.white)
                    .padding(10)
                    .background(ClubTheme.bgDark)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                Toggle(isOn: $attestation) {
                    Text("I confirm this track is original AI music with no copyrighted material.")
                        .font(.system(size: 11.5))
                        .foregroundColor(ClubTheme.textSoft)
                }
                .tint(ClubTheme.accentNeon)

                NeonPillButton(
                    title: uploading ? "⏳ Uploading Track..." : "🚀 Upload Track to Mike's Radio",
                    primary: true,
                    height: 44,
                    fullWidth: true
                ) {
                    performUpload()
                }
                .disabled(uploading)

                if !uploadBanner.isEmpty {
                    Text(uploadBanner)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(uploadBanner.hasPrefix("✅") ? ClubTheme.accentGreen : ClubTheme.accentGold)
                }
            }
        }
    }

    // MARK: - Sub-tab 2: My Radio Uploads

    private var myTracksView: some View {
        VStack(alignment: .leading, spacing: 8) {
            if myUploadsLoading {
                ProgressView().tint(ClubTheme.accentNeon).frame(maxWidth: .infinity).padding(20)
            } else if myUploads.isEmpty {
                Text("You haven't uploaded any tracks yet.")
                    .font(.system(size: 12.5))
                    .foregroundColor(ClubTheme.textMuted)
                    .padding(.top, 12)
            } else {
                ForEach(myUploads) { item in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundColor(.white)
                            if !item.meta.isEmpty {
                                Text(item.meta)
                                    .font(.system(size: 11))
                                    .foregroundColor(ClubTheme.textMuted)
                            }
                        }
                        Spacer()
                        NeonPillButton(title: "🗑️ Delete", accentBorder: ClubTheme.accentRed, height: 34) {
                            pendingDeleteUpload = item
                        }
                    }
                    .padding(10)
                    .background(ClubTheme.surfaceCard)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
    }

    // MARK: - Sub-tab 3: Community Vinyl Deck

    private var vinylDeckView: some View {
        VStack(alignment: .leading, spacing: 8) {
            NeonPillButton(title: "⏹ Stop Vinyl & Return to Live Radio", fullWidth: true) {
                router.stopCommunityVinyl()
            }

            if vinylsLoading {
                ProgressView().tint(ClubTheme.accentNeon).frame(maxWidth: .infinity).padding(20)
            } else if vinyls.isEmpty {
                Text("No community vinyl tracks available right now.")
                    .font(.system(size: 12.5))
                    .foregroundColor(ClubTheme.textMuted)
                    .padding(.top, 12)
            } else {
                ForEach(vinyls) { v in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(v.title)
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text("By \(v.uploader)")
                                .font(.system(size: 11.5))
                                .foregroundColor(ClubTheme.textMuted)
                        }
                        Spacer()
                        NeonPillButton(title: "▶ Spin", primary: true, height: 34) {
                            router.spinCommunityVinyl(url: v.url, title: v.title)
                        }
                    }
                    .padding(10)
                    .background(ClubTheme.surfaceCard)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
    }

    // MARK: - Actions

    private func checkStudioStatus() {
        router.fetchClubData("studio_status") { json in
            studioLocked = JSONParseHelpers.bool(json, "locked")
        }
    }

    private func loadMyUploads() {
        myUploadsLoading = true
        router.fetchClubData("my_uploads") { json in
            myUploadsLoading = false
            let rows = json["uploads"] as? [[String: Any]] ?? []
            myUploads = rows.map {
                MyUploadItem(
                    id: JSONParseHelpers.string($0, "id"),
                    title: JSONParseHelpers.string($0, "title"),
                    meta: JSONParseHelpers.string($0, "meta")
                )
            }
        }
    }

    private func loadVinyls() {
        vinylsLoading = true
        router.fetchClubData("vinyls") { json in
            vinylsLoading = false
            let rows = json["uploads"] as? [[String: Any]] ?? []
            vinyls = rows.compactMap { row in
                let url = JSONParseHelpers.string(row, "url", default: JSONParseHelpers.string(row, "audio_url"))
                guard !url.isEmpty else { return nil }
                return CommunityVinylItem(
                    title: JSONParseHelpers.string(row, "title", default: "Community Track"),
                    uploader: JSONParseHelpers.string(row, "uploader", default: JSONParseHelpers.string(row, "username", default: "Clubber")),
                    url: url
                )
            }
        }
    }

    private func performUpload() {
        let cleanArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let selectedAudio = audioURL else {
            uploadBanner = "⚠️ Please choose an audio file first."
            return
        }
        guard !cleanArtist.isEmpty, !cleanTitle.isEmpty else {
            uploadBanner = "⚠️ Artist and Track Title are required."
            return
        }
        let genreToSend = selectedGenre == Self.allowedGenres[0] ? "" : selectedGenre
        uploading = true
        uploadBanner = "Uploading \(selectedAudio.lastPathComponent)..."
        Task {
            let res = await StripeAndUploadService.uploadTrackMultipart(
                artist: cleanArtist,
                title: cleanTitle,
                genre: genreToSend,
                lyrics: lyrics.trimmingCharacters(in: .whitespacesAndNewlines),
                attestation: attestation,
                audioFileURL: selectedAudio,
                coverImageURL: coverURL
            )
            await MainActor.run {
                uploading = false
                uploadBanner = res.message
                if res.studioLocked { studioLocked = true }
                if res.ok {
                    router.logUploadedTrack(title: cleanTitle, artist: cleanArtist)
                    audioURL = nil
                    coverURL = nil
                    title = ""
                    lyrics = ""
                }
            }
        }
    }
}
