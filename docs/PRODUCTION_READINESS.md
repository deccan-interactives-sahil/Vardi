# VARDI 2.0.1 production readiness

VARDI 2.0.1 is an Android test candidate. Package identity is `com.vardi.fitness`. Production distribution requires the owner’s existing Play signing chain, verified billing and device test evidence.

| ID | State | Next action |
| --- | --- | --- |
| AND-01 | Built for ARM32, ARM64 and universal. Minimum Android 7.0 (API 24). | Install the test APKs on a 64-bit-only phone and a 32-bit phone. Keep VARDI 1.0.15 available as the Android 6 test fallback. |
| AND-02 | Production signing blocked on owner’s upload credential and Play access. | Configure the authorised upload key outside Git, enable the internal test track and confirm Device Catalog coverage and the upgrade path. |
| GPS-01 | Native release compiles and synthetic tests cover age, duplicate filtering and rollback. Device validation pending. | Run the outdoor route, locked-screen, pause/resume, GPS disable, journal recovery and battery checks in [QA results](QA_RESULTS.md). |
| ELG-01 | UP 2025 birth windows and SI education updated. | Review remaining height, zone, category and intake rules, including variants with missing verification metadata. |
| PHY-01 | Maharashtra constable event caps and manual totals available. | Obtain applicable official unit-specific time and distance bands and implement weight. Add table boundary tests before exposing automatic marks. |
| EX-01 | Expiry restore and answer persistence covered locally. | Test killed-process restore and recurring exam navigation on a phone. Add full reviewed track-specific marking patterns, mock tests and authentic licensed papers. |
| CONTENT-01 | Source metadata, topic, difficulty and language intake and offline synchronisation available. | Plan the 3,400-question reviewed editorial programme, expanded syllabus coverage, spaced revision and native-language prompts and options. |
| CAL-01 | Alarm persistence and system-change handling compiled. | Exercise reboot, timezone, clock, denied permission, notification disabled, and calendar delete on supported Android versions. |
| MIG-01 | Import and export fixtures passed locally. | Upgrade from 1.0.15 with real Preferences and IndexedDB data and check counts, per-route matches and repeat import. |
| BILL-01 | Server capability guard and durable grants available. | Deploy the verifier and run Google Play billing tests with authorised licence testers. Confirm successful purchase, pending, cancellation, restore, refunds, revocation and offline grace. |
| OPS-01 | Local service and staff review tools tested. | Set the HTTPS origin and Publisher credentials, configure monitoring and support retention, and complete Play policy declarations and public privacy details. |
| PLAN-01 | Bounded workload adjustment retained. | Add consent-based missed-session rescheduling with safe rest slots, version history and qualified coaching review. |
| UX-01 | Four actual Flutter screens captured in widget tests. | Measure startup, GPS battery, jank and accessibility with real devices. Complete content localisation and TalkBack navigation checks. |
| FOOD-01 | Existing meal budget calculations passed regression tests. | Review local price assumptions, serving-level nutrient data and nutrition guidance with qualified reviewers. |
