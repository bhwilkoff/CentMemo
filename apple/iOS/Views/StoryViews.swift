#if os(iOS) || os(macOS)
import SwiftUI

struct ThemeShareItem: Identifiable { let name: String; var id: String { name } }

/// What the Story shows now: a month, or one theme. Shared by the shelf and the
/// reading column, which stand apart at medium and wide (DESIGN W4).
@Observable final class StoryModel {
    var scope: APIClient.StoryScope?
    var months: [String] = []
    var values: [LifeValue] = []
    var counts: [String: Int] = [:]
    var entries: [LedgerEntry] = []
    /// What `entries` answers: after a theme is chosen they are still the last list's, and a
    /// card or a link made then would carry the wrong memos.
    var loaded: APIClient.StoryScope?
    var showsItsOwn: Bool { scope != nil && loaded == scope }
    var loading = true
    var error: String?
    /// Every memo: whether another page is waiting.
    var hasMore = false
    var loadingMore = false

    var themeID: String? { if case .value(let id) = scope { id } else { nil } }
    var themeName: String? { themeID.flatMap { id in values.first { $0.id == id }?.name } }
    /// Themes are the Story's collections (Decision 065): the ones that hold memos.
    var shelf: [LifeValue] { values.filter { (counts[$0.id] ?? 0) > 0 } }
    var title: String {
        if let themeName { return themeName }
        if case .month(let m) = scope { return LedgerDate.monthName(m) }
        return scope == .every ? "Every memo" : "Story"
    }
    /// How many memos, once every one of them is here.
    var countLine: String? {
        entries.isEmpty || hasMore ? nil : "\(entries.count) \(entries.count == 1 ? "memo" : "memos")"
    }
    func addStarter(_ s: Themes.Starter, _ session: SessionStore) async {
        do {
            _ = try await APIClient.shared.addValue(s.name)
            values = try await APIClient.shared.values()
            session.didChangeData()
            Haptic.success()
        } catch { self.error = session.handle(error) }
    }
    func everyMemo() { scope = .every }

    func load(_ session: SessionStore) async {
        loading = true
        if loaded == nil || loaded != scope { await APIClient.shared.kept { try await self.read() } }
        do {
            try await read()
            error = nil
        } catch { if !Task.isCancelled { self.error = session.handle(error) } }
        loading = false
    }

    private func read() async throws {
        async let newest = APIClient.shared.latestMonth()
        async let themes = APIClient.shared.values()
        async let counted = try? APIClient.shared.themeCounts()
        async let memoSpan = try? APIClient.shared.memoMonths()
        let latest = try await newest ?? LedgerDate.thisMonth
        // Every month from the first memo to the latest one, so none is out of reach.
        var listed: [String] = []
        if let span = await memoSpan {
            var m = span.last
            while m >= span.first { listed.append(m); m = LedgerDate.step(m, by: -1) }
        }
        values = try await themes
        counts = await counted ?? [:]
        if scope == nil { scope = .month(latest) }
        if case .month(let m) = scope, !listed.contains(m) { listed = (listed + [m]).sorted(by: >) }
        months = listed
        let asked = scope!
        // A reload keeps as many pages as the person had opened.
        // The server hands out 1,000 rows at most; past that, Show more stays.
        let limit = min(1000, max(APIClient.storyPage, loaded == asked ? entries.count : 0))
        let found = try await APIClient.shared.stories(asked, limit: limit)
        guard asked == scope else { return }
        entries = found
        hasMore = asked == .every && found.count == limit
        loaded = asked
    }

    func loadMore(_ session: SessionStore) async {
        guard scope == .every, showsItsOwn, !loadingMore else { return }
        loadingMore = true
        defer { loadingMore = false }
        do {
            let next = try await APIClient.shared.stories(.every, offset: entries.count)
            guard scope == .every else { return }
            entries += next
            hasMore = next.count == APIClient.storyPage
        } catch { self.error = session.handle(error) }
    }
}

/// The next page of Every memo.
struct MoreMemos: View {
    let model: StoryModel
    @Environment(SessionStore.self) private var session
    var body: some View {
        if model.scope == .every && model.showsItsOwn && model.hasMore {
            Button(model.loadingMore ? "Loading…" : "Show more") { Task { await model.loadMore(session) } }
                .disabled(model.loadingMore)
                .accessibilityIdentifier("story-more")
        }
    }
}

/// The Story, read in order. Compact: one list that pushes. Medium and wide: the
/// shelf beside the reading column. The Mac places the two in its own columns.
struct StoryView: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.horizontalSizeClass) private var width
    @State private var model = StoryModel()

    var body: some View {
        LoadState(isLoading: model.loading && model.entries.isEmpty, error: model.error, holds: !model.entries.isEmpty, retry: { await model.load(session) }) {
            if width == .regular {
                HStack(spacing: 0) {
                    List { StoryShelf(model: model) }.listStyle(.plain).columnTitle("Story").frame(width: 320)
                    Divider()
                    StoryReading(model: model)
                }
            } else {
                List {
                    StoryShelf(model: model)
                    if model.entries.isEmpty {
                        Text("No memos here yet.").foregroundStyle(Color.brandTextMuted).onGround().columnRowInsets()
                    }
                    ForEach(model.entries) { e in
                        EntryLink(id: e.id) { StoryCard(entry: e) }
                            // A card on the box edge (16pt), its words 16pt inside it (DESIGN L2).
                            .listRowBackground(RoundedRectangle(cornerRadius: Radius.card).fill(Color.brandSurface).padding(.vertical, 4).padding(.horizontal, PaneEdges.box))
                            .listRowInsets(EdgeInsets(top: Spacing.s3, leading: PaneEdges.box * 2, bottom: Spacing.s3, trailing: PaneEdges.box * 2))
                            .listRowSeparator(.hidden)
                    }
                    MoreMemos(model: model).onGround().columnRowInsets()
                }
                .listStyle(.plain)
            }
        }
        .grounded()
        .columnBar("Story")
        .modifier(StoryChrome(model: model))
    }
}

/// The Story's share button and its loading, wherever its parts are placed.
struct StoryChrome: ViewModifier {
    let model: StoryModel
    @Environment(SessionStore.self) private var session
    @State private var sharingTheme: String?
    func body(content: Content) -> some View {
        content
            .toolbar {
                // D12: a whole theme as one card, when the Story shows one theme.
                if let name = model.themeName, model.showsItsOwn, !model.entries.isEmpty {
                    // W6: one Share; a picture or a link is chosen inside it.
                    Button("Share this theme", systemImage: "square.and.arrow.up") { sharingTheme = name }
                        .accessibilityIdentifier("share-theme")
                }
            }
            .sheet(item: Binding(get: { sharingTheme.map(ThemeShareItem.init) }, set: { sharingTheme = $0?.name })) { item in
                if let value = model.values.first(where: { $0.id == model.themeID }) {
                    OneShareSheet {
                        ShareThemeSheet(theme: item.name, entries: model.entries)
                    } page: {
                        MakeLinkSheet(theme: value, entries: model.entries)
                    }
                } else {
                    ShareThemeSheet(theme: item.name, entries: model.entries)
                }
            }
            .task(id: "\(session.dataVersion)-\(String(describing: model.scope))") { await model.load(session) }
            #if DEBUG
            // DEBUG door APP_START_THEME_SHARE=<theme>: that theme's Story with its share sheet up.
            .task {
                guard let name = ProcessInfo.processInfo.environment["APP_START_THEME_SHARE"] else { return }
                for _ in 0..<40 where !model.values.contains(where: { $0.name == name }) { try? await Task.sleep(for: .milliseconds(250)) }
                guard let value = model.values.first(where: { $0.name == name }) else { return }
                model.scope = .value(value.id)
                for _ in 0..<40 where !(model.showsItsOwn && !model.entries.isEmpty) { try? await Task.sleep(for: .milliseconds(250)) }
                sharingTheme = name
            }
            #endif
    }
}

/// The shelf: the themes that hold memos, then the month.
struct StoryShelf: View {
    @Bindable var model: StoryModel
    @Environment(SessionStore.self) private var session
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // W1: no themes yet, so the starters are offered here, each in its color.
        if model.values.isEmpty && !model.loading {
            Section {
                StarterThemeRows(held: model.values) { s in await model.addStarter(s, session) }
            } header: {
                Text("Themes gather your memos into stories. Start with one.").foregroundStyle(Color.brandTextMuted)
                    .font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted).textCase(nil)
            }
        }
        if !model.shelf.isEmpty {
            Section {
                if width != .regular {
                    // On a phone the themes are one row that slides, so the memos start near the top.
                    ScrollView(.horizontal) {
                        HStack(spacing: Spacing.s2) {
                            ForEach(model.shelf) { v in
                                let on = model.themeID == v.id
                                Button { choose(v, on: on) } label: {
                                    ValueChip(name: v.name, isOn: on, count: model.counts[v.id] ?? 0)
                                        .frame(minHeight: 44).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(on ? .isSelected : [])
                                .accessibilityIdentifier("theme-\(v.name)")
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .contentMargins(.horizontal, Spacing.s4, for: .scrollContent)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .onGround()
                } else {
                ForEach(model.shelf) { v in
                    let on = model.themeID == v.id
                    Button { choose(v, on: on) } label: {
                        HStack(spacing: Spacing.s3) {
                            Capsule().fill(ThemeHue.color(v.name)).frame(width: 4, height: 22)
                            Text(v.name).font(TypeRamp.bodyStrong).foregroundStyle(Color.brandText)
                            Spacer()
                            Text("\(model.counts[v.id] ?? 0)").font(TypeRamp.caption).monospacedDigit().foregroundStyle(Color.brandTextMuted)
                            if on { Image(systemName: "checkmark").foregroundStyle(Color.brandPrimary) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("theme-\(v.name)")
                    .onGround().columnRowInsets()
                }
                }
            } header: {
                Text("Themes").font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted).textCase(nil)
            }
        }
        Section {
            if model.themeID == nil {
                Picker("Month", selection: Binding(get: { model.scope ?? .month(LedgerDate.thisMonth) }, set: { model.scope = $0 })) {
                    Text("Every memo").tag(APIClient.StoryScope.every)
                    ForEach(model.months, id: \.self) { Text(LedgerDate.monthName($0, short: width == .regular && textSize.isAccessibilitySize)).tag(APIClient.StoryScope.month($0)) }
                }
                .columnRowInsets()
            } else {
                Button("Every memo") { model.everyMemo() }
                    .accessibilityIdentifier("every-memo")
                    .columnRowInsets()
            }
            if let count = model.countLine {
                Text(count)
                    .font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted)
                    .columnRowInsets(vertical: Spacing.s1)
                    .listRowSeparator(.hidden)
            }
        }
        .onGround()
    }

    /// A tap on the chosen theme returns to every memo.
    private func choose(_ v: LifeValue, on: Bool) {
        if on { model.everyMemo() } else { model.scope = .value(v.id) }
    }
}

/// D6: the memo is the headline; when and where are its footnote. No amount in a Story.
struct StoryCard: View {
    let entry: LedgerEntry
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s2) {
            Text(MemoText.styled(entry.memo?.body ?? "")).font(DisplayType.memo).foregroundStyle(Color.brandText)
            if let names = entry.memo?.valueNames, !names.isEmpty {
                FlowLayout(spacing: Spacing.s2) { ThemeNames(names: names) }
            }
            Text("\(LedgerDate.display(entry.txnDate)) · \(entry.displayMerchant)")
                .font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted)
        }
        .padding(.vertical, Spacing.s1)
    }
}

/// W4, W5: the memos as a page, one column no wider than reading allows.
struct StoryReading: View {
    let model: StoryModel
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var width
    /// Beside the shelf, the month stands level with the shelf's own title (W8).
    private var top: CGFloat { width == .regular ? 0 : Spacing.s8 }
    #else
    private let top = Spacing.s8
    #endif

    var body: some View {
        ScrollView {
            // Whole, not lazy: a page is 100 memos, few enough to lay out at once.
            VStack(alignment: .leading, spacing: Spacing.s8) {
                VStack(alignment: .leading, spacing: Spacing.s1) {
                    if let name = model.themeName {
                        Capsule().fill(ThemeHue.color(name)).frame(width: 40, height: 4)
                    }
                    Text(model.title).font(DisplayType.title).foregroundStyle(Color.brandPrimary)
                }
                .accessibilityAddTraits(.isHeader)
                if model.entries.isEmpty {
                    Text("No memos here yet.").foregroundStyle(Color.brandTextMuted)
                }
                ForEach(model.entries) { e in
                    EntryLink(id: e.id) { page(e) }.buttonStyle(.plain)
                }
                MoreMemos(model: model)
            }
            .frame(maxWidth: Room.measure, alignment: .leading)
            .padding(.horizontal, PaneEdges.pane)
            .padding(.bottom, Spacing.s8)
            .padding(.top, top)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("story-reading")
    }

    private func page(_ e: LedgerEntry) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s3) {
            Text(MemoText.styled(e.memo?.body ?? "")).font(DisplayType.memo).foregroundStyle(Color.brandText).lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
            FlowLayout(spacing: Spacing.s3) {
                HStack(spacing: Spacing.s3) {
                    StoreTile(name: e.displayMerchant, category: e.category, size: 28)
                    Text("\(e.displayMerchant) · \(LedgerDate.display(e.txnDate))")
                        .font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted)
                }
                if let names = e.memo?.valueNames, model.themeID == nil { ThemeNames(names: names, height: 28) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}
#endif
