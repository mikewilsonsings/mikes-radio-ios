import SwiftUI

struct ClubWorldHubView: View {
    @ObservedObject var router: ClubActionRouter
    @State var selectedTab: String
    @State var selectedBarKey: String

    @State private var selectedFloor: String = "All"
    @State private var books: [ClubBookItem] = []
    @State private var booksLoading = false

    private struct RoomEntry: Identifiable {
        let id: String
        let label: String
        let floor: String
        let stationId: String
        let openPopup: Bool
        let isVipSuites: Bool
    }

    private let allRooms: [RoomEntry] = [
        RoomEntry(id: "floor", label: "🕺 Main Floor", floor: "Ground", stationId: "floor", openPopup: false, isVipSuites: false),
        RoomEntry(id: "player", label: "🎧 DJ Radio Booth", floor: "Ground", stationId: "player", openPopup: false, isVipSuites: false),
        RoomEntry(id: "lounge", label: "📹 Video Lounge", floor: "Ground", stationId: "lounge", openPopup: false, isVipSuites: false),
        RoomEntry(id: "vj", label: "🎇 VJ & EQ Wall", floor: "Ground", stationId: "vj", openPopup: false, isVipSuites: false),
        RoomEntry(id: "requests", label: "🎤 Request Kiosk", floor: "Ground", stationId: "requests", openPopup: false, isVipSuites: false),
        RoomEntry(id: "ondemand", label: "🎛️ On-Demand Desk", floor: "Ground", stationId: "ondemand", openPopup: false, isVipSuites: false),
        RoomEntry(id: "arcade", label: "🕹️ Arcade Wing", floor: "Ground", stationId: "arcade", openPopup: false, isVipSuites: false),
        RoomEntry(id: "bar", label: "🍸 Disco Bar", floor: "Ground", stationId: "bar", openPopup: false, isVipSuites: false),
        RoomEntry(id: "pool", label: "🎱 3D Pool Table", floor: "Ground", stationId: "pool", openPopup: true, isVipSuites: false),
        RoomEntry(id: "hookah", label: "💨 Hookah Lounge", floor: "Ground", stationId: "hookah", openPopup: false, isVipSuites: false),
        RoomEntry(id: "info", label: "🤖 AI DJ Core", floor: "Ground", stationId: "info", openPopup: false, isVipSuites: false),
        RoomEntry(id: "mezzanine", label: "🥂 VIP Mezzanine", floor: "VIP", stationId: "mezzanine", openPopup: false, isVipSuites: false),
        RoomEntry(id: "vip", label: "👑 VIP Penthouse", floor: "VIP", stationId: "vip", openPopup: false, isVipSuites: true),
        RoomEntry(id: "b1lib", label: "📚 B1 Library", floor: "B1", stationId: "b1", openPopup: false, isVipSuites: false),
        RoomEntry(id: "b1sp", label: "🥃 1926 Speakeasy", floor: "B1", stationId: "b1", openPopup: false, isVipSuites: false),
        RoomEntry(id: "b2", label: "🦇 B2 Cathedral", floor: "B2", stationId: "b2", openPopup: false, isVipSuites: false),
        RoomEntry(id: "cryptbar", label: "🩸 Crypt Bar", floor: "B2", stationId: "cryptbar", openPopup: false, isVipSuites: false),
        RoomEntry(id: "ironkeep", label: "⛓️ Iron Keep", floor: "B2", stationId: "ironkeep", openPopup: false, isVipSuites: false),
        RoomEntry(id: "oubliette", label: "🕯️ The Oubliette", floor: "B2", stationId: "oubliette", openPopup: false, isVipSuites: false)
    ]

    private let floors = ["All", "Ground", "VIP", "B1", "B2"]

    var body: some View {
        VStack(spacing: 10) {
            HubSheetHeader(
                title: "🧭 3D Club World",
                subtitle: "Current zone: \(router.clubState.floorLabel) • Walk, grab a drink, or browse B1 Books",
                onClose: { router.activeSheet = nil }
            )

            HStack(spacing: 6) {
                NeonPillButton(title: "🧭 Rooms", primary: selectedTab == "rooms", height: 36, fullWidth: true) {
                    selectedTab = "rooms"
                }
                NeonPillButton(title: "🍸 Bars & FX", primary: selectedTab == "bars", height: 36, fullWidth: true) {
                    selectedTab = "bars"
                }
                NeonPillButton(title: "📚 Books", primary: selectedTab == "books", height: 36, fullWidth: true) {
                    selectedTab = "books"
                    if books.isEmpty { loadBooks() }
                }
            }
            .padding(.horizontal, 14)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    switch selectedTab {
                    case "bars": barsTab
                    case "books": booksTab
                    default: roomsTab
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
        }
        .background(ClubTheme.barBg.ignoresSafeArea())
        .onAppear {
            if selectedTab == "books" && books.isEmpty { loadBooks() }
        }
    }

    private var roomsTab: some View {
        let filtered = allRooms.filter { selectedFloor == "All" || $0.floor == selectedFloor }
        let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

        return VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(floors, id: \.self) { f in
                        NeonPillButton(title: f == "All" ? "All Floors" : f, primary: selectedFloor == f, height: 32) {
                            selectedFloor = f
                        }
                    }
                }
            }

            LazyVGrid(columns: cols, spacing: 8) {
                ForEach(filtered) { room in
                    NeonPillButton(title: room.label, height: 42, fullWidth: true) {
                        router.activeSheet = nil
                        if room.isVipSuites {
                            router.openVipSuites()
                        } else {
                            router.walkTo(stationId: room.stationId, openPopup: room.openPopup)
                        }
                    }
                }
            }
        }
    }

    private var barsTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                NeonPillButton(title: "🍸 Disco Bar", primary: selectedBarKey == "disco", height: 36, fullWidth: true) {
                    selectedBarKey = "disco"
                }
                NeonPillButton(title: "🩸 Crypt Bar", primary: selectedBarKey == "crypt", height: 36, fullWidth: true) {
                    selectedBarKey = "crypt"
                }
                NeonPillButton(title: "🥃 Speakeasy", primary: selectedBarKey == "speakeasy", height: 36, fullWidth: true) {
                    selectedBarKey = "speakeasy"
                }
            }

            if selectedBarKey == "disco" {
                SectionHeaderLabel(text: "LIVE MAIN FLOOR STAGE FX")
                HStack(spacing: 8) {
                    NeonPillButton(title: "❄️ CO2 Cryo", primary: true, fullWidth: true) {
                        router.triggerStageFx("triggerCryoJets")
                    }
                    NeonPillButton(title: "🎉 Confetti", primary: true, fullWidth: true) {
                        router.triggerStageFx("triggerConfetti")
                    }
                    NeonPillButton(title: "⚡ Strobe", primary: true, fullWidth: true) {
                        router.triggerStageFx("triggerStrobeDrop")
                    }
                }
            }

            SectionHeaderLabel(text: "SIGNATURE DRINKS")
            ForEach(drinksForCurrentBar, id: \.name) { drink in
                Button {
                    router.serveBarDrink(name: drink.name, hexColor: drink.hex)
                } label: {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(Color(cssHex: drink.hex))
                            .frame(width: 14, height: 14)
                        Text(drink.name)
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(.white)
                        Spacer()
                        Text("Serve ▶")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(ClubTheme.accentNeon)
                    }
                    .padding(12)
                    .background(ClubTheme.surfaceCard)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(cssHex: drink.hex).opacity(0.6), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var drinksForCurrentBar: [(name: String, hex: String)] {
        switch selectedBarKey {
        case "crypt":
            return [
                ("🩸 Crimson Blood Wine", "#ff1744"),
                ("🔮 Void-Walker Elixir", "#aa00ff"),
                ("💀 Soul-Reaper Absinthe", "#00e676"),
                ("🕯️ Cathedral Ember", "#ff6d00")
            ]
        case "speakeasy":
            return [
                ("🌿 Midnight Absinthe", "#4dff88"),
                ("🥃 Gilded Old Fashioned", "#ff9e2c"),
                ("🐝 Prohibition Bee's Knees", "#ffd54f"),
                ("🌹 French 75 Noir", "#ff5c8a"),
                ("🪻 Velvet Aviation", "#b388ff")
            ]
        default:
            return [
                ("🍸 Mystic Martini", "#9d4edd"),
                ("⚡ Electric Cyan Fizz", "#00e5ff"),
                ("🌌 Nebula Starlight Shot", "#ff2e93"),
                ("☕ Midnight Espresso Tonic", "#76ff03")
            ]
        }
    }

    private var booksTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            if booksLoading {
                ProgressView().tint(ClubTheme.accentNeon).frame(maxWidth: .infinity).padding(20)
            } else if books.isEmpty {
                Text("No B1 Library books loaded yet.")
                    .font(.system(size: 12.5))
                    .foregroundColor(ClubTheme.textMuted)
            } else {
                ForEach(books) { book in
                    let coverUrl = URL(string: ClubAvatarLoader.normalizeUrl(book.img))
                    HStack(spacing: 10) {
                        AsyncImage(url: coverUrl) { img in
                            img.resizable().scaledToFill()
                        } placeholder: {
                            Color(hex: 0x1E1138)
                        }
                        .frame(width: 44, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                        VStack(alignment: .leading, spacing: 6) {
                            Text(book.title)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(2)
                            HStack(spacing: 6) {
                                NeonPillButton(title: "📖 Read", primary: true, height: 32) {
                                    router.openBookInGrimoire(asin: book.asin)
                                }
                                if let u = URL(string: book.url), !book.url.isEmpty {
                                    NeonPillButton(title: "Amazon ↗", height: 32) {
                                        router.openExternalUrl(u)
                                    }
                                }
                            }
                        }
                        Spacer()
                    }
                    .padding(10)
                    .background(ClubTheme.surfaceCard)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
    }

    private func loadBooks() {
        booksLoading = true
        router.fetchClubData("books") { json in
            booksLoading = false
            let rows = json["books"] as? [[String: Any]] ?? []
            books = rows.map {
                ClubBookItem(
                    asin: JSONParseHelpers.string($0, "asin"),
                    title: JSONParseHelpers.string($0, "title", default: "B1 Grimoire"),
                    url: JSONParseHelpers.string($0, "url"),
                    img: JSONParseHelpers.string($0, "img")
                )
            }
        }
    }
}
