import Foundation

/// D9: show only some kinds of events in the Narrative. The same rule as the
/// web's narrativeFilter (js/app.js). Skipped events are always apart.
struct NarrativeFilter: Equatable, Sendable {
    enum Show: String, CaseIterable, Sendable { case all = "All", written = "Written", unwritten = "Unwritten" }
    var show: Show = .all
    var theme: String? = nil
    /// Deposits and interest: quiet by default (Ben, 2026-11-22).
    var details = false
    /// One category's spending, chosen from By category (DESIGN K1).
    var category: String? = nil

    var isDefault: Bool { self == NarrativeFilter() }

    func apply(_ entries: [LedgerEntry]) -> [LedgerEntry] {
        entries.filter { e in
            guard !e.isSkipped else { return false }
            if let category {
                if !CategorySpending.counts(e) || CategorySpending.name(e) != category { return false }
            } else if !details && e.isQuietDetail { return false }
            switch show {
            case .all: break
            case .written: if e.memo == nil { return false }
            case .unwritten: if e.memo != nil { return false }
            }
            if let theme { return e.memo?.valueNames.contains(theme) == true }
            return true
        }
    }
}

/// D11: how a month's spending divides among themes, for the month strip. A memo counts
/// under its first theme only. What has no theme yet is one more part, last, with an empty
/// name, so the parts add up to the month's Spent. One bar can't hold two currencies, so it
/// is the one most of the month's themed purchases were in; with no theme there is no bar.
/// Same rule as js/money/money.js byTheme (shared fixture).
enum ThemeStrip {
    struct Part: Equatable, Sendable { let theme: String; let spentMinor: Int; var currency = "USD" }

    static func parts(_ entries: [LedgerEntry]) -> [Part] {
        let themed = entries.filter { !$0.isSkipped && CategorySpending.counts($0) && $0.memo?.valueNames.first != nil }
        let count = Dictionary(grouping: themed, by: \.currency).mapValues(\.count)
        guard let most = count.max(by: { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key })?.key else { return [] }
        var sums: [String: Int] = [:]
        for e in themed where e.currency == most { sums[e.memo!.valueNames[0], default: 0] -= e.amountMinor }
        let parts = sums.map { Part(theme: $0.key, spentMinor: $0.value, currency: most) }
            .sorted { $0.spentMinor != $1.spentMinor ? $0.spentMinor > $1.spentMinor : $0.theme < $1.theme }
        // By the same rule as Spent, skipped purchases included.
        let spent = entries.filter { CategorySpending.counts($0) && $0.currency == most }.reduce(0) { $0 - $1.amountMinor }
        let rest = spent - sums.values.reduce(0, +)
        return rest > 0 ? parts + [Part(theme: "", spentMinor: rest, currency: most)] : parts
    }
}

/// DESIGN K1: what a month's spending went to, by the bank's category. It adds up to
/// the month's Spent, currency by currency. Same rule as js/money/money.js byCategory
/// (shared fixture).
enum CategorySpending {
    struct Part: Hashable, Sendable { let category: String; let spentMinor: Int; var currency = "USD" }

    static func name(_ e: LedgerEntry) -> String { e.category.isEmpty ? "No category" : e.category }
    static func counts(_ e: LedgerEntry) -> Bool { e.amountMinor < 0 && e.status != "rejected" }

    static func parts(_ entries: [LedgerEntry]) -> [Part] {
        var sums: [String: [String: Int]] = [:]
        for e in entries where counts(e) { sums[e.currency, default: [:]][name(e), default: 0] -= e.amountMinor }
        return sums.flatMap { currency, by in by.map { Part(category: $0.key, spentMinor: $0.value, currency: currency) } }
            .sorted { ($1.spentMinor, $0.category, $0.currency) < ($0.spentMinor, $1.category, $1.currency) }
    }
    static func totals(_ parts: [Part]) -> [(currency: String, minor: Int)] {
        Money.byCurrency(parts.map { (currency: $0.currency, minor: $0.spentMinor) })
    }
}
