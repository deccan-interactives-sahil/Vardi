# VARDI 2.0.2 production checklist

| Gate | Status | Required next action |
| --- | --- | --- |
| Play distribution | Packages built with test signing; owner upload key unavailable | Configure the existing upload certificate outside Git, sign the release bundle and distribute through the Play internal test track. Confirm Device Catalog coverage. |
| Physical and emulator QA | No device or emulator available to ADB | Execute the device checklist in [QA results](QA_RESULTS_2_0_2.md), including ARM32, physical ARM64, API 24 and a 16 KB image. |
| GPS measurement and battery | Synthetic fixes exercised | Run a measured route with the screen locked on at least two Android vendors. Compare split timing and distance and record battery use. |
| GPS and notification controls | App and receiver compile; device behavior open | Verify foreground start rejection, permission loss, break in track, GPS tap route, boot recovery, timezone, clock, denied permission and duplicate prevention. |
| Migration | File fixtures verified | In-place install over an actual 1.0.15, 2.0.0 and 2.0.1 dataset on the relevant signing chain. Compare counts and optionally import any lost old IndexedDB routes from a prior 1.0.15 export. |
| Exact Maharashtra marks | Verified 20/15/15 maxima and men’s 1600 m/women’s 800 m events | Obtain the selected unit’s signed time, distance and implement-weight tables and verify boundary examples before enabling automatic scoring. |
| Other recruitment variants | All 52 structurally audited; 27 primary-source check dates still empty | Each recruiting authority must be checked against a named notification. Resolve unsupported regional, medical and service-deduction factors before giving an eligibility answer. |
| Reviewed content | 112 regular and 15 sample questions available; 16 additional original trilingual questions in this build | Assign subject and language reviewers for the 3,400-question programme. Publish authentic full SSC GD/AFCAT practice papers through the editor; obtain licences for any previous-year papers. |
| Adaptive coaching | Session swap is bounded, explicit and history-preserving | Have a qualified coach review programme prescriptions, exercise progression, supervision and candidate safeguards before commercial launch. |
| Multilingual coverage and accessibility | Matching UI keys and starter prompt/options/answers exercised | Review complete legacy and dynamic recruitment, exercise, nutrition and notice copy. Test TalkBack, font scale and edge-to-edge on Android. |
| Backend and Google Play | Local integration tested; HTTPS origin, app Publisher access and real receipts unavailable | Stage with separate credentials, storage and origin. Test checkout, acknowledgement, restore, pending, refunds and revocations before enabling production checkout. |
| Optional features | Home widget, Health Connect, cloud backup and academy tools deferred | Revisit after verification and content gates. |
