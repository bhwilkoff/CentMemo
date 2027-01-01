#if os(iOS) || os(macOS)
import SwiftUI

/// A file waiting for the person's answers before anything is kept.
struct PendingImport: Identifiable {
    let id = UUID()
    let file: OpenedFile
    let filename: String
    var place = ImportPlace.settings
}

/// Decision 078: a bank's file rarely says everything, so what it leaves open is asked here,
/// beside the file's own purchases, which change as the answers do.
struct ImportCheckView: View {
    let pending: PendingImport
    let save: (BankFile.Answers, [ImportRow]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var answers: BankFile.Answers

    init(_ pending: PendingImport, save: @escaping (BankFile.Answers, [ImportRow]) -> Void) {
        self.pending = pending
        self.save = save
        let file = pending.file
        _answers = State(initialValue: .init(currency: file.askCurrency ? Locale.current.currency?.identifier ?? "USD" : nil, plainIsSpent: file.askPlainIsSpent))
    }

    private var file: OpenedFile { pending.file }
    private var read: Result<[ImportRow], Error> { Result { try file.rows(answers) } }
    private var ready: Bool {
        (!file.asksAccount || !answers.account.trimmingCharacters(in: .whitespaces).isEmpty) && (file.askOrder == nil || answers.order != nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        if file.asksAccount {
                            LabeledContent("Account") {
                                TextField("Account", text: $answers.account, prompt: Text("Name of the account").foregroundStyle(Color.brandTextMuted))
                                    .multilineTextAlignment(.trailing).labelsHidden()
                                    .accessibilityIdentifier("import-account")
                            }
                        }
                        if let date = file.askOrder {
                            Picker("\(date) is", selection: $answers.order) {
                                Text("Choose").tag(BankFile.DateOrder?.none)
                                ForEach([BankFile.DateOrder.dmy, .mdy], id: \.self) { o in
                                    if let day = try? BankFile.date(date, o) { Text(LedgerDate.display(day)).tag(BankFile.DateOrder?.some(o)) }
                                }
                            }
                            .accessibilityIdentifier("import-order")
                        }
                        if file.askCurrency {
                            Picker("Currency", selection: $answers.currency) {
                                ForEach(Self.currencies, id: \.self) { c in
                                    Text("\(c), \(Locale.current.localizedString(forCurrencyCode: c) ?? c)").tag(String?.some(c))
                                }
                            }
                            .accessibilityIdentifier("import-currency")
                        }
                        if file.askPlainIsSpent != nil, let first = file.first {
                            Picker(first.name.isEmpty ? "The first amount is" : "\(first.name) is", selection: spentFirst) {
                                Text("Money I spent").tag(true)
                                Text("Money I got").tag(false)
                            }
                            .accessibilityIdentifier("import-spending")
                        }
                    }
                    if !ready, !file.records.isEmpty {
                        Section(header: Text(Self.heading(file.records.count)).foregroundStyle(Color.brandTextMuted)) {
                            ForEach(Array(file.records.prefix(5).enumerated()), id: \.offset) { _, r in
                                LabeledContent {
                                    Text(Money.format(r.amount, currency: r.currency ?? answers.currency ?? "USD")).monospacedDigit().foregroundStyle(Color.brandText)
                                } label: {
                                    Text(r.name.isEmpty ? "No name" : r.name).lineLimit(1)
                                    Text(r.date).font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted)
                                }
                            }
                            more(file.records.count)
                        }
                    }
                    if ready {
                        switch read {
                        case .success(let rows):
                            Section(header: Text(Self.heading(rows.count)).foregroundStyle(Color.brandTextMuted)) {
                                ForEach(rows.prefix(5), id: \.sourceID) { r in
                                    LabeledContent {
                                        Text(Money.format(r.amountMinor, currency: r.currency)).monospacedDigit().foregroundStyle(Color.brandText)
                                    } label: {
                                        Text(r.merchant.isEmpty ? "No name" : r.merchant).lineLimit(1)
                                        Text(LedgerDate.display(r.txnDate)).font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted)
                                    }
                                }
                                more(rows.count)
                            }
                        case .failure(let error):
                            Section { Text(error.localizedDescription).foregroundStyle(Color.semanticError) }
                        }
                    }
                }
                .listRowBackground(Color.brandSurface)
            }
            #if os(macOS)
            .formStyle(.grouped)
            #endif
            .grounded()
            .navigationTitle("Check this file")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        if case .success(let rows) = read { save(answers, rows); dismiss() }
                    } label: { Text("Import").onProminentBar() }
                    .prominentBarButton()
                    .disabled(!ready || (try? read.get().isEmpty) != false)
                    .accessibilityIdentifier("import-go")
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 420)
        #endif
    }

    private static func heading(_ count: Int) -> String { "\(count) \(count == 1 ? "purchase" : "purchases") in this file" }

    /// DESIGN S6's words for what is listed no further.
    @ViewBuilder private func more(_ count: Int) -> some View {
        if count > 5 { Text("and \(count - 5) more").font(TypeRamp.caption).foregroundStyle(Color.brandTextMuted) }
    }

    /// Asked of the first purchase in the file, since "minus means spent" is the bank's question, not a person's.
    private var spentFirst: Binding<Bool> {
        let positive = (file.first?.amount ?? 0) > 0
        return Binding(get: { answers.plainIsSpent == positive }, set: { answers.plainIsSpent = $0 == positive })
    }

    private static let currencies = Locale.commonISOCurrencyCodes
}
#endif
