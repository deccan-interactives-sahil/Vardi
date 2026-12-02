# Android release checklist

## Signing and upload

1. Confirm the Play listing and the latest uploaded version code. The Flutter package is com.vardi.fitness. Verify that Android API 24 is acceptable for the audience before replacing 1.0.15, which supported API 23.
2. Set up Play App Signing with the existing registration. Copy android/key.properties.example to android/key.properties and use the registered upload key. Keep the keystore outside the project tree.
3. Run flutter build appbundle --release with the production HTTPS origin if content or commerce will be live. Inspect the manifest and verify the bundle signature with jarsigner -verify. Use the Play internal track for the first deployment.
4. Configure the existing one-time products vardi_all_access_99 and vardi_force_<id> for each recruitment track. Restore recognises vardi_pro_lifetime. Use India prices ₹49 and ₹99 where applicable. The app displays actual Play billing prices when available.
5. Publish the operator-owned HTTPS privacy policy. Complete Play Data safety, app access, health, content rating, audience and foreground-service declarations as applicable. Review India privacy and under-18 requirements with the operator and a qualified adviser. App acceptance and Play approval are external.

## Device checks

- Upgrade a Play-signed installation that contains saved routes and practice. Repeat import and verify deduplication, route export without coordinates, profile history and original account restore.
- Validate a known outdoor distance and accuracy behaviour with location denied, precise and approximate. Run with the screen locked, during calls, while offline and with battery saving enabled. Check pause, resume, early recovery, finish under storage pressure and service shutdown.
- Run an interval preset with device voice enabled. Pause in recovery, lock the screen and return. Check the held phase and remaining time. Check the pause and resume behavior when opening a workout form guide.
- Verify actual approved, pending, cancelled and revoked license-test purchases. Test temporary network failure, interrupted acknowledgement and access refresh across reinstalls and another device.
- Check Android system Back, font scaling, talkback, dark/light mode, Hindi and Marathi strings, time limits across midnight IST, file-picker cancellation, reminders and support links.
- Capture a location demonstration from a physical Android phone for Play review. Measure APK/AAB size, startup, frame timing and GPS battery impact on low- and mid-tier devices.

[Play app signing](https://developer.android.com/studio/publish/app-signing) · [Location requirements](https://support.google.com/googleplay/android-developer/answer/9799150) · [Foreground services](https://support.google.com/googleplay/android-developer/answer/13392821) · [Data safety](https://support.google.com/googleplay/android-developer/answer/10787469)

## VARDI 2.0.1 Android and service setup

The Flutter SDK used for this candidate targets Android API 36 with minSdk 24. Android 6 support would require a different supported toolchain and dependency validation. VARDI 1.0.15 retains minSdk 23. USB or wireless ADB provides a precise reason for a rejected APK. An ARM32-only file fails on a 64-bit-only device, a minSdk mismatch fails on an older Android release, and a different signing chain prevents an in-place update. Keep the training backup when testing upgrades.

Run the included Node service locally with persistent storage and separate editor and reviewer roles, then deploy behind operator-managed HTTPS. Build the app with `--dart-define=VARDI_API_ORIGIN=https://your-service.example`. `GET /v1/capabilities` must return version 1 with `playVerification: true` for checkout. The service must pass a real Google Publisher verification and Google Play acknowledgement test before accepting production payments. Validate that test accounts receive the expected prices and that confirmed purchases restore after reinstall and on another phone.

Use the owner’s Play Console to check the upload certificate, install through the internal test track, and review device availability. Build the production AAB using `android/key.properties` with the authorised upload key outside the repository. The unsigned candidate bundle is available for inspection and the test APKs use the established test certificate. [Android 16 KB page sizes](https://developer.android.com/guide/practices/page-sizes)

## VARDI 2.0.2

Read the [2.0.2 release notes](RELEASE_NOTES_2_0_2.md), [verification results](QA_RESULTS_2_0_2.md) and [operator checklist](PRODUCTION_READINESS_2_0_2.md). The supplied AAB is unsigned. Keep test signing separate from the owner’s authorised upload key and keep the 2.0.1 baseline available for upgrade comparisons.
