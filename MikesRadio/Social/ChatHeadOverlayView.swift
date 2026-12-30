import SwiftUI
import UIKit

/// In-app draggable, edge-snapping Messenger-style floating DM Chat Heads overlay
/// with drag-to-trash dismiss, preview toast, expanded switcher, online picker, and inline GIF picker.
struct ChatHeadOverlayView: View {
    @ObservedObject var router: ClubActionRouter
    @ObservedObject var chatHeads: ChatHeadStore

    @State private var isExpanded: Bool = false
    @State private var selectedThreadKey: String = ""
    @State private var showOnlinePicker: Bool = false
    @State private var showGifPicker: Bool = false
    @State private var composerText: String = ""

    // Floating bubble drag state
    @State private var bubblePosition: CGPoint = .zero
    @State private var hasInitializedPos: Bool = false
    @State private var isDragging: Bool = false
    @State private var isHoveringTrash: Bool = false
    @State private var snappedRight: Bool = true

    private var activeHeads: [DmThread] {
        chatHeads.getActiveHeads()
    }

    private var shouldShow: Bool {
        chatHeads.isChatHeadsEnabled
            && !activeHeads.isEmpty
            && !router.isChatOverlayOpen
            && !router.isDmWindowOpen
            && !router.splashVisible
    }

    var body: some View {
        GeometryReader { geo in
            if shouldShow {
                ZStack {
                    if isExpanded {
                        expandedWindow(geo: geo)
                    } else {
                        floatingBubbleLayer(geo: geo)
                    }
                }
                .onAppear {
                    if !hasInitializedPos {
                        bubblePosition = CGPoint(x: geo.size.width - 42, y: geo.size.height * 0.30)
                        hasInitializedPos = true
                    }
                }
            }
        }
        .allowsHitTesting(shouldShow)
    }

    // MARK: - Collapsed Floating Bubble + Trash Target + Preview Toast

    private func floatingBubbleLayer(geo: GeometryProxy) -> some View {
        let heads = activeHeads
        let primary = heads.first!
        let totalUnread = chatHeads.totalActiveHeadsUnread
        let trashCenter = CGPoint(x: geo.size.width / 2, y: geo.size.height - 96)

        return ZStack {
            // Drag-to-trash target
            if isDragging {
                ZStack {
                    Circle()
                        .fill(isHoveringTrash ? Color(hex: 0xFF1744, alpha: 0.92) : Color(hex: 0x1A0E33, alpha: 0.85))
                        .frame(width: 62, height: 62)
                        .overlay(Circle().stroke(Color.white.opacity(0.85), lineWidth: 2))
                    Text("✕")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(.white)
                }
                .scaleEffect(isHoveringTrash ? 1.22 : 1.0)
                .position(trashCenter)
                .animation(.easeOut(duration: 0.12), value: isHoveringTrash)
            }

            // Bubble + optional preview toast
            HStack(spacing: 8) {
                if snappedRight, let preview = chatHeads.previewBanner, !isDragging {
                    previewToastPill(sender: preview.sender, text: preview.text)
                }

                // Avatar stack
                ZStack(alignment: .center) {
                    if heads.count > 1 {
                        let secondary = heads[1]
                        let pair = ClubTheme.accentPair(for: secondary.displayName, isMod: secondary.isMod)
                        Circle()
                            .fill(LinearGradient(colors: [pair.0, pair.1], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 46, height: 46)
                            .overlay(Circle().stroke(Color(hex: 0x0A0514, alpha: 0.7), lineWidth: 2))
                            .opacity(0.85)
                            .offset(x: -10)
                    }

                    ZStack {
                        ClubAvatarView(
                            displayName: primary.displayName,
                            explicitUrl: primary.avatarUrl,
                            isMod: primary.isMod,
                            size: 56,
                            borderColor: ClubTheme.accentNeon,
                            borderWidth: 2
                        )
                        .shadow(color: ClubTheme.accentNeon.opacity(0.45), radius: 8)

                        // Online green dot
                        Circle()
                            .fill(ClubTheme.accentGreen)
                            .frame(width: 14, height: 14)
                            .overlay(Circle().stroke(ClubTheme.bgDark, lineWidth: 2))
                            .offset(x: 20, y: 20)

                        // Unread badge
                        if totalUnread > 0 {
                            Text(totalUnread > 9 ? "9+" : "\(totalUnread)")
                                .font(.system(size: 10.5, weight: .heavy))
                                .foregroundColor(.white)
                                .padding(.horizontal, 5)
                                .frame(minWidth: 20)
                                .frame(height: 20)
                                .background(ClubTheme.accentPink)
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(ClubTheme.bgDark, lineWidth: 2))
                                .offset(x: 21, y: -21)
                        }
                    }
                }
                .onTapGesture {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    chatHeads.hidePreviewToast()
                    selectedThreadKey = primary.key
                    chatHeads.markThreadRead(primary.key)
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        isExpanded = true
                    }
                }

                if !snappedRight, let preview = chatHeads.previewBanner, !isDragging {
                    previewToastPill(sender: preview.sender, text: preview.text)
                }
            }
            .position(clampedPosition(in: geo.size))
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { val in
                        if !isDragging {
                            isDragging = true
                            chatHeads.hidePreviewToast()
                        }
                        let nx = max(36, min(geo.size.width - 36, val.location.x))
                        let ny = max(72, min(geo.size.height - 76, val.location.y))
                        bubblePosition = CGPoint(x: nx, y: ny)
                        let dist = hypot(nx - trashCenter.x, ny - trashCenter.y)
                        let hovering = dist < 72
                        if hovering && !isHoveringTrash {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        }
                        isHoveringTrash = hovering
                    }
                    .onEnded { val in
                        let nx = max(36, min(geo.size.width - 36, val.location.x))
                        let ny = max(72, min(geo.size.height - 76, val.location.y))
                        let dropTrash = hypot(nx - trashCenter.x, ny - trashCenter.y) < 72
                        isDragging = false
                        isHoveringTrash = false
                        if dropTrash {
                            chatHeads.dismissAllHeads()
                        } else {
                            let goRight = nx >= geo.size.width / 2
                            snappedRight = goRight
                            let targetX = goRight ? (geo.size.width - 42) : 42
                            withAnimation(.spring(response: 0.26, dampingFraction: 0.72)) {
                                bubblePosition = CGPoint(x: targetX, y: ny)
                            }
                        }
                    }
            )
        }
    }

    private func clampedPosition(in size: CGSize) -> CGPoint {
        let x = bubblePosition.x == 0 ? size.width - 42 : max(36, min(size.width - 36, bubblePosition.x))
        let y = bubblePosition.y == 0 ? size.height * 0.30 : max(72, min(size.height - 76, bubblePosition.y))
        return CGPoint(x: x, y: y)
    }

    private func previewToastPill(sender: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("✉️ \(sender)")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(ClubTheme.accentNeon)
                .lineLimit(1)
            Text(text)
                .font(.system(size: 12))
                .foregroundColor(.white)
                .lineLimit(2)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: 175, alignment: .leading)
        .background(Color(hex: 0x120928, alpha: 0.94))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(ClubTheme.accentNeon.opacity(0.8), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 8)
    }

    // MARK: - Expanded Floating DM Card

    private func expandedWindow(geo: GeometryProxy) -> some View {
        let heads = activeHeads
        let current = chatHeads.getThread(selectedThreadKey) ?? heads.first!

        return ZStack {
            Color(hex: 0x04020C, alpha: 0.62)
                .ignoresSafeArea()
                .onTapGesture {
                    isExpanded = false
                    showGifPicker = false
                    showOnlinePicker = false
                }

            VStack(spacing: 10) {
                // Top Thread Switcher Row
                HStack(spacing: 8) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(heads) { head in
                                let selected = head.key == current.key
                                Button {
                                    selectedThreadKey = head.key
                                    chatHeads.markThreadRead(head.key)
                                } label: {
                                    ZStack(alignment: .topTrailing) {
                                        ClubAvatarView(
                                            displayName: head.displayName,
                                            explicitUrl: head.avatarUrl,
                                            isMod: head.isMod,
                                            size: 46,
                                            borderColor: selected ? ClubTheme.accentNeon : Color.white.opacity(0.45),
                                            borderWidth: selected ? 2.5 : 1
                                        )
                                        .opacity(selected ? 1.0 : 0.72)

                                        if head.unreadCount > 0 {
                                            Text(head.unreadCount > 9 ? "9+" : "\(head.unreadCount)")
                                                .font(.system(size: 9.5, weight: .bold))
                                                .foregroundColor(.white)
                                                .padding(.horizontal, 4)
                                                .frame(minWidth: 18)
                                                .frame(height: 18)
                                                .background(ClubTheme.accentPink)
                                                .clipShape(Capsule())
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Button {
                        showOnlinePicker.toggle()
                        if showOnlinePicker {
                            router.fetchOnlineParticipants { _ in }
                        }
                    } label: {
                        Text("+")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(ClubTheme.accentNeon)
                            .frame(width: 40, height: 40)
                            .background(ClubTheme.surfaceCard)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(ClubTheme.accentNeon.opacity(0.7), lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    NeonPillButton(title: "↗ Club", height: 34) {
                        isExpanded = false
                        router.openDirectMessage(targetId: current.participantId, targetName: current.displayName, fromChat: false)
                    }

                    Button {
                        isExpanded = false
                        showGifPicker = false
                    } label: {
                        Text("✕")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 34, height: 34)
                            .background(ClubTheme.surfaceElevated)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }

                // Main Dark Neon DM Card
                VStack(spacing: 8) {
                    // Header
                    HStack(spacing: 8) {
                        ClubAvatarView(displayName: current.displayName, explicitUrl: current.avatarUrl, isMod: current.isMod, size: 36)
                        VStack(alignment: .leading, spacing: 1) {
                            Text((current.isMod ? "🛡️ " : "") + current.displayName)
                                .font(.system(size: 14.5, weight: .bold))
                                .foregroundColor(.white)
                            Text("🔒 Private DM with \(current.displayName) • \(current.messages.count) msgs")
                                .font(.system(size: 11))
                                .foregroundColor(ClubTheme.accentNeon)
                                .lineLimit(1)
                        }
                        Spacer()
                        Button {
                            chatHeads.dismissHead(current.key)
                            if let next = chatHeads.getActiveHeads().first {
                                selectedThreadKey = next.key
                            } else {
                                isExpanded = false
                            }
                        } label: {
                            Text("Dismiss")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(Color(hex: 0xFF80AB))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color(hex: 0xFF2E93, alpha: 0.16))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    if showOnlinePicker {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Start a DM Chat Head with someone online:")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(ClubTheme.textSoft)
                            if router.onlineParticipants.isEmpty {
                                Text("No other clubbers in Lounge right now.")
                                    .font(.system(size: 11.5))
                                    .foregroundColor(ClubTheme.textMuted)
                            } else {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach(router.onlineParticipants) { p in
                                            Button {
                                                let t = chatHeads.openHeadFor(participantId: p.id, displayName: p.name)
                                                selectedThreadKey = t.key
                                                showOnlinePicker = false
                                            } label: {
                                                Text("👤 \(p.name)")
                                                    .font(.system(size: 11.5, weight: .bold))
                                                    .foregroundColor(.white)
                                                    .padding(.horizontal, 10)
                                                    .padding(.vertical, 6)
                                                    .background(ClubTheme.surfaceElevated)
                                                    .clipShape(Capsule())
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(8)
                        .background(ClubTheme.bgDark)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    // Messages
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 6) {
                                if current.messages.isEmpty {
                                    Text("Start a private DM with \(current.displayName).")
                                        .font(.system(size: 12.5))
                                        .foregroundColor(ClubTheme.textMuted)
                                        .padding(20)
                                }
                                ForEach(current.messages) { msg in
                                    ChatBubbleRowView(item: msg, onTapDm: nil, onOpenUrl: { urlStr in
                                        isExpanded = false
                                        router.openInAppGameUrl(title: "DM Link", urlString: urlStr)
                                    })
                                    .id(msg.id)
                                }
                            }
                        }
                        .onChange(of: current.messages.count) { _ in
                            if let lastId = current.messages.last?.id {
                                withAnimation { proxy.scrollTo(lastId, anchor: .bottom) }
                            }
                        }
                    }
                    .frame(maxHeight: min(320, geo.size.height * 0.42))

                    if showGifPicker {
                        InlineGifPickerView(compact: true, onSelectGif: { gif in
                            let prefix = composerText.trimmingCharacters(in: .whitespacesAndNewlines)
                            let payload = prefix.isEmpty ? gif.url : "\(prefix) \(gif.url)"
                            _ = chatHeads.sendDmFromHead(threadKey: current.key, text: payload)
                            composerText = ""
                            showGifPicker = false
                        }, onClose: {
                            showGifPicker = false
                        })
                    }

                    // Quick reply composer
                    HStack(spacing: 6) {
                        Button {
                            showGifPicker.toggle()
                        } label: {
                            Text("GIF")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(Color(hex: 0x80D8FF))
                                .padding(.horizontal, 9)
                                .frame(height: 40)
                                .background(ClubTheme.surfaceElevated)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        TextField("Message \(current.displayName) privately...", text: $composerText)
                            .font(.system(size: 13.5))
                            .foregroundColor(.white)
                            .submitLabel(.send)
                            .onSubmit { sendExpandedDm(threadKey: current.key) }
                            .padding(.horizontal, 12)
                            .frame(height: 40)
                            .background(ClubTheme.bgDark)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(ClubTheme.accentNeon.opacity(0.6), lineWidth: 1))

                        Button {
                            sendExpandedDm(threadKey: current.key)
                        } label: {
                            Text("➤")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 40, height: 40)
                                .background(ClubTheme.ctaGradient)
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(12)
                .background(Color(hex: 0x0D0620, alpha: 0.98))
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(ClubTheme.accentNeon.opacity(0.75), lineWidth: 1))
            }
            .padding(.horizontal, 14)
            .padding(.top, 56)
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private func sendExpandedDm(threadKey: String) {
        let clean = composerText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        if !chatHeads.sendDmFromHead(threadKey: threadKey, text: clean) {
            router.showToast("Reconnecting to Club Chat...")
        }
        composerText = ""
    }
}
