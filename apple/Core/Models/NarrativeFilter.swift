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

/// D11: how a month's written memos divide among themes, by money spent, for the
/// month strip. A memo counts under its first theme only, so the parts add up to
/// the whole. Same rule as js/app.js themeStrip.
enum ThemeStrip {
    struct Part: Equatable, Sendable { let theme: String; let spentMinor: Int }

    static func parts(_ entries: [LedgerEntry]) -> [Part] {
        var sums: [String: Int] = [:]
        for e in entries where !e.isSkipped && e.amountMinor < 0 {
            guard let theme = e.memo?.valueNames.first else { continue }
            sums[theme, default: 0] -= e.amountMinor
        }
        return sums.map { Part(theme: $0.key, spentMinor: $0.value) }
            .sorted { $0.spentMinor != $1.spentMinor ? $0.spentMinor > $1.spentMinor : $0.theme < $1.theme }
    }
}

/// DESIGN K1: what a month's spending went to, by the bank's category. It adds up to
/// the month's Spent. Same rule as js/money/money.js byCategory (shared fixture).
enum CategorySpending {
    struct Part: Equatable, Sendable { let category: String; let spentMinor: Int }

    static func name(_ e: LedgerEntry) -> String { e.category.isEmpty ? "No category" : e.category }
    static func counts(_ e: LedgerEntry) -> Bool { e.amountMinor < 0 && e.status != "rejected" }

    static func parts(_ entries: [LedgerEntry]) -> [Part] {
        var sums: [String: Int] = [:]
        for e in entries where counts(e) { sums[name(e), default: 0] -= e.amountMinor }
        return sums.map { Part(category: $0.key, spentMinor: $0.value) }
            .sorted { $0.spentMinor != $1.spentMinor ? $0.spentMinor > $1.spentMinor : $0.category < $1.category }
    }
}
