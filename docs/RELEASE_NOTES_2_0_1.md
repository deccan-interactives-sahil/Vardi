# VARDI 2.0.1 test release

Version code 18. Android package `com.vardi.fitness`.

- Home now puts the day’s training session first and shows the latest practice result beside weekly training progress.
- The active run shows distance, target progress, GPS accuracy in ± metres, four glanceable metrics, route controls and a controls lock. Pause and Finish are directly below the route.
- The workout timer uses a clearer ring and previews the next set, recovery or exercise.
- Written practice adds custom topic sets, an easier-to-scan attempt layout and reliable expiry. Published content updates preserve prior downloads when the feed cannot refresh.
- UP Police birth-date checks follow the 2025 entry and category notices. Maharashtra constable practice shows entered marks and the number of events recorded.
- Backup restore previews the record types and protects existing routes. Android reminders can be restored after reboot, an app upgrade, or a timezone change.
- Checkout requires a configured verification service. Verified purchases activate after encrypted grant storage succeeds.

Android 7.0 and later can use the test APKs. Use the ARM64 APK for a 64-bit-only ARM handset and ARM32 for a 32-bit handset. The universal build also supports x86-64. Extract the two per-architecture ZIPs before tapping their APK. The existing test key signs these packages. Use the Play internal track for an upgrade over a Play-signed install so Android preserves the app’s data.

See [known issues](PRODUCTION_READINESS.md), [QA results](QA_RESULTS.md) and [Play setup](RELEASE.md).
