# Privacy and Android permissions

## Data inventory

| Data | Default storage or destination | Control |
| --- | --- | --- |
| Profile, settings, exam and workout results | Local SQLite | Edit profile, manage records, export or remove app data |
| Precise route samples | Local SQLite and the active-session journal | Start, pause and finish recording. Export with or without route coordinates. Delete individual runs or all history |
| Calendar dates | Local SQLite | Edit, delete or choose to send to a calendar managed by its provider |
| Support messages | User-controlled email draft or configured HTTPS operator service | Sending is optional. Support can process access and deletion requests |
| Play product IDs and receipt tokens | Google Play and the configured verifier | Purchase or restore using Google Play. Local access is encrypted with Android Keystore |

Current builds use no mandatory account. The Android manifest disables automatic backup and device-transfer data extraction for app data. Precise routes are excluded from support and payment requests. The operator must verify the public policy, grievance details and retention rules before upload.

## Runtime permissions

- Request precise and approximate location together only after the user sees the run disclosure and chooses to start. An approximate permission alone cannot support the accurate recorder. Manual run logging stays available.
- Request notifications for an active run or a selected date reminder. Android controls whether a foreground-service notification is visible in the notification drawer.
- A user-started foreground service uses the location service type for an active run. It stops on finish or pause, and the app preserves its own recovery checkpoint. No always-on background location permission is declared.
- Calendar and file operations use the system chooser or calendar entry screen. VARDI requests no general storage or contacts permissions.

## Reminder and import data in 2.0.1

The optional Android reminder registry stores the event title and local civil date on the device. It restores alarms after reboot, app upgrade and system clock changes. Notifications are private on the lock screen and deleting a reminder removes its local schedule and any matching notification.

The backup preview shows record counts by type before restore. An import can merge history or restore the candidate profile. Route-free exports omit the coordinate rows and limit run summaries to distance, timing and split metadata. Imports preserve existing saved coordinates when an existing run already has a route. A birth date entered for eligibility is saved in the local candidate profile.
