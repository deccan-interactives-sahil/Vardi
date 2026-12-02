# VARDI feature parity

Baseline `24562e0` is VARDI 2.0.0. Capacitor 1.0.15 remains the reference for legacy migration. “Tested” in this matrix means host tests unless a different environment is stated. See [QA results](QA_RESULTS.md) and the [remaining issues](PRODUCTION_READINESS.md).

| Feature | VARDI 2.0.1 status | Implementation and evidence |
| --- | --- | --- |
| First launch, 12 entry tracks, plan setup, editing, three-session access | Tested | `app/model.dart`, `features/onboarding`; domain and 320 dp widget checks. |
| Home and Android Back | Tested in Flutter; Android integration pending | `app/home.dart`, `app/app.dart`; Home opens the guided session, Back saves it paused. The dashboard uses training, running and practice records for summary values. |
| Trial, Single Force first and All-Access below it | Implemented; needs Play testing | `core/commerce.dart`, `profile/profile_page.dart`; prices from Play when available; reference prices and disabled checkout otherwise. |
| Recruitment catalog, documents and medical | Partial | `assets/catalog/recruitment.json`, `core/catalog.dart`; all 12 tracks and 52 variants resolve. UP Police 2025 date windows and SI degree have source-specific tests. The full source review remains open. |
| Physical simulator and benchmarks | Partial | `preparation/prep_pages.dart`; Army GD table and qualifying thresholds retained. Maharashtra constable reports entered marks and event coverage out of 50. Source-specific bounds and implement weights remain open. |
| Plan, guided workout, intervals and exercise demos | Tested; device audio pending | `training/training.dart`, `training/workout_page.dart`; pause, recovery, draft restore, skip, completed results, next drill and reduced motion. |
| Adaptive workload and missed sessions | Partial | `app/model.dart`, `training/training.dart`; existing plan adjustments and archived plans retained. Explicit missed-session rescheduling remains open. |
| Live GPS and run history | Tested with synthetic fixes; device verification pending | Native `GpsService.kt`, `running/track.dart`, `running/run_pages.dart`; elapsed-realtime projection, stale and duplicate filtering, lock, route zoom and pan, pace gradient and preserved debrief. |
| Manual run, splits and progress | Tested | `running/run_pages.dart`, `app/progress.dart`; recorded distance, time, pace, route presence and comparison. |
| Daily sets, sample, subject, custom topic, flags, bookmarks and mistakes | Tested | `preparation/exams.dart`, `preparation/practice_pages.dart`; midnight IST rotation with matching downloaded set when present, validated offline data, immutable attempt and marking snapshot, timeout and recovery. |
| Full mocks, official exam patterns, previous papers, spaced revision and content breadth | Partial | Published sets and subject marks are supported. Reviewed full-length exams, licensed papers, track-specific banks and spaced scheduling remain open. |
| Editorial, notices and content cache | Tested locally; production blocked | `preparation/editorial_page.dart`, `backend/service.mjs`, `backend/admin`; source and schema checks, human approval, last successful refresh and offline cache. Deployed origin and live review process required. |
| Notifications and recruitment calendar | Implemented; needs Android testing | `ReminderReceiver.kt`, `MainActivity.kt`, `preparation/prep_pages.dart`; scheduled civil dates, persistent inexact alarms, restored on reboot and upgrade. |
| Nutrition and recovery | Partial | `profile/food.dart`; adult completeness guards, servings and budget effects covered by prior regression tests. Local price and professional review remain open. |
| English, Hindi and Marathi | Tested UI keys; partial content | `assets/l10n`; matching keys and substitutions and a Marathi widget smoke test. Complete prompt, option, source and notice translations require reviewed content. |
| File backups and legacy storage | Tested with fixtures; needs on-device upgrade | `profile/migration.dart`, `app/model.dart`, `MainActivity.kt`; record-count preview, deduplication, local transaction and preservation of an existing route. |
| Privacy and billing | Tested locally; production blocked | `profile/profile_page.dart`, `core/commerce.dart`; local deletion, route-free export, Keystore grant persistence before acknowledgement. Play refunds, account changes and restoration need sandbox verification. |
| Optional cloud backup, Home widget and Health Connect | Missing | No mobile sync, native widget or Health Connect integration is configured. |
