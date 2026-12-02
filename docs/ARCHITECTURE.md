# VARDI architecture and data

## Mobile app

- Main loads the bundled versioned catalog and opens SQLite. The widget tree uses Material, AppModel and an inherited notifier. Repository interfaces and platform channels can be replaced in tests.
- The catalog contains the 12 existing recruitment tracks and their variants. The build-time importer consolidates the legacy arrays and resolved physical rules into JSON. No JavaScript is used to generate UI or score sessions in the Flutter app.
- Training, GPS and exam algorithms are pure Dart. Session recipes and plan revisions are snapshotted. Workout clocks persist through each new phase and at short intervals while active. Saved workout duration counts time in completed phases and excludes pauses. A workload adjustment can reduce future sessions in response to pain, fatigue, missed sessions or a slower same-distance benchmark. Completed sessions remain in history.
- SQLite schema v2 indexes records by kind and recency and batches related writes in transactions. Route points are stored separately and read on demand. Unfinished workout, run and exam records are distinct from completed history.
- The Android foreground service reads recent device fixes and journals them to an application-private file. Dart filters movement, smooths pace and interpolates split crossing times. A checkpoint retains the last accepted anchor and filter state, so valid journal fixes can replay across it without a duplicate edge. A restored run pauses before continuing. It uses the most recent recorded sample as the recovery boundary and opens a new segment on resume. Android force-stop or permission revocation can end recording.
- The guided timer and live GPS recorder share work and recovery presets. Phase countdowns derive from elapsed active time. Flutter plays local cues when the live run screen is active. The Android journal continues independently of on-screen rendering.
- Android creates user-authorised reminders and hands calendar events to the installed calendar app. Reminders are inexact and may be delayed by Android power management. App-language voice cues require a compatible offline voice. The device language controls Android notification strings.
- The billing adapter accepts native Play product details and forwards receipts to the configured HTTPS verifier. Successful verifications are cached with Android Keystore protection for up to 14 days. JSON backups and old local purchase flags cannot grant access. Play owner testing is required for renewals of the verification window and refunds.

## Older app migration

1. Before replacing an existing build, export a VARDI 1.0.15 backup under Profile. A route-free backup is appropriate for sharing or diagnostics.
2. In VARDI 2.0, open Privacy and backup and choose Import a training backup. V1 and V2 Capacitor backup files and VARDI Flutter backup files use distinct readers. Candidate data, completions, results, histories and compatible document states merge by stable IDs. Changing the active profile is separate from merging its history.
3. In-place upgrades also attempt to read the prior native Preferences file. With consent, Migrate from this phone reads the previous HTTPS localhost WebView origin to resolve IndexedDB route references. The temporary data bridge loads no remote page and has no user-facing UI. Its fallback retains run totals when a route is inaccessible. A same-package APK alone cannot bypass Android signing or recover data from an uninstalled app.
4. Previous purchases should be restored through Google Play using the original account. Purchased entitlements and consent are excluded from exports.

The explicit in-place migration needs verification against a phone with actual 1.0.15 data. Keep a backup until all route, practice and payment checks pass. Legacy in-progress mocks and archived preparation data are retained as legacy records where they cannot be transformed one-to-one.

## Configuration

The included Node single-instance service is suitable for local integration and small staging. A PostgreSQL migration defines staff roles, auditable transitions and owner-scoped sync records. It is a starting point for an operator-managed database deployment. Mobile cloud account and conflict-synchronisation flows require additional implementation.

Personal GPS positions and detailed training history stay local with the bundled configuration. Store only reviewed, attributable content and keep operational secrets out of apps, artifacts, source control and request logs.

## VARDI 2.0.1 data contract

Track variants may declare a typed eligibility override and an exact civil birth-date range by category. A missing birth date or unmatched category yields an unknown result for that range. The 2025 UP Civil Police SI override uses the graduate requirement and the one-time relaxation in sections 2.6 and 2.9. The constable ranges use the 5 January 2026 corrigendum.

- [UP Civil Police SI advertisement 03/2025](https://uppbpb.gov.in/FilesUploaded/Notice/SI_vigyapti_202567e84cf2-8d04-4072-bdbc-56f3c8e1ccbe.pdf)
- [UP constable advertisement 07/2025 corrigendum](https://uppbpb.gov.in/FilesUploaded/Notice/20260105182150533dbb2e665-07ea-428e-972a-9f75e7701fcf.pdf)
- [Maharashtra Police revised 2024–25 instructions](https://www.mahapolice.gov.in/pdfs/recruitment/2%20SUDHARIT%20NEW%20FINAL%20CANDIDATE%20INSTRUCTION%20SIGN%20COPY.pdf)

The run service projects Android elapsed-realtime fixes onto a fixed epoch for each recording segment. Journal records include the corresponding capture clock. The Flutter filter accepts older journal schema rows and rejects new samples outside the 15-second age window. The run view uses a monotonic elapsed clock and reconciles it with current native samples.

An exam draft stores its selected marking data, most recent observed time, flags and answers. Draft writes are ordered before final submission. SQLite commits the result and deletes the draft in one transaction, keyed by attempt ID. Previously saved drafts resolve scoring from their existing track. The practice service validates the version and cached rows before merging. Reviewed practice remains usable offline if service refresh fails.

The reminder registry persists event dates and titles locally. Android resolves a reminder to 09:00 on the previous day in the current device timezone and uses an inexact alarm. The non-exported receiver rebuilds the schedule after system time, timezone, package and boot broadcasts. Existing calendar records are reconciled on app startup.

Existing SQLite uses schema v2. Backup imports compare stable type and ID pairs, preserve current routes and fill missing routes when present. Coordinates are only emitted through explicit route records. The Capacitor Preferences and IndexedDB migration paths remain available for a same-signature upgrade.

## VARDI 2.0.3 persisted results

- Exam drafts and results may carry `attemptType` and `sampleId`. The latter is the sorted list of stable bundled question IDs. A `sampleCompletion` row references the saved exam. The repository transaction writes both rows and deletes the matching draft. Migration and backup restore infer completion from matching typed or recognised legacy result data.
- Physical assessment record version 1 retains the applicable recruitment and scoring data with each result. Compatible trend series match rule edition, variant, event ID, unit, event distance, actual implement weight and measurement method. Unversioned records remain readable as legacy. Guided stages and confirmed inputs use a per-edition local draft. An in-flight stopwatch is restarted after leaving the simulation.
- Route geometry is generated from accepted coordinates for rendering. The renderer splits at gaps, converts to local metres and uses bounded cubic spans with shared chord-length tangents where safe. The recorded location state machine keeps ownership of measurement. Free runs use 6, 12 and 18 km/h as legend anchors. Benchmark runs use 65%, 100% and 135% of target speed.
