import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var purchases: PurchaseManager
    @Binding var toast: Toast?
    @State private var draft = Settings()
    @State private var loaded = false
    @State private var shareItem: ShareItem?

    struct ShareItem: Identifiable { var id = UUID(); var url: URL }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            unlockSection
            contactSection
            dataSection
            regionSection
            ratesSection
            numbersSection
            Button("Save settings") {
                store.settings = clamped(draft)
                draft = store.settings
                toast = Toast(message: "Settings saved.")
            }
            .font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.onAccent)
            .frame(maxWidth: .infinity).padding(.vertical, 14)
            .background(Theme.accent).clipShape(RoundedRectangle(cornerRadius: 16))
            Text("Not affiliated with Uber, Lyft, DoorDash, SkipTheDishes, Instacart, Amazon or Grubhub.")
                .font(.system(size: 12)).foregroundStyle(Theme.dim)
                .frame(maxWidth: .infinity, alignment: .center)
                .multilineTextAlignment(.center)
        }
        .onAppear {
            if !loaded { draft = store.settings; loaded = true }
        }
        .sheet(item: $shareItem) { item in
            ShareSheet(url: item.url)
        }
        .alert("TopUp Unlock", isPresented: Binding(
            get: { purchases.purchaseError != nil },
            set: { if !$0 { purchases.purchaseError = nil } }
        )) {
            Button("OK") { purchases.purchaseError = nil }
        } message: {
            Text(purchases.purchaseError ?? "")
        }
    }

    func clamped(_ s: Settings) -> Settings {
        var s = s
        func clamp(_ v: Double, _ hi: Double) -> Double { min(max(v, 0), hi) }
        s.bcHourly = clamp(s.bcHourly, 200); s.ontarioHourly = clamp(s.ontarioHourly, 200)
        s.californiaMinWage = clamp(s.californiaMinWage, 200); s.nycHourly = clamp(s.nycHourly, 200)
        s.seattleMinOffer = clamp(s.seattleMinOffer, 200); s.seattleDrivingMinTrip = clamp(s.seattleDrivingMinTrip, 200)
        s.bcPerKm = clamp(s.bcPerKm, 10); s.californiaPerMile = clamp(s.californiaPerMile, 10)
        s.seattlePerMinute = clamp(s.seattlePerMinute, 10); s.seattlePerMile = clamp(s.seattlePerMile, 10)
        s.bcDrivingPerKm = clamp(s.bcDrivingPerKm, 10)
        s.seattleDrivingPerMinute = clamp(s.seattleDrivingPerMinute, 10)
        s.seattleDrivingPerMile = clamp(s.seattleDrivingPerMile, 10)
        s.nycDrivingPerMinute = clamp(s.nycDrivingPerMinute, 10)
        s.nycDrivingPerMile = clamp(s.nycDrivingPerMile, 10)
        s.gstPercent = clamp(s.gstPercent, 40)
        s.dailyTarget = clamp(s.dailyTarget, 1000)
        s.setAsidePercent = clamp(s.setAsidePercent, 60)
        if s.uberAnchor.isEmpty { s.uberAnchor = "2026-12-07" }
        return s
    }

    func heading(_ text: String) -> some View {
        Text(text).font(.system(size: 17, weight: .bold))
    }

    var unlockSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading("Unlock")
            if purchases.unlocked {
                Text("Unlocked. Ads are off, tax set-aside and export are open. Thank you!")
                    .font(.system(size: 14)).foregroundStyle(Theme.dim)
            } else {
                Button {
                    Task { await purchases.purchase() }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Unlock everything").font(.system(size: 16, weight: .bold))
                            Text("Removes ads and unlocks tax set-aside and export.")
                                .font(.system(size: 13))
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(purchases.productPrice ?? "$4.99")
                                .font(.system(size: 18, weight: .bold, design: .monospaced))
                            Text("one-time").font(.system(size: 12))
                        }
                    }
                    .padding(16)
                    .foregroundStyle(Theme.onAccent)
                    .background(Theme.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                Button("Restore purchase") {
                    Task { await purchases.restore() }
                }
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.accent)
            }
        }
    }

    var contactSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading("Contact")
            HStack(spacing: 6) {
                Text("Questions or problems? Email us.")
                    .font(.system(size: 14)).foregroundStyle(Theme.dim)
                Link("solomediaapps@gmail.com",
                     destination: URL(string: "mailto:solomediaapps@gmail.com")!)
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.lime)
            }
        }
    }

    var dataSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading("Your data")
            Text("Your entries save on this device. No sign-in, no account. If you delete the app, its saved entries go with it, so export a CSV now and then to keep a backup you can open in a spreadsheet.")
                .font(.system(size: 13)).foregroundStyle(Theme.dim)
            if store.entries.isEmpty {
                Text("No entries yet. Once you log some, you can export them here.")
                    .font(.system(size: 13)).foregroundStyle(Theme.dim)
            } else {
                let dates = store.entries.map(\.date).sorted()
                Text("\(store.entries.count) entries saved · \(Dates.short(Dates.parse(dates.first!))) – \(Dates.short(Dates.parse(dates.last!)))")
                    .font(.system(size: 13)).foregroundStyle(Theme.dim)
            }
            if purchases.unlocked {
                HStack(spacing: 8) {
                    Button("Export entries (CSV)") { exportCSV(share: false) }
                        .font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.onAccent)
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(Theme.accent).clipShape(RoundedRectangle(cornerRadius: 16))
                        .opacity(store.entries.isEmpty ? 0.4 : 1)
                        .disabled(store.entries.isEmpty)
                    Button("Share") { exportCSV(share: true) }
                        .font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text)
                        .padding(.horizontal, 20).padding(.vertical, 12)
                        .background(Theme.surface2).clipShape(RoundedRectangle(cornerRadius: 16))
                        .opacity(store.entries.isEmpty ? 0.4 : 1)
                        .disabled(store.entries.isEmpty)
                }
            } else {
                Text("Export unlocks with Unlock everything above.")
                    .font(.system(size: 13)).foregroundStyle(Theme.dim)
            }
        }
    }

    func exportCSV(share: Bool) {
        let sorted = store.entries.sorted { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) }
        var csv = "Date,Platform,Entry type,Base pay ($),Tips ($),GST ($),Total ($),Engaged minutes,Distance (as entered),Entry ID\r\n"
        for e in sorted {
            let type = e.kind == "shift" ? "Shift totals"
                : (e.platform.mode == .food ? "Delivery" : "Trip")
            func m(_ c: Int) -> String { String(format: "%.2f", Double(c) / 100) }
            csv += "\(e.date),\(e.platform.label),\(type),\(m(e.baseCents)),\(m(e.tipsCents)),\(m(e.gstCents)),\(m(e.totalCents)),\(e.minutes),\(trimNum(Double(e.distanceMilli) / 1000)),\(e.id)\r\n"
        }
        let name = "topup-entries-\(Dates.key(Date())).csv"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        var data = Data([0xEF, 0xBB, 0xBF])
        data.append(csv.data(using: .utf8) ?? Data())
        try? data.write(to: url)
        shareItem = ShareItem(url: url)
        toast = Toast(message: "Exported \(sorted.count) entries as CSV.")
    }

    var regionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading("Where you drive")
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(Region.allCases, id: \.self) { r in
                    Button(r.rawValue) { draft.region = r }
                        .font(.system(size: 14, weight: draft.region == r ? .bold : .regular))
                        .foregroundStyle(draft.region == r ? Theme.onAccent : Theme.dim)
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(draft.region == r ? Theme.accent : Theme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
            Text(regionDescription)
                .font(.system(size: 13)).foregroundStyle(Theme.dim)
        }
    }
    var regionDescription: String {
        switch draft.region {
        case .bc:
            return "BC: 120% of minimum wage for engaged time plus a per-km distance allowance. Uber averages over two weeks; Skip, DoorDash and Instacart review weekly, Monday to Sunday."
        case .ontario:
            return "Ontario: general minimum wage for assignment time, tips excluded, no per-km allowance."
        case .california:
            return "California (Prop 22, USD): 120% of minimum wage for engaged time plus a per-mile amount. Distance entries are miles."
        case .seattle:
            return "Seattle PayUp (USD, city limits only): per offer, $\(Calc.fmt(draft.seattlePerMinute)) per engaged minute plus $\(Calc.fmt(draft.seattlePerMile)) per engaged mile, or $\(Calc.fmt(draft.seattleMinOffer)) minimum per offer, whichever is greater. Tips excluded. Distance is entered in km and converted to miles."
        case .nyc:
            return "New York City (USD): $\(Calc.fmt(draft.nycHourly)) per hour for trip time before tips, from April 1, 2026. No per-km amount."
        }
    }

    func rateRow(_ label: String, hint: String? = nil, value: Binding<Double>) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.system(size: 14, weight: .medium))
                if let hint {
                    Text(hint).font(.system(size: 12)).foregroundStyle(Theme.dim)
                }
            }
            Spacer()
            TextField("0", value: value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.system(size: 15, design: .monospaced))
                .frame(width: 112)
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .padding(.vertical, 6)
    }

    var ratesSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            heading("Rates")
            Group {
                rateRow("BC hourly rate ($)", hint: "Changes every June 1 with BC CPI.", value: $draft.bcHourly)
                Divider().overlay(Theme.border)
                rateRow("BC per-km ($)", value: $draft.bcPerKm)
                Divider().overlay(Theme.border)
                rateRow("Ontario hourly rate ($)", value: $draft.ontarioHourly)
                Divider().overlay(Theme.border)
                rateRow("California minimum wage ($)", hint: "The calculator uses 120% of this.", value: $draft.californiaMinWage)
                Divider().overlay(Theme.border)
                rateRow("California per-mile ($)", value: $draft.californiaPerMile)
                Divider().overlay(Theme.border)
                rateRow("Seattle per engaged minute (USD $)", hint: "PayUp, Seattle city limits only.", value: $draft.seattlePerMinute)
                Divider().overlay(Theme.border)
                rateRow("Seattle per engaged mile (USD $)", hint: "Km you enter are converted to miles.", value: $draft.seattlePerMile)
                Divider().overlay(Theme.border)
                rateRow("Seattle minimum per offer (USD $)", value: $draft.seattleMinOffer)
                Divider().overlay(Theme.border)
            }
            Group {
                rateRow("New York City hourly rate (USD $)", hint: "Trip time before tips, from April 1, 2026. No per-km.", value: $draft.nycHourly)
                Divider().overlay(Theme.border)
                rateRow("BC driving per-km ($)", hint: "Driving uses the BC hourly rate above plus this per-km.", value: $draft.bcDrivingPerKm)
                Divider().overlay(Theme.border)
                rateRow("Seattle driving per minute (USD $)", hint: "Rideshare trips starting in Seattle.", value: $draft.seattleDrivingPerMinute)
                Divider().overlay(Theme.border)
                rateRow("Seattle driving per mile (USD $)", value: $draft.seattleDrivingPerMile)
                Divider().overlay(Theme.border)
                rateRow("Seattle driving minimum per trip (USD $)", value: $draft.seattleDrivingMinTrip)
                Divider().overlay(Theme.border)
                rateRow("NYC TLC driving per minute (USD $)", value: $draft.nycDrivingPerMinute)
                Divider().overlay(Theme.border)
                rateRow("NYC TLC driving per mile (USD $)", hint: "California and Ontario driving use the rates above.", value: $draft.nycDrivingPerMile)
                Divider().overlay(Theme.border)
                rateRow("GST (%)", hint: "Used for the auto GST on Skip, DoorDash, Instacart and Flex.", value: $draft.gstPercent)
            }
        }
    }

    var numbersSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            heading("Your numbers")
            rateRow("Daily base-pay target ($)", value: $draft.dailyTarget)
            Divider().overlay(Theme.border)
            if purchases.unlocked {
                rateRow("Tax set-aside (%)", hint: "Of pay after GST, shown under the totals.", value: $draft.setAsidePercent)
                Divider().overlay(Theme.border)
            }
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Uber period start (anchor)").font(.system(size: 14, weight: .medium))
                    Text("First day of a two-week Uber pay period (starts 4:00 AM). It rolls every 14 days from here. Check Earnings, then Earnings Guarantee in the Uber app if a period looks off.")
                        .font(.system(size: 12)).foregroundStyle(Theme.dim)
                }
                Spacer()
                DatePicker("", selection: Binding(
                    get: { Dates.parse(draft.uberAnchor) },
                    set: { draft.uberAnchor = Dates.key($0) }
                ), displayedComponents: .date)
                .labelsHidden()
                .frame(width: 144)
                .background(Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .colorScheme(.dark)
            }
            .padding(.vertical, 6)
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    var url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
