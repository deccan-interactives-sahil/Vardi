# VARDI 2.0.3

Android application `com.vardi.fitness`, version code `20`. The previous Flutter test build was version code `19`.

- **Home** shows the next available action, a workout photo, actual weekly consistency and recorded daily objectives.
- **GPS** displays a compact live run with an accuracy estimate, recorded-speed colours and a fullscreen route viewer. Smoothed routes are for display. Recorded distance, splits and accepted coordinates still come from the existing recorder.
- **Written preparation** groups daily and subject practice, mock papers, current affairs, revision and bookmarks. After the free sample is scored, the same set opens saved answers.
- **Physical Test Lab** supports quick recording and a resumable guided practice. Future comparisons use comparable event distances, weights, measurement methods and rules.
- New interface copy is available in English, Hindi and Marathi.

Test APKs use the established Android test certificate. An upgrade from a differently signed install requires Play distribution or a separately backed-up clean installation. The unsigned bundle requires the registered Play upload key and the operator’s production configuration.

## Run the source

Use Flutter 3.50.1, JDK 21 and Android SDK 36. Run `flutter pub get` in the project root, then `flutter run` with a supported Android device. The fonts, hero image and initial content are bundled. The offline flows require no API configuration. See [release setup](RELEASE.md) for the authorised HTTPS origin and Play signing.
