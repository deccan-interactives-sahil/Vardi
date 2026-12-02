# VARDI 2.0.2 verification

| Evidence | Result |
| --- | --- |
| Dart formatting and Git whitespace check | Passed for changed files. |
| Flutter analysis | Zero errors and warnings. 111 informational lints, including the framework’s Material import deprecation and brace style. |
| Flutter unit and widget tests | 37 passed, including the previous 25 regression tests. |
| Native host tests | Three Kotlin/JVM tests passed using JUnit. They exercise civil reminder timing, timezone/DST handling, invalid dates and late restoration. |
| Node integration | Two tests passed for editorial roles and publishing, readiness, receipt handling, malformed payloads, catalogue paging and same-day sets. |
| Android release build | Completed using Flutter 3.50.1, JDK 21, API 36 and Android build tools 36. |
| APK package verification | ARM32, ARM64 and universal packages passed. Signature, minimum and target SDK, non-debuggable manifest and 16 KB ZIP alignment were checked on each. ARM64 and x86-64 ELF load alignment and bundle 16 KB configuration passed. |
| Android integration | The integration command found no supported Android device. SQLite native integration remains pending. |
| Physical devices and emulator | No Android runtime was available. No claims about installed execution, field GPS, receiver delivery, upgrades or battery usage. |
| Production services | No deployed origin, Play credentials or upload key available. Node tests used local storage and injected test receipts. |

The unsigned bundle and test APKs share package `com.vardi.fitness`, code 19, name `2.0.2`, minSdk 24 and targetSdk 36. The universal APK includes `armeabi-v7a`, `arm64-v8a` and `x86_64`. APK certificate SHA-256 is `515b26de5e8338f8c133f90ac0e661194ce97970589ec2775f38650dc48c510d`. The two portable ZIP downloads were checked against their signed APK contents.

Fourteen captures come from Flutter’s actual widget tree using test data. They cover Home, Train, Prepare, Progress, Profile, guided workout, run setup, active run, exam, calendar, checklist, standards, physical simulator and privacy/backup. A separate narrow-screen test covers 320 dp and 135% text. The language test confirms 424 matching UI keys and token placeholders in English, Hindi and Marathi.

## Device and deployment acceptance

1. Install ARM32 on a 32-bit Android 7 or later device, ARM64 on a 64-bit-only phone and the universal build on a compatible emulator. Run a 16 KB platform image and record startup, permissions and load behavior.
2. Start GPS with precise location, approximate-only location, denied notification permission and location turned off. Lock the screen for a measured run, pause while walking, resume and save. Compare distance, pace, split timing, recovery, recent fixes, duplicate prevention and daily battery use. Verify the lock still offers recovery and the persistent notification reaches running.
3. Create one future calendar reminder. Reboot without opening VARDI, update the package, change timezone and device clock, edit and delete alerts and revoke notification permission. Verify delivery and navigation back to Calendar, and ensure a delivered occurrence cannot reappear by moving the clock.
4. Install over sample histories from VARDI 1.0.15, 2.0.0 and 2.0.1 signed by the appropriate channel. Test automatic legacy migration, compare record and route counts, run duplicate imports, and inspect the export that omits GPS geometry. Run `integration_test/android_storage_test.dart` on Android.
5. Exercise TalkBack, 200% font, dark/light, system Back, outdoor use, loss of network, set completion during background/restore and narrow screens in Marathi and Hindi.
6. Deploy a stage server with separate protected credentials, then use Play internal-track accounts for pending, cancellation, successful purchases, acknowledgement, clear-data restore, refunds and revocation. Enable production checkout once the live tests and operator approvals pass.

[Functional audit](BUG_AUDIT_2_0_2.md) · [Production checklist](PRODUCTION_READINESS_2_0_2.md)
