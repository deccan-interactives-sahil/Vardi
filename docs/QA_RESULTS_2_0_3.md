# VARDI 2.0.3 verification

| Check | Result |
| --- | --- |
| Formatting and source whitespace | Passed for changed Dart files and Git diff. |
| Flutter static analysis | No errors or warnings. 127 informational lints, including the toolchain’s Material import deprecation and brace style. |
| Flutter unit and widget tests | 47 passed. Includes 12,000 GPS fixes, route gaps and colour thresholds, sample timeout and review, shared-pack identity, legacy migration, duplicate submissions, paid practice, and guided assessment recovery. |
| Phone-size UI harness | Verified at 320, 360 and 393 logical pixels, up to 135% text, with dark and light themes and English, Hindi and Marathi. Sticky exam and GPS actions and Back navigation were checked in the Flutter test harness. |
| Local Node integration | Two tests passed for local editorial publishing, role safeguards and catalogue behaviour. |
| Native Kotlin/JVM | Three reminder tests passed with JUnit. The Android plugin did not expose a release unit-test task, so the existing native source and test were compiled and run directly on the JVM. |
| Bundle and APK packages | Built with Flutter 3.50.1, JDK 21, Android SDK 36 and build tools 36. Package version, signature, ABI, manifests and 16 KB alignment passed. |
| Runtime | No Android phone or emulator was connected. Install, instrumented SQLite, field GPS, frame pacing, battery and Play billing checks remain open. |

The unsigned bundle and test APKs use package `com.vardi.fitness`, version `2.0.3`, version code `20`, minSdk `24` and targetSdk `36`. The highest version code observed in the previous Android test packages was 19. The universal APK contains ARM32, ARM64 and x86-64. All three APKs share test certificate SHA-256 `515b26de5e8338f8c133f90ac0e661194ce97970589ec2775f38650dc48c510d`. Bundletool validated the release bundle. ZIP alignment passed on each APK, and ELF load alignment passed for the 64-bit libraries. Each portable APK ZIP was verified against the corresponding signed APK.

The preview archive contains 22 actual Flutter captures, including all thirteen requested states. GPS coordinates, timings, study outcomes and candidate data are synthetic. The 12,000-point route test checks geometry creation and measurement integrity on the host. It does not measure frame times on an Android device.

See the [functional audit](BUG_AUDIT_2_0_3.md) and [production checklist](PRODUCTION_READINESS_2_0_3.md).
