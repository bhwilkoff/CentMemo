#if os(iOS) || os(macOS)
import SwiftUI

/// The Narrative as a thread (D10, the Chronicle direction): a pencil line runs
/// down the month. A written memo is a filled mark in its first theme's hue,
/// with the memo as the headline; an event still waiting is a small hollow
/// mark and one quiet line. The money stays a footnote (Decision 065).
struct ThreadRow: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.dynamicTypeSize) private var textSize
    let entry: LedgerEntry
    /// On a Setting's own page the rows leave out the place (said once at the top).
    var showsPlace = true
    private var meta: String {
        showsPlace ? "\(LedgerDate.row(entry.txnDate)) · \(entry.displayMerchant)" : LedgerDate.row(entry.txnDate)
    }

    private var written: Bool { entry.memo != nil }
    /// A theme wears a store hue chosen the same way as a Setting's (Money.merchantHue),
    /// until D14's default themes carry their own colors.
    private var hue: Color {
        guard let theme = entry.memo?.valueNames.first else { return Color.brandPrimary }
        return ThemeHue.color(theme)
    }

    var body: some View {
        let stacked = textSize.isAccessibilitySize
        HStack(alignment: .top, spacing: Spacing.s3) {
            ZStack(alignment: .top) {
                Rectangle().fill(Color.brandBorder).frame(width: 2).frame(maxHeight: .infinity)
                Circle()
                    .fill(written ? hue : Color.brandBackground)
                    .overlay(Circle().strokeBorder(written ? hue : Color.brandBorder, lineWidth: 2))
                    .frame(width: written ? 14 : 10, height: written ? 14 : 10)
                    .padding(.top, written ? 10 : stacked ? 7 : 17)  // on the first line of its words
            }
            .frame(width: 16)
            .accessibilityHidden(true)
            if let memo = entry.memo {
                VStack(alignment: .leading, spacing: Spacing.s1) {
                    Text(MemoText.plain(memo.body)).font(DisplayType.memo).foregroundStyle(Color.brandText).lineLimit(4)
                    // The date and place stay on one line; the theme moves down when it must (W2).
                    FlowLayout(spacing: Spacing.s2) {
                        HStack(spacing: Spacing.s2) {
                            if showsPlace { StoreTile(name: entry.displayMerchant, category: entry.category, size: 24) }
                            Text(meta)
                                .font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted)
                        }
                        if let theme = memo.valueNames.first {
                            Text(theme).font(TypeRamp.caption).foregroundStyle(hue)
                                .frame(minHeight: showsPlace ? 24 : nil)  // on the tile's line
                        }
                    }
                }
                .padding(.vertical, Spacing.s2)
            } else {
                let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.s1))
                    : AnyLayout(HStackLayout(spacing: Spacing.s2))
                layout {
                    Text(meta)
                        .font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted)
                    if !stacked { Spacer(minLength: Spacing.s2) }
                    amount
                }
                .padding(.vertical, Spacing.s1 + 2)
                .frame(minHeight: 44)  // the list's own least height, so the words stand in its middle
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// DESIGN C3.1: spending still waiting for a memo carries a highlighter stroke of the
    /// person's color behind its amount, in ink.
    @ViewBuilder private var amount: some View {
        if entry.amountMinor < 0 && entry.status != "rejected" {
            let said = Money.format(entry.amountMinor, currency: entry.currency)
            Text(said).font(TypeRamp.caption).monospacedDigit().foregroundStyle(Ground.onColor)
                .padding(.horizontal, 5).padding(.vertical, 1)
                .background(session.ground.color, in: RoundedRectangle(cornerRadius: 3))
                .accessibilityLabel("\(said), no memo yet")
        } else {
            MoneyText(minor: entry.amountMinor, currency: entry.currency, font: TypeRamp.caption)
        }
    }
}
#endif
