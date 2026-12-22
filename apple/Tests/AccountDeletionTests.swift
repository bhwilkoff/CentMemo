import Foundation
import Testing

/// The server's answer to a deletion (supabase/functions/delete-account, Decision 075).
struct AccountDeletionTests {
    private func read(_ json: String) throws -> APIClient.Deletion {
        try JSONDecoder().decode(APIClient.Deletion.self, from: Data(json.utf8))
    }

    @Test func revokedSaysNothing() throws {
        #expect(try !read(#"{"deleted":true,"revoked":true}"#).appleLinkRemains)
    }

    @Test func notRevokedIsSaid() throws {
        for reason in ["no_code", "not_configured", "token_invalid_grant", "revoke_400"] {
            #expect(try read(#"{"deleted":true,"revoked":false,"reason":"\#(reason)"}"#).appleLinkRemains, "\(reason)")
        }
    }

    @Test func accountsWithoutAppleSayNothing() throws {
        #expect(try !read(#"{"deleted":true,"revoked":false,"reason":"not_apple"}"#).appleLinkRemains)
    }
}
