import SwiftUI

struct EntryRow: View {
    @EnvironmentObject var store: Store
    var entry: Entry
    @Binding var toast: Toast?
    var startEdit: (Entry) -> Void
    var body: some View {
        let p = entry.platform
        let rate = Calc.rate(settings: store.settings, mode: p.mode)
        let addsUp = entry.baseCents + entry.tipsCents + entry.gstCents == entry.totalCents
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3).fill(p.color).frame(width: 6, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 0) {
                    Text(p.label).font(.system(size: 14, weight: .semibold))
                        .lineLimit(1).minimumScaleFactor(0.65)
                    Text(entry.kind == "shift" ? " · shift totals" : (p.mode == .food ? " · delivery" : " · trip"))
                        .font(.system(size: 14)).foregroundStyle(Theme.dim)
                        .lineLimit(1).minimumScaleFactor(0.65)
                }
                Text(detail(rate: rate)).font(.system(size: 12)).foregroundStyle(Theme.dim)
                if !addsUp {
                    Text("· doesn't add up, tap Edit")
                        .font(.system(size: 12)).foregroundStyle(Theme.warning)
                }
            }
            Spacer()
            Text(money(entry.totalCents))
                .font(.system(size: 18, weight: .bold, design: .monospaced))
            VStack(spacing: 6) {
                Button("Edit") { startEdit(entry) }
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Theme.surface2).clipShape(RoundedRectangle(cornerRadius: 8))
                Button("Delete") {
                    let deleted = entry
                    store.entries.removeAll { $0.id == entry.id }
                    toast = Toast(message: "Deleted \(p.label) \(money(entry.totalCents)).", undo: { [weak store] in
                        store?.entries.append(deleted)
                    })
                }
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.delete)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Theme.surface2).clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(12)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
    func detail(rate: RateInfo) -> String {
        var parts = ["base \(money(entry.baseCents))"]
        if !entry.platform.isFlex { parts.append("tips \(money(entry.tipsCents))") }
        parts.append("GST \(money(entry.gstCents))")
        if entry.minutes > 0 { parts.append(hoursText(entry.minutes)) }
        if entry.distanceMilli > 0 { parts.append(distanceText(entry.distanceMilli, unit: rate.distanceUnit)) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Periods
struct PeriodsView: View {
    @EnvironmentObject var store: Store
    var mode: Mode
    @Binding var toast: Toast?
    var body: some View {
        let rate = Calc.rate(settings: store.settings, mode: mode)
        VStack(alignment: .leading, spacing: 12) {
            Text("\(store.settings.region.fullName): \(rate.label). Tips and GST never count toward the minimum.")
                .font(.system(size: 13)).foregroundStyle(Theme.dim)
            ForEach(Platform.forMode(mode)) { p in
                PeriodCard(platform: p, toast: $toast)
            }
        }
    }
}

struct PeriodCard: View {
    @EnvironmentObject var store: Store
    var platform: Platform
    @Binding var toast: Toast?
    @State private var statementOpen = false
    @State private var stmtHours = ""
    @State private var stmtDistance = ""

    var body: some View {
        let period = Dates.period(platform: platform, settings: store.settings)
        let entries = store.periodEntries(platform)
        let rate = Calc.rate(settings: store.settings, mode: platform.mode)
        let length = platform.id == "uber_eats" ? 14 : 7
        let day = (Dates.cal.dateComponents([.day], from: period.start, to: Dates.cal.startOfDay(for: Date())).day ?? 0) + 1
        let left = length - day
        let total = entries.reduce(0) { $0 + $1.totalCents }
        let base = entries.reduce(0) { $0 + $1.baseCents }
        let tips = entries.reduce(0) { $0 + $1.tipsCents }
        let gst = entries.reduce(0) { $0 + $1.gstCents }
        let minutes = entries.reduce(0) { $0 + $1.minutes }
        let distanceMilli = entries.reduce(0) { $0 + $1.distanceMilli }
        let topUp = Calc.topUp(entries: entries, platform: platform, settings: store.settings)
        let savedTrueUp = store.trueUps.first {
            $0.platformId == platform.id && $0.periodStart == Dates.key(period.start)
        }

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(platform.label)
                    .font(.system(size: 18, weight: .bold)).foregroundStyle(platform.color)
                Spacer()
                Text("\(Dates.short(period.start))–\(Dates.short(period.end)) · day \(day) of \(length)\(left == 0 ? " · last day" : " · \(left) left")")
                    .font(.system(size: 12)).foregroundStyle(Theme.dim)
            }
            ForEach(paydayRows(period: period), id: \.0) { row in
                HStack(alignment: .top, spacing: 8) {
                    Text(row.0).font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.dim).frame(width: 112, alignment: .leading)
                    Text(row.1).font(.system(size: 12))
                }
            }
            if entries.isEmpty {
                Text("Nothing logged this period yet.")
                    .font(.system(size: 13)).foregroundStyle(Theme.dim)
            } else {
                row("Total", money(total), strong: true)
                row("Base (no tips/GST)", money(base))
                row("Tips", money(tips))
                row("GST owing", money(gst))
                if !platform.isFlex {
                    row("Engaged time", minutes > 0 ? hoursText(minutes) : "not entered")
                    row(rate.distanceUnit == "km" ? "Kilometres" : "Miles",
                        distanceText(distanceMilli, unit: rate.distanceUnit))
                    if rate.perDistance > 0 {
                        let allowance = Int((Double(distanceMilli) / 1000 * rate.perDistance * 100).rounded())
                        row("Distance allowance expected", money(allowance))
                    }
                    if rate.perOffer && rate.perMile > 0 {
                        let miles = rate.distanceUnit == "km" && store.settings.region == .seattle && platform.mode == .food
                            ? Double(distanceMilli) / 1000 / 1.609344
                            : Double(distanceMilli) / 1000
                        row("Distance allowance expected",
                            money(Int((miles * rate.perMile * 100).rounded())))
                    }
                }
            }
            Divider().overlay(Theme.border)
            if platform.isFlex {
                Text("No top-up and no per-km on Flex. The GST above is already inside the block pay, backed out for you.")
                    .font(.system(size: 13)).foregroundStyle(Theme.dim)
            } else if entries.isEmpty || topUp == nil {
                Text("Expected top-up: add engaged time (minutes, or start and stop times) or \(rate.distanceUnit) to an entry and this fills in. Pay alone can't tell you the top-up.")
                    .font(.system(size: 13)).foregroundStyle(Theme.dim)
            } else if let topUp {
                HStack {
                    Text("Expected top-up so far").font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Text(money(topUp))
                        .font(.system(size: 24, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.lime)
                }
                Text(explanation(rate: rate, minutes: minutes, distanceMilli: distanceMilli, base: base))
                    .font(.system(size: 12)).foregroundStyle(Theme.dim)
                if platform.id == "skip" {
                    Text("The Skip top-up comes with the weekly pay, not as a separate payment.")
                        .font(.system(size: 12)).foregroundStyle(Theme.dim)
                }
            }
            if !platform.isFlex {
                trueUpSection(period: period, entries: entries, rate: rate,
                              saved: savedTrueUp, topUp: topUp)
            }
        }
        .padding(16)
        .background(Theme.surface)
        .overlay(alignment: .top) { Rectangle().fill(platform.color).frame(height: 3) }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .onAppear {
            if let savedTrueUp {
                statementOpen = true
                stmtHours = trimNum(Double(savedTrueUp.minutes) / 60)
                stmtDistance = trimNum(Double(savedTrueUp.distanceMilli) / 1000)
            }
        }
    }

    func row(_ label: String, _ value: String, strong: Bool = false) -> some View {
        HStack {
            Text(label).font(.system(size: 13)).foregroundStyle(Theme.dim)
            Spacer()
            Text(value).font(.system(size: 14, weight: strong ? .bold : .regular, design: .monospaced))
        }
    }
    func explanation(rate: RateInfo, minutes: Int, distanceMilli: Int, base: Int) -> String {
        if rate.perOffer {
            let unitNote = store.settings.region == .seattle && platform.mode == .food
                ? " Km you enter are converted to miles." : ""
            var text = "Each \(platform.mode == .food ? "offer" : "trip") is floored on its own: at least \(money(Int(rate.minimum * 100))) or $\(Calc.fmt(rate.perMinute)) per engaged minute + $\(Calc.fmt(rate.perMile)) per engaged mile. An over-floor \(platform.mode == .food ? "offer" : "trip") doesn't cancel a short one. Shift totals use the formula without the minimum.\(unitNote)"
            if store.settings.region == .seattle && platform.mode == .food { text += " Seattle city limits only, USD." }
            else if store.settings.region == .seattle { text += " Trips starting in Seattle, USD." }
            else { text += " USD." }
            return text
        }
        let guarantee = Calc.guarantee(entries: store.periodEntries(platform),
                                       platform: platform, settings: store.settings)
        var text = "Guarantee \(money(guarantee)) (\(hoursText(minutes)) × $\(Calc.fmt(rate.hourly))"
        if rate.perDistance > 0 {
            text += " + \(distanceText(distanceMilli, unit: rate.distanceUnit)) × $\(Calc.fmt(rate.perDistance))"
        }
        text += ") minus base \(money(base)). It moves up and down as you log more, same averaging the platform does."
        return text
    }
    func paydayRows(period: (start: Date, end: Date)) -> [(String, String)] {
        let e = period.end
        func d(_ offset: Int) -> String {
            Dates.full(Dates.cal.date(byAdding: .day, value: offset, to: e) ?? e)
        }
        let region = store.settings.region
        let shortfall = "Any shortfall against the minimum comes with the weekly pay."
        let payUp = "PayUp floor is per offer, inside Seattle city limits only."
        switch platform.id {
        case "uber_eats":
            return [("Cutoff", "\(d(1)), 3:59 AM (weekly cycle Mon 4:00 AM–Mon 3:59 AM)"),
                    ("Expected deposit", "\(d(4)) (processed \(d(3)) evening; some banks \(d(5)))"),
                    ("Top-up", "Two-week top-up lands inside a regular weekly deposit after the period ends.")]
        case "skip":
            return [("Cutoff", "\(d(0)), end of day (Mon–Sun week)"),
                    ("Expected deposit", "Processed \(d(2)), in bank by \(d(4)) evening"),
                    ("Top-up", "Inside that weekly pay.")]
        case "doordash":
            return [("Cutoff", "\(d(0)) at midnight (Mon–Sun week)"),
                    ("Expected deposit", "Pay issued \(d(1)), in bank by \(d(3)) night"),
                    ("Top-up", region == .bc ? "BC adjustment issued \(d(2)) by end of day."
                        : region == .seattle ? payUp : shortfall)]
        case "instacart":
            return [("Cutoff", "\(d(0)), end of day (Mon–Sun week)"),
                    ("Expected deposit", "\(d(3))–\(d(5)) for this week (weekly direct deposit)"),
                    ("Top-up", region == .bc
                        ? "BC top-up assessed across the pay period. Adjustment day isn't officially documented; estimate: inside that Wed–Fri deposit."
                        : region == .seattle ? payUp : shortfall)]
        case "flex":
            return [("Cutoff", "Previous week (exact days not verified)"),
                    ("Expected deposit", "Deposited \(d(3)), funds 2–3 business days later")]
        default:
            let top: String
            if region == .seattle && platform.mode == .driving {
                top = "Minimum applies per trip starting in Seattle."
            } else if region == .seattle { top = payUp }
            else { top = shortfall }
            return [("Cutoff", "\(d(0)), end of day (Mon–Sun week shown here)"),
                    ("Top-up", top)]
        }
    }

    @ViewBuilder
    func trueUpSection(period: (start: Date, end: Date), entries: [Entry],
                       rate: RateInfo, saved: TrueUp?, topUp: Int?) -> some View {
        if !statementOpen && saved == nil {
            Button("Check against wage statement") { statementOpen = true }
                .font(.system(size: 13, weight: .semibold))
                .frame(maxWidth: .infinity).padding(.vertical, 10)
                .background(Theme.surface2).clipShape(RoundedRectangle(cornerRadius: 12))
                .foregroundStyle(Theme.text)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("Wage statement check").font(.system(size: 14, weight: .semibold))
                Text("Type the engaged hours and \(rate.distanceUnit) from the \(platform.label) statement for this period.")
                    .font(.system(size: 12)).foregroundStyle(Theme.dim)
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Statement hours").font(.system(size: 11)).foregroundStyle(Theme.dim)
                        TextField("0", text: $stmtHours)
                            .keyboardType(.decimalPad)
                            .font(.system(size: 16, design: .monospaced))
                            .padding(10).background(Theme.surface2)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Statement \(rate.distanceUnit)").font(.system(size: 11)).foregroundStyle(Theme.dim)
                        TextField("0", text: $stmtDistance)
                            .keyboardType(.decimalPad)
                            .font(.system(size: 16, design: .monospaced))
                            .padding(10).background(Theme.surface2)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                HStack(spacing: 8) {
                    Button("Save statement") {
                        let minutes = min(20160, Int(((Double(stmtHours.replacingOccurrences(of: ",", with: ".")) ?? 0) * 60).rounded()))
                        let milli = min(5_000_000, Int(((Double(stmtDistance.replacingOccurrences(of: ",", with: ".")) ?? 0) * 1000).rounded()))
                        let t = TrueUp(platformId: platform.id,
                                       periodStart: Dates.key(period.start),
                                       minutes: minutes, distanceMilli: milli)
                        store.trueUps.removeAll {
                            $0.platformId == platform.id && $0.periodStart == t.periodStart
                        }
                        store.trueUps.append(t)
                        toast = Toast(message: "\(platform.label) statement saved.")
                    }
                    .font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.onAccent)
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                    .background(Theme.accent).clipShape(RoundedRectangle(cornerRadius: 12))
                    if saved != nil {
                        Button("Clear") {
                            store.trueUps.removeAll {
                                $0.platformId == platform.id
                                    && $0.periodStart == Dates.key(period.start)
                            }
                            stmtHours = ""; stmtDistance = ""
                            statementOpen = false
                        }
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.delete)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Theme.surface2).clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                if let saved {
                    let stmtTop = Calc.trueUpTopUp(saved, entries: entries,
                                                   platform: platform, settings: store.settings)
                    HStack(spacing: 6) {
                        Text("Statement math says top-up \(money(stmtTop))")
                            .font(.system(size: 13, weight: .semibold))
                        if let topUp {
                            let diff = stmtTop - topUp
                            Text(diff == 0 ? "— matches your estimate"
                                 : "(\(diff > 0 ? "+" : "−")\(money(abs(diff))) vs your logged estimate)")
                                .font(.system(size: 12)).foregroundStyle(Theme.dim)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Weeks
struct WeeksView: View {
    @EnvironmentObject var store: Store
    var mode: Mode
    @Binding var toast: Toast?
    var startEdit: (Entry, ViewTab) -> Void
    @State private var openWeek: String?

    var body: some View {
        let modeEntries = store.entries.filter { $0.platform.mode == mode }
        let weeks = Dictionary(grouping: modeEntries) {
            Dates.key(Dates.monday(of: Dates.parse($0.date)))
        }.sorted { $0.key > $1.key }
        VStack(alignment: .leading, spacing: 12) {
            Text("Every Mon–Sun week from your entries, newest first. All-in is pay plus expected top-ups."
                 + (mode == .food ? " Uber's top-up is really figured over two weeks, so its weekly split here is an estimate." : "")
                 + " Tap a week to see its entries.")
                .font(.system(size: 13)).foregroundStyle(Theme.dim)
            if weeks.isEmpty {
                Text("No weeks yet. Log deliveries (backdating to Monday is fine) and each Mon–Sun week will total up here, top-ups included.")
                    .font(.system(size: 14)).foregroundStyle(Theme.dim)
            }
            ForEach(weeks, id: \.key) { week in
                weekCard(mondayKey: week.key, entries: week.value)
            }
        }
        .onAppear {
            if openWeek == nil { openWeek = Dates.key(Dates.monday(of: Date())) }
        }
    }

    @ViewBuilder
    func weekCard(mondayKey: String, entries: [Entry]) -> some View {
        let monday = Dates.parse(mondayKey)
        let sunday = Dates.cal.date(byAdding: .day, value: 6, to: monday) ?? monday
        let thisWeek = mondayKey == Dates.key(Dates.monday(of: Date()))
        let lastWeek = mondayKey == Dates.key(Dates.cal.date(
            byAdding: .day, value: -7, to: Dates.monday(of: Date())) ?? Date())
        let totals = weekTotals(entries)
        let pay = totals.pay, topUps = totals.topUps, gst = totals.gst
        let unknownNames = totals.unknown
        let open = openWeek == mondayKey
        VStack(alignment: .leading, spacing: 10) {
            Button {
                openWeek = open ? nil : mondayKey
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text("\(Dates.short(monday)) – \(Dates.short(sunday))")
                                .font(.system(size: 16, weight: .semibold))
                            if thisWeek || lastWeek {
                                Text(thisWeek ? "this week" : "last week")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Theme.onAccent)
                                    .padding(.horizontal, 8).padding(.vertical, 2)
                                    .background(Theme.lime)
                                    .clipShape(Capsule())
                            }
                        }
                        Text("\(entries.count) entries · tap to \(open ? "hide" : "see") them")
                            .font(.system(size: 12)).foregroundStyle(Theme.dim)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("All-in").font(.system(size: 11)).foregroundStyle(Theme.dim)
                        Text(money(pay + topUps))
                            .font(.system(size: 24, weight: .bold, design: .monospaced))
                    }
                }
            }
            .foregroundStyle(Theme.text)
            ForEach(Platform.forMode(mode)) { p in
                let es = entries.filter { $0.platformId == p.id }
                if !es.isEmpty {
                    let pPay = es.reduce(0) { $0 + $1.totalCents }
                    let pTop = Calc.topUp(entries: es, platform: p, settings: store.settings)
                    let rate = Calc.rate(settings: store.settings, mode: mode)
                    HStack(spacing: 8) {
                        Circle().fill(p.color).frame(width: 8, height: 8)
                        Text(p.short).font(.system(size: 14, weight: .semibold))
                        Text("\(es.count) · \(hoursText(es.reduce(0) { $0 + $1.minutes })) · \(distanceText(es.reduce(0) { $0 + $1.distanceMilli }, unit: rate.distanceUnit))")
                            .font(.system(size: 12)).foregroundStyle(Theme.dim)
                        Spacer()
                        Text(money(pPay)).font(.system(size: 14, design: .monospaced))
                        if p.isFlex {
                            EmptyView()
                        } else if let pTop, pTop > 0 {
                            Text("+ \(money(pTop)) top-up")
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundStyle(Theme.lime)
                        } else if pTop == nil {
                            Text("+ top-up ?").font(.system(size: 13)).foregroundStyle(Theme.dim)
                        }
                    }
                }
            }
            Divider().overlay(Theme.border)
            totalRow("Pay total", money(pay))
            totalRow("Expected top-ups", money(topUps) + (unknownNames.isEmpty ? "" : " + ?"))
            totalRow("GST owing (inside pay above)", money(gst))
            totalRow("All-in total", money(pay + topUps), strong: true)
            if !unknownNames.isEmpty {
                Text("Top-up unknown for \(unknownNames.joined(separator: ", ")) — add engaged time or distance to estimate it.")
                    .font(.system(size: 12)).foregroundStyle(Theme.dim)
            }
            if open {
                ForEach(entries.sorted { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }) { e in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Dates.full(Dates.parse(e.date)))
                            .font(.system(size: 12)).foregroundStyle(Theme.dim)
                        EntryRow(entry: e, toast: $toast) { startEdit($0, .weeks) }
                    }
                }
            }
        }
        .padding(16)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    func weekTotals(_ entries: [Entry]) -> (pay: Int, topUps: Int, gst: Int, unknown: [String]) {
        var pay = 0, topUps = 0, gst = 0, unknown: [String] = []
        for p in Platform.forMode(mode) {
            let es = entries.filter { $0.platformId == p.id }
            if es.isEmpty { continue }
            pay += es.reduce(0) { $0 + $1.totalCents }
            gst += es.reduce(0) { $0 + $1.gstCents }
            if let t = Calc.topUp(entries: es, platform: p, settings: store.settings) { topUps += t }
            else { unknown.append(p.short) }
        }
        return (pay, topUps, gst, unknown)
    }
    func totalRow(_ label: String, _ value: String, strong: Bool = false) -> some View {
        HStack {
            Text(label).font(.system(size: 13)).foregroundStyle(Theme.dim)
            Spacer()
            Text(value).font(.system(size: 14, weight: strong ? .bold : .regular, design: .monospaced))
        }
    }
}

// MARK: - History
struct HistoryView: View {
    @EnvironmentObject var store: Store
    var mode: Mode
    @Binding var toast: Toast?
    var startEdit: (Entry, ViewTab) -> Void
    var body: some View {
        let modeEntries = store.entries.filter { $0.platform.mode == mode }
        let days = Dictionary(grouping: modeEntries) { $0.date }
            .sorted { $0.key > $1.key }
        VStack(alignment: .leading, spacing: 12) {
            if modeEntries.isEmpty {
                Text("No entries yet. Log your first delivery on the Log tab and it will show up here by day.")
                    .font(.system(size: 14)).foregroundStyle(Theme.dim)
            } else {
                Text("All time: \(money(modeEntries.reduce(0) { $0 + $1.totalCents })) across \(modeEntries.count) entries · GST \(money(modeEntries.reduce(0) { $0 + $1.gstCents }))")
                    .font(.system(size: 13)).foregroundStyle(Theme.dim)
                ForEach(days, id: \.key) { day in
                    HStack {
                        Text(Dates.full(Dates.parse(day.key)))
                            .font(.system(size: 15, weight: .semibold))
                        Spacer()
                        Text(money(day.value.reduce(0) { $0 + $1.totalCents }))
                            .font(.system(size: 15, weight: .bold, design: .monospaced))
                    }
                    ForEach(day.value.sorted { $0.createdAt > $1.createdAt }) { e in
                        EntryRow(entry: e, toast: $toast) { startEdit($0, .history) }
                    }
                }
            }
        }
    }
}
