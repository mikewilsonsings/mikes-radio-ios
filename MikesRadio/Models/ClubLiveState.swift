import Foundation

struct ClubLiveState: Equatable {
    var inClub: Bool = false
    var isPlaying: Bool = false
    var isMuted: Bool = false
    var nowPlaying: String = "Press ▶ to Tune In"
    var upNext: String = "--"
    var listeners: String = "--"
    var floorLabel: String = "MAIN FLOOR"
    var hypePct: String = "0%"
    var camLabel: String = "3rd"
    var thirdPerson: Bool = true
    var camZoom: Float = 1.0
    var qualityLabel: String = "GFX: High"
    var lyricsOn: Bool = false
    var spatialOn: Bool = false
    var directOn: Bool = false
    var visOn: Bool = true
    var volumePct: Int = 100
    var eqBass: Int = 0
    var eqMid: Int = 0
    var eqTreble: Int = 0
    var username: String = ""
    var clubAlias: String = ""
    var loungeOnlineCount: Int = 1
    var loungeConnected: Bool = false
    var loungeOpen: Bool = false
    var loungeMicOn: Bool = false
    var loungeCamOn: Bool = false
    var loungeVoicesMuted: Bool = false
    var loungeHandRaised: Bool = false
    var loungeQuality: Int = 360
    var interactLabel: String = ""
    var popupOpen: Bool = false
}

struct ChatMessageItem: Identifiable, Equatable {
    let id: UUID
    let sender: String
    let text: String
    let time: String
    let isSelf: Bool
    let isPrivate: Bool
    let isMod: Bool
    let targetName: String
    let senderId: String
    let targetId: String
    let avatarUrl: String

    init(
        id: UUID = UUID(),
        sender: String,
        text: String,
        time: String,
        isSelf: Bool,
        isPrivate: Bool,
        isMod: Bool,
        targetName: String = "",
        senderId: String = "",
        targetId: String = "",
        avatarUrl: String = ""
    ) {
        self.id = id
        self.sender = sender
        self.text = text
        self.time = time
        self.isSelf = isSelf
        self.isPrivate = isPrivate
        self.isMod = isMod
        self.targetName = targetName
        self.senderId = senderId
        self.targetId = targetId
        self.avatarUrl = avatarUrl
    }
}

struct DmThread: Identifiable, Equatable {
    var id: String { key }
    let key: String
    var participantId: String
    var displayName: String
    var isMod: Bool
    var avatarUrl: String
    var unreadCount: Int
    var lastTimestamp: TimeInterval
    var messages: [ChatMessageItem]
}

struct OnlineParticipant: Identifiable, Equatable {
    let id: String
    let name: String
    let avatarUrl: String
}

enum ActiveHubSheet: Identifiable, Equatable {
    case music(tab: String, uploadSubTab: String)
    case club(tab: String, barKey: String)
    case play(tab: String, gameSubTab: String, shopSubTab: String)
    case menu(tab: String)
    case dancePicker
    case liveTrivia
    case liveIcebreaker
    case npcDialogue(name: String, role: String, text: String, stationBtnLabel: String)
    case aliasEditor
    case videoReactions
    case videoControls
    case legal(docType: String)
    case salePromo
    case safariCheckout(url: URL)

    var id: String {
        switch self {
        case .music(let t, let u): return "music-\(t)-\(u)"
        case .club(let t, let b): return "club-\(t)-\(b)"
        case .play(let t, let g, let s): return "play-\(t)-\(g)-\(s)"
        case .menu(let t): return "menu-\(t)"
        case .dancePicker: return "dance"
        case .liveTrivia: return "trivia"
        case .liveIcebreaker: return "icebreaker"
        case .npcDialogue(let n, _, _, _): return "npc-\(n)"
        case .aliasEditor: return "alias"
        case .videoReactions: return "vl-react"
        case .videoControls: return "vl-ctrl"
        case .legal(let d): return "legal-\(d)"
        case .salePromo: return "sale-promo"
        case .safariCheckout(let u): return "safari-\(u.absoluteString)"
        }
    }
}
