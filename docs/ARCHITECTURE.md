# Architecture Overview

PhotoSpaceGuard is organized as a local-first SwiftUI app with a small service
layer and explicit deletion safeguards.

## Runtime Flow

1. `PhotoAccessManager` handles Photos authorization and limited-library state.
2. `ScannerEngine` reads Photos metadata in batches and stores reusable local
   index data through `SQLiteStore`.
3. `FeaturePrintExtractor`, `SimilarityClusterer`, `VideoSummaryService`, and
   `AudioSummaryService` add local signals for review suggestions.
4. `FlowEntropyService` ranks timeline outliers as review candidates.
5. `InformationValueScorer` combines novelty, redundancy, utility, and risk.
6. SwiftUI views present suggestions and collect explicit keep/delete choices.
7. `DeleteGuardService` and `DeletionCoordinator` enforce safety checks before
   any PhotoKit deletion request.
8. `AuditLogStore` records deletion-related events locally.

## Data Boundaries

- Source media remains in Apple Photos.
- The app stores local metadata indexes, feature records, scores, settings, and
  audit events.
- Raw photos and videos are not uploaded in the default implementation.
- Background work can update local suggestions, but it cannot delete assets.

## Deletion Safety

All deletion paths must preserve these rules:

- foreground user action is required
- selected assets are reviewed before mutation
- high-risk flags require explicit confirmation
- audit log is written before mutation
- the user is told that Photos moves deleted assets to Recently Deleted
- background tasks cannot call deletion APIs

## Extensibility

Future CloudKit, NAS, WebDAV, SMB, or third-party model integrations should be
added behind explicit user consent. Any remote transfer of metadata, embeddings,
thumbnails, audio summaries, or source media requires updates to documentation,
permission copy, App Store privacy disclosures, and the privacy manifest.
