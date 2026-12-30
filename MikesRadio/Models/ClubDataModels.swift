import Foundation

struct SongRequestTrack: Identifiable {
    let id: String
    let requestUrl: String
    let title: String
    let artist: String
}

struct OnDemandTrack: Identifiable {
    let id: String
    let title: String
    let artist: String
}

struct QueueHistoryTrack: Identifiable {
    let id = UUID()
    let title: String
    let artist: String
}

struct QueueLyricsPayload {
    var upNext: String = "--"
    var history: [QueueHistoryTrack] = []
    var lyrics: String = ""
}

struct ClubBookItem: Identifiable {
    var id: String { asin.isEmpty ? title : asin }
    let asin: String
    let title: String
    let url: String
    let img: String
}

struct ArcadeGameItem: Identifiable {
    let id: String
    let title: String
    let genre: String
    let img: String
    let url: String
}

struct ArcadePagePayload {
    var total: Int = 0
    var totalPages: Int = 1
    var genres: [String] = []
    var games: [ArcadeGameItem] = []
}

struct ScavengerHuntItem: Identifiable {
    let id: String
    let name: String
    let points: Int
    let hint: String
}

struct QuestsStatusPayload {
    var points: Int = 0
    var streak: Int = 0
    var longestStreak: Int = 0
    var checkedToday: Bool = false
    var completedHunts: Set<String> = []
    var hunts: [ScavengerHuntItem] = []
}

struct CosmeticCatalogItem: Identifiable {
    let id: String
    let slot: String
    let name: String
    let desc: String
    let cost: Int
    let rarity: String
    let theme: String
    let fxTag: String
    let icon: String
    let exclusive: Bool
    let combos: [String]
}

struct CosmeticComboItem: Identifiable {
    let id: String
    let name: String
    let icon: String
    let color: String
    let tier: String
    let bonusPtsPct: Int
    let bonusHypePct: Int
    let visualDesc: String
    let items: [String]
}

struct CosmeticsShopPayload {
    var points: Int = 0
    var owned: Set<String> = []
    var equipped: [String: String] = [:]
    var catalog: [CosmeticCatalogItem] = []
    var combos: [CosmeticComboItem] = []
    var activeCombos: [(id: String, icon: String, name: String, visualDesc: String)] = []
    var ptsBonusPct: Int = 0
    var hypeBonusPct: Int = 0
}

struct PointsBundleItem: Identifiable {
    let id: String
    let icon: String
    let name: String
    let badge: String
    let points: Int
    let desc: String
    let basePriceFormatted: String
    let finalPriceFormatted: String
    let priceDecimal: String
    let onSale: Bool
    let discountPct: Int
    let highlight: Bool
}

struct PointsOrderItem: Identifiable {
    let id = UUID()
    let bundleName: String
    let pointsAwarded: Int
    let discountPct: Int
    let paymentMode: String
    let finalPriceFormatted: String
}

struct ActiveSaleInfo {
    let name: String
    let discountPct: Int
    let tagline: String
    let endsAt: String
    let remainingSec: Int
}

struct NextSaleInfo {
    let name: String
    let discountPct: Int
    let startsLabel: String
    let daysUntil: Int
}

struct PointsStorePayload {
    var ok: Bool = false
    var points: Int = 0
    var stripeCheckoutEnabled: Bool = false
    var stripeLiveMode: Bool = false
    var activeSale: ActiveSaleInfo?
    var nextSale: NextSaleInfo?
    var bundles: [PointsBundleItem] = []
    var recentOrders: [PointsOrderItem] = []
}

struct MyUploadItem: Identifiable {
    let id: String
    let title: String
    let meta: String
}

struct CommunityVinylItem: Identifiable {
    let id = UUID()
    let title: String
    let uploader: String
    let url: String
}

struct TriviaActiveRound {
    let id: String
    let source: String
    let category: String
    let jackpot: Int
    let question: String
    let choices: [String: String]
    let expiresAt: Double
}

struct TriviaLastResult {
    let reason: String
    let winner: String
    let expiresAt: Double
}

struct TriviaLivePayload {
    var active: TriviaActiveRound?
    var lastResult: TriviaLastResult?
    var myChoice: String = ""
    var myOutcome: String = ""
    var outcomeMsg: String = ""
    var jackpotPool: Int = 15
    var remSec: Int = 0
}

struct IcebreakerActiveRound {
    let id: String
    let source: String
    let category: String
    let prompt: String
    let choices: [String: String]
    let counts: [String: Int]
    let expiresAt: Double
}

struct IcebreakerLastResult {
    let prompt: String
    let choices: [String: String]
    let counts: [String: Int]
    let totalVotes: Int
    let expiresAt: Double
}

struct IcebreakerLivePayload {
    var active: IcebreakerActiveRound?
    var lastResult: IcebreakerLastResult?
    var myChoice: String = ""
    var triggering: Bool = false
    var remSec: Int = 0
}

struct DanceClipItem: Identifiable {
    let id: Int
    let name: String
}

enum JSONParseHelpers {
    static func parseDict(_ jsonStr: String) -> [String: Any] {
        guard let data = jsonStr.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        return obj
    }

    static func string(_ dict: [String: Any], _ key: String, default fallback: String = "") -> String {
        if let s = dict[key] as? String { return s }
        if let n = dict[key] as? NSNumber { return n.stringValue }
        return fallback
    }

    static func int(_ dict: [String: Any], _ key: String, default fallback: Int = 0) -> Int {
        if let i = dict[key] as? Int { return i }
        if let d = dict[key] as? Double { return Int(d) }
        if let s = dict[key] as? String, let i = Int(s) { return i }
        return fallback
    }

    static func double(_ dict: [String: Any], _ key: String, default fallback: Double = 0) -> Double {
        if let d = dict[key] as? Double { return d }
        if let i = dict[key] as? Int { return Double(i) }
        if let s = dict[key] as? String, let d = Double(s) { return d }
        return fallback
    }

    static func bool(_ dict: [String: Any], _ key: String, default fallback: Bool = false) -> Bool {
        if let b = dict[key] as? Bool { return b }
        if let i = dict[key] as? Int { return i != 0 }
        if let s = dict[key] as? String {
            return s.lowercased() == "true" || s == "1"
        }
        return fallback
    }

    static func parsePointsStore(_ j: [String: Any]) -> PointsStorePayload {
        var p = PointsStorePayload()
        p.ok = bool(j, "ok")
        p.points = int(j, "points")
        if let sc = j["stripe_checkout"] as? [String: Any] {
            p.stripeCheckoutEnabled = bool(sc, "enabled")
            p.stripeLiveMode = bool(sc, "live_mode")
        }
        if let sale = j["active_sale"] as? [String: Any], int(sale, "discount_pct") > 0 {
            p.activeSale = ActiveSaleInfo(
                name: string(sale, "name", default: "Club Sale"),
                discountPct: int(sale, "discount_pct"),
                tagline: string(sale, "tagline"),
                endsAt: string(sale, "ends_at"),
                remainingSec: int(sale, "remaining_sec")
            )
        }
        if let next = j["next_sale"] as? [String: Any], !string(next, "name").isEmpty {
            p.nextSale = NextSaleInfo(
                name: string(next, "name"),
                discountPct: int(next, "discount_pct"),
                startsLabel: string(next, "starts_label"),
                daysUntil: int(next, "days_until")
            )
        }
        if let arr = j["bundles"] as? [[String: Any]] {
            p.bundles = arr.map { b in
                PointsBundleItem(
                    id: string(b, "id"),
                    icon: string(b, "icon", default: "💎"),
                    name: string(b, "name", default: "Points Bundle"),
                    badge: string(b, "badge"),
                    points: int(b, "points"),
                    desc: string(b, "desc"),
                    basePriceFormatted: string(b, "base_price_formatted"),
                    finalPriceFormatted: string(b, "final_price_formatted", default: "$4.99"),
                    priceDecimal: string(b, "price_decimal", default: "4.99"),
                    onSale: bool(b, "on_sale"),
                    discountPct: int(b, "discount_pct"),
                    highlight: bool(b, "highlight")
                )
            }
        }
        if let orders = j["recent_orders"] as? [[String: Any]] {
            p.recentOrders = orders.prefix(5).map { o in
                PointsOrderItem(
                    bundleName: string(o, "bundle_name", default: "Points Bundle"),
                    pointsAwarded: int(o, "points_awarded"),
                    discountPct: int(o, "discount_pct"),
                    paymentMode: string(o, "payment_mode", default: "stripe"),
                    finalPriceFormatted: string(o, "final_price_formatted")
                )
            }
        }
        return p
    }

    static func parseTrivia(_ j: [String: Any]) -> TriviaLivePayload {
        var payload = TriviaLivePayload()
        payload.myChoice = string(j, "myChoice")
        payload.myOutcome = string(j, "myOutcome")
        payload.outcomeMsg = string(j, "outcomeMsg")
        payload.jackpotPool = int(j, "jackpotPool", default: 15)
        payload.remSec = int(j, "remSec")
        if let a = j["active"] as? [String: Any], !string(a, "id").isEmpty {
            let rawChoices = a["choices"] as? [String: Any] ?? [:]
            var map: [String: String] = [:]
            for (k, v) in rawChoices { map[k] = "\(v)" }
            payload.active = TriviaActiveRound(
                id: string(a, "id"),
                source: string(a, "source", default: "club"),
                category: string(a, "category", default: "Music Trivia"),
                jackpot: int(a, "jackpot", default: payload.jackpotPool),
                question: string(a, "question"),
                choices: map,
                expiresAt: double(a, "expiresAt")
            )
        }
        if let lr = j["lastResult"] as? [String: Any], !lr.isEmpty {
            payload.lastResult = TriviaLastResult(
                reason: string(lr, "reason"),
                winner: string(lr, "winner"),
                expiresAt: double(lr, "expiresAt")
            )
        }
        return payload
    }

    static func parseIcebreaker(_ j: [String: Any]) -> IcebreakerLivePayload {
        var payload = IcebreakerLivePayload()
        payload.myChoice = string(j, "myChoice")
        payload.triggering = bool(j, "triggering")
        payload.remSec = int(j, "remSec")
        if let a = j["active"] as? [String: Any], !string(a, "id").isEmpty {
            let rawChoices = a["choices"] as? [String: Any] ?? [:]
            let rawCounts = a["counts"] as? [String: Any] ?? [:]
            var cMap: [String: String] = [:]
            var nMap: [String: Int] = [:]
            for (k, v) in rawChoices { cMap[k] = "\(v)" }
            for (k, v) in rawCounts { nMap[k] = (v as? Int) ?? Int("\(v)") ?? 0 }
            payload.active = IcebreakerActiveRound(
                id: string(a, "id"),
                source: string(a, "source", default: "modbot"),
                category: string(a, "category", default: "Club Icebreaker"),
                prompt: string(a, "prompt"),
                choices: cMap,
                counts: nMap,
                expiresAt: double(a, "expiresAt")
            )
        }
        if let lr = j["lastResult"] as? [String: Any], !lr.isEmpty {
            let rawChoices = lr["choices"] as? [String: Any] ?? [:]
            let rawCounts = lr["counts"] as? [String: Any] ?? [:]
            var cMap: [String: String] = [:]
            var nMap: [String: Int] = [:]
            for (k, v) in rawChoices { cMap[k] = "\(v)" }
            for (k, v) in rawCounts { nMap[k] = (v as? Int) ?? Int("\(v)") ?? 0 }
            payload.lastResult = IcebreakerLastResult(
                prompt: string(lr, "prompt"),
                choices: cMap,
                counts: nMap,
                totalVotes: int(lr, "totalVotes"),
                expiresAt: double(lr, "expiresAt")
            )
        }
        return payload
    }
}
