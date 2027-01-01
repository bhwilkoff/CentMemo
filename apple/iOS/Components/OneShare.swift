#if os(iOS) || os(macOS)
import SwiftUI

/// W6 (Decision 069): one Share. Ben, 2026-11-26: "Why are "share" and "make a link"
/// different things?" Inside it, the person chooses what goes out: a picture they send
/// (nothing kept online) or a page at centmemo.com they can turn off.
enum ShareKind: String, CaseIterable, Identifiable { case picture, link; var id: Self { self } }

private struct ShareKindKey: EnvironmentKey { static let defaultValue: Binding<ShareKind>? = nil }
extension EnvironmentValues {
    var shareKind: Binding<ShareKind>? {
        get { self[ShareKindKey.self] }
        set { self[ShareKindKey.self] = newValue }
    }
}

struct OneShareSheet<Picture: View, Page: View>: View {
    /// Held here, not by the page that opened it: a sheet can show what its opener held a moment before.
    @State private var kind: ShareKind
    private let picture: () -> Picture
    private let page: () -> Page

    init(start: ShareKind = .picture, @ViewBuilder picture: @escaping () -> Picture, @ViewBuilder page: @escaping () -> Page) {
        _kind = State(initialValue: start)
        self.picture = picture
        self.page = page
    }

    var body: some View {
        Group {
            switch kind {
            case .picture: picture()
            case .link: page()
            }
        }
        .environment(\.shareKind, $kind)
    }
}

/// The switch at the top of either studio, and the one fact each choice needs.
struct ShareKindChrome: ViewModifier {
    @Environment(\.shareKind) private var kind

    func body(content: Content) -> some View {
        if let kind {
            content
                #if os(iOS)
                .toolbar {
                    ToolbarItem(placement: .principal) { picker(kind) }
                }
                #endif
                .safeAreaInset(edge: .top, spacing: 0) {
                    VStack(spacing: Spacing.s2) {
                        // A Mac sheet draws no control in the middle of its bar, so the
                        // switch heads the page there.
                        #if os(macOS)
                        picker(kind)
                        #endif
                        Text(kind.wrappedValue == .picture ? "A picture you send. Nothing is kept online."
                                                           : "A page at centmemo.com. You can turn it off.")
                            .font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted)
                            .accessibilityIdentifier("share-kind-fact")
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, Spacing.s2)
                    .background(Color.brandBackground)
                }
        } else {
            content
        }
    }

    private func picker(_ kind: Binding<ShareKind>) -> some View {
        Picker("Share as", selection: kind) {
            Text("Picture").tag(ShareKind.picture)
            Text("Link").tag(ShareKind.link)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .accessibilityIdentifier("share-kind")
    }
}
#endif
