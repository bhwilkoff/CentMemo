import Foundation

/// W3 (Decision 069): a memo saves itself. What the person wrote is kept on this device,
/// sealed, before it is sent, and stays until the server has it, so a memo written
/// offline or in a closing app is never lost. Ben, 2026-11-26: "Why not just have it autosave?"
struct MemoDraft: Codable, Sendable, Equatable {
    var body: String
    var valueIDs: [String]

    /// What the server keeps: the words trimmed, the themes in any order.
    func same(as other: MemoDraft) -> Bool {
        body.trimmingCharacters(in: .whitespacesAndNewlines) == other.body.trimmingCharacters(in: .whitespacesAndNewlines)
            && Set(valueIDs) == Set(other.valueIDs)
    }
}

/// The last send of a memo from this device: until the server is read again, it says more
/// about what the server holds than the answer the page opened with.
struct MemoDelivery: Sendable, Equatable {
    enum State: Sendable { case sending, failed, landed }
    let id = UUID()
    let draft: MemoDraft
    var state = State.sending

    /// Whether the server holds `d`. While a send is on its way, or after one failed, nobody
    /// knows, so the answer is no and what is written now is sent.
    static func serverHas(_ d: MemoDraft, read: MemoDraft, last: MemoDelivery?) -> Bool {
        guard let last else { return d.same(as: read) }
        return last.state == .landed && d.same(as: last.draft)
    }
}

extension APIClient {
    private var outboxName: String? {
        guard let who: String = session?.userID else { return nil }
        return who + "/memo-outbox"
    }

    /// Every memo not yet confirmed by the server, by purchase.
    func unsent() -> [String: MemoDraft] {
        guard let name = outboxName, let data = ReadStore.load(name, durable: true) else { return [:] }
        return (try? JSONDecoder().decode([String: MemoDraft].self, from: data)) ?? [:]
    }

    private func writeOutbox(_ all: [String: MemoDraft]) {
        guard let name = outboxName, let who = session?.userID, let data = try? JSONEncoder().encode(all) else { return }
        ReadStore.save(data, as: name, durable: true, if: { Self.signedInID.withLock { $0 } == who })
        Shared.setUnsentIDs(Array(all.keys))
    }

    func keep(_ draft: MemoDraft, for transactionID: String) {
        var all = unsent()
        guard all[transactionID] != draft else { return }
        all[transactionID] = draft
        writeOutbox(all)
    }

    /// What is written is what the server already has, so there is nothing to send: an edit
    /// taken back must not leave its abandoned draft to be sent (or to delete the memo) later.
    func forget(_ transactionID: String) {
        var all = unsent()
        if all.removeValue(forKey: transactionID) != nil { writeOutbox(all) }
    }

    /// Signing out or deleting the account: the person chose to leave nothing behind.
    func discardUnsent() {
        if let name = outboxName { ReadStore.remove(name, durable: true); Shared.setUnsentIDs([]) }
    }

    /// The server refused this memo itself (bad data, a purchase or theme that is gone):
    /// trying again won't help, and it must not hold back the others. No signal, a server
    /// error, and sign-in trouble will pass.
    nonisolated static func refused(_ error: Error) -> Bool {
        guard case APIError.refused(_, let code) = error else { return false }
        return [400, 403, 404, 409, 413, 422].contains(code)
    }

    /// Sends each draft, going past the ones the server refuses (they stay kept).
    static func sendEach(_ drafts: [String: MemoDraft], send: (String, MemoDraft) async throws -> Void) async -> Int {
        var sent = 0
        for (id, draft) in drafts.sorted(by: { $0.key < $1.key }) {
            do { try await send(id, draft); sent += 1 }
            catch { if !refused(error) { break } }
        }
        return sent
    }

    /// Sends one memo; it leaves the device's keeping only if nothing newer was written meanwhile.
    func send(_ draft: MemoDraft, for transactionID: String) async throws {
        keep(draft, for: transactionID)
        let this = MemoDelivery(draft: draft), before = sending[transactionID]
        delivered[transactionID] = this
        // One at a time, in the order they were written, and not stopped by the next keystroke.
        let turn = Task {
            _ = await before?.result
            try await saveMemo(transactionID: transactionID, body: draft.body, valueIDs: draft.valueIDs)
        }
        sending[transactionID] = turn
        let result = await turn.result
        if delivered[transactionID]?.id == this.id {
            if case .success = result { delivered[transactionID]?.state = .landed } else { delivered[transactionID]?.state = .failed }
            sending[transactionID] = nil
        }
        try result.get()
        var all = unsent()
        if all[transactionID] == draft { all[transactionID] = nil; writeOutbox(all) }
    }

    /// A read that began when `last` was the newest send, with none on its way, is the server's word.
    func trustRead(_ transactionID: String, since last: MemoDelivery?) {
        if last?.state != .sending, delivered[transactionID] == last { delivered[transactionID] = nil }
    }

    /// Whatever was written but not sent, sent now (on opening, and on coming back).
    /// Returns how many reached the server.
    @discardableResult
    func sendUnsent() async -> Int {
        await Self.sendEach(unsent()) { try await send($1, for: $0) }
    }
}
