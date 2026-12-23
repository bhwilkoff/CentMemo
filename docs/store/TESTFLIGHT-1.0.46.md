# 1.0.46 (47): TestFlight notes, draft

Draft for the owner to edit. Not sent to Apple.

## State, December 23, 2026

- Newest on TestFlight: 1.0.45 (46), iOS and Mac. It already has Delete account
  in Settings; it does not yet ask Apple to end the Sign in with Apple link.
- 1.0.46 (47) adds that step (Decision 075). The number is not on App Store
  Connect, so no further version bump is needed.
- The server half (`delete-account`) is deployed (Decision 075).
- Not uploaded: `appstore-build.yml` has never run and this repository has no
  GitHub Actions secrets. The seven it needs are listed in
  `docs/CLOUD-SUBMISSION.md`, section 3.

## What to Test

Deleting your account now also removes CentMemo from your Apple Account's Sign
in with Apple list. Settings, then Delete account. Apple asks you to confirm it
is you. This permanently deletes the account, so try it only with an account you
are willing to lose.

## Uploading, once the secrets exist

`submit` defaults to true, so pass `submit=false`. Run `ios`, wait for it, then
`mac`; `all` would also try tvOS, which this app does not have.

    gh workflow run appstore-build.yml -f platform=ios -f submit=false
    gh workflow run appstore-build.yml -f platform=mac -f submit=false
