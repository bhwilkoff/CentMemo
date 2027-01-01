#if os(iOS) || os(macOS)
import SwiftUI

/// Home: purchases with no memo yet, newest first (money-story-design).
struct UnexaminedView: View {
    private let wallet = FinanceSources.current
    #if os(macOS)
    private static let emptyWords = "Connect Apple Wallet in CentMemo on your iPhone, or import a CSV from your bank, Apple Card, Venmo, PayPal, or Cash App here."
    #else
    private static let emptyWords = "Import a CSV from your bank, Apple Card, Venmo, PayPal, or Cash App to start writing."
    #endif
    @Environment(SessionStore.self) private var session
    @State private var entries: [LedgerEntry] = []
    @State private var picked: [(APIClient.Suggestion, LedgerEntry)] = []
    @State private var shown = 0
    @State private var hasAny = true
    @State private var loading = true
    @State private var error: String?

    var body: some View {
        LoadState(isLoading: loading && entries.isEmpty, error: error, holds: !entries.isEmpty, retry: load) {
            if entries.isEmpty {
                if hasAny {
                    ContentUnavailableView("Nothing is waiting for a memo.", systemImage: "checkmark")
                } else {
                    ContentUnavailableView {
                        Label("Nothing in your Narrative yet", systemImage: "tray")
                    } description: {
                        // FinanceKit Addendum 3.3: what is read and why, before the person is asked.
                        Text(LocalizedStringKey(wallet.unavailableReason == nil ? ConnectorPolicy.walletNotice : Self.emptyWords))
                    } actions: {
                        if wallet.unavailableReason == nil { WalletSyncButton(finance: wallet, prominent: true) }
                        ImportButton(from: .unexamined)
                        ExportPathsButton()
                    }
                }
            } else {
                List {
                    // D7: one invitation at a time, with its reason; "Another" shows the
                    // next of up to three. No count of what is left (no to-do lists).
                    if !picked.isEmpty {
                        let (s, e) = picked[shown % picked.count]
                        Section {
                            EntryLink(id: e.id, highlights: false) { SuggestionCard(suggestion: s, entry: e) }
                                // The card ends on "Write a memo", so no chevron; without one
                                // the link is exactly the card, and its corner is the card's.
                                .navigationLinkIndicatorVisibility(.hidden)
                                .skipAction(e) { await skip(e) }
                                // In the card's corner, beside the reason (Ben, 2026-11-23: "within
                                // the card as well"). An overlay, not a child, so it never opens the event.
                                .overlay(alignment: .topTrailing) {
                                    if picked.count > 1 {
                                        Button {
                                            shown += 1
                                            Haptic.selection()
                                        } label: {
                                            Image(systemName: "arrow.clockwise")
                                                .frame(width: 44, height: 44).contentShape(Rectangle())
                                        }
                                        .buttonStyle(.borderless)
                                        .font(TypeRamp.bodyStrong).foregroundStyle(Color.brandPrimary)
                                        .accessibilityLabel("Another suggestion")
                                        .padding(.top, Spacing.s1).padding(.trailing, Spacing.s1)
                                        .accessibilityIdentifier("suggestion-another")
                                    }
                                }
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                                .listRowInsets(EdgeInsets(top: Spacing.s1, leading: PaneEdges.box, bottom: Spacing.s3, trailing: PaneEdges.box))
                        }
                    }
                    ForEach(entries) { e in
                        EntryLink(id: e.id) { EntryRow(entry: e) }.onGround().columnRowInsets()
                            .skipAction(e) { await skip(e) }
                    }
                }
                .listStyle(.plain)
                .opensFirst(picked.first?.1.id ?? entries.first?.id)
            }
        }
        .columnTitle("Unexamined")
        .grounded()
        .columnBar("Unexamined")
        .asksAboutImports(from: .unexamined)
        .refreshable { await load() }
        .task(id: session.dataVersion) { await load() }
    }

    /// Suggestions are a garnish: if they fail to load, the list still shows.
    private func pick(_ found: [APIClient.Suggestion], from list: [LedgerEntry]) async -> [(APIClient.Suggestion, LedgerEntry)] {
        var out: [(APIClient.Suggestion, LedgerEntry)] = []
        for s in found.prefix(3) {
            if let e = list.first(where: { $0.id == s.transactionID }) { out.append((s, e)) }
            else if let e = try? await APIClient.shared.transaction(s.transactionID) { out.append((s, e)) }
        }
        return out
    }

    private func skip(_ e: LedgerEntry) async {
        entries.removeAll { $0.id == e.id }
        picked.removeAll { $0.1.id == e.id }
        do { try await APIClient.shared.setSkipped(e.id, true); session.didChangeData() }
        catch { self.error = session.handle(error); await load() }
    }

    private func load() async {
        loading = true
        // What this device last held, at once; the server's answer replaces it.
        if entries.isEmpty, let list = await APIClient.shared.kept({ try await APIClient.shared.unexamined() }), !list.isEmpty {
            picked = await APIClient.shared.kept { await pick(try await APIClient.shared.suggestions(), from: list) } ?? []
            entries = list
            LaunchTrace.mark("Unexamined shows \(list.count) kept")
        }
        do {
            // The list and its suggestions arrive together, so at regular width the
            // first suggestion (not the first row) opens on the right.
            async let found = try? APIClient.shared.suggestions()
            let list = try await APIClient.shared.unexamined()
            let picks = await pick(await found ?? [], from: list)
            if picks.map(\.0) != picked.map(\.0) || picks.map(\.1) != picked.map(\.1) { picked = picks }
            if list != entries { entries = list }
            LaunchTrace.mark("Unexamined shows \(list.count)")
            if entries.isEmpty { hasAny = try await APIClient.shared.hasAnyTransactions() }
            error = nil
        } catch { if !Task.isCancelled { self.error = session.handle(error) } }
        loading = false
    }
}

/// Every transaction in a month, with the month's totals as plain facts.
struct LedgerView: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var showSkipped = false
    @State private var showCategories = false
    /// The month before, read when By category opens.
    @State private var before: (month: String, entries: [LedgerEntry])?
    @State private var filter = NarrativeFilter()
    @State private var month: String?
    /// The first and latest months with purchases: where the arrows stop.
    @State private var first: String?
    @State private var latest: String?
    /// Nothing has ever been brought in, as the server said: the way in is offered here too.
    @State private var none = false
    /// The month on screen, and whether the person chose it.
    @State private var loaded: String?
    @State private var stepped = false
    @State private var entries: [LedgerEntry] = []
    @State private var loading = true
    @State private var error: String?

    var body: some View {
        // The month and its arrows stay through an error, so there is a way back.
        LoadState(isLoading: loading && month == nil, error: error, holds: month != nil, retry: load) {
            List {
                if let month {
                    // The month bar is a row, so it stands on the same edges as every
                    // other row (as a section header it ran past the column's edge).
                    HStack {
                        Button { step(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44, alignment: .leading).contentShape(Rectangle()) }
                            .disabled(month <= (first ?? ""))
                            .accessibilityLabel("Previous month")
                        Spacer()
                        Text(LedgerDate.monthName(month)).font(TypeRamp.bodyStrong).foregroundStyle(Color.brandText)
                        Spacer()
                        Button { step(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44, alignment: .trailing).contentShape(Rectangle()) }
                            .disabled(month >= max(latest ?? LedgerDate.thisMonth, LedgerDate.thisMonth))
                            .accessibilityLabel("Next month")
                    }
                    .buttonStyle(.borderless)
                    .onGround().listRowSeparator(.hidden).columnRowInsets(vertical: 0)
                    if !entries.isEmpty || loaded == month { totals.onGround().columnRowInsets(vertical: Spacing.s2) }
                    let parts = ThemeStrip.parts(entries)
                    if !parts.isEmpty {
                        MonthStrip(parts: parts).onGround().listRowSeparator(.hidden).columnRowInsets(vertical: Spacing.s2)
                    }
                    if entries.contains(where: CategorySpending.counts) { categories(month) }
                }
                if entries.isEmpty, loaded != month {
                    if loading { ProgressView().frame(maxWidth: .infinity).onGround().listRowSeparator(.hidden) }
                } else if entries.isEmpty {
                    Text("Nothing recorded this month.").foregroundStyle(Color.brandTextMuted).onGround()
                    if let latest, latest != month, !loading {
                        Button("Go to \(LedgerDate.monthName(latest))") { go(to: latest) }
                            .buttonStyle(.bordered).onGround().listRowSeparator(.hidden)
                    } else if none {
                        ImportButton(from: .narrative).onGround().listRowSeparator(.hidden)
                    }
                } else {
                    if filter.apply(entries).isEmpty && (filter.show != .all || filter.theme != nil || filter.category != nil) {
                        VStack(alignment: .leading, spacing: Spacing.s2) {
                            Text("Nothing matches this filter.").foregroundStyle(Color.brandTextMuted)
                            Button("Show all") { filter.show = .all; filter.theme = nil; filter.category = nil }
                                .buttonStyle(.bordered)
                        }
                        .onGround().listRowSeparator(.hidden).columnRowInsets()
                    }
                    ForEach(filter.apply(entries)) { e in
                        EntryLink(id: e.id) { ThreadRow(entry: e) }.onGround()
                            .listRowSeparator(.hidden)
                            .columnRowInsets(vertical: 0)
                            .skipAction(e) { await skip(e, !e.isSkipped) }
                    }
                    let quiet = entries.filter { !$0.isSkipped && $0.isQuietDetail }.count
                    if quiet > 0 {
                        Button { withAnimation { filter.details.toggle() } } label: {
                            Text(filter.details ? "Hide deposits and interest" : "\(quiet) deposits and interest hidden · Show")
                                .font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted).tapTarget()
                        }
                        .buttonStyle(.plain).onGround().listRowSeparator(.hidden).columnRowInsets()
                        .accessibilityIdentifier("quiet-details")
                    }
                    let skipped = entries.filter(\.isSkipped)
                    if !skipped.isEmpty {
                        // Separate rows (not a DisclosureGroup, whose children share one
                        // cell and cannot take their own swipe).
                        Section {
                            if showSkipped {
                                ForEach(skipped) { e in
                                    EntryLink(id: e.id) { EntryRow(entry: e) }.onGround().columnRowInsets()
                                        .skipAction(e) { await skip(e, false) }
                                }
                            }
                        } header: {
                            Button { withAnimation { showSkipped.toggle() } } label: {
                                OpensRow(title: "\(skipped.count) skipped", open: showSkipped)
                            }
                            .textCase(nil)
                            .accessibilityValue(showSkipped ? "Expanded" : "Collapsed")
                        }
                    }
                }
            }
            .listStyle(.plain)
            // A waiting purchase's row is 44pt, its words level with its chevron.
            .environment(\.defaultMinListRowHeight, 44)
            .opensFirst(entries.first { !$0.isSkipped && !$0.isQuietDetail }?.id)
        }
        .columnTitle("Narrative")
        .grounded()
        .columnBar("Narrative")
        .asksAboutImports(from: .narrative)
        // D9: show only some kinds of events (a native filter menu).
        .toolbar {
            ToolbarItem(placement: .mainAction) {
                Menu {
                    Picker("Show", selection: $filter.show) {
                        ForEach(NarrativeFilter.Show.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    // A theme still chosen stays listed, so the menu never reads "Every theme" while it filters.
                    let themes = Set(entries.flatMap { $0.memo?.valueNames ?? [] }).union(filter.theme.map { [$0] } ?? []).sorted()
                    if !themes.isEmpty {
                        Picker("Theme", selection: $filter.theme) {
                            Text("Every theme").tag(String?.none)
                            ForEach(themes, id: \.self) { Text($0).tag(String?.some($0)) }
                        }
                    }
                    Toggle("Include deposits and interest", isOn: $filter.details)
                } label: {
                    Image(systemName: filter.isDefault ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                }
                .accessibilityLabel("Filter")
                .accessibilityValue([filter.show == .all ? nil : filter.show.rawValue, filter.theme, filter.category,
                                     filter.details ? "Deposits and interest" : nil].compactMap { $0 }.joined(separator: ", "))
                .accessibilityIdentifier("narrative-filter")
            }
        }
        .refreshable { await load() }
        .task(id: "\(session.dataVersion)-\(month ?? "")") { await load() }
    }

    /// DESIGN K1: the month by category beside the month before; a tap shows those purchases.
    @ViewBuilder private func categories(_ month: String) -> some View {
        Button { withAnimation { showCategories.toggle(); if !showCategories { filter.category = nil } } } label: {
            OpensRow(title: "By category", open: showCategories)
        }
        .buttonStyle(.plain).onGround().listRowSeparator(.hidden).columnRowInsets(vertical: 0)
        .accessibilityValue(showCategories ? "Expanded" : "Collapsed")
        .accessibilityIdentifier("by-category")
        .task(id: "\(showCategories)-\(month)-\(session.dataVersion)") {
            guard showCategories else { return }
            let last = LedgerDate.step(month, by: -1)
            if let rows = try? await APIClient.shared.month(last) { before = (last, rows) }
        }
        if showCategories {
            let last = LedgerDate.step(month, by: -1)
            let then = before?.month == last ? CategorySpending.parts(before?.entries ?? []) : nil
            let lastName = LedgerDate.monthName(last).split(separator: " ").first.map(String.init) ?? ""
            let now = CategorySpending.parts(entries)
            ForEach(CategorySpending.totals(now), id: \.currency) { t in
                categoryRow("All spending", t.minor, then.map { CategorySpending.totals($0).first { $0.currency == t.currency }?.minor ?? 0 }, lastName, t.currency, category: nil)
            }
            ForEach(now, id: \.self) { p in
                categoryRow(p.category, p.spentMinor, then.map { $0.first { $0.category == p.category && $0.currency == p.currency }?.spentMinor ?? 0 }, lastName, p.currency, category: p.category)
            }
        }
    }

    private func categoryRow(_ name: String, _ spent: Int, _ then: Int?, _ lastName: String, _ currency: String, category: String?) -> some View {
        let on = filter.category == category
        return Button { filter.category = category; Haptic.selection() } label: {
            HStack(alignment: .firstTextBaseline) {
                Text(name).font(on ? TypeRamp.bodyStrong : TypeRamp.body).foregroundStyle(Color.brandText)
                if on { Image(systemName: "checkmark").font(TypeRamp.caption).foregroundStyle(Color.brandPrimary).accessibilityHidden(true) }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(Money.format(spent, currency: currency)).font(TypeRamp.bodyStrong).foregroundStyle(Color.brandText)
                    if let then { Text("\(Money.format(then, currency: currency)) in \(lastName)").font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted) }
                }
                .monospacedDigit()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onGround().columnRowInsets()
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("category-\(name)")
    }

    private var totals: some View {
        let live = entries.filter { $0.status != "rejected" }
        // One line for each currency: amounts in two currencies are never added.
        func total(_ rows: [LedgerEntry]) -> String {
            let sums = Money.byCurrency(rows.map { (currency: $0.currency, minor: abs($0.amountMinor)) })
            return sums.isEmpty ? Money.format(0) : sums.map { Money.format($0.minor, currency: $0.currency) }.joined(separator: "\n")
        }
        let written = entries.filter { $0.memo != nil }.count
        // Side by side until the text is too large for thirds of a phone.
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.s3))
            : AnyLayout(HStackLayout(alignment: .top))
        return layout {
            fact("Spent", total(live.filter { $0.amountMinor < 0 }))
            fact("Paid or credited", total(live.filter { $0.amountMinor > 0 }))
            fact("Memos", "\(written) of \(written + entries.filter(\.asksForMemo).count)")
        }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted)
            Text(value).font(TypeRamp.bodyStrong).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func step(_ n: Int) {
        guard let month else { return }
        go(to: LedgerDate.step(month, by: n))
    }

    private func go(to ym: String) {
        stepped = true
        month = ym
        filter.category = nil
        Haptic.selection()
    }

    private func skip(_ e: LedgerEntry, _ skipped: Bool) async {
        do { try await APIClient.shared.setSkipped(e.id, skipped); session.didChangeData() }
        catch { self.error = session.handle(error) }
    }

    private func load() async {
        loading = true
        do {
            if month == nil {
                // Choosing the month runs this again, for that month.
                if let m = await APIClient.shared.kept({ try await APIClient.shared.latestMonth() }) ?? nil { month = m }
                else { month = try await APIClient.shared.latestMonth() ?? LedgerDate.thisMonth }
                return
            }
            let asked = month!
            if loaded != asked {
                // Never one month's purchases under another month's name, even offline.
                entries = await APIClient.shared.kept({ try await APIClient.shared.month(asked) }) ?? []
                loaded = nil
                if !entries.isEmpty { LaunchTrace.mark("Narrative shows \(entries.count) kept") }
            }
            // A month that began since this device last looked.
            async let newest = APIClient.shared.latestMonth()
            async let oldest = try? APIClient.shared.firstMonth()
            let rows = try await APIClient.shared.month(asked)
            if rows != entries { entries = rows }
            loaded = asked
            LaunchTrace.mark("Narrative shows \(rows.count)")
            error = nil
            first = await oldest
            let recent = try await newest
            latest = recent
            none = recent == nil && rows.isEmpty
            if let recent, recent != asked, !stepped { month = recent; return }
        } catch { if !Task.isCancelled { self.error = session.handle(error) } }
        loading = false
    }
}

/// A row that opens in place: the system's own right-hand arrow, turned when open.
/// Not a DisclosureGroup, whose rows share one cell and can't be swiped.
private struct OpensRow: View {
    let title: String
    let open: Bool
    var body: some View {
        HStack {
            Text(title).font(TypeRamp.caption)
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                .rotationEffect(.degrees(open ? 90 : 0)).accessibilityHidden(true)
        }
        .foregroundStyle(Color.brandTextMuted).tapTarget()
    }
}

/// DESIGN C3.2: a theme a tap turns on or off. Where a theme is only named, see ThemeNames.
struct ValueChip: View {
    let name: String
    let isOn: Bool
    /// On Story's row of chips: how many memos the theme holds.
    var count: Int?
    /// W2: each theme in its own color (D14), as a mark: a dot beside the name, and a
    /// stroke of the color when the theme is on. The words stay ink (DESIGN C3).
    var body: some View {
        let hue = ThemeHue.color(name)
        HStack(spacing: Spacing.s1) {
            Image(systemName: isOn ? "checkmark.circle.fill" : "circle.fill")
                .font(.system(size: isOn ? 12 : 8)).foregroundStyle(hue)
            Text(name).font(TypeRamp.caption)
            if let count { Text("\(count)").font(TypeRamp.caption).monospacedDigit().foregroundStyle(Color.brandTextMuted) }
        }
        .padding(.horizontal, Spacing.s3).padding(.vertical, Spacing.s1)
        .overlay(Capsule().strokeBorder(isOn ? hue : Color.brandBorder, lineWidth: isOn ? 2 : 1))
        .foregroundStyle(Color.brandText)
    }
}
#endif
