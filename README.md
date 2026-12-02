# VARDI 2.0

VARDI is an independent preparation app for Indian defence, paramilitary and police recruitment. The mobile app is rendered by Flutter with Android integrations for location, file transfer, notifications, Play Billing and locally installed voices.

## Build and run

Use Flutter stable 3.50.1, Dart 3.14, JDK 21, Android platform and build tools 36, and Android NDK 28.2.13676358. The Gradle wrapper uses 9.5.0. VARDI 2.0 targets Android API 36 and supports Android API 24 or later. Set up the SDK with Android Studio and accept its licences before building.

    flutter doctor -v
    flutter pub get
    flutter analyze --no-fatal-infos
    flutter test
    node --test backend/test/*.test.mjs
    flutter run

An Android debug APK can be built with:

    flutter build apk --debug --target-platform android-arm64

Build an unsigned release candidate with:

    flutter build appbundle --release

Permanent release signing uses an operator-managed upload key. See the release checklist before uploading an AAB. Keep the Android package as com.vardi.fitness and check the next version code in Play Console before building for upload. Proposal 2.0.0 uses code 17.

The app starts offline. To enable the optional HTTPS content, support and independent Play verification service, pass an owner-controlled origin at build time.

    flutter build appbundle --release --dart-define=VARDI_API_ORIGIN=https://YOUR-HOST

See [Migration status](docs/MIGRATION_STATUS.md), [Android release checklist](docs/RELEASE.md), [design system](docs/DESIGN.md), [architecture and data](docs/ARCHITECTURE.md), [verification](docs/VERIFICATION.md) and [backend setup](backend/README.md).
