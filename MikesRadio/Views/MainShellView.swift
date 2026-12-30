import SwiftUI

struct MainShellView: View {
    @ObservedObject var router: ClubActionRouter
    @ObservedObject private var chatHeads = ChatHeadStore.shared

    var body: some View {
        ZStack {
            ClubTheme.bgDark.ignoresSafeArea()

            // Main layered club shell: Top Radio Bar + 3D Viewport + Bottom 4-Tab Dock
            VStack(spacing: 0) {
                if router.showClubBars {
                    nativeTopBar
                }

                // Middle live 3D WebGL viewport + floating controls
                ZStack {
                    ClubWebViewContainer(router: router)
                        .id(router.webViewInstanceId)

                    // Bottom-left 360-degree analog joystick
                    if router.showClubBars && !router.clubState.popupOpen && router.joystickEnabled {
                        VStack {
                            Spacer()
                            HStack {
                                VirtualJoystickView { dx, dy in
                                    router.updateJoystick(dx: dx, dy: dy)
                                }
                                .padding(.leading, 14)
                                .padding(.bottom, 14)
                                Spacer()
                            }
                        }
                    }

                    // Bottom-right dynamic interact chip + action FAB
                    if router.showClubBars && !router.clubState.popupOpen {
                        VStack {
                            Spacer()
                            HStack {
                                Spacer()
                                VStack(alignment: .trailing, spacing: 8) {
                                    if !router.clubState.interactLabel.isEmpty {
                                        Button { router.triggerClubInteract() } label: {
                                            Text("⚡ \(router.clubState.interactLabel)")
                                                .font(.system(size: 11, weight: .bold))
                                                .foregroundColor(.white)
                                                .lineLimit(1)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 5)
                                                .background(ClubTheme.cyanPillGradient)
                                                .clipShape(Capsule())
                                                .overlay(Capsule().stroke(ClubTheme.accentNeon.opacity(0.8), lineWidth: 1))
                                        }
                                        .buttonStyle(.plain)
                                    }

                                    Button { router.triggerClubInteract() } label: {
                                        Text("⚡")
                                            .font(.system(size: 24))
                                            .foregroundColor(.white)
                                            .frame(width: 58, height: 58)
                                            .background(ClubTheme.fabGradient)
                                            .clipShape(Circle())
                                            .shadow(color: ClubTheme.accentPink.opacity(0.55), radius: 8, y: 3)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.trailing, 14)
                                .padding(.bottom, 16)
                            }
                        }
                    }

                    // Native Fullscreen Video Lounge Top Bar & 7-Button Call Dock
                    if router.clubState.inClub && router.clubState.loungeOpen {
                        VStack {
                            videoLoungeTopBar
                            Spacer()
                            videoLoungeCallDock
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if router.showClubBars {
                    nativeBottomDock
                }
            }

            // Live Club Chat Overlay
            if router.isChatOverlayOpen {
                LiveChatOverlayView(router: router, chatHeads: chatHeads)
                    .transition(.move(edge: .bottom))
            }

            // Dedicated Isolated 1-on-1 DM Window
            if router.isDmWindowOpen {
                DedicatedDmWindowView(router: router, chatHeads: chatHeads)
                    .transition(.move(edge: .trailing))
            }

            // Fullscreen In-App Game Overlay
            if router.isInAppGameOpen {
                InAppGameOverlayView(router: router)
                    .transition(.opacity)
            }

            // Draggable In-App Floating DM Chat Heads
            ChatHeadOverlayView(router: router, chatHeads: chatHeads)

            // Native Splash Overlay
            if router.splashVisible {
                splashOverlay
                    .transition(.opacity)
            }

            // Native Offline / Error Overlay
            if router.offlineVisible {
                offlineOverlay
            }

            // Toast Banner
            if let toast = router.toastMessage {
                VStack {
                    Spacer()
                    ToastBannerView(message: toast)
                        .padding(.bottom, 76)
                }
                .allowsHitTesting(false)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: router.splashVisible)
        .animation(.easeInOut(duration: 0.18), value: router.toastMessage)
        .sheet(item: $router.activeSheet) { sheet in
            sheetContent(for: sheet)
        }
        .sheet(isPresented: Binding(get: { router.sharePayload != nil }, set: { if !$0 { router.sharePayload = nil } })) {
            if let items = router.sharePayload {
                ShareSheetWrapper(items: items)
            }
        }
    }

    // MARK: - Top Radio & Quick-Action Bar

    private var nativeTopBar: some View {
        let st = router.clubState
        return HStack(spacing: 6) {
            // Interactive Radio Deck Pill -> Music Hub
            HStack(spacing: 8) {
                Button { router.togglePlay() } label: {
                    Text(st.isPlaying ? "⏸" : "▶")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 38, height: 38)
                        .background(ClubTheme.fabGradient)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 2) {
                    Text(st.nowPlaying)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    let sub = st.listeners != "--" && !st.listeners.isEmpty
                        ? "\(st.floorLabel) • 👥 \(st.listeners) • Music Hub ▾"
                        : "\(st.floorLabel) • 24/7 AI Radio ▾"
                    Text(sub)
                        .font(.system(size: 10.5))
                        .foregroundColor(ClubTheme.textSoft)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture {
                    router.activeSheet = .music(tab: "deck", uploadSubTab: "upload")
                }

                Button { router.toggleMute() } label: {
                    Text(st.isMuted ? "🔇" : "🔊")
                        .font(.system(size: 15))
                        .frame(width: 36, height: 36)
                        .background {
                            if st.isMuted {
                                ClubTheme.fabGradient
                            } else {
                                ClubTheme.surfaceElevated
                            }
                        }
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 7)
            .frame(height: 50)
            .background(ClubTheme.cyanPillGradient)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(ClubTheme.accentNeon.opacity(0.65), lineWidth: 1))

            // Hype drop pill
            Button { router.triggerHypeDrop() } label: {
                Text("🔥 \(st.hypePct)")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(ClubTheme.accentGold)
                    .padding(.horizontal, 9)
                    .frame(minWidth: 54)
                    .frame(height: 38)
                    .background(ClubTheme.surfaceCard)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(ClubTheme.accentViolet.opacity(0.55), lineWidth: 1))
            }
            .buttonStyle(.plain)

            // 15-Dance Picker button
            Button { router.openDancePicker() } label: {
                Text("💃")
                    .font(.system(size: 16))
                    .frame(width: 38, height: 38)
                    .background(ClubTheme.surfaceCard)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(ClubTheme.accentViolet.opacity(0.55), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(ClubTheme.barBg)
    }

    // MARK: - Bottom 4-Tab Unified Club Dock

    private var nativeBottomDock: some View {
        let unread = router.totalUnreadBadgeCount
        return HStack(spacing: 0) {
            dockButton(icon: "🧭", label: "Club") {
                router.activeSheet = .club(tab: "rooms", barKey: "disco")
            }

            Button { router.openLiveChat() } label: {
                ZStack(alignment: .topTrailing) {
                    VStack(spacing: 2) {
                        Text("💬").font(.system(size: 19))
                        Text("Chat").font(.system(size: 10.5, weight: .bold)).foregroundColor(ClubTheme.textMain)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if unread > 0 {
                        Text(unread > 99 ? "99+" : "\(unread)")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 4)
                            .frame(minWidth: 17)
                            .frame(height: 17)
                            .background(ClubTheme.fabGradient)
                            .clipShape(Capsule())
                            .padding(.top, 3)
                            .padding(.trailing, 14)
                    }
                }
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)

            dockButton(icon: "🕹️", label: "Play") {
                router.activeSheet = .play(tab: "games", gameSubTab: "casino", shopSubTab: "buy_points")
            }

            dockButton(icon: "⚙️", label: "Menu") {
                router.activeSheet = .menu(tab: "controls")
            }
        }
        .frame(height: 58)
        .padding(.horizontal, 6)
        .background(ClubTheme.barBg)
    }

    private func dockButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(icon).font(.system(size: 19))
                Text(label).font(.system(size: 10.5, weight: .bold)).foregroundColor(ClubTheme.textMain)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Video Lounge Bars

    private var videoLoungeTopBar: some View {
        HStack {
            Text("📹 Live Video Lounge • 👥 \(router.clubState.loungeOnlineCount) online")
                .font(.system(size: 13.5, weight: .bold))
                .foregroundColor(.white)
                .lineLimit(1)
            Spacer()
            NeonPillButton(title: "✕ Club", height: 34) { router.closeVideoLounge() }
        }
        .padding(.horizontal, 12)
        .frame(height: 48)
        .background(Color(hex: 0x0B051B, alpha: 0.92))
    }

    private var videoLoungeCallDock: some View {
        let st = router.clubState
        return HStack(spacing: 8) {
            loungeCallBtn(st.loungeMicOn ? "🎤" : "🔇", active: st.loungeMicOn) { router.toggleLoungeMic() }
            loungeCallBtn(st.loungeCamOn ? "📹" : "📷", active: st.loungeCamOn) { router.toggleLoungeCam() }
            loungeCallBtn("🔄") { router.flipLoungeCamera() }
            loungeCallBtn(st.loungeVoicesMuted ? "🔕" : "🔊", dimmed: st.loungeVoicesMuted) { router.toggleLoungeVoices() }
            loungeCallBtn("😀", active: st.loungeHandRaised) { router.activeSheet = .videoReactions }
            loungeCallBtn("💬") { router.openLiveChat() }
            loungeCallBtn("⚙️") { router.activeSheet = .videoControls }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 66)
        .background(Color(hex: 0x0B051B, alpha: 0.94))
    }

    private func loungeCallBtn(_ emoji: String, active: Bool = false, dimmed: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(emoji)
                .font(.system(size: 18))
                .frame(width: 44, height: 44)
                .background {
                    if active {
                        ClubTheme.cyanPillGradient
                    } else {
                        ClubTheme.surfaceCard
                    }
                }
                .clipShape(Circle())
                .overlay(Circle().stroke(active ? ClubTheme.accentNeon : ClubTheme.accentViolet.opacity(0.5), lineWidth: 1))
                .opacity(dimmed ? 0.5 : 1.0)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Splash & Offline Overlays

    private var splashOverlay: some View {
        VStack(spacing: 16) {
            Spacer()
            Image("SplashLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 132, height: 132)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .shadow(color: ClubTheme.accentNeon.opacity(0.45), radius: 18)

            Text("Mike's Radio")
                .font(.system(size: 28, weight: .heavy))
                .foregroundColor(.white)
            Text("24/7 AI RADIO • 3D CLUB")
                .font(.system(size: 12, weight: .bold))
                .tracking(1.6)
                .foregroundColor(ClubTheme.accentNeon)

            VStack(spacing: 6) {
                ProgressView(value: Double(router.splashProgress), total: 100.0)
                    .tint(ClubTheme.accentNeon)
                    .frame(maxWidth: 240)
                HStack {
                    Text(router.splashStatus)
                        .font(.system(size: 11.5))
                        .foregroundColor(ClubTheme.textSoft)
                        .lineLimit(1)
                    Spacer()
                    Text("\(router.splashProgress)%")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(ClubTheme.accentNeon)
                }
                .frame(maxWidth: 240)
            }
            .padding(.top, 8)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ClubTheme.bgDark.ignoresSafeArea())
    }

    private var offlineOverlay: some View {
        VStack(spacing: 14) {
            Image("SplashLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 96, height: 96)
                .opacity(0.85)
            Text("Connection Interrupted")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.white)
            Text(router.offlineDetail)
                .font(.system(size: 13))
                .foregroundColor(ClubTheme.textMuted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            NeonPillButton(title: "Retry Connection", primary: true, height: 44) {
                router.offlineVisible = false
                if let wv = router.webView {
                    if wv.url != nil { wv.reload() }
                    else { wv.load(URLRequest(url: RadioSharedConstants.siteURL)) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ClubTheme.bgDark.ignoresSafeArea())
    }

    // MARK: - Sheet Router

    @ViewBuilder
    private func sheetContent(for sheet: ActiveHubSheet) -> some View {
        switch sheet {
        case .music(let tab, let uploadSubTab):
            MusicHubView(router: router, selectedTab: tab, uploadSubTab: uploadSubTab)
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
        case .club(let tab, let barKey):
            ClubWorldHubView(router: router, selectedTab: tab, selectedBarKey: barKey)
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
        case .play(let tab, let gameSubTab, let shopSubTab):
            PlayHubView(router: router, selectedTab: tab, gameSubTab: gameSubTab, shopSubTab: shopSubTab)
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
        case .menu(let tab):
            MenuHubView(router: router, chatHeads: chatHeads, selectedTab: tab)
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
        case .dancePicker:
            DancePickerSheetView(router: router)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.hidden)
        case .liveTrivia:
            LiveTriviaSheetView(router: router)
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
        case .liveIcebreaker:
            LiveIcebreakerSheetView(router: router)
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
        case .npcDialogue(let name, let role, let text, let btn):
            NpcDialogueSheetView(router: router, name: name, role: role, text: text, stationBtnLabel: btn)
                .presentationDetents([.medium])
                .presentationDragIndicator(.hidden)
        case .aliasEditor:
            AliasEditorSheetView(router: router)
                .presentationDetents([.medium])
                .presentationDragIndicator(.hidden)
        case .videoReactions:
            VideoReactionsSheetView(router: router)
                .presentationDetents([.height(230)])
                .presentationDragIndicator(.hidden)
        case .videoControls:
            VideoLoungeControlsSheetView(router: router)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.hidden)
        case .legal(let docType):
            LegalDocumentSheetView(router: router, docType: docType)
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
        case .salePromo:
            SalePromoPopupView(router: router)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.hidden)
        case .safariCheckout(let url):
            SafariViewControllerWrapper(url: url) {
                router.activeSheet = nil
                router.evalJS("if(window.ClubPointsStore&&ClubPointsStore.refresh)ClubPointsStore.refresh();if(window.ClubPhase2&&ClubPhase2.loadCosmetics)ClubPhase2.loadCosmetics();")
            }
            .ignoresSafeArea()
        }
    }
}
