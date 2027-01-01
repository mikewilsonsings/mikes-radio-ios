import SwiftUI

struct MenuHubView: View {
    @ObservedObject var router: ClubActionRouter
    @ObservedObject var chatHeads: ChatHeadStore
    @State var selectedTab: String

    @State private var chatAlertsOn = ClubNotificationManager.shared.isChatNotificationsEnabled
    @State private var joinAlertsOn = ClubNotificationManager.shared.isJoinNotificationsEnabled
    @State private var zoomSlider: Double = 1.0

    private let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "5.6.5"

    var body: some View {
        let userPrefix = router.clubState.username.isEmpty ? "" : "Signed in as \(router.clubState.username) • "
        VStack(spacing: 10) {
            HubSheetHeader(
                title: "⚙️ Club Menu & Settings",
                subtitle: "\(userPrefix)v\(appVersion) • OTA #\(router.otaVersion)",
                onClose: { router.activeSheet = nil }
            )

            HStack(spacing: 6) {
                NeonPillButton(title: "🎛️ Controls", primary: selectedTab == "controls", height: 36, fullWidth: true) {
                    selectedTab = "controls"
                }
                NeonPillButton(title: "👤 Account & VIP", primary: selectedTab == "account", height: 36, fullWidth: true) {
                    selectedTab = "account"
                }
                NeonPillButton(title: "🔔 App", primary: selectedTab == "app", height: 36, fullWidth: true) {
                    selectedTab = "app"
                }
            }
            .padding(.horizontal, 14)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    switch selectedTab {
                    case "account": accountTab
                    case "app": appTab
                    default: controlsTab
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
        }
        .background(ClubTheme.barBg.ignoresSafeArea())
        .onAppear {
            zoomSlider = Double(router.thirdPersonZoom)
        }
    }

    private var controlsTab: some View {
        let st = router.clubState
        let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

        return VStack(alignment: .leading, spacing: 10) {
            SectionHeaderLabel(text: "3D VIEW, GRAPHICS & ON-SCREEN HUD")
            LazyVGrid(columns: cols, spacing: 8) {
                NeonPillButton(title: "⚡ \(st.qualityLabel)", fullWidth: true) { router.cycleQuality() }
                NeonPillButton(title: "🎥 Camera: \(st.camLabel)", fullWidth: true) { router.toggleCameraView() }
                NeonPillButton(title: router.radarEnabled ? "🗺️ Minimap: ON" : "🗺️ Minimap: OFF", primary: router.radarEnabled, fullWidth: true) {
                    router.toggleRadar()
                }
                NeonPillButton(title: router.joystickEnabled ? "🎮 Joystick: ON" : "🎮 Joystick: OFF", primary: router.joystickEnabled, fullWidth: true) {
                    router.toggleJoystick()
                }
                NeonPillButton(title: "📸 Photo Cam", fullWidth: true) { router.togglePhotoCam() }
                NeonPillButton(title: "🧭 Guided Tour", fullWidth: true) { router.startGuidedTour() }
            }

            NeonCard {
                HStack {
                    Text(String(format: "🔍 3rd-Person Zoom: %.2f×", zoomSlider))
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()
                    NeonPillButton(title: "1.0×", height: 30) {
                        zoomSlider = 1.0
                        router.setThirdPersonZoom(1.0)
                    }
                }
                Slider(value: $zoomSlider, in: 0.45...2.40, step: 0.05)
                    .tint(ClubTheme.accentNeon)
                    .onChange(of: zoomSlider) { val in
                        router.setThirdPersonZoom(Float(val))
                    }
            }
        }
    }

    private var accountTab: some View {
        let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeaderLabel(text: "ACCOUNT & IDENTITY")
            LazyVGrid(columns: cols, spacing: 8) {
                NeonPillButton(title: "👤 Public Profile", fullWidth: true) { router.openProfile() }
                NeonPillButton(title: "✏️ Club Alias", fullWidth: true) { router.openAliasEditor() }
                NeonPillButton(title: "⚙️ Account Settings", fullWidth: true) { router.openAccountSettings() }
                NeonPillButton(title: "🚪 Sign Out", accentBorder: ClubTheme.accentRed, fullWidth: true) { router.signOut() }
            }

            SectionHeaderLabel(text: "VIP ACCESS & CLUB POINTS")
            LazyVGrid(columns: cols, spacing: 8) {
                NeonPillButton(title: "💎 Buy Club Points", primary: true, fullWidth: true) {
                    router.openPointsStore()
                }
                NeonPillButton(title: "👑 VIP Suites", fullWidth: true) { router.openVipSuites() }
                NeonPillButton(title: "✨ VIP Perks", fullWidth: true) { router.openVipPerks() }
                NeonPillButton(title: "🏆 Quests & Events", fullWidth: true) {
                    router.activeSheet = .play(tab: "events", gameSubTab: "casino", shopSubTab: "buy_points")
                }
            }
        }
    }

    private var appTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeaderLabel(text: "DM CHAT HEADS & ALERTS")
            NeonCard {
                Toggle(isOn: $chatHeads.isChatHeadsEnabled) {
                    Text("🫧 In-App Floating DM Chat Heads")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                }
                .tint(ClubTheme.accentNeon)

                Toggle(isOn: $chatAlertsOn) {
                    Text("💬 Chat & DM Alerts (with Quick Reply)")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                }
                .tint(ClubTheme.accentNeon)
                .onChange(of: chatAlertsOn) { val in
                    ClubNotificationManager.shared.isChatNotificationsEnabled = val
                }

                Toggle(isOn: $joinAlertsOn) {
                    Text("👋 User Sign-On Alerts")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                }
                .tint(ClubTheme.accentNeon)
                .onChange(of: joinAlertsOn) { val in
                    ClubNotificationManager.shared.isJoinNotificationsEnabled = val
                }

                Text("📻 24/7 Background Radio & Lock Screen controls stay active automatically via iOS Audio Session. Add the Home Screen widget via Long-Press → + → Mike's Radio.")
                    .font(.system(size: 11))
                    .foregroundColor(ClubTheme.textMuted)
            }

            SectionHeaderLabel(text: "UPDATES & STATION LINKS")
            NeonPillButton(title: "⚡ Sync Live Updates (OTA #\(router.otaVersion))", primary: true, fullWidth: true) {
                router.syncOtaLive()
            }

            let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
            LazyVGrid(columns: cols, spacing: 8) {
                NeonPillButton(title: "☕ Donate", fullWidth: true) {
                    if let u = URL(string: "https://www.paypal.com/donate/?business=TEEXGHB5N4CN4") { router.openExternalUrl(u) }
                }
                NeonPillButton(title: "📻 Classic", fullWidth: true) {
                    if let u = URL(string: "https://mikesradio.com/public/radio") { router.openExternalUrl(u) }
                }
                NeonPillButton(title: "🎵 Mozart AI", fullWidth: true) {
                    if let u = URL(string: "https://mozartai.com/user/hypnotizingbroadway1945") { router.openExternalUrl(u) }
                }
                NeonPillButton(title: "📺 YouTube", fullWidth: true) {
                    if let u = URL(string: "https://www.youtube.com/@hypnotizingbroadway1945") { router.openExternalUrl(u) }
                }
            }

            SectionHeaderLabel(text: "LEGAL & COMPLIANCE")
            HStack(spacing: 8) {
                NeonPillButton(title: "🔒 Privacy Policy", fullWidth: true) { router.openLegalDocument("privacy") }
                NeonPillButton(title: "📜 Terms of Service", fullWidth: true) { router.openLegalDocument("terms") }
            }
        }
    }
}
