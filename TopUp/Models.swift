import Foundation
import SwiftUI

// MARK: - TopUp: Gig Pay Tracker
// Native mirror of Dan's calculator. Entries and settings save on
// this device only (UserDefaults JSON). No sign-in, no account.

enum Mode: String, Codable { case food, driving }
enum ViewTab: String, CaseIterable { case log = "Log", periods = "Periods", weeks = "Weeks", history = "History", settings = "Settings" }
enum Region: String, Codable, CaseIterable {
    case bc = "BC", ontario = "Ontario", california = "California", seattle = "Seattle", nyc = "New York City"
    var fullName: String {
        switch self {
        case .bc: return "British Columbia"
        case .ontario: return "Ontario"
        case .california: return "California"
        case .seattle: return "Seattle"
        case .nyc: return "New York City"
        }
    }
}

struct Platform: Identifiable, Equatable {
    let id: String
    let label: String
    let short: String
    let color: Color
    let mode: Mode
    static let all: [Platform] = [
        Platform(id: "uber_eats", label: "Uber Eats", short: "Uber", color: Color(hex: 0x06c167), mode: .food),
        Platform(id: "skip", label: "SkipTheDishes", short: "Skip", color: Color(hex: 0xff7a1a), mode: .food),
        Platform(id: "doordash", label: "DoorDash", short: "DoorDash", color: Color(hex: 0xff4438), mode: .food),
        Platform(id: "instacart", label: "Instacart", short: "Instacart", color: Color(hex: 0x5cb531), mode: .food),
        Platform(id: "flex", label: "Amazon Flex", short: "Flex", color: Color(hex: 0x2fb3ec), mode: .food),
        Platform(id: "grubhub", label: "Grubhub", short: "Grubhub", color: Color(hex: 0xf63440), mode: .food),
        Platform(id: "uber_rideshare", label: "Uber (rideshare)", short: "Uber", color: Color(hex: 0xe8e8e8), mode: .driving),
        Platform(id: "lyft", label: "Lyft", short: "Lyft", color: Color(hex: 0xff00bf), mode: .driving),
    ]
    static func byId(_ id: String) -> Platform { all.first { $0.id == id } ?? all[0] }
    static func forMode(_ mode: Mode) -> [Platform] { all.filter { $0.mode == mode } }
    var isFlex: Bool { id == "flex" }
    var manualGST: Bool { ["uber_eats", "uber_rideshare", "lyft"].contains(id) }
}

extension Color {
    init(hex: UInt) {
        self.init(red: Double((hex >> 16) & 0xff) / 255,
                  green: Double((hex >> 8) & 0xff) / 255,
                  blue: Double(hex & 0xff) / 255)
    }
}

enum Theme {
    static let bg = Color(hex: 0x050607)
    static let surface = Color(hex: 0x12161a)
    static let surface2 = Color(hex: 0x1a2026)
    static let text = Color(hex: 0xf4f6f5)
    static let dim = Color(hex: 0x9aa5a1)
    static let border = Color(hex: 0x262e35)
    static let accent = Color(hex: 0x06c167)
    static let onAccent = Color(hex: 0x04150c)
    static let lime = Color(hex: 0xb6f09c)
    static let warning = Color(hex: 0xffb020)
    static let delete = Color(hex: 0xff8a80)
}

struct Entry: Identifiable, Codable, Equatable {
    var id: String = UUID().uuidString
    var platformId: String
    var kind: String // delivery | shift
    var date: String // yyyy-MM-dd
    var amountCents: Int // pay field as entered (base / transit / amount / block)
    var tipsCents: Int
    var gstCents: Int
    var totalCents: Int
    var minutes: Int
    var distanceMilli: Int // as entered x1000
    var createdAt: Double = Date().timeIntervalSince1970
    var platform: Platform { Platform.byId(platformId) }
    var baseCents: Int {
        switch platformId {
        case "uber_eats", "uber_rideshare", "lyft": return amountCents
        case "skip": return amountCents - gstCents // amount is transit pay (GST inside), tips are separate
        default: return max(0, amountCents - tipsCents - gstCents)
        }
    }
}

struct TrueUp: Codable, Equatable {
    var platformId: String
    var periodStart: String
    var minutes: Int
    var distanceMilli: Int
}

struct Settings: Codable, Equatable {
    var region: Region = .bc
    var bcHourly = 21.89
    var bcPerKm = 0.35
    var ontarioHourly = 17.95
    var californiaMinWage = 16.90
    var californiaPerMile = 0.37
    var seattlePerMinute = 0.47
    var seattlePerMile = 0.80
    var seattleMinOffer = 5.34
    var nycHourly = 22.13
    var bcDrivingPerKm = 0.45
    var seattleDrivingPerMinute = 0.70
    var seattleDrivingPerMile = 1.63
    var seattleDrivingMinTrip = 6.12
    var nycDrivingPerMinute = 0.681
    var nycDrivingPerMile = 1.283
    var gstPercent = 5.0
    var dailyTarget = 130.0
    var setAsidePercent = 12.0
    var uberAnchor = "2026-12-07"
}

struct RateInfo {
    var hourly: Double = 0
    var perDistance: Double = 0
    var perMinute: Double = 0
    var perMile: Double = 0
    var minimum: Double = 0
    var perOffer = false
    var distanceUnit = "km" // entered unit
    var label = ""
}

enum Calc {
    static func rate(settings s: Settings, mode: Mode) -> RateInfo {
        var r = RateInfo()
        switch (s.region, mode) {
        case (.bc, .food):
            r.hourly = s.bcHourly; r.perDistance = s.bcPerKm; r.distanceUnit = "km"
            r.label = "$\(fmt(s.bcHourly))/hr engaged + $\(fmt(s.bcPerKm))/km"
        case (.bc, .driving):
            r.hourly = s.bcHourly; r.perDistance = s.bcDrivingPerKm; r.distanceUnit = "km"
            r.label = "$\(fmt(s.bcHourly))/hr engaged + $\(fmt(s.bcDrivingPerKm))/km"
        case (.ontario, _):
            r.hourly = s.ontarioHourly; r.distanceUnit = "km"
            r.label = "$\(fmt(s.ontarioHourly))/hr, no per-km"
        case (.california, _):
            r.hourly = s.californiaMinWage * 1.2; r.perDistance = s.californiaPerMile; r.distanceUnit = "mi"
            r.label = "120% of $\(fmt(s.californiaMinWage)) = $\(fmt(r.hourly))/hr engaged + $\(fmt(s.californiaPerMile))/mile (USD)"
        case (.seattle, .food):
            r.perOffer = true; r.perMinute = s.seattlePerMinute; r.perMile = s.seattlePerMile
            r.minimum = s.seattleMinOffer; r.distanceUnit = "km"
            r.label = "PayUp per offer: $\(fmt(s.seattlePerMinute))/engaged min + $\(fmt(s.seattlePerMile))/engaged mile, $\(fmt(s.seattleMinOffer)) minimum (USD, city limits only)"
        case (.seattle, .driving):
            r.perOffer = true; r.perMinute = s.seattleDrivingPerMinute; r.perMile = s.seattleDrivingPerMile
            r.minimum = s.seattleDrivingMinTrip; r.distanceUnit = "mi"
            r.label = "$\(fmt(s.seattleDrivingPerMinute))/min + $\(fmt(s.seattleDrivingPerMile))/mile, $\(fmt(s.seattleDrivingMinTrip)) minimum per trip (USD)"
        case (.nyc, .food):
            r.hourly = s.nycHourly; r.distanceUnit = "km"
            r.label = "$\(fmt(s.nycHourly))/hr trip time before tips (USD)"
        case (.nyc, .driving):
            r.perOffer = true; r.perMinute = s.nycDrivingPerMinute; r.perMile = s.nycDrivingPerMile
            r.minimum = 0; r.distanceUnit = "mi"
            r.label = "TLC $\(String(format: "%.3f", s.nycDrivingPerMinute))/min + $\(String(format: "%.3f", s.nycDrivingPerMile))/mile (USD)"
        }
        return r
    }

    static func autoGST(amountCents: Int, settings s: Settings) -> Int {
        let r = s.gstPercent / 100
        guard amountCents > 0, r > 0 else { return 0 }
        return Int((Double(amountCents) / (1 + r) * r).rounded())
    }

    // nil = unknown (no basis entered)
    static func topUp(entries: [Entry], platform: Platform, settings s: Settings) -> Int? {
        if platform.isFlex { return 0 }
        let rate = rate(settings: s, mode: platform.mode)
        if rate.perOffer {
            var basis = false
            var sum = 0
            for e in entries {
                let miles = rate.distanceUnit == "km" && s.region == .seattle && platform.mode == .food
                    ? Double(e.distanceMilli) / 1000 / 1.609344
                    : Double(e.distanceMilli) / 1000
                if e.minutes > 0 || e.distanceMilli > 0 || (rate.minimum > 0 && e.kind == "delivery") { basis = true }
                let formula = Double(e.minutes) * rate.perMinute * 100 + miles * rate.perMile * 100
                let floor = e.kind == "delivery" ? max(rate.minimum * 100, formula) : formula
                sum += max(0, Int(floor.rounded()) - e.baseCents)
            }
            return basis ? sum : nil
        }
        let minutes = entries.reduce(0) { $0 + $1.minutes }
        let distance = Double(entries.reduce(0) { $0 + $1.distanceMilli }) / 1000
        guard minutes > 0 || distance > 0 else { return nil }
        let guarantee = Int((Double(minutes) / 60 * rate.hourly * 100).rounded())
            + Int((distance * rate.perDistance * 100).rounded())
        let base = entries.reduce(0) { $0 + $1.baseCents }
        return max(0, guarantee - base)
    }

    static func guarantee(entries: [Entry], platform: Platform, settings s: Settings) -> Int {
        let rate = rate(settings: s, mode: platform.mode)
        let minutes = entries.reduce(0) { $0 + $1.minutes }
        let distance = Double(entries.reduce(0) { $0 + $1.distanceMilli }) / 1000
        return Int((Double(minutes) / 60 * rate.hourly * 100).rounded())
            + Int((distance * rate.perDistance * 100).rounded())
    }

    static func trueUpTopUp(_ t: TrueUp, entries: [Entry], platform: Platform, settings s: Settings) -> Int {
        let rate = rate(settings: s, mode: platform.mode)
        let base = entries.reduce(0) { $0 + $1.baseCents }
        if rate.perOffer {
            let miles = rate.distanceUnit == "km" && s.region == .seattle && platform.mode == .food
                ? Double(t.distanceMilli) / 1000 / 1.609344
                : Double(t.distanceMilli) / 1000
            let deliveries = entries.filter { $0.kind == "delivery" }.count
            let g = max(Int((Double(deliveries) * rate.minimum * 100).rounded()),
                        Int((Double(t.minutes) * rate.perMinute * 100 + miles * rate.perMile * 100).rounded()))
            return max(0, g - base)
        }
        let g = Int((Double(t.minutes) / 60 * rate.hourly * 100).rounded())
            + Int((Double(t.distanceMilli) / 1000 * rate.perDistance * 100).rounded())
        return max(0, g - base)
    }

    static func fmt(_ v: Double) -> String { String(format: "%.2f", v) }
}

enum Dates {
    static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        return c
    }()
    static func key(_ d: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_CA")
        return f.string(from: d)
    }
    static func parse(_ s: String) -> Date {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_CA")
        return f.date(from: s) ?? Date()
    }
    static func monday(of d: Date) -> Date {
        let start = cal.startOfDay(for: d)
        let weekday = cal.component(.weekday, from: start) // 1 Sun
        let offset = (weekday + 5) % 7 // days since Monday
        return cal.date(byAdding: .day, value: -offset, to: start) ?? start
    }
    static func period(platform: Platform, settings s: Settings, on date: Date = Date()) -> (start: Date, end: Date) {
        if platform.id == "uber_eats" {
            let anchor = cal.startOfDay(for: parse(s.uberAnchor))
            let today = cal.startOfDay(for: date)
            let days = cal.dateComponents([.day], from: anchor, to: today).day ?? 0
            let periods = Int(floor(Double(days) / 14))
            let start = cal.date(byAdding: .day, value: periods * 14, to: anchor) ?? anchor
            return (start, cal.date(byAdding: .day, value: 13, to: start) ?? start)
        }
        let mon = monday(of: date)
        return (mon, cal.date(byAdding: .day, value: 6, to: mon) ?? mon)
    }
    static func short(_ d: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "MMM d"; f.locale = Locale(identifier: "en_CA")
        return f.string(from: d)
    }
    static func range(_ a: Date, _ b: Date) -> String {
        let fa = DateFormatter(); fa.dateFormat = "MMM"; fa.locale = Locale(identifier: "en_CA")
        if fa.string(from: a) == fa.string(from: b) {
            let fd = DateFormatter(); fd.dateFormat = "d"; fd.locale = Locale(identifier: "en_CA")
            return "\(short(a))–\(fd.string(from: b))"
        }
        return "\(short(a))–\(short(b))"
    }
    static func full(_ d: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "EEEE, MMM d"; f.locale = Locale(identifier: "en_CA")
        return f.string(from: d)
    }
}

func money(_ cents: Int) -> String {
    let sign = cents < 0 ? "-" : ""
    let a = abs(cents)
    return "\(sign)$\(a / 100).\(String(format: "%02d", a % 100))"
}
func hoursText(_ minutes: Int) -> String {
    if minutes == 0 { return "0 h" }
    let h = Double(minutes) / 60
    return h < 10 ? String(format: "%.2f h", h) : String(format: "%.1f h", h)
}
func distanceText(_ milli: Int, unit: String) -> String {
    let v = Double(milli) / 1000
    if v == v.rounded() { return "\(Int(v)) \(unit)" }
    return String(format: "%.1f %@", v, unit)
}

@MainActor
final class Store: ObservableObject {
    @Published var entries: [Entry] = [] { didSet { save("entries", entries) } }
    @Published var settings = Settings() { didSet { save("settings", settings) } }
    @Published var trueUps: [TrueUp] = [] { didSet { save("trueUps", trueUps) } }
    private var loading = true

    init() {
        if let e: [Entry] = load("entries") { entries = e }
        if let s: Settings = load("settings") { settings = s }
        if let t: [TrueUp] = load("trueUps") { trueUps = t }
        loading = false
    }
    private func save<T: Encodable>(_ key: String, _ value: T) {
        guard !loading, let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: "topup.\(key)")
    }
    private func load<T: Decodable>(_ key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: "topup.\(key)") else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
    func periodEntries(_ platform: Platform, on date: Date = Date()) -> [Entry] {
        let p = Dates.period(platform: platform, settings: settings, on: date)
        let lo = Dates.key(p.start), hi = Dates.key(p.end)
        return entries.filter { $0.platformId == platform.id && $0.date >= lo && $0.date <= hi }
    }
}
