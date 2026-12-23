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
        if let name = outboxName { ReadStore.remove(name, durable: true) }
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
        try await saveMemo(transactionID: transactionID, body: draft.body, valueIDs: draft.valueIDs)
        var all = unsent()
        if all[transactionID] == draft { all[transactionID] = nil; writeOutbox(all) }
    }

    /// Whatever was written but not sent, sent now (on opening, and on coming back).
    /// Returns how many reached the server.
    @discardableResult
    func sendUnsent() async -> Int {
        await Self.sendEach(unsent()) { try await send($1, for: $0) }
    }
}
