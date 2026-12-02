# VARDI verification

- VARDI 1.0.15 source archive and 47 baseline automated tests passed before migration.
- Flutter test suite covers recruitment resolution for all 12 tracks, known scoring variants, workload adjustment, exam scoring and timer recovery, GPS geodesy and drift, split interpolation, zero-fix recovery, food costs, and legacy backup idempotency.
- Widget tests exercise the direct Home workout action, restoration after Back, 320 px onboarding with enlarged text, light appearance and Marathi shell labels. Previews are rendered by Flutter using a local test profile.
- The backend integration test exercises editor authentication, independent review, scheduled publication, the support loop and simulated purchase verification.
- Phase 3 adds regressions for interval boundaries and restored presets, route continuity at a checkpoint, pause and skip behavior, and accessible form controls under reduced motion.
- Android integration source is included. An attached device or emulator is required to execute its SQLite and native runtime tests.
- Hardware GPS, force-stop and call-interruption behavior, Play Billing transactions, installed-app migration, battery, startup and frame measurements are pending.
- Full language coverage, independent review of every category-specific rule, authenticated accounts and mobile cloud sync, and a full editorial bank are still outstanding. See the migration and production checklists.

## Phase 3 host checks

The clean-source Flutter test run passed all 17 tests. Static analysis completed with no errors or warnings. The local Node editorial integration test also passed. Android Debug Bridge reported no connected device.

## Android packages

VARDI 2.0.0 uses package com.vardi.fitness and version code 17. It targets Android 16 (API 36) and requires at least Android 7.0 (API 24).

| Package | Size | Verification |
|---|---:|---|
| Vardi-2.0.0-arm64-test.apk | 20,624,282 bytes | Release-mode, test-signed. Signature matches the earlier VARDI Android test certificate. APK signature, manifest and 16 KiB alignment checks passed. |
| Vardi-2.0.0-unsigned.aab | 56,906,946 bytes | Bundletool validation, manifest inspection and ZIP integrity passed. The manifest declares the location foreground service. The bundle has no upload signature. |

The compressed test download contains a byte-identical APK. Physical phone tests, Google Play verification and upload-key signing are pending. The current Flutter version warns that a future toolchain update will require migration to built-in Kotlin.
