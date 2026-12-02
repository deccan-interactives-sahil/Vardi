# VARDI 2.0 migration status

Baseline: VARDI 1.0.15 version code 16, SHA-256 `5aac25247da3d4c6a0fb1f9aa5a2b885e69b2ef9f07dc3d14b4d285a7553639a`. This rebuild lives in its own Flutter project. The release archive and Capacitor source stay available for upgrade comparison. Baseline archive verification and all 47 baseline Node tests passed.

## Phase 1 audit and foundation

The audit followed the application entry points and all source modules, native bridges, package manifests, content stores and tests. The baseline has one mutable state object, screen rendering in JavaScript, native foreground location and Preferences mirroring. The eligible standards resolver overrides some of the age, event and education values still used directly from the catalog. The standards and manual inputs are disclosed as preliminary. Plans interpolate towards targets with periodic deloads. Existing completion IDs are week/weekday keyed. The GPS tracker filters inaccurate, stale, duplicate and implausible fixes, preserves breaks and applies exponential pace smoothing. The run checkpoint starts only after movement. The clock and workout schedule do not run a guided workout. The practice bank includes authored offline questions and generated number drills, date rotation, a timed interface and mistake review. Its editorial service and Play verification are optional and the release service origin is blank. Consent and entitlements are excluded from user backups. A distribution upgrade needs the original application identity and Play signing chain.

### Existing feature inventory

| Area and baseline files | Migration route | Baseline limitation / requirement |
|---|---|---|
| Onboarding, trial, selection, terms and first launch · app, views, plan-setup, index, ux | Typed candidate input, review and preview, then Home; three-workout offer anchored to plan activation | Baseline routes new profiles to the plan; several inputs are recorded without program effects |
| Five tabs, Back, dialogs, themes, accessibility · navigation, dashboard, views, ux, CSS, HomeExitGuard | Flutter navigation shell with platform Back and native focus/semantics | Partial language coverage; visit history matters |
| Twelve tracks, branches and visual assets · data, recruitment, track-art, track-transition, prep-notices | Single bundled versioned catalog using the existing assets and references | Candidate categories, exemptions and intake dates need exact evidence |
| Eligibility, medical and documents · data, views, prep-notices, preparation | Preliminary field-by-field assessment with a source, personalised checklists | Stage/source details and curricular guidance need revision as notices change |
| Periodised schedule, exercise cues, catch-up, saved weeks · data, coach, preparation, local-tools, views | Deterministic typed recipes, profile-specific plan revisions, interactive workout, offline SQLite | Recovery changes mostly substitute one session. Old local checkmarks use `wN-D` |
| Live GPS, screen lock, permission disclosure, route history, manual entry and voice · gps, run-training, run-maps, run-debrief, app, RunPermissions, Coaching | Dart track engine, Android foreground service/journal, Flutter route chart and history | First fix and no-fix interruption can be lost; phone accuracy varies |
| Benchmarks and physical simulator · dashboard, recruitment, app | Event-specific measurements and scoring with independent stored history | Maharashtra unit marking tables unavailable; preserve manual marks |
| Food, nutrition, regional guidance · data, views, local-tools | Structured serving quantities and approximate cost by budget; minor-safe guidance | Budget currently changes generic advice |
| Daily tests, revision, practice timer · practice-bank, prep-language, preparation, native-bridge, remote-config | Typed sets and scoring, subject/topic filters, recoverable attempts, optional content service | Limited authored bank; live feed blank; no fabricated PYQs or news |
| Calendar, reminders, documents and interview stages · local-tools, prep-notices, preparation, Coaching | Local events from call letters, explicit provenance, Android calendar export | Day reminders depend on configured channel/provider and dates |
| Dashboard metrics, progress, reports and snapshots · dashboard, app, run-debrief, preparation | Recorded data only, time ranges, exercise marks and exam accuracy | Existing progress is mainly recent runs and weekly reports |
| Persistence and import/export · storage, TrainingFiles, training-backup | Versioned SQLite, v1/v2 file parser, repeat-safe import, optional in-place bridge | `vardi:state` uses LocalStorage and also Android `CapacitorStorage` Preferences after native sync. Routes and checkpoint live in origin-scoped `vardi-routes` IndexedDB on HTTPS localhost |
| Purchases, trial, restore · native-bridge, app, server/play | Preserve all product IDs, Google Play product prices, receipt verification through backend | Local Boolean flags are historical hints only; restore verified ownership |
| Privacy and feedback · privacy.html, local-tools, views, native-bridge | Granular local deletion, route-free export, disclosure, support inbox/API | Published privacy URL, operator details and policy declarations remain owner tasks |
| Backend and authoring · server/service, play, editor | Versioned content and SQL schema, review and publish interface | 1.0.15 file-based service supports single instance; configuration and publisher credentials are external |
| Native release and CI · Gradle, manifest, play-release | Flutter with the same package, API 36, explicit signing, automated tests | Device-specific location, billing and upgrade verification require hardware and Play |

## Tracking

Implementation, integration, on-device and production verification are separate milestones. See `VERIFICATION.md` for build measurements and unresolved issues.

## Implementation matrix

| Phase | Implemented and exercised locally | Remaining verification or feature work |
|---|---|---|
| Foundation | Native Flutter screens, responsive theme, five destinations, Back handling and committed lockfile. English plus Hindi and Marathi ARB resources and local fonts. | Remaining copy and source document translations. TalkBack and large-text checks on device. |
| Core preparation | All 12 catalog tracks and original post variants, preview, profile edits, versioned plans, preliminary eligibility and event simulator. | Confirm each recruitment zone, exemption and intake rule. Add authoritative marking tables for units where the official table is absent. |
| Fitness and GPS | Guided workouts and live GPS intervals share three offline presets. The recorder preserves phase, filtering state and split boundaries across checkpoints. Workout history records active time and includes offline form demonstrations for four movements. | Confirm locked-screen GPS, foreground cue behavior, process recovery and upgrades on a physical phone. Further movement coverage and coaching review are open. |
| Written and recruitment | Rotating sets, subject practice, timer auto-submission, negative marking, results, bookmarks and mistakes. Offline editorial downloads, sourced briefs and notices, date reminders, checklist stages. | Author and review licensed or original full-length papers and publish reviewed content. Archived 1.0.15 practice records that cannot be aligned to new question IDs remain in legacy storage. |
| Professional experience | Comparison chart with date ranges, workout and exam counts, milestone derivation, configurable food cost and quantities, privacy controls and older-file import. | Further analytics, schedule remapping and complete regional copy. Measure accessibility, startup, frames and battery on supported devices. |
| Commercial systems | Local staff dashboard, staged publication and audit trail, Google Publisher adapter, secured Play grants, support tickets, PostgreSQL schema and role policies. | Owner configuration, independent real-Play tests and live content. PostgreSQL deployment, optional user accounts, production monitoring, and mobile cloud conflict resolution are pending. |
| Production | Android package and version settings, upload-key template, reproducible tests and CI, data migration fixtures, verification documentation. | Sign with the registered upload key, validate a real migration on-device and complete Play Console declarations before publishing. |

## Known issue resolution tracker

1. Debug credentials are isolated from production signing. Release configuration uses only the supplied upload key.
2. The HTTPS origin is explicit and belongs to the operator.
3. The live question feed can publish independently of APK releases. Content must be approved first.
4. Play receipt verification is implemented in the local service and uses an operator-owned Publisher credential. Live verification is pending.
5. Home opens the guided workout itself.
6. Plan creation lands on Home.
7. Army GD includes table-backed marks. Maharashtra retains clearly labelled manual marks until applicable official unit tables are verified.
8. The plan adjusts upcoming workload for pain, fatigue, poor completion and comparable benchmarks. Changes are candidate-approved and retain previous plan snapshots.
9. GPS checkpoints include sessions before the first fix. A restored filter reconnects valid journal samples to the saved anchor. Test Android process termination on a handset.
10. Calendar accepts personal dates and can save sourced dates from published notices. Live dates depend on editorial publishing.
11. Hindi and Marathi have expanded core-flow coverage. Full translated copy, source notices and authored test content remain pending.
12. Candidate journey uses experience, time, schedule, equipment, supervision and test date for planning. Category affects document prompts. Official category rules require independent review.
13. The mobile app uses a single versioned recruitment catalog.
14. Nutrition budgets change quantities and sample ingredients and show estimated cost.
15. Written practice has subject navigation, review flags, bookmarks, time-on-question, timeout and negative scoring. Official past papers require rights and review.
16. Progress derives counts, trends and comparable results from stored records.
17. Profile edits start a new plan revision and preserve recorded history.
18. The legacy parser and repeated import are tested. Actual Android upgrade, billing, battery and locked-screen recording remain on the release checklist.

## Phase 3 fitness and GPS follow-up

- Interval running now uses elapsed recording time for work and recovery. A paused or interrupted run resumes its preset and phase. On-screen phase changes use haptics and optional speech. The Android recorder can continue while the screen locks.
- Workout duration excludes paused time. Skipping during recovery skips the whole exercise and leaves a paused workout paused.
- The exercise library and guided workouts include accessible pose demonstrations for incline push-ups, bodyweight squats, supported pull-ups and planks.
- Device verification requires a handset or emulator. Full-length, rights-cleared written exam content and deeper examination tools are the next implementation phase.

## VARDI 2.0.1 follow-up

The 2.0.1 audit began from `24562e0`, the verified 2.0.0 version-code-17 baseline. The package name and SQLite schema stay at `com.vardi.fitness` and schema v2. New record keys and additive JSON fields default safely when missing. The backup reader supports older file formats, confirms the user’s restore choice, and merges compatible records in one SQLite transaction.

| Phase | Progress |
| --- | --- |
| A | Audited app, catalog, native channels and local backend. Baseline was green. [Audit findings](BUG_AUDIT.md). |
| B | Sourced UP Police eligibility, added Maharashtra manual score totals, fixed GPS wall-clock drift and protected existing routes on import. |
| C | Added custom topic practice, saved exam marking and bounded timing, cache validation and localised copy. Persistent reminders restore after system changes. |
| D | Tightened editorial intake, protected offline editorial content, added checkout capabilities and moved purchase activation after encrypted persistence. |
| E | Implemented the Home, live run, guided workout and practice layouts based on the supplied visual references. |
| F | [QA results](QA_RESULTS.md), [release notes](RELEASE_NOTES_2_0_1.md) and [production issue tracker](PRODUCTION_READINESS.md). |

The [feature parity matrix](FEATURE_PARITY.md) records the scope of each verified and incomplete feature.

## VARDI 2.0.2

Baseline `13fed26`. This update preserves the five-tab Flutter app, package ID, SQLite schema v2, archived practice IDs and legacy migration bridge. Missing additive JSON fields default safely. File preview validates typed records before committing a merge. New purchase metadata extends encrypted cache records while retaining the original timestamp keys.

[Functional audit](BUG_AUDIT_2_0_2.md) · [Feature parity](FEATURE_PARITY_2_0_2.md) · [Recruitment sources](RECRUITMENT_SOURCES_2_0_2.md) · [Release notes](RELEASE_NOTES_2_0_2.md) · [QA](QA_RESULTS_2_0_2.md) · [Production checklist](PRODUCTION_READINESS_2_0_2.md)

## VARDI 2.0.3

The `3871261` baseline is extended in place. The next incomplete phase was release-focused GPS visualisation, sample completion and the guided Physical Test Lab. The app remains `com.vardi.fitness` and moves to version code 20. SQLite remains schema v2. Sample completions are derived on load and backup import from saved results. Historical physical records retain their original values.

[Functional audit](BUG_AUDIT_2_0_3.md) · [Feature parity](FEATURE_PARITY_2_0_3.md) · [Release notes](RELEASE_NOTES_2_0_3.md) · [QA](QA_RESULTS_2_0_3.md) · [Open production issues](PRODUCTION_READINESS_2_0_3.md)
