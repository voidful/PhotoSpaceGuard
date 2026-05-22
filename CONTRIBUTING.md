# Contributing

Thanks for taking the time to improve PhotoSpaceGuard.

## Local Setup

1. Open `PhotoSpaceGuard.xcodeproj` in Xcode.
2. Use an iOS 17 or newer simulator.
3. Keep `CODE_SIGNING_ALLOWED=NO` for simulator-only command-line builds.
4. For device testing, configure your own development team and bundle ID.

## Before Opening a Pull Request

- Keep changes focused and explain the user impact.
- Run the relevant unit tests or explain why they could not be run.
- Do not commit personal photos, real user libraries, provisioning profiles,
  signing certificates, tokens, private keys, or local Xcode user state.
- Keep privacy-sensitive behavior local-first unless the PR includes explicit
  user consent, documentation, and privacy manifest updates.
- Any code path that can delete or mutate Photos assets must preserve the delete
  guard, audit log, and foreground user confirmation requirements.

## Style

- Prefer SwiftUI and service patterns already present in the app.
- Keep user-facing copy simple and non-technical.
- Use clear tests for scoring, clustering, scanning, and deletion safety logic.
