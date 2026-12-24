import Foundation
import Testing

/// Memos written and not yet sent (MemoOutbox.swift, ReadStore.swift).
@MainActor
struct OutboxTests {
    private let drafts = ["a": MemoDraft(body: "one", valueIDs: []), "b": MemoDraft(body: "two", valueIDs: [])]

    private func sending(failingFirst error: Error) async -> [String] {
        var reached: [String] = []
        _ = await APIClient.sendEach(drafts) { id, _ in
            reached.append(id)
            if id == "a" { throw error }
        }
        return reached
    }

    // MEASURES (function): one memo that can never save does not leave every later memo unsent
    // IF RED (1): fix sendEach before the build ships
    // SEEN RED: apple/Core/Networking/MemoOutbox.swift: `if !refused(error) { break }` -> `break`
    @Test func aRefusedMemoDoesNotHoldBackTheNext() async {
        #expect(await sending(failingFirst: APIClient.APIError.refused("gone", code: 409)) == ["a", "b"])
    }

    // MEASURES (function): with no signal the pass stops and nothing is given up
    // IF RED (2): fix refused() before the build ships
    // SEEN RED: apple/Core/Networking/MemoOutbox.swift: `return [400, 403, 404, 409, 413, 422].contains(code)` -> `return true`
    @Test func aServerErrorStopsThePass() async {
        #expect(await sending(failingFirst: APIClient.APIError.refused("down", code: 503)) == ["a"])
    }

    // MEASURES (function): turning Wallet off, or a session ending, does not erase words not yet sent
    // IF RED (1): stop wipeReads touching the unsent folder
    // SEEN RED: apple/Core/Networking/ReadStore.swift: `if let folder { try? FileManager.default.removeItem(at: folder) }` -> `if let kept { try? FileManager.default.removeItem(at: kept) }`
    @Test func wipingTheReadsKeepsWhatIsUnsent() {
        let name = "outbox-test/" + UUID().uuidString
        ReadStore.save(Data("words".utf8), as: name, durable: true, if: { true })
        ReadStore.wipeReads()
        #expect(ReadStore.load(name, durable: true) == Data("words".utf8))
        ReadStore.remove(name, durable: true)
        #expect(ReadStore.load(name, durable: true) == nil)
    }

    // MEASURES (function): a memo they cleared just after it was sent does not stay in their Narrative
    // IF RED (1): fix serverHas before the build ships
    // SEEN RED: apple/Core/Networking/MemoOutbox.swift: `return last.state == .landed && d.same(as: last.draft)` -> `return last.state == .landed && (d.same(as: last.draft) || d.same(as: read))`
    @Test func whatTheyWentBackToIsSentAfterAnEdit() {
        let empty = MemoDraft(body: "", valueIDs: []), hello = MemoDraft(body: "hello", valueIDs: [])
        for state in [MemoDelivery.State.sending, .failed, .landed] {
            #expect(!MemoDelivery.serverHas(empty, read: empty, last: MemoDelivery(draft: hello, state: state)), "\(state)")
        }
        #expect(MemoDelivery.serverHas(hello, read: empty, last: MemoDelivery(draft: hello, state: .landed)))
        #expect(MemoDelivery.serverHas(empty, read: empty, last: nil))
    }
}
