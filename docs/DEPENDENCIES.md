# Third-party components and assets

Flutter and Dart use their upstream BSD-style licences. Flutter SDK localisation supports English, Hindi and Marathi platform UI. The checked-in pubspec.lock pins the resolved Dart packages. Direct mobile dependencies include path, sqflite and the Flutter team's in_app_purchase. Their transitive package licences are included through Flutter's standard licence mechanism. Node service uses standard library modules. Kotlin, Android Gradle Plugin, Gradle and Android build tooling retain their respective upstream licences and SDK terms.

Manrope and Noto Sans Devanagari are bundled under SIL OFL 1.1. See assets/fonts for the font licences. Track photos use the bundled VARDI 1.0.15 assets. The original credit metadata is documented in PHOTO_CREDITS.txt. Brand assets belong to VARDI. No licensed previous-year papers, proprietary fitness-app assets or mock official current affairs ship with this project.

Before production, run dependency and licence review for the exact resolved lockfile and container image. Check the Flutter SDK and Google Play Billing release requirements again before signing.
