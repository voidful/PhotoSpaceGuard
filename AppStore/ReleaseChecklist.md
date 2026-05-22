# Release Checklist

## Xcode

- [x] App target product type is `com.apple.product-type.application`.
- [x] Bundle ID: `com.example.PhotoSpaceGuard` in the open-source project. Replace with your own bundle ID before release.
- [x] Minimum deployment target: iOS 17.0.
- [x] Device family: iPhone + iPad.
- [x] All interface orientations are declared for iPhone and iPad.
- [x] App icon includes a 1024x1024 iOS marketing icon.
- [x] App icon has no alpha channel.
- [x] `PrivacyInfo.xcprivacy` is included in app resources.
- [x] `NSPhotoLibraryUsageDescription` is present.
- [x] `NSPhotoLibraryAddUsageDescription` is present for add-only API fallback.
- [x] `BGTaskSchedulerPermittedIdentifiers` is present.
- [x] `UIBackgroundModes` includes `processing`.
- [x] `ITSAppUsesNonExemptEncryption` is false.

## App Store Connect

- [ ] Create app record with your own production Bundle ID.
- [ ] Upload `AppStore/Web/spg-privacy-policy.html` to a public URL and paste it as Privacy Policy URL.
- [ ] Upload `AppStore/Web/spg-support.html` to a public URL and paste it as Support URL.
- [ ] Fill App Privacy as no collected data, if no data leaves the device.
- [x] Add iPhone portrait screenshots in `AppStore/Screenshots/iPhone-6.7/` at `1284 x 2778`.
- [x] Add iPad screenshots in `AppStore/UploadScreenshots/iPad-2048x2732-valid-only/` at `2048 x 2732`.
- [ ] Set price to NT$190.
- [ ] Add review notes from `AppStore/ReviewNotes.zh-Hant.md`.
- [ ] Confirm export compliance: no non-exempt encryption.
- [ ] Confirm age rating.

## Manual QA

- [ ] Fresh install asks for Photos permission and goes to home.
- [ ] Small library scan does not show empty/buggy state.
- [ ] 10GB+ library scan keeps UI responsive and shows loading.
- [ ] Quick review supports left/right gestures without vertical scroll conflict.
- [ ] Exiting quick review saves keep/delete decisions.
- [ ] Detailed group page lets the user select any item in the group.
- [ ] Delete request moves items to Apple Photos Recently Deleted.
- [ ] Background task never deletes.
- [ ] Privacy policy is reachable from Settings.

## Archive

```bash
xcodebuild clean archive \
  -project PhotoSpaceGuard.xcodeproj \
  -scheme PhotoSpaceGuard \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/PhotoSpaceGuard.xcarchive
```

Use Xcode Organizer or `xcodebuild -exportArchive` with an App Store Connect export options plist after signing is configured.
