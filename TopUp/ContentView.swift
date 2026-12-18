import SwiftUI
import UIKit

struct ContentView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var purchases: PurchaseManager
    @State private var tab: ViewTab = .log
    @State private var mode: Mode = .food
    @State private var platformId = "uber_eats"
    @State private var lastFood = "uber_eats"
    @State private var lastDriving = "uber_rideshare"
    @State private var toast: Toast?
    @State private var editState: EditState?
    @State private var adFailed = false

    var platform: Platform { Platform.byId(platformId) }

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                if tab == .log {
                    LogView(mode: $mode, platformId: $platformId, tab: $tab,
                            toast: $toast, editState: $editState,
                            switchMode: switchMode)
                } else {
                    ScrollView {
                        VStack(spacing: 12) {
                            header(slim: false)
                            modeToggle
                            tabBar
                            switch tab {
                            case .periods: PeriodsView(mode: mode, toast: $toast)
                            case .weeks: WeeksView(mode: mode, toast: $toast, startEdit: startEdit)
                            case .history: HistoryView(mode: mode, toast: $toast, startEdit: startEdit)
                            case .settings: SettingsView(toast: $toast)
                            case .log: EmptyView()
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 16)
                    }
                }
                if !purchases.unlocked && !adFailed {
                    AdBannerView(loadFailed: $adFailed)
                        .frame(height: 50)
                        .frame(maxWidth: .infinity)
                        .background(Theme.surface)
                }
            }
            if let toast {
                ToastView(toast: toast) { self.toast = nil }
                    .padding(.bottom, purchases.unlocked ? 24 : 74)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .foregroundStyle(Theme.text)
        .preferredColorScheme(.dark)
        .onChange(of: toast?.id) { _ in
            guard toast != nil else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 7) { toast = nil }
        }
    }

    func switchMode(_ newMode: Mode) {
        if mode == .food { lastFood = platformId } else { lastDriving = platformId }
        mode = newMode
        platformId = newMode == .food ? lastFood : lastDriving
        editState = nil
    }
    func startEdit(_ entry: Entry, origin: ViewTab) {
        mode = entry.platform.mode
        platformId = entry.platformId
        editState = EditState(entry: entry, origin: origin)
        tab = .log
    }

    // MARK: Header + tabs (shared)
    @ViewBuilder func header(slim: Bool) -> some View {
        HeaderView(mode: mode, platform: platform, slim: slim)
    }
    var modeToggle: some View {
        HStack(spacing: 4) {
            ForEach([Mode.food, Mode.driving], id: \.self) { m in
                Button(m == .food ? "Food" : "Driving") { switchMode(m) }
                    .font(.system(size: 14, weight: mode == m ? .bold : .regular))
                    .foregroundStyle(mode == m ? Theme.onAccent : Theme.dim)
                    .frame(maxWidth: .infinity).frame(height: 36)
                    .background(mode == m ? Theme.accent : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(4)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
    var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(ViewTab.allCases, id: \.self) { t in
                Button(t.rawValue) {
                    if t != .log { editState = nil }
                    tab = t
                }
                .font(.system(size: 14, weight: tab == t ? .semibold : .regular))
                .foregroundStyle(tab == t ? .white : Theme.dim)
                .frame(maxWidth: .infinity).frame(height: 36)
                .background(tab == t ? Theme.surface2 : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(4)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct Toast: Equatable {
    var id = UUID()
    var message: String
    var undo: (() -> Void)?
    static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
}
struct ToastView: View {
    var toast: Toast
    var dismiss: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Text(toast.message).font(.system(size: 14))
            if let undo = toast.undo {
                Button("Undo") { undo(); dismiss() }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.lime)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            Button("×") { dismiss() }.foregroundStyle(Theme.dim)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(Theme.surface2)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 16)
    }
}

struct EditState: Equatable {
    var entry: Entry
    var origin: ViewTab
}

// MARK: - Header totals
struct HeaderView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var purchases: PurchaseManager
    var mode: Mode
    var platform: Platform
    var slim: Bool

    var body: some View {
        let platforms = Platform.forMode(mode)
        var pay = 0, topUps = 0, gst = 0, unknown = false
        for p in platforms {
            let es = store.periodEntries(p)
            pay += es.reduce(0) { $0 + $1.totalCents }
            gst += es.reduce(0) { $0 + $1.gstCents }
            if !es.isEmpty {
                if let t = Calc.topUp(entries: es, platform: p, settings: store.settings) { topUps += t }
                else { unknown = true }
            }
        }
        let selEntries = store.periodEntries(platform)
        let selPay = selEntries.reduce(0) { $0 + $1.totalCents }
        let selTop = Calc.topUp(entries: selEntries, platform: platform, settings: store.settings)
        let period = Dates.period(platform: platform, settings: store.settings)
        let todayKey = Dates.key(Date())
        let todayBase = store.entries
            .filter { $0.date == todayKey && $0.platform.mode == mode }
            .reduce(0) { $0 + $1.baseCents }
        let targetCents = Int(store.settings.dailyTarget * 100)
        let progress = targetCents > 0 ? min(1, Double(todayBase) / Double(targetCents)) : 0
        let setAside = Int((Double(pay - gst) * store.settings.setAsidePercent / 100).rounded())
        let uberPeriod = Dates.period(platform: Platform.byId("uber_eats"), settings: store.settings)
        let week = Dates.period(platform: Platform.byId("skip"), settings: store.settings)

        return VStack(alignment: .leading, spacing: slim ? 2 : 4) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(mode == .food ? "All apps total" : "Driving total")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.dim)
                    HStack(spacing: 4) {
                        Text(money(pay + topUps))
                            .font(.system(size: slim ? 28 : 32, weight: .bold, design: .monospaced))
                        if unknown { Text("+ ?").foregroundStyle(Theme.dim) }
                    }
                    HStack(spacing: 4) {
                        Text("\(mode == .food ? "all apps pay" : "driving pay") \(money(pay)) +")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        Text("top-ups \(money(topUps))\(unknown ? " + ?" : "")")
                            .font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.lime)
                    }
                    HStack(spacing: 6) {
                        Circle().fill(platform.color).frame(width: 8, height: 8)
                        Text(selectedLine(selPay: selPay, selTop: selTop, period: period))
                            .font(.system(size: 12, design: .monospaced))
                    }
                }
                Spacer()
                if slim {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("Today base").font(.system(size: 11)).foregroundStyle(Theme.dim)
                        Text(money(todayBase))
                            .font(.system(size: 16, weight: .bold, design: .monospaced))
                    }
                }
            }
            if !slim {
                Text(mode == .food
                     ? "That's every app together: Uber on its 2-week period (\(Dates.range(uberPeriod.start, uberPeriod.end))), Skip, DoorDash, Instacart, Flex and Grubhub Mon–Sun (\(Dates.range(week.start, week.end))). The top-ups above are all apps added up, not just Uber."
                     : "Uber (rideshare) and Lyft together, Mon–Sun (\(Dates.range(week.start, week.end))).")
                    .font(.system(size: 12)).foregroundStyle(Theme.dim)
                Text("Today base \(money(todayBase))")
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
            }
            HStack(spacing: 12) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3).fill(Theme.surface2)
                        RoundedRectangle(cornerRadius: 3).fill(Theme.accent)
                            .frame(width: geo.size.width * progress)
                    }
                }
                .frame(height: 4)
                if purchases.unlocked {
                    Text("GST owing \(money(gst)) · Set aside \(trimNum(store.settings.setAsidePercent))% \(money(setAside))")
                        .font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.dim)
                        .lineLimit(1).fixedSize()
                } else {
                    Text("GST owing \(money(gst))")
                        .font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.dim)
                        .lineLimit(1).fixedSize()
                }
            }
            if unknown {
                let names = platforms.filter {
                    let es = store.periodEntries($0)
                    return !es.isEmpty && Calc.topUp(entries: es, platform: $0, settings: store.settings) == nil
                }.map(\.short).joined(separator: ", ")
                let unit = Calc.rate(settings: store.settings, mode: mode).distanceUnit
                Text("Add engaged time (minutes or start–stop) or \(unit) on \(names) to estimate that top-up")
                    .font(.system(size: 12)).foregroundStyle(Theme.dim)
            }
        }
    }
    func selectedLine(selPay: Int, selTop: Int?, period: (start: Date, end: Date)) -> String {
        let range = Dates.range(period.start, period.end)
        let total = selPay + (selTop ?? 0)
        var line = platform.id == "uber_eats"
            ? "\(platform.short) period total · \(range) \(money(total))"
            : "\(platform.short) this week total · \(range) \(money(total))"
        if platform.isFlex { line += " · no top-up" }
        else if selTop == nil && !store.periodEntries(platform).isEmpty { line += " + ?" }
        if !slim && !platform.isFlex {
            line += " · pay \(money(selPay)) + top-ups \(money(selTop ?? 0))"
        }
        return line
    }
}
func trimNum(_ v: Double) -> String {
    v == v.rounded() ? String(Int(v)) : String(v)
}
