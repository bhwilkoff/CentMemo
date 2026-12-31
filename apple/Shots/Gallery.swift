#if DEBUG && SHOTS
import SwiftUI

/// The capture build's screens that no launch door reaches: each opens as the app presents
/// it, over the screen it opens from, with invented data (APP_SHOW, tools/shots.json). An
/// unknown name is said in full view, so a typing mistake is refused and never reads as Home.
struct Gallery: ViewModifier {
    @State private var shown: String?
    private static let name = ProcessInfo.processInfo.environment["APP_SHOW"]

    func body(content: Content) -> some View {
        content
            .preferredColorScheme(.light)
            .sheet(item: Binding(get: { shown.map(Screen.init) }, set: { shown = $0?.name })) { screen in
                switch screen.name {
                case "ExportPathRows":
                    NavigationStack {
                        Form { ExportPathRows().listRowBackground(Color.brandSurface) }
                            .cardForm()
                            .grounded()
                            .navigationTitle("Where to get a CSV")
                            .inlineTitle()
                            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { shown = nil } } }
                    }
                    .shotsSheet(height: 520)
                case "ImportCheckView":
                    if let file = try? OpenedFile(ImportButton.bankSample) {
                        ImportCheckView(PendingImport(file: file, filename: "checking.csv", place: .unexamined)) { _, _ in }
                            .shotsSheet()
                    }
                default:
                    Text("NO SUCH SCREEN: \(screen.name)").font(.largeTitle).padding().shotsSheet()
                }
            }
            .task {
                #if os(iOS)
                UIView.setAnimationsEnabled(false)
                if ProcessInfo.processInfo.environment["APP_LANDSCAPE"] == "1" {
                    try? await Task.sleep(for: .milliseconds(300))
                    (UIApplication.shared.connectedScenes.first as? UIWindowScene)?
                        .requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
                }
                #endif
                if let name = Self.name {
                    try? await Task.sleep(for: .seconds(1.5))
                    shown = name
                }
            }
            #if os(macOS)
            .task {
                // GitHub's Mac opens the app from a script, behind whatever is there, and a web page draws nothing
                // in a window nobody can see. A person has it in front. Never on the owner's Mac, which runs jobs too.
                guard ProcessInfo.processInfo.environment["RUNNER_ENVIRONMENT"] == "github-hosted" else { return }
                NSApp.activate()
                for _ in 0..<24 {
                    NSApp.windows.filter { $0.isVisible && !$0.occlusionState.contains(.visible) }.forEach { $0.orderFrontRegardless() }
                    try? await Task.sleep(for: .milliseconds(500))
                }
            }
            #endif
    }

    private struct Screen: Identifiable { let name: String; var id: String { name } }
}

extension View {
    func shotsGallery() -> some View { modifier(Gallery()) }

    /// A sheet on the Mac takes its size from what is in it.
    @ViewBuilder fileprivate func shotsSheet(height: CGFloat = 420) -> some View {
        #if os(macOS)
        frame(minWidth: 460, minHeight: height)
        #else
        self
        #endif
    }
}
#endif
