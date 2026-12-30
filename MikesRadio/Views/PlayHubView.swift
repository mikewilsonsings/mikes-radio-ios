import SwiftUI

struct PlayHubView: View {
    @ObservedObject var router: ClubActionRouter
    @State var selectedTab: String
    @State var gameSubTab: String
    @State var shopSubTab: String

    @State private var activeGameModal: ActiveGameModal?

    // Support Arcade state
    @State private var arcadeQuery = ""
    @State private var arcadeGenre = "All"
    @State private var arcadePage = 1
    @State private var arcadeData = ArcadePagePayload()
    @State private var arcadeLoading = false
    @State private var arcadeSearchTask: Task<Void, Never>?

    // Events & Quests state
    @State private var quests = QuestsStatusPayload()
    @State private var questsLoading = false

    // Points Store (Stripe Checkout) state
    @State private var store = PointsStorePayload()
    @State private var storeLoading = false
    @State private var storeStatusMsg = ""
    @State private var busyBundleId = ""

    // Cosmetics Boutique state
    @State private var cosmetics = CosmeticsShopPayload()
    @State private var cosmeticsLoading = false
    @State private var cosSlotTab = "all"
    @State private var cosRarity = "all"
    @State private var cosSearch = ""

    var body: some View {
        VStack(spacing: 10) {
            HubSheetHeader(
                title: "🕹️ Play, Events & Shop",
                subtitle: "Chat Games, 3,000+ Support Arcade, Trivia, Quests & Club Shop",
                onClose: { router.activeSheet = nil }
            )

            HStack(spacing: 6) {
                NeonPillButton(title: "🎮 Games", primary: selectedTab == "games", height: 36, fullWidth: true) {
                    selectedTab = "games"
                }
                NeonPillButton(title: "🕹️ Arcade", primary: selectedTab == "arcade", height: 36, fullWidth: true) {
                    selectedTab = "arcade"
                    if arcadeData.games.isEmpty { loadArcade() }
                }
                NeonPillButton(title: "🏆 Events", primary: selectedTab == "events", height: 36, fullWidth: true) {
                    selectedTab = "events"
                    loadQuests()
                }
                NeonPillButton(title: "🛍️ Shop", primary: selectedTab == "shop", height: 36, fullWidth: true) {
                    selectedTab = "shop"
                    loadShopSubTab(shopSubTab)
                }
            }
            .padding(.horizontal, 14)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    switch selectedTab {
                    case "arcade": arcadeBrowserTab
                    case "events": eventsQuestsTab
                    case "shop": shopTab
                    default:
                        ClubGamesHubPanel(router: router, initialSubTab: gameSubTab, activeModal: $activeGameModal)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
        }
        .background(ClubTheme.barBg.ignoresSafeArea())
        .onAppear {
            if selectedTab == "arcade" { loadArcade() }
            if selectedTab == "events" { loadQuests() }
            if selectedTab == "shop" { loadShopSubTab(shopSubTab) }
        }
        .sheet(item: $activeGameModal) { modal in
            GameModalSheetView(router: router, modal: modal) {
                activeGameModal = nil
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.hidden)
        }
    }

    // MARK: - Tab 2: Support Arcade Browser (3,000+ Games)

    private var arcadeBrowserTab: some View {
        let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
        return VStack(alignment: .leading, spacing: 10) {
            TextField("🔍 Search 3,000+ support arcade games...", text: $arcadeQuery)
                .font(.system(size: 13.5))
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(ClubTheme.surfaceCard)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(ClubTheme.accentNeon.opacity(0.6), lineWidth: 1))
                .onChange(of: arcadeQuery) { _ in
                    arcadeSearchTask?.cancel()
                    arcadeSearchTask = Task {
                        try? await Task.sleep(nanoseconds: 300_000_000)
                        guard !Task.isCancelled else { return }
                        await MainActor.run {
                            arcadePage = 1
                            loadArcade()
                        }
                    }
                }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    let allGenres = ["All"] + arcadeData.genres
                    ForEach(allGenres, id: \.self) { g in
                        NeonPillButton(title: g, primary: arcadeGenre == g, height: 30) {
                            arcadeGenre = g
                            arcadePage = 1
                            loadArcade()
                        }
                    }
                }
            }

            if arcadeLoading {
                ProgressView().tint(ClubTheme.accentNeon).frame(maxWidth: .infinity).padding(24)
            } else if arcadeData.games.isEmpty {
                Text("No arcade games found.")
                    .font(.system(size: 12.5))
                    .foregroundColor(ClubTheme.textMuted)
            } else {
                LazyVGrid(columns: cols, spacing: 8) {
                    ForEach(arcadeData.games) { game in
                        Button {
                            router.launchArcadeGame(gameId: game.id, title: game.title, url: game.url)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                AsyncImage(url: URL(string: ClubAvatarLoader.normalizeUrl(game.img))) { img in
                                    img.resizable().scaledToFill()
                                } placeholder: {
                                    Color(hex: 0x1E1138)
                                }
                                .frame(height: 92)
                                .frame(maxWidth: .infinity)
                                .clipped()

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(game.title)
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                    HStack {
                                        Text(game.genre.isEmpty ? "Arcade" : game.genre)
                                            .font(.system(size: 10))
                                            .foregroundColor(ClubTheme.textMuted)
                                            .lineLimit(1)
                                        Spacer()
                                        Text("▶ PLAY")
                                            .font(.system(size: 10, weight: .heavy))
                                            .foregroundColor(ClubTheme.accentNeon)
                                    }
                                }
                                .padding([.horizontal, .bottom], 8)
                            }
                            .background(ClubTheme.surfaceCard)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(ClubTheme.accentViolet.opacity(0.45), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack {
                    NeonPillButton(title: "◀ Prev", height: 34) {
                        if arcadePage > 1 { arcadePage -= 1; loadArcade() }
                    }
                    .disabled(arcadePage <= 1)
                    Spacer()
                    Text("Page \(arcadePage) / \(max(1, arcadeData.totalPages)) (\(arcadeData.total))")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(ClubTheme.textSoft)
                    Spacer()
                    NeonPillButton(title: "Next ▶", height: 34) {
                        if arcadePage < arcadeData.totalPages { arcadePage += 1; loadArcade() }
                    }
                    .disabled(arcadePage >= arcadeData.totalPages)
                }
            }
        }
    }

    // MARK: - Tab 3: Events & Daily Quests

    private var eventsQuestsTab: some View {
        let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeaderLabel(text: "LIVE MULTIPLAYER CLUB EVENTS")
            LazyVGrid(columns: cols, spacing: 8) {
                NeonPillButton(title: "🧠 Trivia Night", primary: true, height: 42, fullWidth: true) {
                    router.activeSheet = .liveTrivia
                }
                NeonPillButton(title: "🧊 Icebreaker", primary: true, height: 42, fullWidth: true) {
                    router.activeSheet = .liveIcebreaker
                }
                NeonPillButton(title: "🎵 Music Bingo", height: 42, fullWidth: true) {
                    activeGameModal = .bingo
                }
                NeonPillButton(title: "⚔️ Dice Duel", height: 42, fullWidth: true) {
                    activeGameModal = .duel
                }
            }

            HStack(spacing: 8) {
                NeonPillButton(title: "🏆 Leaderboard", fullWidth: true) {
                    router.sendClubChat(text: "!scores", isPrivate: false, targetId: "", targetName: "")
                }
                NeonPillButton(title: "🎁 Free 25 Bonus", fullWidth: true) {
                    router.sendClubChat(text: "!bonus", isPrivate: false, targetId: "", targetName: "")
                }
            }

            SectionHeaderLabel(text: "DAILY CHECK-IN & SCAVENGER HUNTS")
            if questsLoading {
                ProgressView().tint(ClubTheme.accentNeon).frame(maxWidth: .infinity).padding(16)
            } else {
                NeonCard(borderColor: ClubTheme.accentNeon.opacity(0.6)) {
                    HStack {
                        Text("💎 \(quests.points) pts")
                            .font(.system(size: 16, weight: .heavy))
                            .foregroundColor(ClubTheme.accentGold)
                        Spacer()
                        Text("🔥 Streak: \(quests.streak)d (Best: \(quests.longestStreak)d)")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(ClubTheme.accentNeon)
                    }
                    NeonPillButton(
                        title: quests.checkedToday ? "✓ Checked In Today!" : "⚡ Claim Daily Check-In Bonus",
                        primary: !quests.checkedToday,
                        fullWidth: true
                    ) {
                        router.claimDailyCheckIn { loadQuests() }
                    }
                    .disabled(quests.checkedToday)
                }

                ForEach(quests.hunts) { h in
                    let done = quests.completedHunts.contains(h.id)
                    NeonCard(borderColor: done ? ClubTheme.accentGreen.opacity(0.7) : ClubTheme.accentViolet.opacity(0.4)) {
                        HStack {
                            Text((done ? "✅ " : "🗺️ ") + h.name)
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundColor(.white)
                            Spacer()
                            Text("+\(h.points) pts")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(ClubTheme.accentGold)
                        }
                        if !h.hint.isEmpty {
                            Text(h.hint)
                                .font(.system(size: 11.5))
                                .foregroundColor(ClubTheme.textMuted)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Tab 4: Shop (Buy Points via Stripe + 108 Cosmetics + ModBot Perks)

    private var shopTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                NeonPillButton(title: "💎 Buy Points", primary: shopSubTab == "buy_points", height: 34, fullWidth: true) {
                    shopSubTab = "buy_points"
                    loadShopSubTab("buy_points")
                }
                NeonPillButton(title: "✨ Cosmetics", primary: shopSubTab == "cosmetics", height: 34, fullWidth: true) {
                    shopSubTab = "cosmetics"
                    loadShopSubTab("cosmetics")
                }
                NeonPillButton(title: "🔊 Perks", primary: shopSubTab == "perks", height: 34, fullWidth: true) {
                    shopSubTab = "perks"
                }
            }

            switch shopSubTab {
            case "cosmetics": cosmeticsShopView
            case "perks": ModBotPerksPanelView(router: router)
            default: buyPointsView
            }
        }
    }

    private var buyPointsView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("💎 Balance: \(store.points) Club Points")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundColor(ClubTheme.accentGold)
                Spacer()
                NeonPillButton(title: "🔄 Refresh", height: 32) { loadPointsStore() }
            }

            if !storeStatusMsg.isEmpty {
                Text(storeStatusMsg)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(ClubTheme.accentNeon)
            }

            if let sale = store.activeSale {
                NeonCard(borderColor: ClubTheme.accentPink) {
                    Text("🔥 \(sale.name.uppercased()) — \(sale.discountPct)% OFF!")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundColor(ClubTheme.accentGold)
                    if !sale.tagline.isEmpty {
                        Text(sale.tagline)
                            .font(.system(size: 12))
                            .foregroundColor(.white)
                    }
                }
            } else if let next = store.nextSale {
                NeonCard {
                    Text("🗓️ Next Sale: \(next.name) (\(next.discountPct)% off) • \(next.startsLabel)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(ClubTheme.textSoft)
                }
            }

            if storeLoading {
                ProgressView().tint(ClubTheme.accentNeon).frame(maxWidth: .infinity).padding(20)
            } else {
                ForEach(store.bundles) { b in
                    NeonCard(borderColor: b.highlight ? ClubTheme.accentGold : ClubTheme.accentViolet.opacity(0.5)) {
                        HStack {
                            Text("\(b.icon) \(b.name)")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.white)
                            Spacer()
                            if !b.badge.isEmpty {
                                Text(b.badge)
                                    .font(.system(size: 10, weight: .heavy))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(ClubTheme.fabGradient)
                                    .clipShape(Capsule())
                            }
                        }

                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("+\(b.points) pts")
                                .font(.system(size: 14, weight: .heavy))
                                .foregroundColor(ClubTheme.accentNeon)
                            Spacer()
                            if b.onSale && !b.basePriceFormatted.isEmpty {
                                Text(b.basePriceFormatted)
                                    .font(.system(size: 12))
                                    .strikethrough()
                                    .foregroundColor(ClubTheme.textMuted)
                            }
                            Text(b.finalPriceFormatted)
                                .font(.system(size: 16, weight: .heavy))
                                .foregroundColor(ClubTheme.accentGold)
                        }

                        if !b.desc.isEmpty {
                            Text(b.desc)
                                .font(.system(size: 11.5))
                                .foregroundColor(ClubTheme.textSoft)
                        }

                        if store.stripeCheckoutEnabled || true {
                            NeonPillButton(
                                title: busyBundleId == b.id ? "⏳ Opening Stripe Checkout..." : "💳 Pay with Stripe (\(b.finalPriceFormatted))",
                                primary: true,
                                height: 42,
                                fullWidth: true
                            ) {
                                busyBundleId = b.id
                                storeStatusMsg = "Creating secure Stripe Checkout for \(b.name)..."
                                router.purchasePointsWithStripeCheckout(bundleId: b.id) { ok, msg in
                                    busyBundleId = ""
                                    storeStatusMsg = ok ? "Complete checkout in Safari, then tap 🔄 Refresh." : "⚠️ \(msg)"
                                }
                            }
                            .disabled(!busyBundleId.isEmpty)
                        }
                    }
                }

                if !store.recentOrders.isEmpty {
                    SectionHeaderLabel(text: "RECENT ORDERS")
                    ForEach(store.recentOrders) { o in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(o.bundleName)
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundColor(.white)
                                Text("+\(o.pointsAwarded) pts • \(o.paymentMode.uppercased())")
                                    .font(.system(size: 11))
                                    .foregroundColor(ClubTheme.textMuted)
                            }
                            Spacer()
                            Text(o.finalPriceFormatted)
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundColor(ClubTheme.accentGreen)
                        }
                        .padding(10)
                        .background(ClubTheme.surfaceCard)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }

                HStack(spacing: 8) {
                    NeonPillButton(title: "📜 Terms of Service", height: 32, fullWidth: true) { router.openLegalDocument("terms") }
                    NeonPillButton(title: "🔒 Privacy Policy", height: 32, fullWidth: true) { router.openLegalDocument("privacy") }
                }
            }
        }
    }

    private var cosmeticsShopView: some View {
        let slots = [("all", "✨ All"), ("ring", "⭕ Rings"), ("aura", "🌌 Auras"), ("crown", "👑 Crowns"), ("trail", "☄️ Trails"), ("combos", "⚡ Combos"), ("owned", "✓ Owned")]
        let rarities = ["all", "common", "rare", "epic", "legendary", "mythic", "exclusive"]

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                NeonPillButton(title: "👁 Live 3D Try-On", fullWidth: true) { router.openWebCosmeticsPreview() }
                NeonPillButton(title: "💎 Buy Points (\(cosmetics.points))", primary: true, fullWidth: true) {
                    shopSubTab = "buy_points"
                    loadPointsStore()
                }
            }

            if !cosmetics.activeCombos.isEmpty {
                NeonCard(borderColor: ClubTheme.accentGold) {
                    Text("⚡ ACTIVE SYNERGY COMBOS (+\(cosmetics.ptsBonusPct)% pts • +\(cosmetics.hypeBonusPct)% hype)")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundColor(ClubTheme.accentGold)
                    ForEach(cosmetics.activeCombos, id: \.id) { c in
                        Text("\(c.icon) \(c.name) — \(c.visualDesc)")
                            .font(.system(size: 12))
                            .foregroundColor(.white)
                    }
                }
            }

            // 2x2 Equipped Loadout Grid
            let equippedSlots = [("ring", "⭕ Ring"), ("aura", "🌌 Aura"), ("crown", "👑 Crown"), ("trail", "☄️ Trail")]
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                ForEach(equippedSlots, id: \.0) { s in
                    let eqId = cosmetics.equipped[s.0] ?? ""
                    let eqName = cosmetics.catalog.first(where: { $0.id == eqId })?.name ?? "None"
                    Button {
                        if !eqId.isEmpty {
                            router.buyOrEquipCosmetic(itemId: eqId, slot: s.0, isOwned: true, isEquipped: true) { loadCosmetics() }
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.1).font(.system(size: 10.5, weight: .bold)).foregroundColor(ClubTheme.accentNeon)
                            Text(eqName).font(.system(size: 12, weight: .bold)).foregroundColor(.white).lineLimit(1)
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(ClubTheme.surfaceCard)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(slots, id: \.0) { s in
                        NeonPillButton(title: s.1, primary: cosSlotTab == s.0, height: 32) { cosSlotTab = s.0 }
                    }
                }
            }

            if cosSlotTab != "combos" {
                TextField("🔍 Search cosmetics...", text: $cosSearch)
                    .font(.system(size: 13))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .background(ClubTheme.surfaceCard)
                    .clipShape(Capsule())

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(rarities, id: \.self) { r in
                            NeonPillButton(title: r.capitalized, primary: cosRarity == r, height: 28) { cosRarity = r }
                        }
                    }
                }
            }

            if cosmeticsLoading {
                ProgressView().tint(ClubTheme.accentNeon).frame(maxWidth: .infinity).padding(20)
            } else if cosSlotTab == "combos" {
                ForEach(cosmetics.combos) { combo in
                    NeonCard(borderColor: Color(cssHex: combo.color)) {
                        HStack {
                            Text("\(combo.icon) \(combo.name)")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                            Spacer()
                            Text("+\(combo.bonusPtsPct)% pts")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(ClubTheme.accentGold)
                        }
                        Text(combo.visualDesc)
                            .font(.system(size: 11.5))
                            .foregroundColor(ClubTheme.textSoft)
                        NeonPillButton(title: "⚡ Equip Full Combo Now", primary: true, height: 36, fullWidth: true) {
                            router.equipCosmeticCombo(comboId: combo.id) { loadCosmetics() }
                        }
                    }
                }
            } else {
                let filtered = cosmetics.catalog.filter { item in
                    if cosSlotTab == "owned" && !cosmetics.owned.contains(item.id) { return false }
                    if cosSlotTab != "all" && cosSlotTab != "owned" && item.slot != cosSlotTab { return false }
                    if cosRarity != "all" && item.rarity.lowercased() != cosRarity { return false }
                    let q = cosSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    if !q.isEmpty && !item.name.lowercased().contains(q) && !item.desc.lowercased().contains(q) { return false }
                    return true
                }
                ForEach(filtered) { item in
                    let isOwned = cosmetics.owned.contains(item.id)
                    let isEquipped = cosmetics.equipped[item.slot] == item.id
                    NeonCard(borderColor: ClubTheme.rarityColor(item.rarity).opacity(0.65)) {
                        HStack {
                            Text("\(item.icon) \(item.name)")
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundColor(.white)
                            Spacer()
                            Text(item.rarity.uppercased())
                                .font(.system(size: 9.5, weight: .heavy))
                                .foregroundColor(ClubTheme.rarityColor(item.rarity))
                        }
                        if !item.desc.isEmpty {
                            Text(item.desc)
                                .font(.system(size: 11.5))
                                .foregroundColor(ClubTheme.textMuted)
                        }
                        HStack {
                            Text(isOwned ? (isEquipped ? "✓ Equipped" : "Owned") : (item.exclusive ? "🔒 Story Exclusive" : "💎 \(item.cost) pts"))
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(isOwned ? ClubTheme.accentGreen : ClubTheme.accentGold)
                            Spacer()
                            NeonPillButton(
                                title: isEquipped ? "Unequip" : (isOwned ? "Equip" : (item.exclusive ? "🔒 Locked" : "Buy • \(item.cost)")),
                                primary: !isEquipped && (!item.exclusive || isOwned),
                                height: 34
                            ) {
                                if item.exclusive && !isOwned {
                                    router.showToast("Unlock via \"The Lost Master Tape\" story hunt!")
                                } else {
                                    router.buyOrEquipCosmetic(itemId: item.id, slot: item.slot, isOwned: isOwned, isEquipped: isEquipped) {
                                        loadCosmetics()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Data Loaders

    private func loadArcade() {
        arcadeLoading = true
        router.fetchClubData("arcade:\(arcadeGenre)|\(arcadePage)|\(arcadeQuery)") { json in
            arcadeLoading = false
            var p = ArcadePagePayload()
            p.total = JSONParseHelpers.int(json, "total")
            p.totalPages = JSONParseHelpers.int(json, "totalPages", default: 1)
            p.genres = (json["genres"] as? [String]) ?? []
            let rows = json["games"] as? [[String: Any]] ?? []
            p.games = rows.map {
                ArcadeGameItem(
                    id: JSONParseHelpers.string($0, "id"),
                    title: JSONParseHelpers.string($0, "title"),
                    genre: JSONParseHelpers.string($0, "genre"),
                    img: JSONParseHelpers.string($0, "img"),
                    url: JSONParseHelpers.string($0, "url")
                )
            }
            arcadeData = p
        }
    }

    private func loadQuests() {
        questsLoading = true
        router.fetchClubData("quests") { json in
            questsLoading = false
            var q = QuestsStatusPayload()
            q.points = JSONParseHelpers.int(json, "points")
            q.streak = JSONParseHelpers.int(json, "streak")
            q.longestStreak = JSONParseHelpers.int(json, "longest_streak")
            q.checkedToday = JSONParseHelpers.bool(json, "checked_today")
            q.completedHunts = Set((json["completed_hunts"] as? [String]) ?? [])
            let rows = json["hunts"] as? [[String: Any]] ?? []
            q.hunts = rows.map {
                ScavengerHuntItem(
                    id: JSONParseHelpers.string($0, "id"),
                    name: JSONParseHelpers.string($0, "name"),
                    points: JSONParseHelpers.int($0, "points"),
                    hint: JSONParseHelpers.string($0, "hint")
                )
            }
            quests = q
        }
    }

    private func loadShopSubTab(_ sub: String) {
        if sub == "buy_points" { loadPointsStore() }
        if sub == "cosmetics" { loadCosmetics() }
    }

    private func loadPointsStore() {
        storeLoading = true
        router.fetchClubData("points_store") { json in
            storeLoading = false
            store = JSONParseHelpers.parsePointsStore(json)
        }
    }

    private func loadCosmetics() {
        cosmeticsLoading = true
        router.fetchClubData("shop") { json in
            cosmeticsLoading = false
            var c = CosmeticsShopPayload()
            c.points = JSONParseHelpers.int(json, "points")
            c.owned = Set((json["owned"] as? [String]) ?? [])
            if let eq = json["equipped"] as? [String: Any] {
                for (k, v) in eq { c.equipped[k] = "\(v)" }
            }
            let catRows = json["catalog"] as? [[String: Any]] ?? []
            c.catalog = catRows.map { r in
                CosmeticCatalogItem(
                    id: JSONParseHelpers.string(r, "id"),
                    slot: JSONParseHelpers.string(r, "slot"),
                    name: JSONParseHelpers.string(r, "name"),
                    desc: JSONParseHelpers.string(r, "desc", default: JSONParseHelpers.string(r, "description")),
                    cost: JSONParseHelpers.int(r, "cost"),
                    rarity: JSONParseHelpers.string(r, "rarity", default: "common"),
                    theme: JSONParseHelpers.string(r, "theme"),
                    fxTag: JSONParseHelpers.string(r, "fx_tag"),
                    icon: JSONParseHelpers.string(r, "icon", default: "✨"),
                    exclusive: JSONParseHelpers.bool(r, "exclusive"),
                    combos: (r["combos"] as? [String]) ?? []
                )
            }
            let comboRows = json["combos"] as? [[String: Any]] ?? []
            c.combos = comboRows.map { r in
                CosmeticComboItem(
                    id: JSONParseHelpers.string(r, "id"),
                    name: JSONParseHelpers.string(r, "name"),
                    icon: JSONParseHelpers.string(r, "icon", default: "⚡"),
                    color: JSONParseHelpers.string(r, "color", default: "#7C4DFF"),
                    tier: JSONParseHelpers.string(r, "tier"),
                    bonusPtsPct: JSONParseHelpers.int(r, "bonus_pts_pct"),
                    bonusHypePct: JSONParseHelpers.int(r, "bonus_hype_pct"),
                    visualDesc: JSONParseHelpers.string(r, "visual_desc"),
                    items: (r["items"] as? [String]) ?? []
                )
            }
            let activeRows = json["active_combos"] as? [[String: Any]] ?? []
            c.activeCombos = activeRows.map {
                (
                    id: JSONParseHelpers.string($0, "id"),
                    icon: JSONParseHelpers.string($0, "icon", default: "⚡"),
                    name: JSONParseHelpers.string($0, "name"),
                    visualDesc: JSONParseHelpers.string($0, "visual_desc")
                )
            }
            if let b = json["bonuses"] as? [String: Any] {
                c.ptsBonusPct = JSONParseHelpers.int(b, "pts_bonus_pct")
                c.hypeBonusPct = JSONParseHelpers.int(b, "hype_bonus_pct")
            }
            cosmetics = c
        }
    }
}
