#if os(iOS) || os(macOS)
import SwiftUI

/// One purchase in a list: merchant, date and category, amount; the first
/// lines of the memo when there is one.
struct EntryRow: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let entry: LedgerEntry

    var body: some View {
        // At the accessibility sizes the amount goes under the name, which gets the width.
        let stacked = textSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.s2))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.s3))
        layout {
            StoreTile(name: entry.displayMerchant, category: entry.category)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.displayMerchant).font(TypeRamp.bodyStrong)
                Text(subtitle).font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted)
            }
            if !stacked { Spacer(minLength: Spacing.s2) }
            MoneyText(minor: entry.amountMinor, currency: entry.currency)
        }
        // DESIGN L2: the rule starts on the words edge. Left alone it starts at the first
        // Text it finds, which is the letters inside the tile.
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        [LedgerDate.row(entry.txnDate), entry.category.isEmpty ? nil : entry.category,
         entry.status == "pending" ? "Pending" : nil].compactMap { $0 }.joined(separator: " · ")
    }
}

/// Amounts in tabular figures; credits in the success color, spending never red.
struct MoneyText: View {
    let minor: Int
    var currency = "USD"
    var font: Font = TypeRamp.tabular

    var body: some View {
        Text(Money.format(minor, currency: currency))
            .font(font).monospacedDigit()
            .foregroundStyle(minor > 0 ? Color.semanticSuccess : Color.brandText)
    }
}

extension View {
    /// Small words that act still take a full 44-point tap.
    func tapTarget() -> some View { frame(minWidth: 44, minHeight: 44, alignment: .leading).contentShape(Rectangle()) }
}

/// Chips that wrap onto new lines (SwiftUI has no flow layout of its own).
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        rows(proposal.width ?? .infinity, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (i, frame) in rows(bounds.width, subviews).frames.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                              proposal: ProposedViewSize(frame.size))
        }
    }

    private func rows(_ width: CGFloat, _ subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = [], x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for view in subviews {
            var size = view.sizeThatFits(.unspecified)
            // Wider than the row (a long name at a large text size): it wraps inside it.
            if size.width > width { size = view.sizeThatFits(ProposedViewSize(width: width, height: nil)); size.width = min(size.width, width) }
            if x > 0, x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxX = max(maxX, x - spacing)
        }
        return (frames, CGSize(width: maxX, height: y + rowHeight))
    }
}

/// Loading, empty, and error states shared by every list (universal-feature-states).
struct LoadState<Content: View>: View {
    let isLoading: Bool
    let error: String?
    /// There is something to show: an error is then a line above it, not instead of it.
    var holds = false
    let retry: () async -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        if let error, holds {
            VStack(spacing: 0) {
                HStack {
                    Text(error).font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted)
                    Spacer()
                    Button("Try again") { Task { await retry() } }.font(TypeRamp.caption).tapTarget()
                }
                .padding(.horizontal, PaneEdges.words).padding(.vertical, Spacing.s2)
                content()
            }
        } else if let error {
            ContentUnavailableView {
                Label("Couldn't load", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error)
            } actions: {
                Button("Try again") { Task { await retry() } }
            }
        } else if isLoading {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            content()
        }
    }
}
#endif
