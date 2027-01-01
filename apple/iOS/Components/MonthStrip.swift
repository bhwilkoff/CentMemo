#if os(iOS) || os(macOS)
import SwiftUI

/// A theme's color: the store hues chosen by the theme's name (Money.merchantHue),
/// the same everywhere it shows (the thread's marks, the month strip), until D14's
/// default themes carry their own colors.
enum ThemeHue {
    /// D14: each theme's own color (Themes.assignColors, the web's twin).
    static func color(_ theme: String) -> Color { swatch(Themes.colorKey(theme)) }

    static func swatch(_ key: String) -> Color {
        switch key {
        case "clay": .semanticThemeClay
        case "persimmon": .semanticThemePersimmon
        case "ochre": .semanticThemeOchre
        case "olive": .semanticThemeOlive
        case "moss": .semanticThemeMoss
        case "sage": .semanticThemeSage
        case "teal": .semanticThemeTeal
        case "sky": .semanticThemeSky
        case "slate": .semanticThemeSlate
        case "iris": .semanticThemeIris
        case "plum": .semanticThemePlum
        case "rose": .semanticThemeRose
        default: .semanticThemeStone
        }
    }
}

/// DESIGN C3.2: where a theme is only named, a short dash of its color and the name in
/// quiet ink, every theme named. It returns the items, so the caller's FlowLayout wraps them.
struct ThemeNames: View {
    let names: [String]
    var height: CGFloat?
    var body: some View {
        ForEach(names, id: \.self) { n in
            HStack(spacing: 4) {
                Capsule().fill(ThemeHue.color(n)).frame(width: 12, height: 3)
                Text(n).font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted)
            }
            .frame(minHeight: height)
        }
    }
}

/// D11: the month by theme. One bar split by money spent under each theme, and a
/// legend that names each part, so color is never the only signal (WCAG 1.4.1).
struct MonthStrip: View {
    let parts: [ThemeStrip.Part]
    private var total: Int { parts.reduce(0) { $0 + $1.spentMinor } }
    private func color(_ p: ThemeStrip.Part) -> Color { p.theme.isEmpty ? .brandBorder : ThemeHue.color(p.theme) }
    private func name(_ p: ThemeStrip.Part) -> String { p.theme.isEmpty ? "No theme yet" : p.theme }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s2) {
            GeometryReader { g in
                HStack(spacing: 2) {
                    ForEach(parts, id: \.theme) { p in
                        Rectangle().fill(color(p))
                            .frame(width: max(4, (g.size.width - CGFloat(parts.count - 1) * 2) * CGFloat(p.spentMinor) / CGFloat(max(total, 1))))
                    }
                }
            }
            .frame(height: 10)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .accessibilityHidden(true)
            FlowLayout(spacing: Spacing.s3) {
                ForEach(parts, id: \.theme) { p in
                    HStack(spacing: 6) {
                        Capsule().fill(color(p)).frame(width: 14, height: 4)
                        Text(name(p)).font(TypeRamp.caption).foregroundStyle(Color.brandText)
                        Text(Money.format(p.spentMinor, currency: p.currency)).font(TypeRamp.caption).monospacedDigit().foregroundStyle(Color.brandTextMuted)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .accessibilityIdentifier("month-strip")
    }
}
#endif
