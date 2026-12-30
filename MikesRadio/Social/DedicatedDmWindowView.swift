import SwiftUI

struct DedicatedDmWindowView: View {
    @ObservedObject var router: ClubActionRouter
    @ObservedObject var chatHeads: ChatHeadStore

    @State private var composerText: String = ""
    @State private var showGifPicker: Bool = false
    @FocusState private var composerFocused: Bool

    private var thread: DmThread? {
        chatHeads.getThread(router.dmWindowThreadKey)
    }

    private var isPeerOnline: Bool {
        let lower = router.dmWindowTargetName.lowercased()
        return router.onlineParticipants.contains { $0.name.lowercased() == lower || (!$0.id.isEmpty && $0.id == router.dmWindowTargetId) }
    }

    var body: some View {
        let messages = Array((thread?.messages ?? []).reversed())

        VStack(spacing: 8) {
            // Unmistakable Per-Person DM Header
            HStack(spacing: 8) {
                Button {
                    composerFocused = false
                    showGifPicker = false
                    router.closeDmWindow(returnToChat: router.dmWindowOpenedFromChat)
                } label: {
                    Text("←")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 36, height: 36)
                        .background(ClubTheme.surfaceElevated)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)

                ZStack(alignment: .bottomTrailing) {
                    ClubAvatarView(
                        displayName: router.dmWindowTargetName,
                        explicitUrl: thread?.avatarUrl ?? "",
                        isMod: router.dmWindowTargetIsMod,
                        size: 40
                    )
                    if isPeerOnline {
                        Circle()
                            .fill(ClubTheme.accentGreen)
                            .frame(width: 11, height: 11)
                            .overlay(Circle().stroke(ClubTheme.bgDark, lineWidth: 1.5))
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text((router.dmWindowTargetIsMod ? "🛡️ " : "") + router.dmWindowTargetName)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(isPeerOnline ? "🔒 Private DM • ● Online" : "🔒 Private DM with \(router.dmWindowTargetName)")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(ClubTheme.accentNeon)
                        .lineLimit(1)
                }
                Spacer()

                // Pop out floating in-app Chat Head bubble
                Button {
                    _ = chatHeads.openHeadFor(
                        participantId: router.dmWindowTargetId,
                        displayName: router.dmWindowTargetName,
                        showToast: true
                    )
                    router.closeDmWindow(returnToChat: false)
                    router.showToast("🫧 Popped out DM Chat Head for \(router.dmWindowTargetName)")
                } label: {
                    Text("🫧")
                        .font(.system(size: 16))
                        .frame(width: 36, height: 36)
                        .background(ClubTheme.surfaceElevated)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(ClubTheme.accentViolet.opacity(0.6), lineWidth: 1))
                }
                .buttonStyle(.plain)

                Button {
                    composerFocused = false
                    showGifPicker = false
                    router.closeDmWindow(returnToChat: false)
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
            .padding(8)
            .background(ClubTheme.surfaceCard)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(ClubTheme.accentNeon.opacity(0.45), lineWidth: 1))

            // Clickable alert if ANOTHER person sends a DM
            if let alert = router.dmWindowOtherAlert {
                Button {
                    router.openDirectMessage(targetId: alert.targetId, targetName: alert.sender, fromChat: router.dmWindowOpenedFromChat)
                } label: {
                    Text("✉️ New DM from \(alert.sender): \(alert.preview)  •  Open →")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(ClubTheme.cyanPillGradient)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(ClubTheme.accentNeon, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }

            // Top-docked composer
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

                TextField("Private DM to \(router.dmWindowTargetName)...", text: $composerText)
                    .font(.system(size: 14))
                    .foregroundColor(.white)
                    .focused($composerFocused)
                    .submitLabel(.send)
                    .onSubmit { sendDm() }
                    .padding(.horizontal, 12)
                    .frame(height: 42)
                    .background(ClubTheme.cyanPillGradient)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(ClubTheme.accentNeon.opacity(0.65), lineWidth: 1))

                NeonPillButton(title: "Send ➤", primary: true, height: 42) {
                    sendDm()
                }
            }

            if showGifPicker {
                InlineGifPickerView(compact: false, onSelectGif: { gif in
                    let prefix = composerText.trimmingCharacters(in: .whitespacesAndNewlines)
                    let payload = prefix.isEmpty ? gif.url : "\(prefix) \(gif.url)"
                    _ = chatHeads.sendDmFromHead(threadKey: router.dmWindowThreadKey, text: payload)
                    composerText = ""
                    showGifPicker = false
                }, onClose: {
                    showGifPicker = false
                })
            }

            // DM Feed (newest at top)
            ScrollView {
                LazyVStack(spacing: 8) {
                    if messages.isEmpty {
                        Text("Start a private 1-on-1 DM with \(router.dmWindowTargetName).")
                            .font(.system(size: 13))
                            .foregroundColor(ClubTheme.textMuted)
                            .padding(.top, 30)
                    }
                    ForEach(messages) { msg in
                        ChatBubbleRowView(item: msg, onTapDm: nil, onOpenUrl: { urlStr in
                            router.openInAppGameUrl(title: "DM Link", urlString: urlStr)
                        })
                    }
                }
                .padding(.bottom, 160)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(Color(hex: 0x090418, alpha: 0.98).ignoresSafeArea())
        .onAppear {
            chatHeads.markThreadRead(router.dmWindowThreadKey)
        }
    }

    private func sendDm() {
        let clean = composerText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        _ = chatHeads.sendDmFromHead(threadKey: router.dmWindowThreadKey, text: clean)
        composerText = ""
    }
}
