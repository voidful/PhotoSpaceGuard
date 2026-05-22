# Privacy and Safety Model

PhotoSpaceGuard is designed to make cleanup suggestions without taking control
away from the user.

## Current Privacy Claims

- Raw photos and videos are not uploaded by the default app flow.
- No third-party analytics SDK, ad SDK, or cloud AI service is included.
- Local indexes and audit logs stay on the device.
- The privacy manifest declares no collected data and no tracking.

## Local Data

The app may store the following on device:

- Photos metadata needed for sorting and grouping.
- Feature print records and similarity group metadata.
- Video and audio summary signals.
- Information value scores.
- Keep/delete review decisions.
- Deletion audit events.
- Basic app settings.

Deleting the app removes this local app data. Deleting Photos assets is handled
by Apple Photos and moves assets to Recently Deleted.

## Safety Guardrails

Deletion is never automatic. A valid deletion flow requires:

- explicit foreground user intent
- a reviewed deletion plan
- high-risk confirmation for sensitive, favorite, edited, or unique assets
- a visible Recently Deleted notice
- audit log write before mutation
- PhotoKit deletion through system APIs

Background tasks are limited to scanning and suggestion refresh.

## Public Repository Hygiene

Before publishing changes, scan for:

- real names, personal emails, private phone numbers, and local absolute paths
- Apple team IDs, bundle IDs tied to a private account, certificates, and
  provisioning profiles
- API keys, tokens, private keys, and service credentials
- real user screenshots or media
- generated archives and App Store upload packages

The repository `.gitignore` excludes common local and signing artifacts, but
contributors should still review staged files before pushing.
