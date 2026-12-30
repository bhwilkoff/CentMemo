import SwiftUI
import SwiftData

@main
struct CentMemoApp: App {
    // Owned here (not `.environment(AppStore())` inline) so a re-evaluated
    // Scene body never swaps in a fresh store and drops navigation state.
    @State private var store = AppStore()
    @State private var session = SessionStore()

    init() {
        #if os(iOS)
        NavigationLook.apply()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                // A new color redraws every view in its look (Decision 074); the
                // tab and the inbox's path live in the store, so they stay put.
                .id(session.ground)
                .environment(store)
                .environment(session)
                // Universal Links + custom-scheme dispatch.
                // On iOS 17+, .onOpenURL fires for BOTH Universal Links
                // AND custom schemes — do NOT use .onContinueUserActivity,
                // which silently misses Universal Links.
                //
                // Don't route directly from here. Drop the parsed request
                // into an "intent inbox" the root view consumes once
                // foregrounded — Siri intents, widget URLs, and Top Shelf
                // deep links all arrive through the same inbox, so routing
                // lives in exactly one place.
                .onOpenURL { url in
                    // FILL IN: route by url.scheme, then by path
                    // switch url.scheme {
                    // case "https": store.post(.item(url.lastPathComponent))
                    // case "appname": store.post(.item(url.lastPathComponent))
                    // default: break
                    // }
                }
        }
        #if os(iOS)
        .backgroundTask(.appRefresh(WalletAccessCheck.id)) { await WalletAccessCheck.run() }
        #endif
        #if os(macOS)
        .defaultSize(width: 1180, height: 760)
        .windowResizability(.contentMinSize)
        .commands {
            MacCommands(store: store, session: session)
            MemoFormatCommands()
        }
        #endif
        #if os(macOS)
        Settings {
            // Signed out, the window keeps nothing of the person who was here.
            Group { if session.isSignedIn { SettingsView() } else { SignedOutSettings() } }
                .id(session.ground)
                .environment(store)
                .environment(session)
                .tint(Color.brandPrimary)
                .frame(width: 640, height: 520)  // wide enough for every section's tab
        }
        #endif
        // SwiftData: do NOT use the bare .modelContainer(for:) modifier if
        // this target includes tvOS. Its default store lives in Application
        // Support, which is NOT writable on a real Apple TV (the simulator
        // is lenient — the crash only appears on hardware; Decision 017).
        // Build the container explicitly with an App Group configuration
        // and a fallback chain so the app always launches:
        //
        // .modelContainer(Self.makeModelContainer())
        //
        // static func makeModelContainer() -> ModelContainer {
        //     let schema = Schema([/* your models */])
        //     if let groupContainer = try? ModelContainer(
        //         for: schema,
        //         configurations: ModelConfiguration(
        //             groupContainer: .identifier("group.com.example.appname"))) {
        //         return groupContainer
        //     }
        //     if let plain = try? ModelContainer(for: schema) { return plain }
        //     return try! ModelContainer(
        //         for: schema,
        //         configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        // }
    }
}

/// One entry point, three native view trees (iOS/iPadOS, tvOS, macOS). Core/
/// is shared; the experience is not — never port one platform's layout to
/// another. Add each platform branch EXPLICITLY; a bare #else silently gives
/// a new platform the iOS view.
struct RootView: View {
    @Environment(AppStore.self) private var store
    @Environment(SessionStore.self) private var session
    @Environment(\.scenePhase) private var phase
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #endif

    var body: some View {
        platformRoot
            // Wallet access turned off in Settings: delete the synced Wallet data
            // (the FinanceKit entitlement request's promise). Checked on every return
            // to the foreground, which is when someone comes back from Settings.
            .onChange(of: phase, initial: true) { _, now in
                if now == .background { WalletAccessCheck.schedule(email: session.email) }
                guard now == .active, session.isSignedIn else { return }
                Task {
                    // W3: memos written but not yet sent (offline, or the app closed first).
                    if await APIClient.shared.sendUnsent() > 0 { session.didChangeData() }
                    await FinanceRevocation.check(email: session.email)
                    await FinanceBackgroundSync.enableIfConnected(email: session.email)
                }
            }
            .onChange(of: session.isSignedIn) { _, signedIn in
                if !signedIn {
                    store.forgetPerson()
                    #if os(iOS) || os(macOS)
                    ImportStatus.shared.text = nil
                    ImportStatus.shared.checking = nil
                    #endif
                }
            }
            // The ONE place the inbox is consumed: deep links and test doors
            // alike land in the store and are routed here.
            .onChange(of: store.inbox, initial: true) { _, pending in
                if !pending.isEmpty { store.drainInbox() }
            }
            // Test doors (DEBUG builds only; LaunchDoors.current is empty in
            // Release). APP_DOOR_SECONDS bounds the door's activity.
            .task {
                #if DEBUG && os(macOS)
                if ProcessInfo.processInfo.environment["APP_OPEN_SETTINGS"] == "1" { openSettings() }
                // Harness doors: APP_WINDOW=900x700 and APP_APPEARANCE=light|dark (DESIGN W7).
                if let size = ProcessInfo.processInfo.environment["APP_WINDOW"]?.split(separator: "x").compactMap({ Double($0) }), size.count == 2 {
                    NSApp.windows.first { $0.isVisible }?.setContentSize(NSSize(width: size[0], height: size[1]))
                }
                if let look = ProcessInfo.processInfo.environment["APP_APPEARANCE"] {
                    NSApp.appearance = NSAppearance(named: look == "light" ? .aqua : .darkAqua)
                }
                #endif
                #if DEBUG
                // Harness door: sign the synthetic test account in (never a real one).
                let env = ProcessInfo.processInfo.environment
                // Signs in as the account the test names, switching if another synthetic
                // account is signed in (the stranger test must not leave the owner tests
                // running as the stranger).
                if let email = env["APP_TEST_EMAIL"], let password = env["APP_TEST_PASSWORD"],
                   !session.isSignedIn || session.email?.lowercased() != email.lowercased() {
                    if session.isSignedIn { await session.signOut() }
                    try? await APIClient.shared.signInForTesting(email: email, password: password)
                    session.didSignIn()
                }
                // A door's sign-in lasts only for door launches. On Ben's own Duo a later
                // ordinary launch stayed signed in as the synthetic owner, and his real
                // Wallet synced into it (2026-11-22). Any launch without the door signs out.
                if env["APP_TEST_EMAIL"] != nil {
                    UserDefaults.standard.set(true, forKey: "doorSession")
                } else if UserDefaults.standard.bool(forKey: "doorSession") {
                    UserDefaults.standard.removeObject(forKey: "doorSession")
                    if session.isSignedIn, SessionStore.isSynthetic(session.email) { await session.signOut() }
                }
                #endif
                let doors = LaunchDoors.current
                guard !doors.isEmpty, store.openDoorsOnce(doors) else { return }
                if let seconds = doors.doorSeconds {
                    guard (try? await Task.sleep(for: .seconds(seconds))) != nil else { return }
                    store.endDoor()
                }
            }
    }

    @ViewBuilder private var platformRoot: some View {
        #if os(tvOS)
        ContentView_tvOS()
        #elseif os(macOS)
        #if SHOTS
        ContentView_macOS().shotsGallery()
        #else
        ContentView_macOS()
        #endif
        #else
        #if SHOTS
        ContentView_iOS().shotsGallery()
        #else
        ContentView_iOS()
        #endif
        #endif
    }
}
