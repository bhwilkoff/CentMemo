#if os(iOS) || os(macOS)
import SwiftUI
import UniformTypeIdentifiers

/// Values, money in (import, Apple Wallet), connecting Claude, and the account.
struct SettingsView: View {
    @Environment(SessionStore.self) private var session
    @State private var values: [LifeValue] = []
    @State private var error: String?
    /// Where it happened: it shows under that part of Settings.
    @State private var errorAt = SettingsPane.account
    @State private var deleting = false
    @State private var cardImported = false
    @State private var confirmDelete = false
    @State private var copied = false
    @State private var removing: LifeValue?
    @State private var walletAccounts: [WalletAccount] = []
    @State private var unshared: Set<String> = []
    @State private var claudeWallet = APIClient.ClaudeWallet()
    @State private var claudeChoice = NewestChoice()
    @State private var walletRemoval: WalletRemoval?
    private let finance = FinanceSources.current
    @FocusState private var naming: String?
    @State private var savedNames: [String: String] = [:]
    @State private var unsentAtSignOut = 0
    @State private var confirmSignOut = false

    @Environment(\.horizontalSizeClass) private var width
    @State private var pane: SettingsPane = {
        #if DEBUG
        // DEBUG door APP_START_PANE=themes (design_shots on the Duo's two panes).
        if let raw = ProcessInfo.processInfo.environment["APP_START_PANE"], let p = SettingsPane(rawValue: raw) { return p }
        #endif
        return .look
    }()

    var body: some View {
        panes
            .asksAboutImports(from: .settings)
            .onChange(of: naming) { old, _ in if let old { Task { await rename(old) } } }
            .onDisappear { for v in values { Task { await rename(v.id) } } }
            .alert(unsentAtSignOut == 1 ? "1 memo isn’t sent yet" : "\(unsentAtSignOut) memos aren’t sent yet", isPresented: $confirmSignOut) {
                Button("Stay signed in", role: .cancel) { }
                Button("Sign out and discard", role: .destructive) { Task { await session.signOut() } }
            } message: {
                Text("Connect to the internet to send them, or sign out and lose them.")
            }
    }

    /// Sends what is waiting first; asks before discarding what can't be sent.
    private func signOut() async {
        await APIClient.shared.sendUnsent()
        unsentAtSignOut = APIClient.shared.unsent().count
        if unsentAtSignOut == 0 { await session.signOut() } else { confirmSignOut = true }
    }

    @ViewBuilder private var panes: some View {
        #if os(macOS)
        // The Mac's Settings window: one tab per section, in the app menu (⌘,).
        TabView(selection: $pane) {
            ForEach(SettingsPane.allCases) { p in
                Tab(p.title, systemImage: p.symbol, value: p) {
                    Form {
                        section(p).listRowBackground(Color.brandSurface)
                        problem(p)
                    }
                    .cardForm()
                    .grounded()
                }
            }
        }
        .modifier(DeleteAccountAlert(shown: $confirmDelete) { await deleteAccount() })
        .modifier(RemoveThemeAlert(theme: $removing) { await remove($0) })
        .modifier(RemoveWalletAlert(removal: $walletRemoval) { await removeWallet($0) })
        .task(id: session.dataVersion) { await load() }
        .task(id: session.dataVersion) { await loadWallet() }
        #else
        phone
        #endif
    }

    private var phone: some View {
        Group {
            if width == .regular {
                // The open Duo (Ben, 2026-11-23): "work like a regular sidebar with the
                // actual settings showing on the right", one stack for the screen and
                // the list as a plain column, as TwoPane (Ear Drama iOS-DESIGN 3.6e).
                HStack(spacing: 0) {
                    List {
                        ForEach(SettingsPane.allCases) { p in
                            Button { pane = p; Haptic.selection() } label: {
                                Label(p.title, systemImage: p.symbol).frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(pane == p ? Color.brandSurfaceAlt : Color.clear)
                            .accessibilityAddTraits(pane == p ? .isSelected : [])
                            .accessibilityIdentifier("settings-pane-\(p.rawValue)")
                            .onGround().columnRowInsets()
                        }
                    }
                    .listStyle(.plain)
                    .columnTitle("Settings")
                    .frame(width: 380)
                    Divider()
                    // W5: the choices keep a reading width beside the list, and start at the divider.
                    Form {
                        section(pane).listRowBackground(Color.brandSurface)
                        problem(pane)
                    }
                    .modifier(PaneMargins(on: true))
                    .frame(maxWidth: Room.measure + PaneEdges.pane * 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                Form {
                    ForEach(SettingsPane.allCases) { p in
                        section(p).listRowBackground(Color.brandSurface)
                        problem(p)
                    }
                }
            }
        }
        .grounded()
        .columnBar("Settings")
        .modifier(DeleteAccountAlert(shown: $confirmDelete) { await deleteAccount() })
        .modifier(RemoveThemeAlert(theme: $removing) { await remove($0) })
        .modifier(RemoveWalletAlert(removal: $walletRemoval) { await removeWallet($0) })
        .task(id: session.dataVersion) { await load() }
        .task(id: session.dataVersion) { await loadWallet() }
    }

    /// An iPad never has Wallet's data, and shows what the iPhone sent.
    private var onPad: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad
        #else
        false
        #endif
    }

    /// Something to choose about: this device can read Wallet, or the account already holds its purchases.
    private var offersClaudeWallet: Bool {
        ConnectorPolicy.sharesWallet && claudeWallet.offered && (finance.unavailableReason == nil || !walletAccounts.isEmpty)
    }

    @ViewBuilder private func problem(_ p: SettingsPane) -> some View {
        if let error, errorAt == p { Section { Text(error).foregroundStyle(Color.semanticError) } }
    }
    /// A load this page itself dropped, for a newer one, is not a failure to show.
    private func failed(_ p: SettingsPane, _ e: Error) {
        guard !Task.isCancelled, (e as? URLError)?.code != .cancelled else { return }
        error = session.handle(e); errorAt = p
    }

    @ViewBuilder private func section(_ p: SettingsPane) -> some View {
        switch p {
        case .look:
            Section(header: Text("Color").foregroundStyle(Color.brandTextMuted)) {
                FlowLayout(spacing: Spacing.s3) {
                    ForEach(Ground.allCases) { g in
                        Button { Task { do { try await session.choose(g); error = nil } catch { failed(.look, error) } } } label: {
                            VStack(spacing: Spacing.s1) {
                                Circle().fill(g.color).frame(width: 40, height: 40)
                                    .overlay(Circle().strokeBorder(session.ground == g ? Color.brandPrimary : Color.brandBorder,
                                                                   lineWidth: session.ground == g ? 3 : 1))
                                Text(g.name).font(TypeRamp.caption).fixedSize()
                                    .fontWeight(session.ground == g ? .semibold : .regular)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(g.name)
                        .accessibilityIdentifier("ground-\(g.rawValue)")
                        .accessibilityAddTraits(session.ground == g ? .isSelected : [])
                    }
                }
                .frame(maxWidth: .infinity)
            }
        case .themes:
            Section(header: Text("Themes").foregroundStyle(Color.brandTextMuted)) {
                if values.isEmpty {
                    Text("Add a starter theme below, or name one on any memo.").foregroundStyle(Color.brandTextMuted)
                }
                ForEach($values) { $v in
                    HStack(spacing: Spacing.s3) {
                        Capsule().fill(ThemeHue.color(v.name)).frame(width: 4, height: 22)
                        TextField("Theme", text: $v.name).labelsHidden()
                            .focused($naming, equals: v.id)
                            .onSubmit { Task { await rename(v.id) } }
                        #if os(macOS)
                        // The Mac's forms have no swipe.
                        Button("Remove \(v.name)", systemImage: "minus.circle") { removing = v }
                            .labelStyle(.iconOnly).buttonStyle(.borderless)
                            .help("Remove this theme")
                        #endif
                    }
                }
                .onDelete { idx in removing = idx.first.map { values[$0] } }
            }
            // D14: Ben's starter themes the person doesn't have yet, each in the
            // color it would take.
            let held = Set(values.map { Themes.key($0.name) })
            if Themes.starters.contains(where: { !held.contains(Themes.key($0.name)) }) {
                Section(header: Text("Starter themes").foregroundStyle(Color.brandTextMuted)) {
                    StarterThemeRows(held: values) { s in await addStarter(s) }
                }
            }
        case .moneyIn:
            Section {
                ImportButton(from: .settings)
                // Ben: "share the documented path for each of the csv pathways to
                // allow for easier import." Same words as the web's Import page.
                DisclosureGroup("Where to get a CSV") {
                    ExportPathRows()
                }
                .accessibilityIdentifier("export-paths")
                if let reason = finance.unavailableReason {
                    VStack(alignment: .leading, spacing: Spacing.s1) {
                        Text("Apple Wallet")
                        Text(onPad ? "Connect Apple Wallet in CentMemo on your iPhone, and your purchases appear here too." : reason)
                            .font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted)
                    }
                    .accessibilityElement(children: .combine)
                } else {
                    WalletSyncButton(finance: finance)
                    if cardImported || !walletAccounts.isEmpty {
                        Text("Use Apple Wallet or an Apple Card export, not both. A purchase in both shows twice.")
                            .font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted)
                            .accessibilityIdentifier("wallet-and-export")
                    }
                }
                ForEach(walletAccounts.filter { unshared.contains($0.sourceID) }) { a in
                    VStack(alignment: .leading, spacing: Spacing.s1) {
                        Text("You no longer share \(a.displayName) with CentMemo.").font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted)
                        Button("Delete \(a.displayName) purchases", role: .destructive) { walletRemoval = .account(a) }
                            .accessibilityIdentifier("wallet-delete-one")
                    }
                }
                if !walletAccounts.isEmpty {
                    Button("Delete Apple Wallet purchases", role: .destructive) { walletRemoval = .everything }
                        .accessibilityIdentifier("wallet-delete")
                }
            } header: {
                Text("Bring in purchases").foregroundStyle(Color.brandTextMuted)
            } footer: {
                // FinanceKit Addendum 3.3: what is read, how it is used, and the policy,
                // shown before the person is asked for access.
                if finance.unavailableReason == nil {
                    Text(LocalizedStringKey(ConnectorPolicy.walletNotice)).foregroundStyle(Color.brandTextMuted)
                }
            }
        case .links:
            YourLinksSection()
        case .claude:
            Section {
                Text(APIClient.mcpURL).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                Button(copied ? "Copied" : "Copy connector address") {
                    Clipboard.copy(APIClient.mcpURL)
                    copied = true
                }
            } header: {
                Text("Connect Claude").foregroundStyle(Color.brandTextMuted)
            } footer: {
                let later = claudeWallet.offered && !offersClaudeWallet ? " " + ConnectorPolicy.switchComesLater : ""
                Text(ConnectorPolicy.claudeReads + later + " In Claude, open Settings, then Connectors, then Add custom connector.").foregroundStyle(Color.brandTextMuted)
            }
            if offersClaudeWallet {
                Section {
                    Toggle("Let Claude read Apple Wallet purchases", isOn: Binding(get: { claudeWallet.allowed }, set: { on in Task { await letClaude(on) } }))
                        .accessibilityIdentifier("claude-wallet")
                } footer: {
                    Text(ConnectorPolicy.walletChoice).foregroundStyle(Color.brandTextMuted)
                }
            }
        case .account:
            Section(header: Text("Account").foregroundStyle(Color.brandTextMuted)) {
                if let email = session.email, !Self.hidesAddress { LabeledContent("Signed in as", value: email) }
                Button("Sign out") { Task { await signOut() } }
                Button(deleting ? "Deleting…" : "Delete account", role: .destructive) { confirmDelete = true }.disabled(deleting)
            }
        case .about:
            AboutSection()
        }
    }

    /// The store's picture of this page shows no address (WalletSyncUITests). Never on in a release.
    private static var hidesAddress: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["APP_HIDE_ADDRESS"] == "1"
        #else
        false
        #endif
    }

    private func load() async {
        if values.isEmpty, let held = await APIClient.shared.kept({ try await APIClient.shared.values() }) { adopt(held) }
        do { adopt(try await APIClient.shared.values()); if errorAt == .themes { error = nil } } catch { failed(.themes, error) }
    }
    private func addStarter(_ s: Themes.Starter) async {
        do {
            _ = try await APIClient.shared.addValue(s.name)
            adopt(try await APIClient.shared.values())
            session.didChangeData()
            Haptic.success()
        } catch { failed(.themes, error) }
    }
    private func loadWallet() async {
        let asked = claudeChoice.asked
        if let found = try? await APIClient.shared.claudeWallet(), claudeChoice.stands(asked) { claudeWallet = found }
        cardImported = (try? await APIClient.shared.hasImportedAppleCard()) ?? cardImported
        guard let held = try? await APIClient.shared.walletAccounts() else { return }
        unshared = held.isEmpty ? [] : await finance.unshared(since: Shared.financeToken(FinanceSources.tokenKey(session.email)))
        walletAccounts = held
    }
    private func letClaude(_ on: Bool) async {
        claudeChoice.begin()
        defer { claudeChoice.end() }
        let before = claudeWallet.allowed
        claudeWallet.allowed = on
        do { try await APIClient.shared.setClaudeWallet(on); if errorAt == .claude { error = nil } }
        catch { claudeWallet.allowed = before; failed(.claude, error) }
    }
    private func removeWallet(_ r: WalletRemoval) async {
        do {
            try await r.perform(email: session.email)
            await loadWallet()
            session.didChangeData()
            Haptic.success()
        } catch {
            failed(.moneyIn, error)
            Haptic.error()
        }
    }
    /// A name is saved on Return, on leaving the field, and on leaving the screen; an empty
    /// or refused one goes back to what it was.
    private func rename(_ id: String) async {
        guard let i = values.firstIndex(where: { $0.id == id }), let old = savedNames[id] else { return }
        let new = values[i].name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard new != old else { return }
        guard !new.isEmpty else { values[i].name = old; return }
        savedNames[id] = new
        do { try await APIClient.shared.renameValue(id, to: new); session.didChangeData() }
        catch {
            savedNames[id] = old
            if let i = values.firstIndex(where: { $0.id == id }) { values[i].name = old }
            failed(.themes, error)
        }
    }
    private func adopt(_ fresh: [LifeValue]) {
        values = fresh
        savedNames = Dictionary(fresh.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
    }
    private func remove(_ v: LifeValue) async {
        do { try await APIClient.shared.deleteValue(v.id); session.didChangeData() } catch { failed(.themes, error) }
    }
    private func deleteAccount() async {
        var code: String?
        if !SessionStore.isSynthetic(session.email) {
            switch await AppleReauthorization.ask() {
            case .canceled: return
            case .code(let c): code = c
            case .unavailable: break
            }
        }
        deleting = true
        defer { deleting = false }
        do { try await session.deleteAccount(appleCode: code) } catch { failed(.account, error) }
    }
}

private struct AboutSection: View {
    var body: some View {
        Section {
            link("Privacy", "privacy")
            link("Terms", "terms")
            link("Support", "support")
        }
    }

    /// C2: links are the pencil. A Mac link ignores the tint, and a color set on its section too.
    private func link(_ title: String, _ page: String) -> some View {
        Link(destination: URL(string: "https://centmemo.com/\(page)/")!) {
            Text(title).foregroundStyle(Color.brandPrimary)
        }
    }
}

#if os(macOS)
/// The Mac's Settings window can be open with nobody signed in.
struct SignedOutSettings: View {
    var body: some View {
        Form {
            Section { Text("Sign in to see your settings.") }
            AboutSection()
        }
        .cardForm()
        .grounded()
    }
}
#endif

/// Removing a theme takes it off every memo that wears it, so it asks first.
private struct RemoveThemeAlert: ViewModifier {
    @Binding var theme: LifeValue?
    let remove: (LifeValue) async -> Void
    func body(content: Content) -> some View {
        content.alert("Remove “\(theme?.name ?? "")”?", isPresented: Binding(get: { theme != nil }, set: { if !$0 { theme = nil } }), presenting: theme) { v in
            Button("Keep it", role: .cancel) { }
            Button("Remove from all memos", role: .destructive) { Task { await remove(v) } }
        } message: { _ in
            Text("It comes off every memo that has it. Your memos stay.")
        }
    }
}

/// The memos go with the purchases, so it says so and asks first.
private struct RemoveWalletAlert: ViewModifier {
    @Binding var removal: WalletRemoval?
    let remove: (WalletRemoval) async -> Void
    private var name: String { if case .account(let a) = removal { a.displayName } else { "Apple Wallet" } }
    func body(content: Content) -> some View {
        content.alert("Delete \(name) purchases?", isPresented: Binding(get: { removal != nil }, set: { if !$0 { removal = nil } }), presenting: removal) { r in
            Button("Keep them", role: .cancel) { }
            Button("Delete purchases and memos", role: .destructive) { Task { await remove(r) } }
        } message: { _ in
            Text("This also deletes the memos you wrote on them, and can't be undone. Purchases you imported stay.")
        }
    }
}

/// An alert, not a confirmation dialog: iOS 26 shows that dialog as a sheet with
/// only the destructive button (cancel-role buttons hidden), and a permanent
/// action needs a visible way back (seen on the iPhone 12, 2026-11-22).
private struct DeleteAccountAlert: ViewModifier {
    @Binding var shown: Bool
    let delete: () async -> Void
    func body(content: Content) -> some View {
        content.alert("Delete your account?", isPresented: $shown) {
            Button("Keep my account", role: .cancel) { }
            Button("Delete everything, permanently", role: .destructive) { Task { await delete() } }
        } message: {
            Text("This removes every event, memo, and theme, and can't be undone.")
        }
    }
}

/// The Settings sidebar's sections at regular width; compact width shows them all in one list.
enum SettingsPane: String, CaseIterable, Identifiable {
    case look, themes, moneyIn, links, claude, account, about
    var id: String { rawValue }
    var title: String {
        switch self {
        case .look: "Color"
        case .themes: "Themes"
        case .moneyIn: "Bring in purchases"
        case .links: "Your links"
        case .claude: "Connect Claude"
        case .account: "Account"
        case .about: "Privacy and terms"
        }
    }
    var symbol: String {
        switch self {
        case .look: "paintpalette"
        case .themes: "tag"
        case .moneyIn: "tray.and.arrow.down"
        case .links: "link"
        case .claude: "powerplug"
        case .account: "person.crop.circle"
        case .about: "hand.raised"
        }
    }
}

/// Each source's documented CSV export path (docs/research/p2p-csv-export-paths.md).
struct ExportPath {
    let name: String, steps: String
    static let all = [
        ExportPath(name: "Your bank", steps: "On your bank's website, open the account and look for Export or Download, then choose CSV. CentMemo asks about anything the file leaves out."),
        ExportPath(name: "Apple Card", steps: "In Wallet, open Apple Card, then Card Balance, then Export Transactions (CSV). Or export from card.apple.com."),
        ExportPath(name: "Venmo", steps: "In Venmo, tap Me, then the gear, then Statements. Pick a month and download it, once for each month you want."),
        ExportPath(name: "PayPal", steps: "On paypal.com (the app can't export): open Activity, tap the download icon, choose Custom, pick up to 12 months and CSV. Big reports can take a while; PayPal emails you."),
        ExportPath(name: "Cash App", steps: "On cash.app/account (the app gives PDFs only): open Activity and tap the CSV button next to search."),
    ]
}

struct ExportPathRows: View {
    var body: some View {
        ForEach(ExportPath.all, id: \.name) { p in
            VStack(alignment: .leading, spacing: 2) {
                Text(p.name).font(TypeRamp.bodyStrong)
                Text(p.steps).font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted)
            }
        }
    }
}

/// The same paths from an empty Unexamined, where a person has no file yet.
struct ExportPathsButton: View {
    @Environment(SessionStore.self) private var session
    @State private var shown = false
    @State private var picked: Result<URL, Error>?
    private var status = ImportStatus.shared

    var body: some View {
        Button("Where to get a CSV") { shown = true }
            .accessibilityIdentifier("export-paths-first")
            // The file is read once these steps have gone: its questions are a sheet too.
            .sheet(isPresented: $shown, onDismiss: {
                guard let file = picked else { return }
                picked = nil
                Task { await status.open(file, from: .unexamined, session) }
            }) {
                ExportPathsSheet { picked = $0; shown = false }
                    #if os(macOS)
                    .frame(minWidth: 460, minHeight: 520)
                    #endif
            }
    }
}

/// The steps for each place, and the way to bring the file in once it is saved.
struct ExportPathsSheet: View {
    let chose: (Result<URL, Error>) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var picking = false

    var body: some View {
        NavigationStack {
            Form {
                ExportPathRows()
                    .listRowBackground(Color.brandSurface)
                    #if os(iOS)
                    // Close rows: all five places are on the shortest screen, the closed Duo.
                    .listRowInsets(EdgeInsets(top: Spacing.s2, leading: Spacing.s4, bottom: Spacing.s2, trailing: Spacing.s4))
                    #endif
            }
                .cardForm()
                // The card and the button share one margin, also beside the Duo's status strip.
                .contentMargins(.horizontal, Spacing.s4, for: .scrollContent)
                .grounded()
                .pinnedBelow {
                    Button { picking = true } label: { Text("Choose a file").frame(maxWidth: 320) }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .accessibilityIdentifier("choose-a-file")
                        .frame(maxWidth: .infinity)
                        .padding(Spacing.s4)
                }
                .navigationTitle("Where to get a CSV")
                .inlineTitle()
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
                .fileImporter(isPresented: $picking, allowedContentTypes: ImportStatus.fileTypes, onCompletion: chose)
        }
        // A sheet doesn't take the app's tint everywhere it opens, and the button is an action.
        .tint(Color.brandPrimary)
        #if os(iOS)
        // An iPad's small sheet cut the last place off; a page holds all of them.
        .presentationSizing(.page)
        #endif
    }
}

/// Where an import was asked for: its questions open over that screen.
enum ImportPlace { case settings, unexamined, narrative }

/// An import from the file to its answer. It outlives the button that began it: a list rebuilds
/// its rows while an import runs, and the questions and the result must still appear (Decision 057).
@Observable @MainActor
final class ImportStatus {
    static let shared = ImportStatus()
    static let fileTypes: [UTType] = [.commaSeparatedText, .tabSeparatedText, .plainText]
    var text: String?
    var checking: PendingImport?
    private(set) var working = false

    func open(_ picked: Result<URL, Error>, from place: ImportPlace, _ session: SessionStore) async {
        do {
            let url = try picked.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            await read(BankFile.text(try Data(contentsOf: url)), filename: url.lastPathComponent, from: place, session)
        } catch {
            text = session.handle(error)
            Haptic.error()
        }
    }

    func read(_ csv: String, filename: String, from place: ImportPlace, _ session: SessionStore) async {
        do {
            let file = try OpenedFile(csv)
            if file.asksAccount || file.askOrder != nil {
                if file.asksAccount, file.first == nil { text = "No purchases found in this file."; Haptic.error(); return }
                checking = PendingImport(file: file, filename: filename, place: place)
            } else {
                await keep(file, try file.rows(.init()), .init(), filename: filename, session)
            }
        } catch {
            text = session.handle(error)
            Haptic.error()
        }
    }

    func keep(_ file: OpenedFile, _ rows: [ImportRow], _ answers: BankFile.Answers, filename: String, _ session: SessionStore) async {
        working = true
        defer { working = false }
        let account: ImportAccount = switch file.kind {
        case .known(let kind): ImportAccount(kind)
        case .bank: ImportAccount(bank: answers.account, rows: rows, card: answers.plainIsSpent == true)
        }
        guard !rows.isEmpty else {
            text = "No purchases found in this \(account.displayName) file."
            Haptic.error()
            return
        }
        do {
            let r = try await APIClient.shared.importExport(account, rows, filename: filename)
            text = "\(account.displayName): \(r.inserted) new" + (r.skipped > 0 ? ", \(r.skipped) already in CentMemo." : ".")
            session.didChangeData()
            Haptic.success()
        } catch {
            text = session.handle(error)
            Haptic.error()
        }
    }
}

extension View {
    /// Asks what a bank's file leaves out. It stands on the screen, not on the button: a row a
    /// list rebuilds would take the open questions with it.
    func asksAboutImports(from place: ImportPlace) -> some View { modifier(ImportQuestions(place: place)) }
}

private struct ImportQuestions: ViewModifier {
    let place: ImportPlace
    @Environment(SessionStore.self) private var session
    private var status = ImportStatus.shared

    init(place: ImportPlace) { self.place = place }

    func body(content: Content) -> some View {
        let mine = status.checking?.place == place ? status.checking : nil
        content.sheet(item: Binding(get: { mine }, set: { if $0 == nil { status.checking = nil } })) { p in
            ImportCheckView(p) { answers, rows in Task { await status.keep(p.file, rows, answers, filename: p.filename, session) } }
        }
    }
}

/// Picks a CSV export with the system file importer and imports it through the same idempotent path as the web (Decision 057).
struct ImportButton: View {
    let place: ImportPlace
    @Environment(SessionStore.self) private var session
    @State private var picking = false
    private var status = ImportStatus.shared

    init(from place: ImportPlace) { self.place = place }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s1) {
            Button(status.working ? "Importing…" : "Import a CSV") { picking = true }.disabled(status.working)
            if let result = status.text { Text(result).font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted).accessibilityIdentifier("import-result") }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: ImportStatus.fileTypes) { picked in
            Task { await status.open(picked, from: place, session) }
        }
        #if DEBUG
        // DEBUG door APP_IMPORT_SAMPLE=1: the same import, fed a three-row Apple Card
        // export, so a device run needs no Files picker (ImportUITests).
        .task {
            // Once per launch: a view's task can start again before the first reports.
            let door = ProcessInfo.processInfo.environment["APP_IMPORT_SAMPLE"]
            if let door, !Self.sampleImported {
                Self.sampleImported = true
                // The Mac's Settings window opens before the test sign-in has finished, and
                // closes over a switch of accounts: wait for the named one, outside the view.
                let who = ProcessInfo.processInfo.environment["APP_TEST_EMAIL"]?.lowercased()
                Task {
                    for _ in 0..<60 where !session.isSignedIn || session.email?.lowercased() != who {
                        try? await Task.sleep(for: .seconds(0.5))
                    }
                    guard session.isSignedIn, session.email?.lowercased() == who else { return }
                    await status.read(door == "venmo" ? Self.venmoSample : door == "bank" ? Self.bankSample : Self.sample, filename: "sample.csv", from: place, session)
                }
            }
        }
        #endif
    }

    #if DEBUG
    static var sampleImported = false
    /// tests/fixtures/venmo-sample.csv, word for word.
    static let venmoSample = #"""
    Account Statement - (@sample-person) ,,,,,,,,,,,,,,,,,,,,,
    Account Activity,,,,,,,,,,,,,,,,,,,,,
    ,ID,Datetime,Type,Status,Note,From,To,Amount (total),Amount (tip),Amount (tax),Amount (fee),Tax Rate,Tax Exempt,Funding Source,Destination,Beginning Balance,Ending Balance,Statement Period Venmo Fees,Terminal Location,Year to Date Venmo Fees,Disclaimer
    ,,,,,,,,,,,,,,,,$12.50,,,,,
    ,3912345678901234567,2026-11-03T18:33:12,Payment,Complete,"Pizza night 🍕, my half",Sample Person,Alex Rivera,- $18.50,,0,,0,,Apple Card,,,,,Venmo,,
    ,3912345678901234568,2026-11-05T09:01:44,Payment,Complete,Concert tickets,Jordan Lee,Sample Person,+ $40.00,,0,,0,,,Venmo balance,,,,Venmo,,
    ,3912345678901234569,2026-11-09T21:10:02,Standard Transfer,Issued,,,,"- $1,021.50",,0,,0,,,Bank,,,,Venmo,,
    ,,,,,,,,,,,,,,,,,$12.50,$0.00,,$0.00,
    ,,,,,,,,,,,,,,,,,,,,,"In case of errors or questions about your
    electronic transfers, contact us."
    """#
    /// A bank's file with dates that read both ways, and no currency.
    static let bankSample = """
    Date,Amount,Description
    03/11/2026,-18.50,SURF SHOP
    04/11/2026,-6.00,FERRY
    05/11/2026,-23.75,CORNER BAKERY
    07/11/2026,-54.20,FARMERS MARKET
    08/11/2026,-12.00,CITY MUSEUM
    10/11/2026,-36.40,GARDEN SUPPLY
    12/11/2026,-8.25,HARBOR COFFEE
    """
    static let sample = """
    Transaction Date,Clearing Date,Description,Merchant,Category,Type,Amount (USD),Purchased By
    11/18/2026,11/19/2026,"BLUE PAN PIZZA 3930 W 38TH AVE DENVER 80212 CO USA",Blue Pan Pizza,Restaurants,Purchase,64.37,Sample Person
    11/16/2026,11/17/2026,"DENVER ZOO 2300 STEELE ST DENVER 80205 CO USA",Denver Zoo,Entertainment,Purchase,82.00,Sample Person
    11/14/2026,,"APPLE.COM/BILL ONE APPLE PARK WAY 866-712-7753 95014 CA USA",Apple Services,Other,Purchase,9.99,Sample Person
    """
    #endif
}

/// Connect Apple Wallet: asks FinanceKit for access, then syncs changes since
/// the saved history token (Decision 057). DEBUG builds can use the sample
/// source (APP_SAMPLE_FINANCE=1) because the simulator and an unentitled build
/// have no Wallet data.
struct WalletSyncButton: View {
    let finance: FinanceSource
    /// The filled button on the empty screen.
    var prominent = false
    @Environment(SessionStore.self) private var session
    @State private var working = false
    @State private var result: String?

    private var tokenKey: String { FinanceSources.tokenKey(session.email) }
    /// What a sync did: some of these events may be ones the bank changed.
    static func said(_ n: Int, _ accounts: Int) -> String {
        accounts == 0 ? "No Apple Card, Apple Cash, or Savings account in Apple Wallet is shared with CentMemo."
            : n == 0 ? "Nothing new in Apple Wallet."
            : "\(n.formatted()) new or changed event\(n == 1 ? "" : "s") from \(accounts) account\(accounts == 1 ? "" : "s")."
    }
    /// A saved history token means Wallet is connected and the tap brings what is new.
    /// Read with dataVersion, because a deletion elsewhere on the screen clears the token.
    private var connected: Bool { session.dataVersion >= 0 && Shared.financeToken(tokenKey) != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s1) {
            Group {
                let title = working ? "Syncing…" : connected ? "Sync Apple Wallet" : "Connect Apple Wallet"
                if prominent {
                    // The style's own white label vanishes on dark mode's pale primary.
                    Button { Task { await sync() } } label: { Text(title).foregroundStyle(Color.brandOnPrimary) }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button(title) { Task { await sync() } }
                }
            }
                .disabled(working)
                .accessibilityIdentifier("wallet-sync")
            if let result {
                Text(result).font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted)
                    .accessibilityIdentifier("wallet-result")
            }
        }
        .onChange(of: connected) { _, now in if !now { result = nil } }
    }

    private func sync() async {
        working = true
        defer { working = false }
        // Real Wallet data never syncs into a synthetic account (it once did, from a
        // test build left signed in on a personal phone, 2026-11-22).
        if finance.isWallet, SessionStore.isSynthetic(session.email) {
            result = "This is a test account. Sign out and sign in with Apple to connect your Wallet."
            Haptic.error()
            return
        }
        do {
            guard try await finance.requestAccess() else {
                result = "Apple Wallet access wasn't allowed. You can change this in Settings, Privacy & Security, Financial Data."
                return
            }
            let (r, accounts) = try await FinanceSources.sync(finance, key: tokenKey)
            if finance.isWallet { FinanceBackgroundSync.enable() }
            result = Self.said(r.inserted, accounts)
            session.didChangeData()
            Haptic.success()
        } catch {
            result = session.handle(error)
            Haptic.error()
        }
    }
}
#endif
