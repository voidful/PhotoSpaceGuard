# Development Guide

## Project Layout

- `PhotoSpaceGuard/App`: application entry points and shared environment state.
- `PhotoSpaceGuard/Models`: value types for metadata, scoring, deletion plans,
  backup status, audit events, and settings.
- `PhotoSpaceGuard/Services`: scanning, feature extraction, scoring, grouping,
  background tasks, delete guards, and coordinators.
- `PhotoSpaceGuard/Storage`: SQLite schema, feature cache, and audit log
  repositories.
- `PhotoSpaceGuard/Views`: SwiftUI screens and reusable view components.
- `PhotoSpaceGuard/Tests`: unit and integration-oriented tests for core logic.
- `AppStore`: release copy, generated screenshot sources, and privacy drafts.

## Build Commands

```bash
xcodebuild -list -project PhotoSpaceGuard.xcodeproj
```

```bash
xcodebuild build \
  -project PhotoSpaceGuard.xcodeproj \
  -scheme PhotoSpaceGuard \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO
```

```bash
xcodebuild test \
  -project PhotoSpaceGuard.xcodeproj \
  -scheme PhotoSpaceGuard \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  CODE_SIGNING_ALLOWED=NO
```

## Signing

The public project uses placeholder signing values:

- App bundle ID: `com.example.PhotoSpaceGuard`
- Test bundle ID: `com.example.PhotoSpaceGuardTests`
- Development team: empty

Set your own bundle identifier and Apple development team locally before running
on a physical device or submitting to App Store Connect. Do not commit private
team IDs, provisioning profiles, or signing certificates.

## Adding Models

`ModelRunner.swift` currently falls back to a heuristic scorer when no compiled
Core ML model exists in the bundle. If a real model is added later, document:

- model origin and license
- input and output schema
- on-device versus remote execution
- rollback behavior
- privacy and consent implications

Model weights should not include private user data.
