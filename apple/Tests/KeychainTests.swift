import Foundation
import os
import Testing

/// What `Keychain` writes to while the Core tests run.
nonisolated struct MemorySecrets: SecretStore {
    private let items = OSAllocatedUnfairLock(initialState: [String: Data]())
    func save(_ data: Data, account: String) { items.withLock { $0[account] = data } }
    func load(account: String) -> Data? { items.withLock { $0[account] } }
    func delete(account: String) { items.withLock { $0[account] = nil } }
}

@MainActor
struct KeychainTests {
    // MEASURES (function): a test run keeps its secrets in memory and never asks this Mac's keychain
    // IF RED (1): restore CORE_TESTS on CentMemoTests in project.yml before the tests run on a Mac
    // SEEN RED: project.yml: `SWIFT_ACTIVE_COMPILATION_CONDITIONS: "$(inherited) CORE_TESTS"` -> `SWIFT_ACTIVE_COMPILATION_CONDITIONS: "$(inherited)"`
    @Test func testsNeverTouchTheKeychain() {
        #expect(Keychain.store is MemorySecrets)
    }
}
