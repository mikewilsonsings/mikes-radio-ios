import SwiftUI
import UIKit
import WebKit

// MARK: - 1. Login Sale Promo Popup

struct SalePromoPopupView: View {
    @ObservedObject var router: ClubActionRouter

    var body: some View {
        let catalog = router.cachedSaleCatalog
        let sale = catalog.activeSale
        let pct = sale?.discountPct ?? 20
        let featured = catalog.bundles.filter {
            $0.onSale && ($0.highlight || ["clubber_1200", "vip_3500", "headliner_8000"].contains($0.id))
        }.prefix(3)

        VStack(spacing: 12) {
            HubSheetHeader(
                title: "🔥 \(pct)% OFF CLUB POINTS!",
                subtitle: sale?.name ?? "Limited-Time Club Points Sale",
                onClose: { router.activeSheet = nil }
            )

            ScrollView {
                VStack(spacing: 10) {
                    NeonCard(borderColor: ClubTheme.accentPink) {
                        Text(sale?.tagline.isEmpty == false ? sale!.tagline : "Stock up on Club Points and unlock 108 3D cosmetics & VIP perks!")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(.white)
                    }

                    ForEach(Array(featured)) { b in
                        NeonCard(borderColor: ClubTheme.accentGold.opacity(0.7)) {
                            HStack {
                                Text("\(b.icon) \(b.name)")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(.white)
                                Spacer()
                                Text(b.basePriceFormatted)
                                    .font(.system(size: 12))
                                    .strikethrough()
                                    .foregroundColor(ClubTheme.textMuted)
                                Text(b.finalPriceFormatted)
                                    .font(.system(size: 15, weight: .heavy))
                                    .foregroundColor(ClubTheme.accentGold)
                            }
                            Text("+\(b.points) Club Points")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(ClubTheme.accentNeon)
                        }
                    }

                    NeonPillButton(title: "💎 Shop Club Points Sale (\(pct)% OFF)", primary: true, height: 44, fullWidth: true) {
                        router.openPointsStore()
                    }
                    HStack(spacing: 8) {
                        NeonPillButton(title: "✨ Browse 108 Cosmetics", fullWidth: true) {
                            router.openCosmeticsShop()
                        }
                        NeonPillButton(title: "Maybe Later", fullWidth: true) {
                            router.activeSheet = nil
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
        }
        .background(ClubTheme.barBg.ignoresSafeArea())
    }
}

// MARK: - 2. 15-Dance Emote Picker

struct DancePickerSheetView: View {
    @ObservedObject var router: ClubActionRouter
    @State private var clips: [DanceClipItem] = []
    @State private var activeIdx: Int = -1

    var body: some View {
        let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
        VStack(spacing: 10) {
            HubSheetHeader(title: "💃 15-Dance Emote Picker", subtitle: "Strike a move on the 3D Dance Floor", onClose: { router.activeSheet = nil })

            HStack(spacing: 8) {
                NeonPillButton(title: "🔀 Next Dance", primary: true, fullWidth: true) { router.cycleDance() }
                NeonPillButton(title: "🛑 Stop Dancing", accentBorder: ClubTheme.accentPink, fullWidth: true) {
                    activeIdx = -1
                    router.selectDance(-1)
                }
            }
            .padding(.horizontal, 14)

            ScrollView {
                LazyVGrid(columns: cols, spacing: 8) {
                    ForEach(clips) { clip in
                        NeonPillButton(title: "#\(clip.id + 1) \(clip.name)", primary: activeIdx == clip.id, height: 40, fullWidth: true) {
                            activeIdx = clip.id
                            router.selectDance(clip.id)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
        }
        .background(ClubTheme.barBg.ignoresSafeArea())
        .onAppear {
            router.fetchClubData("dances") { json in
                activeIdx = JSONParseHelpers.int(json, "activeIdx", default: -1)
                if let raw = json["clips"] as? [Any] {
                    clips = raw.enumerated().map { idx, val in
                        if let dict = val as? [String: Any] {
                            return DanceClipItem(id: idx, name: JSONParseHelpers.string(dict, "label", default: JSONParseHelpers.string(dict, "name", default: "Dance \(idx + 1)")))
                        }
                        return DanceClipItem(id: idx, name: "\(val)")
                    }
                }
            }
        }
    }
}

// MARK: - 3. Live Trivia Night Popup

struct LiveTriviaSheetView: View {
    @ObservedObject var router: ClubActionRouter
    @State private var customCategory: String = ""

    var body: some View {
        let p = router.liveTriviaPayload
        VStack(spacing: 10) {
            HubSheetHeader(title: "🧠 Live Trivia Night", subtitle: "Jackpot Pool: \(p.jackpotPool) pts", onClose: { router.activeSheet = nil })

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ModBotVideoCardView(router: router, videoHeight: 176) {
                        router.openVideoLoungeWeb()
                    }

                    if let active = p.active {
                        NeonCard(borderColor: ClubTheme.accentNeon) {
                            HStack {
                                Text("📚 \(active.category)")
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundColor(ClubTheme.accentNeon)
                                Spacer()
                                Text("💎 \(active.jackpot) pts • ⏱️ \(p.remSec)s")
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundColor(ClubTheme.accentGold)
                            }
                            Text(active.question)
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.white)

                            ForEach(["A", "B", "C", "D"], id: \.self) { letter in
                                if let text = active.choices[letter], !text.isEmpty {
                                    NeonPillButton(
                                        title: "\(letter). \(text)",
                                        primary: p.myChoice == letter,
                                        height: 42,
                                        fullWidth: true
                                    ) {
                                        router.answerTrivia(letter) { refreshTrivia() }
                                    }
                                }
                            }

                            if !p.outcomeMsg.isEmpty {
                                Text(p.outcomeMsg)
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundColor(ClubTheme.accentGold)
                            }

                            if active.source == "modbot" {
                                NeonPillButton(title: "⏭️ Skip Round (!skip)", fullWidth: true) {
                                    router.sendClubChat(text: "!skip", isPrivate: false, targetId: "", targetName: "")
                                }
                            }
                        }
                    } else {
                        NeonCard {
                            if let res = p.lastResult {
                                Text("Last Round: \(res.winner.isEmpty ? res.reason : "Winner: 🏆 \(res.winner)")")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(ClubTheme.accentGold)
                            } else {
                                Text("No active trivia round right now. Start one for the whole club!")
                                    .font(.system(size: 13))
                                    .foregroundColor(ClubTheme.textSoft)
                            }

                            NeonPillButton(title: "⚡ Start Club Trivia", primary: true, height: 42, fullWidth: true) {
                                router.startTrivia { refreshTrivia() }
                            }

                            TextField("Optional category (e.g. 80s Rock)...", text: $customCategory)
                                .font(.system(size: 13))
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .frame(height: 38)
                                .background(ClubTheme.bgDark)
                                .clipShape(Capsule())

                            NeonPillButton(title: "📹 Trigger !trivia in Lounge", height: 40, fullWidth: true) {
                                let cat = customCategory.trimmingCharacters(in: .whitespacesAndNewlines)
                                if cat.isEmpty {
                                    router.triggerModbotTrivia()
                                } else {
                                    router.sendClubChat(text: "!trivia \(cat)", isPrivate: false, targetId: "", targetName: "")
                                }
                                customCategory = ""
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
        }
        .background(ClubTheme.barBg.ignoresSafeArea())
        .onAppear { refreshTrivia() }
    }

    private func refreshTrivia() {
        router.fetchClubData("trivia_live") { json in
            router.liveTriviaPayload = JSONParseHelpers.parseTrivia(json)
        }
    }
}

// MARK: - 4. Live Club Icebreaker Popup

struct LiveIcebreakerSheetView: View {
    @ObservedObject var router: ClubActionRouter

    var body: some View {
        let p = router.liveIcebreakerPayload
        VStack(spacing: 10) {
            HubSheetHeader(title: "🧊 Live Club Icebreaker", subtitle: "Vote together with the Lounge", onClose: { router.activeSheet = nil })

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ModBotVideoCardView(router: router, videoHeight: 176) {
                        router.openVideoLoungeWeb()
                    }

                    if let active = p.active {
                        NeonCard(borderColor: ClubTheme.accentNeon) {
                            HStack {
                                Text("🧊 \(active.category)")
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundColor(ClubTheme.accentNeon)
                                Spacer()
                                Text("⏱️ \(p.remSec)s")
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundColor(ClubTheme.accentGold)
                            }
                            Text(active.prompt)
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.white)

                            ForEach(["A", "B", "C", "D"], id: \.self) { letter in
                                if let text = active.choices[letter], !text.isEmpty {
                                    let count = active.counts[letter] ?? 0
                                    NeonPillButton(
                                        title: "\(letter). \(text)  [\(count)]",
                                        primary: p.myChoice == letter,
                                        height: 42,
                                        fullWidth: true
                                    ) {
                                        router.replyIcebreaker(letter) { refreshIcebreaker() }
                                    }
                                }
                            }
                        }
                    } else {
                        NeonCard {
                            if let lr = p.lastResult {
                                Text("Last Poll (\(lr.totalVotes) votes): \(lr.prompt)")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(ClubTheme.accentGold)
                            } else {
                                Text("No active icebreaker right now. Kick one off in Lounge!")
                                    .font(.system(size: 13))
                                    .foregroundColor(ClubTheme.textSoft)
                            }
                            NeonPillButton(title: "🧊 Start !icebreaker in Lounge", primary: true, height: 42, fullWidth: true) {
                                router.triggerModbotIcebreaker()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { refreshIcebreaker() }
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
        }
        .background(ClubTheme.barBg.ignoresSafeArea())
        .onAppear { refreshIcebreaker() }
    }

    private func refreshIcebreaker() {
        router.fetchClubData("icebreaker_live") { json in
            router.liveIcebreakerPayload = JSONParseHelpers.parseIcebreaker(json)
        }
    }
}

// MARK: - 5. NPC Dialogue Popup

struct NpcDialogueSheetView: View {
    @ObservedObject var router: ClubActionRouter
    let name: String
    let role: String
    let text: String
    let stationBtnLabel: String

    var body: some View {
        VStack(spacing: 12) {
            HubSheetHeader(title: "🗣️ \(name)", subtitle: role.isEmpty ? "3D Club Resident" : role, onClose: { router.activeSheet = nil })

            VStack(spacing: 10) {
                NeonCard(borderColor: ClubTheme.accentNeon.opacity(0.65)) {
                    Text(text)
                        .font(.system(size: 14.5))
                        .foregroundColor(.white)
                }
                HStack(spacing: 8) {
                    NeonPillButton(title: "💬 Keep Chatting", primary: true, fullWidth: true) { router.npcNextLine() }
                    NeonPillButton(title: "🕺 Bust a Move", fullWidth: true) { router.npcDance() }
                }
                if !stationBtnLabel.isEmpty {
                    NeonPillButton(title: stationBtnLabel, primary: true, height: 42, fullWidth: true) {
                        router.npcOpenStation()
                    }
                }
            }
            .padding(.horizontal, 14)
            Spacer()
        }
        .background(ClubTheme.barBg.ignoresSafeArea())
    }
}

// MARK: - 6. Club Alias Editor

struct AliasEditorSheetView: View {
    @ObservedObject var router: ClubActionRouter
    @State private var aliasInput: String = ""

    var body: some View {
        VStack(spacing: 12) {
            HubSheetHeader(title: "✏️ Club Alias & Nameplate", subtitle: "Update how your name appears in Chat & 3D Club", onClose: { router.activeSheet = nil })

            VStack(spacing: 10) {
                TextField("Enter your Club Alias...", text: $aliasInput)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(ClubTheme.surfaceCard)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(ClubTheme.accentNeon.opacity(0.7), lineWidth: 1))

                NeonPillButton(title: "✓ Save Club Alias", primary: true, height: 44, fullWidth: true) {
                    router.setClubAlias(aliasInput)
                    router.activeSheet = nil
                }
            }
            .padding(.horizontal, 14)
            Spacer()
        }
        .background(ClubTheme.barBg.ignoresSafeArea())
        .onAppear {
            aliasInput = router.clubState.clubAlias.isEmpty ? router.clubState.username : router.clubState.clubAlias
        }
    }
}

// MARK: - 7. Video Lounge Reactions

struct VideoReactionsSheetView: View {
    @ObservedObject var router: ClubActionRouter
    private let emojis = ["🔥", "❤️", "👏", "😂", "🎵", "🤘"]

    var body: some View {
        VStack(spacing: 12) {
            HubSheetHeader(title: "😀 Video Lounge Reactions", subtitle: "Send a live emoji reaction or raise your hand", onClose: { router.activeSheet = nil })

            HStack(spacing: 8) {
                ForEach(emojis, id: \.self) { emoji in
                    Button {
                        router.sendLoungeReaction(emoji)
                        router.activeSheet = nil
                    } label: {
                        Text(emoji)
                            .font(.system(size: 26))
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(ClubTheme.surfaceCard)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)

            NeonPillButton(
                title: router.clubState.loungeHandRaised ? "✋ Lower Hand" : "✋ Raise Hand",
                primary: router.clubState.loungeHandRaised,
                height: 44,
                fullWidth: true
            ) {
                router.toggleLoungeHand()
                router.activeSheet = nil
            }
            .padding(.horizontal, 14)
            Spacer()
        }
        .background(ClubTheme.barBg.ignoresSafeArea())
    }
}

// MARK: - 8. Video Lounge Settings & People Online

struct VideoLoungeControlsSheetView: View {
    @ObservedObject var router: ClubActionRouter
    @State private var voicesVolume: Double = 100

    var body: some View {
        VStack(spacing: 10) {
            HubSheetHeader(title: "⚙️ Video Lounge Controls", subtitle: "Quality, audio & people online", onClose: { router.activeSheet = nil })

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeaderLabel(text: "VIDEO QUALITY")
                    HStack(spacing: 8) {
                        NeonPillButton(title: "Low (240p)", primary: router.clubState.loungeQuality == 240, fullWidth: true) { router.setLoungeQuality(240) }
                        NeonPillButton(title: "Balanced (360p)", primary: router.clubState.loungeQuality == 360, fullWidth: true) { router.setLoungeQuality(360) }
                        NeonPillButton(title: "HD (720p)", primary: router.clubState.loungeQuality == 720, fullWidth: true) { router.setLoungeQuality(720) }
                    }

                    HStack(spacing: 8) {
                        NeonPillButton(title: "🎬 Movie / Grid", fullWidth: true) { router.toggleLoungeMovieMode() }
                        NeonPillButton(title: "↻ Reconnect Call", fullWidth: true) { router.reconnectLounge() }
                    }

                    NeonCard {
                        HStack {
                            Text("🔊 Voices Volume")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundColor(.white)
                            Spacer()
                            Text("\(Int(voicesVolume))%")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundColor(ClubTheme.accentNeon)
                        }
                        Slider(value: $voicesVolume, in: 0...100, step: 1)
                            .tint(ClubTheme.accentNeon)
                            .onChange(of: voicesVolume) { val in
                                router.setLoungeVoicesVolume(Int(val))
                            }
                    }

                    SectionHeaderLabel(text: "PEOPLE ONLINE (TAP TO DM)")
                    if router.onlineParticipants.isEmpty {
                        Text("No other clubbers in Lounge right now.")
                            .font(.system(size: 12.5))
                            .foregroundColor(ClubTheme.textMuted)
                    } else {
                        ForEach(router.onlineParticipants) { person in
                            Button {
                                router.openDirectMessage(targetId: person.id, targetName: person.name, fromChat: false)
                            } label: {
                                HStack(spacing: 10) {
                                    ClubAvatarView(displayName: person.name, explicitUrl: person.avatarUrl, size: 36)
                                    Text(person.name)
                                        .font(.system(size: 13.5, weight: .bold))
                                        .foregroundColor(.white)
                                    Spacer()
                                    Text("✉️ DM")
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundColor(ClubTheme.accentNeon)
                                }
                                .padding(10)
                                .background(ClubTheme.surfaceCard)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
        }
        .background(ClubTheme.barBg.ignoresSafeArea())
        .onAppear {
            router.fetchOnlineParticipants { _ in }
        }
    }
}

// MARK: - 9. Legal Document Viewer Sheet

struct LegalDocumentSheetView: View {
    @ObservedObject var router: ClubActionRouter
    @State var docType: String

    private var embedURL: URL {
        switch docType {
        case "terms": return URL(string: "https://club.mikesradio.com/terms?embed=1")!
        case "legal": return URL(string: "https://club.mikesradio.com/legal")!
        default: return URL(string: "https://club.mikesradio.com/privacy?embed=1")!
        }
    }

    private var externalURL: URL {
        switch docType {
        case "terms": return URL(string: "https://club.mikesradio.com/terms")!
        case "legal": return URL(string: "https://club.mikesradio.com/legal")!
        default: return URL(string: "https://club.mikesradio.com/privacy")!
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            HubSheetHeader(title: "📜 Legal & Compliance", subtitle: "Mike's Radio Policies", onClose: { router.activeSheet = nil })

            HStack(spacing: 6) {
                NeonPillButton(title: "🔒 Privacy Policy", primary: docType == "privacy", height: 34, fullWidth: true) { docType = "privacy" }
                NeonPillButton(title: "📜 Terms of Service", primary: docType == "terms", height: 34, fullWidth: true) { docType = "terms" }
                NeonPillButton(title: "↗ Web", height: 34) { router.openExternalUrl(externalURL) }
            }
            .padding(.horizontal, 14)

            LegalWebViewWrapper(url: embedURL) { extUrl in
                router.openExternalUrl(extUrl)
            }
            .id(docType)
            .ignoresSafeArea(.container, edges: .bottom)
        }
        .background(ClubTheme.bgDark.ignoresSafeArea())
    }
}

private struct LegalWebViewWrapper: UIViewRepresentable {
    let url: URL
    let onExternal: (URL) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onExternal: onExternal) }

    func makeUIView(context: Context) -> WKWebView {
        let wv = WKWebView()
        wv.navigationDelegate = context.coordinator
        wv.isOpaque = false
        wv.backgroundColor = UIColor(red: 10/255, green: 5/255, blue: 20/255, alpha: 1)
        wv.load(URLRequest(url: url))
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        let onExternal: (URL) -> Void
        init(onExternal: @escaping (URL) -> Void) { self.onExternal = onExternal }
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let u = navigationAction.request.url else { decisionHandler(.allow); return }
            let host = (u.host ?? "").lowercased()
            let path = u.path.lowercased()
            if (host == "club.mikesradio.com" || host == "about.mikesradio.com") &&
                (path.contains("privacy") || path.contains("terms") || path.contains("legal")) {
                decisionHandler(.allow)
            } else if u.scheme == "http" || u.scheme == "https" {
                onExternal(u)
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }
    }
}
