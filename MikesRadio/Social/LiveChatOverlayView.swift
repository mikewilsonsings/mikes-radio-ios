import SwiftUI

struct LiveChatOverlayView: View {
    @ObservedObject var router: ClubActionRouter
    @ObservedObject var chatHeads: ChatHeadStore

    @State private var composerText: String = ""
    @State private var showGifPicker: Bool = false
    @FocusState private var composerFocused: Bool

    var body: some View {
        let dmUnread = chatHeads.allThreadsUnread
        let dmTabTitle = dmUnread > 0 ? "Private DMs (\(min(99, dmUnread))\(dmUnread > 99 ? "+" : ""))" : "Private DMs"

        VStack(spacing: 8) {
            // Header
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("💬 Live Club Chat")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(.white)
                    let conn = router.clubState.loungeConnected ? "Connected" : "Connecting..."
                    let alias = router.clubState.clubAlias.isEmpty ? router.clubState.username : router.clubState.clubAlias
                    let asStr = alias.isEmpty ? "" : " as \(alias)"
                    Text("\(conn)\(asStr) • 👥 \(router.clubState.loungeOnlineCount) online")
                        .font(.system(size: 11.5))
                        .foregroundColor(ClubTheme.textMuted)
                        .lineLimit(1)
                }
                Spacer()
                NeonPillButton(title: "📹 Video", height: 36) {
                    router.openVideoLoungeWeb()
                }
                Button {
                    composerFocused = false
                    showGifPicker = false
                    router.isChatOverlayOpen = false
                } label: {
                    Text("✕")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 36, height: 36)
                        .background(ClubTheme.cyanPillGradient)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(ClubTheme.accentNeon.opacity(0.8), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }

            // Room Chat / Private DMs Tabs
            HStack(spacing: 8) {
                NeonPillButton(title: "Room Chat", primary: !router.chatIsDmTab, height: 38, fullWidth: true) {
                    router.chatIsDmTab = false
                }
                NeonPillButton(title: dmTabTitle, primary: router.chatIsDmTab, height: 38, fullWidth: true) {
                    router.chatIsDmTab = true
                    showGifPicker = false
                    composerFocused = false
                    router.fetchOnlineParticipants { _ in }
                }
            }

            if !router.chatIsDmTab {
                // TOP-DOCKED KEYBOARD-SAFE COMPOSER (Room Chat)
                HStack(spacing: 6) {
                    Button {
                        composerFocused = false
                        showGifPicker.toggle()
                    } label: {
                        Text("GIF")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundColor(Color(hex: 0x80D8FF))
                            .frame(minWidth: 48)
                            .frame(height: 42)
                            .padding(.horizontal, 8)
                            .background(showGifPicker ? ClubTheme.accentViolet.opacity(0.6) : ClubTheme.surfaceElevated)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(ClubTheme.accentNeon.opacity(0.55), lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    TextField("Message Room Chat or !command...", text: $composerText)
                        .font(.system(size: 14))
                        .foregroundColor(.white)
                        .focused($composerFocused)
                        .submitLabel(.send)
                        .onSubmit { sendRoomMessage() }
                        .padding(.horizontal, 12)
                        .frame(height: 42)
                        .background(ClubTheme.cyanPillGradient)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(ClubTheme.accentNeon.opacity(0.65), lineWidth: 1))

                    NeonPillButton(title: "Send ➤", primary: true, height: 42) {
                        sendRoomMessage()
                    }
                }

                if showGifPicker {
                    InlineGifPickerView(compact: false, onSelectGif: { gif in
                        let prefix = composerText.trimmingCharacters(in: .whitespacesAndNewlines)
                        let payload = prefix.isEmpty ? gif.url : "\(prefix) \(gif.url)"
                        router.sendClubChat(text: payload, isPrivate: false, targetId: "", targetName: "")
                        composerText = ""
                        showGifPicker = false
                    }, onClose: {
                        showGifPicker = false
                    })
                }

                // Quick ModBot Command Strip
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(router.quickChatCommands, id: \.self) { cmd in
                            Button {
                                router.sendClubChat(text: cmd, isPrivate: false, targetId: "", targetName: "")
                            } label: {
                                Text(cmd)
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundColor(ClubTheme.accentNeon)
                                    .padding(.horizontal, 10)
                                    .frame(height: 30)
                                    .background(ClubTheme.surfaceCard)
                                    .clipShape(Capsule())
                                    .overlay(Capsule().stroke(ClubTheme.accentViolet.opacity(0.55), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Room Messages Feed (Newest at top directly under composer)
                ScrollView {
                    LazyVStack(spacing: 8) {
                        if router.roomMessages.isEmpty {
                            Text("Welcome to Live Club Chat! Say hi or tap a !command above.")
                                .font(.system(size: 13))
                                .foregroundColor(ClubTheme.textMuted)
                                .padding(.top, 30)
                        }
                        ForEach(router.roomMessages) { msg in
                            ChatBubbleRowView(item: msg, onTapDm: {
                                guard !msg.isSelf else { return }
                                router.openDirectMessage(targetId: msg.senderId, targetName: msg.sender, fromChat: true)
                            }, onOpenUrl: { urlStr in
                                router.openInAppGameUrl(title: "Club Link", urlString: urlStr)
                            })
                        }
                    }
                    .padding(.bottom, 160)
                }
            } else {
                // Private DMs Inbox Tab
                dmInboxView
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(Color(hex: 0x0B051B, alpha: 0.98).ignoresSafeArea())
    }

    private var dmInboxView: some View {
        let threads = chatHeads.getAllThreads()
        let existingKeys = Set(threads.map(\.key))
        let otherOnline = router.onlineParticipants.filter {
            !existingKeys.contains(ChatHeadStore.normalizeKey(name: $0.name, fallbackId: $0.id))
        }

        return ScrollView {
            LazyVStack(spacing: 8) {
                if !threads.isEmpty {
                    SectionHeaderLabel(text: "ACTIVE PRIVATE CONVERSATIONS")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(threads) { thread in
                        Button {
                            router.openDirectMessage(targetId: thread.participantId, targetName: thread.displayName, fromChat: true)
                        } label: {
                            HStack(spacing: 10) {
                                ZStack(alignment: .bottomTrailing) {
                                    ClubAvatarView(displayName: thread.displayName, explicitUrl: thread.avatarUrl, isMod: thread.isMod, size: 44)
                                    Circle()
                                        .fill(ClubTheme.accentGreen)
                                        .frame(width: 11, height: 11)
                                        .overlay(Circle().stroke(ClubTheme.bgDark, lineWidth: 1.5))
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text((thread.isMod ? "🛡️ " : "") + thread.displayName)
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundColor(.white)
                                        Spacer()
                                        if let last = thread.messages.last {
                                            Text(last.time)
                                                .font(.system(size: 10.5))
                                                .foregroundColor(ClubTheme.textMuted)
                                        }
                                    }
                                    Text(thread.messages.last.map { ClubGifManager.formatPreviewText($0.text) } ?? "Tap to open private DM")
                                        .font(.system(size: 12))
                                        .foregroundColor(ClubTheme.textSoft)
                                        .lineLimit(1)
                                }
                                if thread.unreadCount > 0 {
                                    Text(thread.unreadCount > 9 ? "9+" : "\(thread.unreadCount)")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 7)
                                        .frame(height: 22)
                                        .background(ClubTheme.accentPink)
                                        .clipShape(Capsule())
                                }
                            }
                            .padding(10)
                            .background(ClubTheme.surfaceCard)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(thread.unreadCount > 0 ? ClubTheme.accentNeon.opacity(0.75) : ClubTheme.accentViolet.opacity(0.4), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                SectionHeaderLabel(text: "ONLINE IN LOUNGE (TAP TO DM)")
                    .frame(maxWidth: .infinity, alignment: .leading)

                if otherOnline.isEmpty && threads.isEmpty {
                    Text("No other clubbers in Lounge right now. Check back soon!")
                        .font(.system(size: 12.5))
                        .foregroundColor(ClubTheme.textMuted)
                        .padding(.top, 16)
                } else {
                    ForEach(otherOnline) { person in
                        Button {
                            router.openDirectMessage(targetId: person.id, targetName: person.name, fromChat: true)
                        } label: {
                            HStack(spacing: 10) {
                                ClubAvatarView(displayName: person.name, explicitUrl: person.avatarUrl, size: 38)
                                Text(person.name)
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundColor(.white)
                                Spacer()
                                Text("✉️ DM")
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundColor(ClubTheme.accentNeon)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(ClubTheme.surfaceElevated)
                                    .clipShape(Capsule())
                            }
                            .padding(10)
                            .background(ClubTheme.surfaceCard)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(ClubTheme.accentViolet.opacity(0.35), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.bottom, 60)
        }
    }

    private func sendRoomMessage() {
        let clean = composerText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        router.sendClubChat(text: clean, isPrivate: false, targetId: "", targetName: "")
        composerText = ""
    }
}

struct ChatBubbleRowView: View {
    let item: ChatMessageItem
    var onTapDm: (() -> Void)? = nil
    let onOpenUrl: (String) -> Void

    var body: some View {
        let parsed = ClubGifManager.parseMessage(item.text)
        let bg: Color = item.isSelf
            ? Color(hex: 0x183B56, alpha: 0.85)
            : (item.isMod ? Color(hex: 0x2C1542, alpha: 0.88) : Color(hex: 0x1E1138, alpha: 0.88))
        let border: Color = item.isSelf
            ? ClubTheme.accentNeon.opacity(0.6)
            : (item.isMod ? ClubTheme.accentGold.opacity(0.7) : ClubTheme.accentViolet.opacity(0.45))

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                ClubAvatarView(displayName: item.sender, explicitUrl: item.avatarUrl, isMod: item.isMod, size: 26)
                Text((item.isMod ? "🛡️ " : "") + item.sender)
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(item.isMod ? ClubTheme.accentGold : (item.isSelf ? ClubTheme.accentNeon : .white))
                if !item.isSelf, let onTapDm {
                    Button(action: onTapDm) {
                        Text("✉️ DM")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(ClubTheme.accentNeon)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(ClubTheme.bgDark.opacity(0.7))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Text(item.time)
                    .font(.system(size: 10))
                    .foregroundColor(ClubTheme.textMuted)
            }

            if !parsed.displayText.isEmpty {
                Text(parsed.displayText)
                    .font(.system(size: 13.5))
                    .foregroundColor(.white)
                    .textSelection(.enabled)
            }

            ForEach(parsed.gifs) { gif in
                GifBubbleCardView(match: gif, maxHeight: 170, onTapOpen: onOpenUrl)
            }

            if let firstUrl = parsed.nonGifUrls.first {
                Button {
                    onOpenUrl(firstUrl)
                } label: {
                    Text("🕹️ Open Link / Game In-App ▶")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(ClubTheme.ctaGradient)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(bg)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(border, lineWidth: 1))
    }
}
