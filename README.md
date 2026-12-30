# PhotoSpaceGuard

PhotoSpaceGuard is a local-first iOS photo and video cleanup app built with
SwiftUI. It helps people review large photo libraries, find likely cleanup
candidates, and delete only after an explicit foreground confirmation flow.

The app currently uses a Traditional Chinese UI and is designed around privacy,
explainable recommendations, and deletion safety. Raw photos and videos are not
uploaded by the default app flow.

![PhotoSpaceGuard screenshots](AppStore/Screenshots/iPhone-6.7/preview-contact-sheet.jpg)

[Documentation](docs) · [Contributing](CONTRIBUTING.md)

## Highlights

- Local-first scan pipeline for Photos metadata, thumbnails, feature prints,
  video keyframes, and audio summaries.
- Similar photo grouping, timeline outlier ranking, and four-axis information
  value scoring: novelty, redundancy, utility, and risk.
- Explicit delete guard that requires user intent, risk review, audit logging,
  and the Apple Photos Recently Deleted notice.
- Background processing is limited to scanning, thumbnail warmup, and suggestion
  refresh. It never deletes assets.
- No third-party analytics SDK, ad SDK, cloud model, or external upload path in
  the current implementation.

## Requirements

- Xcode with an iOS 17 SDK or newer
- iOS 17 or newer
- Swift 5

## Build

Open the included Xcode project:

```bash
open PhotoSpaceGuard.xcodeproj
```

Or build from the command line:

```bash
xcodebuild build \
  -project PhotoSpaceGuard.xcodeproj \
  -scheme PhotoSpaceGuard \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO
```

For device builds or App Store submission, set your own Apple development team
and bundle identifier in Xcode. The open-source project intentionally uses
placeholder signing values.

## Test

```bash
xcodebuild test \
  -project PhotoSpaceGuard.xcodeproj \
  -scheme PhotoSpaceGuard \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  CODE_SIGNING_ALLOWED=NO
```

If the simulator name is not installed locally, replace it with one listed by:

```bash
xcrun simctl list devices available
```

## Documentation

- [Development guide](docs/DEVELOPMENT.md)
- [Architecture overview](docs/ARCHITECTURE.md)
- [Privacy and safety model](docs/PRIVACY_AND_SAFETY.md)
- [App Store notes](AppStore/README.md)
- [Detailed product notes](PhotoSpaceGuard/README.md)

## Repository Privacy

This repository is prepared for public release. It excludes local Xcode state,
generated upload bundles, signing assets, provisioning profiles, private keys,
tokens, and personal contact information. Before publishing your own fork, scan
for private identifiers and replace placeholder bundle IDs with values you own.

## License

PhotoSpaceGuard is released under the [MIT License](LICENSE).
