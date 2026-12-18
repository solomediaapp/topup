import SwiftUI
import UIKit

enum Field: String, CaseIterable { case pay, tips, gst, minutes, distance, started, stopped }

struct LogView: View {
    @EnvironmentObject var store: Store
    @Binding var mode: Mode
    @Binding var platformId: String
    @Binding var tab: ViewTab
    @Binding var toast: Toast?
    @Binding var editState: EditState?
    var switchMode: (Mode) -> Void

    @State private var kind = "delivery"
    @State private var date = Date()
    @State private var values: [Field: String] = [:]
    @State private var active: Field = .pay
    @State private var timeMode = "minutes" // minutes | range
    @State private var gstOverride = false
    @State private var loadedEditId: String?

    var platform: Platform { Platform.byId(platformId) }
    var rate: RateInfo { Calc.rate(settings: store.settings, mode: mode) }
    var editing: Bool { editState != nil }

    func cents(_ f: Field) -> Int {
        let v = Double(values[f] ?? "") ?? 0
        return Int((v * 100).rounded())
    }
    var autoGSTCents: Int {
        switch platformId {
        case "skip": return Calc.autoGST(amountCents: cents(.pay), settings: store.settings)
        case "flex": return Calc.autoGST(amountCents: cents(.pay), settings: store.settings)
        case "doordash", "instacart", "grubhub":
            return Calc.autoGST(amountCents: max(0, cents(.pay) - cents(.tips)), settings: store.settings)
        default: return cents(.gst)
        }
    }
    var gstCents: Int { platform.manualGST || gstOverride ? cents(.gst) : autoGSTCents }
    var totalCents: Int {
        switch platformId {
        case "skip": return cents(.pay) + cents(.tips)
        case "flex", "doordash", "instacart", "grubhub": return cents(.pay)
        default: return cents(.pay) + cents(.tips) + gstCents
        }
    }
    var baseCents: Int {
        switch platformId {
        case "uber_eats", "uber_rideshare", "lyft": return cents(.pay)
        case "skip": return cents(.pay) - gstCents
        default: return max(0, cents(.pay) - cents(.tips) - gstCents)
        }
    }
    var rangeMinutes: Int? {
        guard let s = parseTime(values[.started] ?? ""), let e = parseTime(values[.stopped] ?? "") else { return nil }
        var diff = e - s
        if diff < 0 { diff += 24 * 60 }
        return diff
    }
    var minutes: Int {
        if platform.isFlex { return 0 }
        if timeMode == "range" { return rangeMinutes ?? 0 }
        return Int(values[.minutes] ?? "") ?? 0
    }
    var warning: String? {
        if platform.manualGST { return nil }
        if platformId == "skip" && gstCents >= cents(.pay) && cents(.pay) > 0 {
            return "GST can't match the transit pay. Tap GST auto or fix it."
        }
        if platform.isFlex && gstCents >= cents(.pay) && cents(.pay) > 0 {
            return "GST can't match the block pay. Tap GST auto or fix it."
        }
        if ["doordash", "instacart", "grubhub"].contains(platformId)
            && cents(.tips) + gstCents >= cents(.pay) && cents(.pay) > 0 {
            return "Tips are inside the amount made. It must beat tips + GST."
        }
        return nil
    }
    var hint: String? {
        if editing || warning != nil { return nil }
        switch platformId {
        case "skip": return "Transit pay + tip, like Skip shows it. GST figures itself."
        case "doordash", "instacart", "grubhub": return "Amount made already includes tips. GST is figured for you."
        default: return nil
        }
    }
    var fieldOrder: [Field] {
        if platform.isFlex { return [.pay, .gst] }
        var order: [Field] = [.pay, .tips, .gst]
        if timeMode == "minutes" { order.append(.minutes) }
        order.append(.distance)
        return order
    }

    var body: some View {
        VStack(spacing: 6) {
            HeaderView(mode: mode, platform: platform, slim: true)
            tabBar
            if let editState {
                HStack {
                    Button("‹ Back to \(editState.origin.rawValue)") {
                        tab = editState.origin
                        self.editState = nil
                        clearForm()
                    }
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.accent)
                    Spacer()
                    Text("Editing \(platform.short) · \(Dates.full(Dates.parse(editState.entry.date)))")
                        .font(.system(size: 12)).foregroundStyle(Theme.dim)
                }
            }
            kindDateRow
            moneyFields
            if platform.isFlex {
                Text("No top-up, no per-km. GST is inside the block pay.")
                    .font(.system(size: 13)).foregroundStyle(Theme.dim)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12).background(Theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
            } else {
                engagedControls
            }
            previewRow
            if let warning {
                Text(warning).font(.system(size: 12)).foregroundStyle(Theme.warning)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if let hint {
                Text(hint).font(.system(size: 12)).foregroundStyle(Theme.dim)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if Dates.key(date) != Dates.key(Date()) {
                Text("Logging for \(Dates.full(date)). It counts toward the period that day falls in, not today.")
                    .font(.system(size: 12)).foregroundStyle(Theme.warning)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            pad
            bottomRow
            platformStrip
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .onAppear { loadEditIfNeeded() }
        .onChange(of: editState?.entry.id) { _ in loadEditIfNeeded() }
        .onChange(of: platformId) { _ in
            if !editing {
                kind = platform.isFlex ? "shift" : "delivery"
                timeMode = platformId == "skip" ? "range" : "minutes"
                active = .pay
            }
        }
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
        .padding(4).background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    var kindDateRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(["delivery", "shift"], id: \.self) { k in
                    Button(k == "delivery" ? (mode == .food ? "One delivery" : "One trip") : "Shift totals") {
                        kind = k
                        if platformId == "skip" {
                            if k == "delivery" { timeMode = "range" }
                            else {
                                if let m = rangeMinutes { values[.minutes] = String(m) }
                                timeMode = "minutes"
                            }
                        }
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(kind == k ? .black : Theme.dim)
                    .frame(maxWidth: .infinity).frame(height: 36)
                    .background(kind == k ? platform.color : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .disabled(platform.isFlex && k == "delivery")
                    .opacity(platform.isFlex && k == "delivery" ? 0.4 : 1)
                }
            }
            .padding(4).background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            ZStack {
                Text(date.formatted(.dateTime.month().day().year()))
                    .font(.system(size: 14, design: .monospaced))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1).minimumScaleFactor(0.8)
                DatePicker("", selection: $date, displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .opacity(0.011)
                    .colorScheme(.dark)
            }
            .frame(width: 144, height: 44)
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    func fieldCard(_ field: Field, label: String, display: String) -> some View {
        Button { active = field } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.system(size: 11)).foregroundStyle(Theme.dim)
                Text(display)
                    .font(.system(size: 18, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.text)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12).padding(.vertical, 4)
            .background(active == field ? Theme.surface2 : Theme.surface)
            .overlay(RoundedRectangle(cornerRadius: 16)
                .stroke(active == field ? platform.color : Color.clear, lineWidth: 2))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .contentShape(Rectangle())
        }
    }
    func moneyDisplay(_ f: Field) -> String {
        let v = values[f] ?? ""
        return v.isEmpty ? "$0" : "$\(v)"
    }
    var moneyFields: some View {
        HStack(spacing: 8) {
            switch platformId {
            case "skip":
                fieldCard(.pay, label: "Transit pay", display: moneyDisplay(.pay))
                fieldCard(.tips, label: "Tips", display: moneyDisplay(.tips))
                fieldCard(.gst, label: "GST · auto",
                          display: gstOverride ? moneyDisplay(.gst) : money(autoGSTCents))
            case "flex":
                fieldCard(.pay, label: "Block pay", display: moneyDisplay(.pay))
                fieldCard(.gst, label: "GST · auto",
                          display: gstOverride ? moneyDisplay(.gst) : money(autoGSTCents))
            case "doordash", "instacart", "grubhub":
                fieldCard(.pay, label: "Amount made", display: moneyDisplay(.pay))
                fieldCard(.tips, label: "Tips", display: moneyDisplay(.tips))
                fieldCard(.gst, label: "GST · auto",
                          display: gstOverride ? moneyDisplay(.gst) : money(autoGSTCents))
            default:
                fieldCard(.pay, label: "Base pay", display: moneyDisplay(.pay))
                fieldCard(.tips, label: "Tips", display: moneyDisplay(.tips))
                fieldCard(.gst, label: "GST", display: moneyDisplay(.gst))
            }
        }
    }

    var engagedControls: some View {
        VStack(spacing: 8) {
            HStack {
                if minutes > 0 {
                    HStack(spacing: 4) {
                        Text("= \(minutes) min")
                            .font(.system(size: 13)).foregroundStyle(Theme.lime)
                        Text("engaged\(timeMode == "range" && (rangeMinutes ?? 0) > 0 && isPastMidnight ? " (past midnight)" : "")")
                            .font(.system(size: 12)).foregroundStyle(Theme.dim)
                    }
                } else {
                    Text("Engaged time · opt").font(.system(size: 14)).foregroundStyle(Theme.dim)
                }
                Spacer()
                HStack(spacing: 4) {
                    ForEach(["minutes", "range"], id: \.self) { t in
                        Button(t == "minutes" ? "Minutes" : "Start–stop") {
                            if t == "minutes", let m = rangeMinutes { values[.minutes] = String(m) }
                            timeMode = t
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(timeMode == t ? .black : Theme.dim)
                        .frame(width: 100, height: 32)
                        .background(timeMode == t ? platform.color : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
                .padding(4).background(Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            HStack(spacing: 8) {
                if timeMode == "minutes" {
                    fieldCard(.minutes, label: "Engaged min · opt",
                              display: (values[.minutes] ?? "").isEmpty ? "0" : values[.minutes]!)
                    fieldCard(.distance, label: "\(rate.distanceUnit == "km" ? "Km" : "Miles") · opt",
                              display: (values[.distance] ?? "").isEmpty ? "0" : values[.distance]!)
                } else {
                    fieldCard(.started, label: "Started", display: timeDisplay(values[.started] ?? ""))
                    fieldCard(.stopped, label: "Stopped", display: timeDisplay(values[.stopped] ?? ""))
                    fieldCard(.distance, label: "\(rate.distanceUnit == "km" ? "Km" : "Miles") · opt",
                              display: (values[.distance] ?? "").isEmpty ? "0" : values[.distance]!)
                }
            }
        }
    }
    var isPastMidnight: Bool {
        guard let s = parseTime(values[.started] ?? ""), let e = parseTime(values[.stopped] ?? "") else { return false }
        return e < s
    }
    func parseTime(_ v: String) -> Int? {
        // entered as HHMM digits on the pad
        let digits = v.filter(\.isNumber)
        guard digits.count >= 3 else { return nil }
        let h = Int(digits.prefix(digits.count - 2)) ?? -1
        let m = Int(digits.suffix(2)) ?? -1
        guard h >= 0, h < 24, m >= 0, m < 60 else { return nil }
        return h * 60 + m
    }
    func timeDisplay(_ v: String) -> String {
        guard let t = parseTime(v) else { return v.isEmpty ? "--:--" : v }
        return String(format: "%d:%02d", t / 60, t % 60)
    }

    var previewRow: some View {
        HStack {
            Text(previewText).font(.system(size: 13)).foregroundStyle(Theme.dim)
            Spacer()
            if gstOverride && !platform.manualGST {
                Button("GST auto") {
                    gstOverride = false
                    values[.gst] = ""
                }
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.accent)
            }
            Button("Clear") { clearForm() }
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Theme.surface2)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .opacity(values.values.allSatisfy(\.isEmpty) ? 0.4 : 1)
        }
    }
    var previewText: String {
        var t = "Total \(money(totalCents))"
        if !editing && !gstOverride && !platform.isFlex {
            t += " · counts \(money(baseCents)) to the minimum"
        }
        return t
    }

    var pad: some View {
        let rows: [[String]] = [["7", "8", "9"], ["4", "5", "6"], ["1", "2", "3"], [".", "0", "⌫"]]
        let keyH: CGFloat = 40
        return HStack(alignment: .top, spacing: 6) {
            VStack(spacing: 6) {
                ForEach(0..<4, id: \.self) { row in
                    HStack(spacing: 6) {
                        ForEach(rows[row], id: \.self) { key in
                            Button(key) { tapKey(key) }
                                .font(.system(size: key == "." ? 30 : 24, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Theme.text)
                                .opacity(key == "." && (active == .minutes || active == .started || active == .stopped) ? 0.3 : 1)
                                .frame(maxWidth: .infinity)
                                .frame(height: keyH)
                                .background(Theme.surface)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                .contentShape(Rectangle())
                        }
                    }
                }
            }
            VStack(spacing: 6) {
                Button("Next") { nextField() }
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.text)
                    .frame(maxWidth: .infinity).frame(height: keyH * 2 + 6)
                    .background(Theme.surface2)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .contentShape(Rectangle())
                Button(submitLabel) { submit() }
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity).frame(height: keyH * 2 + 6)
                    .background(platform.color)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .contentShape(Rectangle())
            }
            .frame(width: 86)
        }
    }
    var submitLabel: String {
        editing ? "Save" : (kind == "shift" ? "Add shift" : "Add")
    }

    var bottomRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach([Mode.food, Mode.driving], id: \.self) { m in
                    Button(m == .food ? "Food" : "Driving") { switchMode(m) }
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(mode == m ? Theme.onAccent : Theme.dim)
                        .frame(width: 66, height: 32)
                        .background(mode == m ? Theme.accent : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(4).background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            Button {
                tab = .history
            } label: {
                HStack(spacing: 6) {
                    Text("Today").font(.system(size: 14, weight: .semibold))
                        .lineLimit(1).fixedSize()
                    Text(todaySummary).font(.system(size: 12)).foregroundStyle(Theme.dim)
                        .lineLimit(1).minimumScaleFactor(0.75)
                    Spacer(minLength: 4)
                    Text("History ›").font(.system(size: 13)).foregroundStyle(Theme.dim)
                        .lineLimit(1).fixedSize()
                }
                .padding(.horizontal, 12).frame(height: 44)
                .background(Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .foregroundStyle(Theme.text)
        }
    }
    var todaySummary: String {
        let today = store.entries.filter { $0.date == Dates.key(Date()) && $0.platform.mode == mode }
        if today.isEmpty { return "· nothing logged yet" }
        let total = today.reduce(0) { $0 + $1.totalCents }
        return "· \(today.count) \(today.count == 1 ? "entry" : "entries") · \(money(total))"
    }

    var platformStrip: some View {
        HStack(spacing: 0) {
            ForEach(Platform.forMode(mode)) { p in
                let period = Dates.period(platform: p, settings: store.settings)
                let day = (Dates.cal.dateComponents([.day], from: period.start, to: Dates.cal.startOfDay(for: Date())).day ?? 0) + 1
                let length = p.id == "uber_eats" ? 14 : 7
                Button {
                    platformId = p.id
                } label: {
                    VStack(spacing: 2) {
                        Text(p.short)
                            .font(.system(size: mode == .food ? 12 : 14, weight: .bold))
                            .foregroundStyle(p.id == platformId ? p.color : Theme.dim)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Text(p.isFlex ? "no top-up" : "day \(day)/\(length)")
                            .font(.system(size: 11)).foregroundStyle(Theme.dim)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .background(p.id == platformId ? Theme.surface : Color.clear)
                    .overlay(alignment: .top) {
                        if p.id == platformId {
                            Rectangle().fill(p.color).frame(height: 3)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, -16)
    }

    // MARK: Input
    func tapKey(_ key: String) {
        var v = values[active] ?? ""
        if key == "⌫" {
            if active == .gst && !platform.manualGST && !gstOverride {
                gstOverride = true
                v = String(format: "%.2f", Double(autoGSTCents) / 100)
            }
            if !v.isEmpty { v.removeLast() }
            values[active] = v
            return
        }
        if active == .gst && !platform.manualGST && !gstOverride {
            gstOverride = true
            v = ""
        }
        if active == .minutes || active == .started || active == .stopped {
            if key == "." { return }
            if v.count >= (active == .minutes ? 5 : 4) { return }
            if v == "0" { v = key } else { v += key }
            values[active] = v
            return
        }
        if key == "." {
            if v.contains(".") { return }
            v = v.isEmpty ? "0." : v + "."
        } else {
            if let dot = v.firstIndex(of: ".") {
                let decimals = v.distance(from: v.index(after: dot), to: v.endIndex)
                if decimals >= (active == .distance ? 3 : 2) { return }
            }
            if v.filter(\.isNumber).count >= 9 { return }
            if v == "0" { v = key } else { v += key }
        }
        values[active] = v
    }
    func nextField() {
        let order = fieldOrder
        if let i = order.firstIndex(of: active), i + 1 < order.count {
            active = order[i + 1]
        } else {
            submit()
        }
    }
    func clearForm() {
        values = [:]
        gstOverride = false
        active = .pay
        date = Date()
    }
    func loadEditIfNeeded() {
        guard let editState, loadedEditId != editState.entry.id else { return }
        loadedEditId = editState.entry.id
        let e = editState.entry
        kind = e.kind
        date = Dates.parse(e.date)
        timeMode = "minutes"
        gstOverride = !platform.manualGST
        values = [
            .pay: String(format: "%.2f", Double(e.amountCents) / 100),
            .tips: String(format: "%.2f", Double(e.tipsCents) / 100),
            .gst: String(format: "%.2f", Double(e.gstCents) / 100),
            .minutes: e.minutes > 0 ? String(e.minutes) : "",
            .distance: e.distanceMilli > 0 ? trimNum(Double(e.distanceMilli) / 1000) : "",
        ]
        active = .pay
    }
    func submit() {
        if cents(.pay) <= 0 {
            toast = Toast(message: ["doordash", "instacart", "grubhub"].contains(platformId)
                ? "Enter the amount made first."
                : "Enter the \(platform.isFlex ? "block" : platformId == "skip" ? "transit" : "base") pay first.")
            return
        }
        if let warning { toast = Toast(message: warning); return }
        if timeMode == "range" && !platform.isFlex {
            let hasStart = parseTime(values[.started] ?? "") != nil
            let hasStop = parseTime(values[.stopped] ?? "") != nil
            if hasStart != hasStop {
                toast = Toast(message: "Enter both the start and stop times, or switch to Minutes.")
                return
            }
            if hasStart && hasStop && rangeMinutes == 0 {
                toast = Toast(message: "Start and stop are the same time. Check them, or switch to Minutes.")
                return
            }
        }
        let distanceMilli = Int(((Double(values[.distance] ?? "") ?? 0) * 1000).rounded())
        if let editState {
            var e = editState.entry
            e.kind = kind
            e.date = Dates.key(date)
            e.amountCents = cents(.pay)
            e.tipsCents = platform.isFlex ? 0 : cents(.tips)
            e.gstCents = gstCents
            e.totalCents = totalCents
            e.minutes = minutes
            e.distanceMilli = platform.isFlex ? 0 : distanceMilli
            if let i = store.entries.firstIndex(where: { $0.id == e.id }) {
                store.entries[i] = e
            }
            let origin = editState.origin
            self.editState = nil
            loadedEditId = nil
            clearForm()
            tab = origin
            toast = Toast(message: "\(platform.label) entry updated.")
            return
        }
        let entry = Entry(platformId: platformId, kind: kind, date: Dates.key(date),
                          amountCents: cents(.pay),
                          tipsCents: platform.isFlex ? 0 : cents(.tips),
                          gstCents: gstCents, totalCents: totalCents,
                          minutes: minutes,
                          distanceMilli: platform.isFlex ? 0 : distanceMilli)
        store.entries.append(entry)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        var message = "Saved \(platform.label) \(money(totalCents))."
        if minutes > 0 { message += " \(minutes) min engaged." }
        let entryId = entry.id
        toast = Toast(message: message, undo: { [weak store] in
            store?.entries.removeAll { $0.id == entryId }
        })
        clearForm()
        kind = platform.isFlex ? "shift" : "delivery"
        timeMode = platformId == "skip" ? "range" : "minutes"
    }
}
