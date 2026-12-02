# VARDI 2.0.1 bug audit

The 2.0.0 baseline is commit `24562e0`. The audit included Flutter, Android, the offline catalog, the Node service, Play configuration, and the published test packages. The baseline passed 17 Flutter tests and one Node service test.

| ID | Baseline finding | Area |
| --- | --- | --- |
| AND-01 | The reviewed APK ships only armeabi-v7a. A 64-bit-only phone requires an arm64-v8a package. Android 7 is the Flutter baseline. | Android release |
| ELG-01 | UP sub-inspector and constable variants share constable age and education rules. | Recruitment catalog |
| EX-01 | Answers could change between the deadline and the next periodic timer tick. Save and submission took mutable snapshots of an attempt. | Exam |
| EX-02 | The navigation palette precedes the question and grows with the question count. | Exam |
| GPS-01 | Location timestamps are recalculated from wall time on every sample, so a wall-clock adjustment can invalidate legitimate points. | Android GPS |
| CAL-01 | One-off alarms are lost when Android restarts. Reminder date calculations depend on the timezone of the date object. | Recruitment calendar |
| MIG-01 | Restore could overwrite an existing route and had no import preview by record type. | Backup |
| API-01 | An empty or malformed editorial response can erase usable cached content. | Editorial |
| UI-01 | Active run and guided workout spread current objectives, controls and next actions across multiple panels. | Interface |

The audited APK has a test signing certificate. Its 12 tracks contain 52 variants. The baseline includes 17 reference-only variants, 27 variant sources without a checked date, 96 regular questions and 15 samples. See the feature parity matrix and QA results for the current state.

## Resolution

AND-01, ELG-01, EX-01, EX-02, GPS-01, CAL-01, MIG-01, API-01 and UI-01 have code changes in this candidate. [QA results](QA_RESULTS.md) link each finding to its implementation evidence. [Production readiness](PRODUCTION_READINESS.md) tracks the remaining phone, content and service checks.
