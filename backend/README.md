# VARDI editorial service

Run locally with Node.js 22 or later. The service binds to loopback.

    set -a
    . ./.env
    set +a
    node service.mjs

Copy .env.example first. Use separate secrets of at least 32 characters for the editor and reviewer. Set VARDI_STORAGE to a private persistent JSON path. The dashboard is at http://127.0.0.1:8787/editor. Editors save structured JSON and submit drafts. Reviewers approve the revision, publish it or send it back. Approved revisions with a future timestamp become eligible at that time. The dashboard supports source URLs, revision history, previews and support ticket statuses.

The JSON service is designed for a single small staff instance. Put it behind HTTPS and authenticated staff access before any external deployment, with request-size limits, per-client rate limits and backup/retention procedures. Inject secrets on the server. The separate PostgreSQL migration defines Supabase tables and policies. The local service has no PostgreSQL adapter. An operator can adopt the SQL model when deploying accounts and moving content to a managed service.

## API

- GET /v1/content returns reviewed question sets for the mobile app with a current or historic IST publication date. Each contains id, title, date, durationMinutes and questions.
- GET /v2/catalog optionally filters by family and returns published revisions whose scheduled time has passed.
- POST /v1/verify-play accepts product and purchaseToken. The server uses the Android Publisher API and returns purchased only for approved, unconsumed purchases. Configure the service account with app-specific Play access.
- POST /v1/support accepts category and message. GET /v1/support/{id} retrieves a ticket status using the random ID.
- /v2/editor/entries, /v2/editor/transition, /v2/editor/tickets and /v2/editor/audit are staff routes. The Node test verifies role separation, scheduled visibility and support and mocks the Play verification request.

A question set content JSON contains date in YYYY-MM-DD, optional durationMinutes from 1 to 180, and a questions array. Each question needs id, pack (army, afcat or police), subj, q, opts (four distinct strings), zero-based ans and exp. Optional expHi and expMr are displayed when available. Other editorial types store structured payloads with a source and schedule. Recruitment data, PDF references and question content require operator review before publication.

## 2.0.2 environments and catalogue protocol

Set `VARDI_ENV` to `development`, `staging` or `production`. Use a separate `VARDI_STORAGE` path and separate editor/reviewer credentials for each environment. The Node process binds to loopback. Front staging and production with operator-managed HTTPS and configure the mobile build’s `VARDI_API_ORIGIN` for that environment. Keep Publisher credentials in a protected server file outside the repository.

Checkout is opt-in through `VARDI_ENABLE_PLAY_CHECKOUT=true` and requires `VARDI_GOOGLE_CREDENTIAL_FILE`. Keep checkout disabled until the staging Play product IDs, service-account permissions, token verification and acknowledgement have passed live internal-track tests. The capabilities endpoint checks configured Publisher authentication and access to the app’s one-time product catalogue before advertising checkout. A real receipt still has to pass verification. The app also checks Play availability and product details.

`GET /v1/content?offset=0&known=<catalogVersion>` returns the versioned practice catalogue. The app requests `nextOffset` while the fingerprint is unchanged, then commits the download together. A matching fingerprint returns `notModified`. Publication remains editor-draft → reviewer approval → timed publication. `metadataVersion: 2` question sets need canonical subjects and topic IDs, supported tracks, source, revision, publication date and the other two locale copies. Use `patternId: ssc_gd_2026` or `afcat_02_2026` only for complete sets that meet the verified pattern. Existing legacy payloads remain readable.

Eligibility, physical rules, exam patterns and translations can be staged and reviewed as separate records. Updating a safety-sensitive mobile rule requires source reconciliation in the bundled catalogue. Staff publishing alone does not rewrite the app’s eligibility or scoring rules.
