# VARDI 2.0.1 QA results

The starting Flutter suite passed 17 tests. The 2.0.1 candidate passed 25 Flutter tests and one Node service integration test. Static analysis reported zero errors or warnings and 101 informational lints, primarily Material import deprecations and brace style. Changed Dart files passed the formatter and Git whitespace checks. The Android release build succeeded. Its tooling reported a future Flutter migration to built-in Kotlin.

## Implemented and automated

| Audit ID | Implementation and outcome | Evidence |
| --- | --- | --- |
| AND-01 | Built release-mode ARM32, ARM64 and universal packages plus an unsigned AAB. | Bundletool, `aapt`, `apksigner`, `zipalign`, and ELF program header inspection. |
| ELG-01 | UP Police checks exact civil dates for configured categories and SI requires a degree. | `test/release_201_test.dart` covers both inclusive boundaries, reserved categories, sex-specific constable windows and unsupported categories. |
| EX-01 | Exam drafts save in order with immutable answer and marking snapshots. Expiry locks editing and persists one result. | Domain tests cover scoring, time, restore, flags and expiry. Widget test opens an expired draft and verifies one recorded attempt and cleared draft. |
| EX-02 | Question and response actions come before the answer palette. Current question and answer selection have distinct accessible states. | Widget navigation and Flutter screen capture. |
| GPS-01 | Native samples include a capture clock derived from Android elapsed realtime. Sampling age is validated without relying on a mutable wall clock. | Synthetic tests cover rollback, stale points, duplicates, jitter, splits, interrupted checkpoints and route preservation. Native code compiled. |
| CAL-01 | Calendar reminders persist locally and restore using civil dates. | Manifest inspection confirms non-exported receiver and boot and upgrade filters. Android lifecycle behavior requires device checks. |
| MIG-01 | Backup preview displays unique record counts. Merge persists compatible records atomically and fills a route only when needed. | Tests cover repeat imports, legacy metadata, route privacy and conflicting coordinates. |
| API-01 | Empty and invalid refreshes preserve locally downloaded data. Schema and editorial role validation protect published content. | Flutter payload validation tests and Node review/publish, bad content and verifier tests. |
| BILL-01 | Required service readiness response before checkout. Secure grants persist before the app enables access or acknowledges a verified payment. | Test with failed Keystore write and concurrent receipts. Node verifier is synthetic. |
| UI-01 | Home, run, workout and exam retain native interactions and use the reference layout hierarchy. | Flutter screen captures at 393 dp, 360 dp timeout and navigation test, 320 dp onboarding at 135% text and Marathi light-mode smoke test. |

## Package verification

| Artifact | ABI | Verification |
| --- | --- | --- |
| ARM32 test APK | armeabi-v7a | Signature verified, non-debuggable, APK ZIP 16 KB alignment |
| ARM64 test APK | arm64-v8a | Signature verified, non-debuggable, APK ZIP and ELF 16 KB alignment |
| Universal test APK | arm64-v8a, armeabi-v7a, x86_64 | Signature verified, non-debuggable, ZIP alignment and 64-bit native ELF alignment |
| Unsigned AAB | All three ABIs | Bundletool validation and `PAGE_ALIGNMENT_16K` bundle configuration |

All manifests report `com.vardi.fitness`, `2.0.1+18`, minimum API 24 and target API 36. APK test certificate SHA-256 is `515b26de5e8338f8c133f90ac0e661194ce97970589ec2775f38650dc48c510d`. Each downloadable ZIP contains the verified APK byte for byte. The native service declares the Android location foreground type. [Android page-size guidance](https://developer.android.com/guide/practices/page-sizes)

## Emulator and physical-device checks pending

There was no connected Android device or emulator available to ADB. The four captures were created by the actual Flutter widget tree with local test data.

1. Install the ARM32 APK on a compatible lower-end phone, the ARM64 APK on a 64-bit-only device, and the universal package on a modern Android device. Record model, Android version, ABI and install outcome. Repeat on a 16 KB Android image or device and validate first launch.
2. Test a measured outdoor route in open sky and near buildings. Compare distance and split times with the measured reference. Lock the screen for at least 10 minutes, pause while moving, resume, background VARDI, restart the process, briefly disable GPS, and confirm that history matches the recorded route and date.
3. Change device time and timezone during a run. Check monotonic distance and timer, GPS accuracy, discarded stale fixes, the route gradient, and zoom and pan. Measure a typical long run’s battery cost.
4. Test calendar edit, delete, notification denial and reapproval, reboot with pending reminders, timezone changes, and signed package replacement. Confirm one notification for a single scheduled event.
5. Upgrade a same-signature 1.0.15 installation containing Preferences data, IndexedDB routes, completions, assessments and past practice. Compare record counts and sample coordinates. Verify repeat import and route-free export. Also upgrade a 2.0.0 test install.
6. Test TalkBack, 200% system font, text wrapping, reduced motion, Android Back, first launch in airplane mode and outdoor legibility.

## Production-service checks pending

The checkout candidate has no configured production HTTPS origin or Play upload key. Stage reviewed content and test Google Play checkout, server verification, acknowledgement, restore, pending transactions, cancellations, refunds, revocation, and device replacement on an authorised internal testing track. See [production readiness](PRODUCTION_READINESS.md).
