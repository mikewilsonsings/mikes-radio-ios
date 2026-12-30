import SwiftUI

enum ActiveGameModal: Identifiable {
    case simpleWager(title: String, subtitle: String, cmd: String, cta: String, withVideo: Bool)
    case roulette
    case trackRace
    case shellGame
    case duckPond
    case cyberArena
    case flagshipNoWager(title: String, subtitle: String, cmd: String)
    case boardMatch(title: String, cmd: String)
    case wordle
    case bingo
    case duel

    var id: String {
        switch self {
        case .simpleWager(let t, _, let c, _, _): return "w-\(t)-\(c)"
        case .roulette: return "roulette"
        case .trackRace: return "race"
        case .shellGame: return "shell"
        case .duckPond: return "duck"
        case .cyberArena: return "cyber"
        case .flagshipNoWager(let t, _, let c): return "flag-\(t)-\(c)"
        case .boardMatch(let t, let c): return "board-\(t)-\(c)"
        case .wordle: return "wordle"
        case .bingo: return "bingo"
        case .duel: return "duel"
        }
    }
}

struct ClubGamesHubPanel: View {
    @ObservedObject var router: ClubActionRouter
    @State var subTab: String
    @Binding var activeModal: ActiveGameModal?

    @State private var aiInput: String = ""
    @State private var aiFeed: [ChatMessageItem] = []

    init(router: ClubActionRouter, initialSubTab: String = "casino", activeModal: Binding<ActiveGameModal?>) {
        self.router = router
        self._subTab = State(initialValue: initialSubTab)
        self._activeModal = activeModal
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    NeonPillButton(title: "🎰 Casino", primary: subTab == "casino", height: 34) { subTab = "casino" }
                    NeonPillButton(title: "🔫 3D & Web", primary: subTab == "arcade", height: 34) { subTab = "arcade" }
                    NeonPillButton(title: "♟️ Board & Word", primary: subTab == "board", height: 34) { subTab = "board" }
                    NeonPillButton(title: "🤖 ModBot AI", primary: subTab == "ai", height: 34) { subTab = "ai" }
                }
            }

            switch subTab {
            case "arcade": arcadeGamesTab
            case "board": boardWordTab
            case "ai": modBotAiTab
            default: casinoTab
            }
        }
    }

    private let twoCols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    private var casinoTab: some View {
        LazyVGrid(columns: twoCols, spacing: 8) {
            gameTile("🎰 Slot Machine", sub: "!slots • Live Video") {
                activeModal = .simpleWager(title: "🎰 Slot Machine", subtitle: "Spin the ModBot Reels", cmd: "!slots", cta: "🎰 SPIN SLOTS", withVideo: true)
            }
            gameTile("🎡 Roulette", sub: "!roulette • Live Video") {
                activeModal = .roulette
            }
            gameTile("🔵 Plinko", sub: "!plinko • Live Video") {
                activeModal = .simpleWager(title: "🔵 Plinko Drop", subtitle: "Drop disc for multipliers", cmd: "!plinko", cta: "🔵 DROP DISC", withVideo: true)
            }
            gameTile("🎫 Scratch-Off", sub: "!scratch • Live Video") {
                activeModal = .simpleWager(title: "🎫 Scratch-Off Ticket", subtitle: "Instant prize ticket", cmd: "!scratch", cta: "🎫 SCRATCH TICKET", withVideo: true)
            }
            gameTile("🏁 Track Race", sub: "!race • Live Video") {
                activeModal = .trackRace
            }
            gameTile("🥤 Shell Game", sub: "!shell • Live Video") {
                activeModal = .shellGame
            }
            gameTile("🎯 Prize Wheel", sub: "!wheel • Live Video") {
                activeModal = .simpleWager(title: "🎯 Prize Wheel", subtitle: "Spin the jackpot wheel", cmd: "!wheel", cta: "🎯 SPIN WHEEL", withVideo: true)
            }
            gameTile("🦆 Duck Pond", sub: "!duck • Live Video") {
                activeModal = .duckPond
            }
        }
    }

    private var arcadeGamesTab: some View {
        let actionGames: [(String, String)] = [
            ("🔨 Whack", "!whack"), ("🎳 Skeeball", "!skeeball"), ("🎯 Shoot", "!shoot"),
            ("🏹 Darts", "!darts"), ("⚽ Striker", "!striker"), ("🧸 Claw", "!claw"), ("🕹️ Pinball", "!pinball")
        ]
        let retroGames: [(String, String)] = [
            ("🔴 Simon", "!simon"), ("🧱 Tetris", "!tetris"), ("💎 Crush", "!crush"),
            ("📦 Stacker", "!stacker"), ("🐦 Flappy", "!flappy"), ("🪙 Pusher", "!pusher"),
            ("🏓 Breakout", "!breakout"), ("👾 Invaders", "!invaders"), ("🐍 Snake", "!snake")
        ]

        return VStack(alignment: .leading, spacing: 10) {
            SectionHeaderLabel(text: "3D FLAGSHIP GAMES")
            LazyVGrid(columns: twoCols, spacing: 8) {
                gameTile("🧟 SHIFT ZERO", sub: "!horror • 3D Survival") {
                    activeModal = .flagshipNoWager(title: "🧟 SHIFT ZERO", subtitle: "3D Survival Horror", cmd: "!horror")
                }
                gameTile("🔫 Cyber-Arena 3D", sub: "!fps / !dm • 3D Shooter") {
                    activeModal = .cyberArena
                }
                gameTile("⚔️ Quest 3D", sub: "!quest • 3D Adventure") {
                    activeModal = .flagshipNoWager(title: "⚔️ Quest 3D", subtitle: "3D Club Adventure", cmd: "!quest")
                }
                gameTile("🎱 3D Pool Table", sub: "Walk to Main Floor Pool") {
                    router.activeSheet = nil
                    router.walkTo(stationId: "pool", openPopup: true)
                }
            }

            SectionHeaderLabel(text: "ACTION & SKILL WEB ARCADE")
            LazyVGrid(columns: twoCols, spacing: 8) {
                ForEach(actionGames, id: \.1) { item in
                    gameTile(item.0, sub: "\(item.1) <bet>") {
                        activeModal = .simpleWager(title: item.0, subtitle: "Wager points & play in-app", cmd: item.1, cta: "🚀 Launch \(item.0)", withVideo: false)
                    }
                }
            }

            SectionHeaderLabel(text: "RETRO & PUZZLE WEB ARCADE")
            LazyVGrid(columns: twoCols, spacing: 8) {
                ForEach(retroGames, id: \.1) { item in
                    gameTile(item.0, sub: "\(item.1) <bet>") {
                        activeModal = .simpleWager(title: item.0, subtitle: "Wager points & play in-app", cmd: item.1, cta: "🚀 Launch \(item.0)", withVideo: false)
                    }
                }
            }
        }
    }

    private var boardWordTab: some View {
        let boards: [(String, String)] = [
            ("♟️ Chess", "!chess"), ("🔤 Scrabble", "!scrabble"), ("🔴 Connect 4", "!c4"),
            ("🏁 Checkers", "!checkers"), ("❌ Tic-Tac-Toe", "!ttt")
        ]
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeaderLabel(text: "BOARD & STRATEGY MATCHES")
            LazyVGrid(columns: twoCols, spacing: 8) {
                ForEach(boards, id: \.1) { b in
                    gameTile(b.0, sub: "\(b.1) bot/@user") {
                        activeModal = .boardMatch(title: b.0, cmd: b.1)
                    }
                }
            }

            SectionHeaderLabel(text: "WORD & NAVAL PUZZLES")
            LazyVGrid(columns: twoCols, spacing: 8) {
                gameTile("🟩 Lounge Wordle", sub: "!wordle • 5-letter guess") {
                    activeModal = .wordle
                }
                gameTile("🚢 Battleship Sonar", sub: "!ship <bet>") {
                    activeModal = .simpleWager(title: "🚢 Battleship Sonar", subtitle: "Naval combat in-app", cmd: "!ship", cta: "🚀 Launch Battleship", withVideo: false)
                }
                gameTile("🌐 WordSphere", sub: "!wordsphere <bet>") {
                    activeModal = .simpleWager(title: "🌐 WordSphere", subtitle: "3D Word puzzle in-app", cmd: "!wordsphere", cta: "🚀 Launch WordSphere", withVideo: false)
                }
            }
        }
    }

    private var modBotAiTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            NeonCard {
                TextField("Question, shoutout, or @user...", text: $aiInput)
                    .font(.system(size: 13.5))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(ClubTheme.bgDark)
                    .clipShape(Capsule())

                LazyVGrid(columns: twoCols, spacing: 8) {
                    NeonPillButton(title: "🤖 Ask AI (!ask)", primary: true, fullWidth: true) {
                        let q = aiInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !q.isEmpty else { router.showToast("Type a question first"); return }
                        router.sendClubChat(text: "!ask \(q)", isPrivate: false, targetId: "", targetName: "")
                        aiInput = ""
                    }
                    NeonPillButton(title: "🎱 8-Ball (!8ball)", fullWidth: true) {
                        let q = aiInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        router.sendClubChat(text: q.isEmpty ? "!8ball" : "!8ball \(q)", isPrivate: false, targetId: "", targetName: "")
                        aiInput = ""
                    }
                    NeonPillButton(title: "📖 Backstory", fullWidth: true) {
                        router.sendClubChat(text: "!backstory", isPrivate: false, targetId: "", targetName: "")
                    }
                    NeonPillButton(title: "🔥 Roast", fullWidth: true) {
                        router.sendClubChat(text: "!roast", isPrivate: false, targetId: "", targetName: "")
                    }
                    NeonPillButton(title: "📣 Shoutout", fullWidth: true) {
                        let q = aiInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !q.isEmpty else { router.showToast("Type a shoutout first"); return }
                        router.sendClubChat(text: "!shoutout \(q)", isPrivate: false, targetId: "", targetName: "")
                        aiInput = ""
                    }
                    NeonPillButton(title: "👍 Upvote Track", fullWidth: true) {
                        router.sendClubChat(text: "!like", isPrivate: false, targetId: "", targetName: "")
                    }
                }
            }

            LiveModBotFeedView(router: router, gameTitle: "ModBot AI")
        }
    }

    private func gameTile(_ title: String, sub: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(sub)
                    .font(.system(size: 10.5))
                    .foregroundColor(ClubTheme.textMuted)
                    .lineLimit(1)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ClubTheme.surfaceCard)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(ClubTheme.accentViolet.opacity(0.45), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - ModBot Shop / Lounge Perks Panel (Embedded in Play -> Shop -> Perks)

struct ModBotPerksPanelView: View {
    @ObservedObject var router: ClubActionRouter
    @State private var bannerText = ""

    private let sfxList: [(label: String, key: String)] = [
        ("📯 Airhorn", "airhorn"), ("🥁 Rimshot", "rimshot"), ("🎺 Fanfare", "fanfare"),
        ("😢 Sad", "sad"), ("🔫 Laser", "laser"), ("💰 Jackpot", "jackpot"), ("🔔 Gong", "gong")
    ]
    private let colors: [(label: String, key: String, hex: UInt32)] = [
        ("Cyan", "cyan", 0x00E5FF), ("Pink", "pink", 0xFF2E93), ("Gold", "gold", 0xFFD54F), ("Red", "red", 0xFF1744)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ModBotVideoCardView(router: router, videoHeight: 165) {
                router.openVideoLoungeWeb()
            }

            SectionHeaderLabel(text: "LIVE SOUND EFFECTS (5 PTS EACH)")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 98), spacing: 6)], spacing: 6) {
                ForEach(sfxList, id: \.key) { s in
                    NeonPillButton(title: s.label, height: 34, fullWidth: true) {
                        router.sendClubChat(text: "!sfx \(s.key)", isPrivate: false, targetId: "", targetName: "")
                    }
                }
            }

            SectionHeaderLabel(text: "HUD ACCENT COLOR (20 PTS)")
            HStack(spacing: 6) {
                ForEach(colors, id: \.key) { c in
                    NeonPillButton(title: c.label, accentBorder: Color(hex: c.hex), height: 34, fullWidth: true) {
                        router.sendClubChat(text: "!hudcolor \(c.key)", isPrivate: false, targetId: "", targetName: "")
                    }
                }
            }

            SectionHeaderLabel(text: "INSTANT PERKS")
            HStack(spacing: 8) {
                NeonPillButton(title: "🎉 Party (10 pts)", primary: true, fullWidth: true) {
                    router.sendClubChat(text: "!party", isPrivate: false, targetId: "", targetName: "")
                }
                NeonPillButton(title: "⚡ 3x Boost (20 pts)", primary: true, fullWidth: true) {
                    router.sendClubChat(text: "!boost", isPrivate: false, targetId: "", targetName: "")
                }
            }

            SectionHeaderLabel(text: "SCROLLING HUD BANNER (15 PTS)")
            HStack(spacing: 6) {
                TextField("Scrolling HUD banner text (15 pts)...", text: $bannerText)
                    .font(.system(size: 13))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 38)
                    .background(ClubTheme.surfaceCard)
                    .clipShape(Capsule())
                NeonPillButton(title: "📢 Post", primary: true, height: 38) {
                    let clean = bannerText.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !clean.isEmpty else { return }
                    router.sendClubChat(text: "!banner \(clean)", isPrivate: false, targetId: "", targetName: "")
                    bannerText = ""
                }
            }

            LiveModBotFeedView(router: router, gameTitle: "Lounge Perks")
        }
    }
}

// MARK: - Interactive Game Modal Sheet

struct GameModalSheetView: View {
    @ObservedObject var router: ClubActionRouter
    let modal: ActiveGameModal
    let onDismiss: () -> Void

    @State private var wager: Int = 5
    @State private var roulettePick: String = "red"
    @State private var rouletteNumber: String = ""
    @State private var raceLane: Int = 1
    @State private var duckPick: Int = 1
    @State private var wordleGuess: String = ""
    @State private var duelUser: String = ""
    @State private var boardOpponent: String = "bot"
    @State private var opponents: [(label: String, value: String)] = [("🤖 ModBot", "bot")]

    private let wagers = [1, 2, 3, 5, 8, 10]

    var body: some View {
        VStack(spacing: 10) {
            HubSheetHeader(title: modalTitle, subtitle: modalSubtitle, onClose: onDismiss)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if showsModBotVideo {
                        ModBotVideoCardView(router: router, videoHeight: 185) {
                            onDismiss()
                            router.openVideoLoungeWeb()
                        }
                    }

                    modalControls

                    LiveModBotFeedView(router: router, gameTitle: modalTitle, onBeforeOpenGame: onDismiss)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
        }
        .background(ClubTheme.barBg.ignoresSafeArea())
        .onAppear {
            if case .boardMatch = modal {
                router.fetchOnlineParticipants { list in
                    var opts: [(label: String, value: String)] = [(label: "🤖 ModBot", value: "bot")]
                    for p in list { opts.append((label: "👤 \(p.name)", value: "@\(p.name)")) }
                    opponents = opts
                }
            }
        }
    }

    private var showsModBotVideo: Bool {
        switch modal {
        case .simpleWager(_, _, _, _, let v): return v
        case .roulette, .trackRace, .shellGame, .duckPond: return true
        default: return false
        }
    }

    private var modalTitle: String {
        switch modal {
        case .simpleWager(let t, _, _, _, _): return t
        case .roulette: return "🎡 Live Roulette"
        case .trackRace: return "🏁 Track Race"
        case .shellGame: return "🥤 3-Cup Shell Game"
        case .duckPond: return "🦆 Duck Pond"
        case .cyberArena: return "🔫 Cyber-Arena 3D"
        case .flagshipNoWager(let t, _, _): return t
        case .boardMatch(let t, _): return t
        case .wordle: return "🟩 Lounge Wordle"
        case .bingo: return "🎵 Live Music Bingo"
        case .duel: return "⚔️ Dice Duel"
        }
    }

    private var modalSubtitle: String {
        switch modal {
        case .simpleWager(_, let s, _, _, _): return s
        case .flagshipNoWager(_, let s, _): return s
        case .roulette: return "Pick color, parity, or exact number 0–36"
        case .trackRace: return "Pick lane 1–4 and wager points"
        case .shellGame: return "Shuffle cups then pick Cup 1, 2, or 3"
        case .duckPond: return "Grab Duck #1–#6 for hidden prizes"
        case .cyberArena: return "Get Arena Link or start 3-min Deathmatch"
        case .boardMatch: return "Challenge ModBot or an online clubber"
        case .wordle: return "Start a round and submit 5-letter guesses"
        case .bingo: return "Join Live Music Bingo & view your card"
        case .duel: return "Challenge any clubber to a dice duel"
        }
    }

    private var wagerBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("WAGER AMOUNT")
                .font(.system(size: 10.5, weight: .heavy))
                .foregroundColor(ClubTheme.accentNeon)
            HStack(spacing: 6) {
                ForEach(wagers, id: \.self) { amt in
                    NeonPillButton(title: "\(amt) pt", primary: wager == amt, height: 34, fullWidth: true) {
                        wager = amt
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var modalControls: some View {
        switch modal {
        case .simpleWager(_, _, let cmd, let cta, _):
            NeonCard {
                wagerBar
                NeonPillButton(title: cta, primary: true, height: 44, fullWidth: true) {
                    send("\(cmd) \(wager)")
                }
            }

        case .roulette:
            let picks = ["red", "black", "green", "even", "odd", "low", "high"]
            NeonCard {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(picks, id: \.self) { p in
                            NeonPillButton(title: p.uppercased(), primary: roulettePick == p && rouletteNumber.isEmpty, height: 34) {
                                roulettePick = p
                                rouletteNumber = ""
                            }
                        }
                    }
                }
                TextField("Or exact number (0–36)", text: $rouletteNumber)
                    .keyboardType(.numberPad)
                    .font(.system(size: 13.5))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 38)
                    .background(ClubTheme.bgDark)
                    .clipShape(Capsule())
                wagerBar
                NeonPillButton(title: "🎡 SPIN ROULETTE", primary: true, height: 44, fullWidth: true) {
                    let cleanNum = rouletteNumber.trimmingCharacters(in: .whitespacesAndNewlines)
                    let choice: String
                    if let n = Int(cleanNum), (0...36).contains(n) {
                        choice = "\(n)"
                    } else {
                        choice = roulettePick
                    }
                    send("!roulette \(choice) \(wager)")
                }
            }

        case .trackRace:
            let lanes = [(1, "1 Vinyl"), (2, "2 Synth"), (3, "3 Punk"), (4, "4 Disco")]
            NeonCard {
                HStack(spacing: 6) {
                    ForEach(lanes, id: \.0) { l in
                        NeonPillButton(title: l.1, primary: raceLane == l.0, height: 36, fullWidth: true) {
                            raceLane = l.0
                        }
                    }
                }
                wagerBar
                NeonPillButton(title: "🏁 START TRACK RACE", primary: true, height: 44, fullWidth: true) {
                    send("!race \(raceLane) \(wager)")
                }
            }

        case .shellGame:
            NeonCard {
                wagerBar
                NeonPillButton(title: "🥤 SHUFFLE CUPS (!shell)", primary: true, height: 42, fullWidth: true) {
                    send("!shell \(wager)")
                }
                HStack(spacing: 8) {
                    NeonPillButton(title: "🥤 Cup 1", fullWidth: true) { send("1") }
                    NeonPillButton(title: "🥤 Cup 2", fullWidth: true) { send("2") }
                    NeonPillButton(title: "🥤 Cup 3", fullWidth: true) { send("3") }
                }
            }

        case .duckPond:
            NeonCard {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    ForEach(1...6, id: \.self) { d in
                        NeonPillButton(title: "🦆 #\(d)", primary: duckPick == d, height: 36, fullWidth: true) {
                            duckPick = d
                        }
                    }
                }
                wagerBar
                NeonPillButton(title: "🦆 GRAB DUCK", primary: true, height: 44, fullWidth: true) {
                    send("!duck \(duckPick) \(wager)")
                }
            }

        case .cyberArena:
            NeonCard {
                NeonPillButton(title: "🔫 Get Arena Link (!fps)", primary: true, height: 42, fullWidth: true) { send("!fps") }
                NeonPillButton(title: "⚔️ Start 3m Deathmatch (!dm)", height: 42, fullWidth: true) { send("!dm") }
            }

        case .flagshipNoWager(let title, _, let cmd):
            NeonCard {
                NeonPillButton(title: "🚀 Launch \(title)", primary: true, height: 44, fullWidth: true) { send(cmd) }
            }

        case .boardMatch(_, let cmd):
            NeonCard {
                Text("SELECT OPPONENT")
                    .font(.system(size: 10.5, weight: .heavy))
                    .foregroundColor(ClubTheme.accentNeon)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(opponents, id: \.value) { op in
                            NeonPillButton(title: op.label, primary: boardOpponent == op.value, height: 34) {
                                boardOpponent = op.value
                            }
                        }
                    }
                }
                wagerBar
                NeonPillButton(title: "▶ START MATCH", primary: true, height: 44, fullWidth: true) {
                    send("\(cmd) \(boardOpponent) \(wager)")
                }
            }

        case .wordle:
            NeonCard {
                NeonPillButton(title: "🟩 Start New Wordle (!wordle)", primary: true, height: 42, fullWidth: true) {
                    send("!wordle")
                }
                HStack(spacing: 6) {
                    TextField("5-letter word (e.g. AUDIO)", text: $wordleGuess)
                        .textInputAutocapitalization(.characters)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 40)
                        .background(ClubTheme.bgDark)
                        .clipShape(Capsule())
                    NeonPillButton(title: "Guess ➤", primary: true, height: 40) {
                        let clean = wordleGuess.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                        guard clean.count == 5, clean.allSatisfy(\.isLetter) else {
                            router.showToast("Enter a valid 5-letter word")
                            return
                        }
                        send(clean)
                        wordleGuess = ""
                    }
                }
            }

        case .bingo:
            NeonCard {
                HStack(spacing: 8) {
                    NeonPillButton(title: "🎵 Join (!bingo)", primary: true, fullWidth: true) { send("!bingo") }
                    NeonPillButton(title: "🃏 My Card (!card)", fullWidth: true) { send("!card") }
                }
            }

        case .duel:
            NeonCard {
                TextField("Username to challenge...", text: $duelUser)
                    .font(.system(size: 13.5))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(ClubTheme.bgDark)
                    .clipShape(Capsule())
                HStack(spacing: 8) {
                    NeonPillButton(title: "⚔️ Challenge (!duel)", primary: true, fullWidth: true) {
                        let target = duelUser.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !target.isEmpty else { router.showToast("Enter a username"); return }
                        send("!duel \(target)")
                    }
                    NeonPillButton(title: "✅ Accept (!accept)", fullWidth: true) { send("!accept") }
                }
            }
        }
    }

    private func send(_ cmd: String) {
        router.sendClubChat(text: cmd, isPrivate: false, targetId: "", targetName: "")
    }
}

// MARK: - Live ModBot Text Feed & Dynamic Game URL Detector

struct LiveModBotFeedView: View {
    @ObservedObject var router: ClubActionRouter
    let gameTitle: String
    var onBeforeOpenGame: (() -> Void)? = nil

    @State private var lines: [ChatMessageItem] = []
    @State private var detectedUrl: String?

    private static let urlRegex = try! NSRegularExpression(pattern: #"https?://[^\s<>"'\)]+"#)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let urlStr = detectedUrl {
                NeonPillButton(title: "▶ OPEN \(gameTitle.uppercased()) NOW", primary: true, height: 44, fullWidth: true) {
                    onBeforeOpenGame?()
                    router.openInAppGameUrl(title: gameTitle, urlString: urlStr)
                }
            }

            NeonCard {
                Text("LIVE MODBOT FEED")
                    .font(.system(size: 10.5, weight: .heavy))
                    .foregroundColor(ClubTheme.accentNeon)
                if lines.isEmpty {
                    Text("Tap a command above — ModBot results and game links appear here live!")
                        .font(.system(size: 12))
                        .foregroundColor(ClubTheme.textMuted)
                } else {
                    ForEach(lines) { item in
                        HStack(alignment: .top, spacing: 6) {
                            Text(item.isPrivate ? "DM • \(item.sender):" : "\(item.sender):")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(item.isPrivate ? ClubTheme.accentGold : (item.isSelf ? .white : ClubTheme.accentNeon))
                            Text(item.text)
                                .font(.system(size: 12))
                                .foregroundColor(ClubTheme.textMain)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
        .onChange(of: router.latestGameFeedMessage) { msg in
            guard let msg else { return }
            lines.insert(msg, at: 0)
            if lines.count > 10 { lines = Array(lines.prefix(10)) }
            let ns = msg.text as NSString
            if let match = Self.urlRegex.firstMatch(in: msg.text, range: NSRange(location: 0, length: ns.length)) {
                detectedUrl = ns.substring(with: match.range)
            }
        }
    }
}
