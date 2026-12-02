# VARDI 2.0.2 Android test release

Package `com.vardi.fitness`, version code 19, minimum Android 7.0 and target API 36. ARM32, ARM64 and universal test packages use the existing VARDI test certificate. Google Play installs need a same-signature upgrade through Play.

- Custom practice filters by subject, topic, language and difficulty, and shows the actual number of matches. The starter adds 16 original questions with worked explanations in English, Hindi and Marathi. Spaced revision and focus topics use your own results.
- SSC GD and AFCAT have official notification-based marking patterns. General practice uses a separate scoring scheme. Maharashtra Police has a sourced written syllabus and manual physical marks with verified event caps.
- Live GPS confirms foreground-service startup before showing an active run. Resuming after a clock change keeps the route segmented and avoids filling the pause with distance.
- Maharashtra training adds controlled acceleration and supervised shot-put cues. An eligible missed session can move to a recovery slot in the current week without adding a workout.
- Backup preview lists invalid and duplicate rows. An existing route, saved results and explicitly supported settings are protected during repeat imports.
- Online practice sync preserves separate same-day sets and leaves cached practice usable when the network or payload fails. Purchase callbacks are bound to their own receipt and checkout stays disabled until it is enabled by the operator.

The build is a test candidate. Use [2.0.2 production checks](PRODUCTION_READINESS_2_0_2.md) before a Play release.
