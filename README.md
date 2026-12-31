# Brandit Punching

A Flutter-powered Chrome extension for discovering, extracting, organizing and exporting publicly available business contact email addresses.

## Product capabilities

- **Current-page extraction:** reads rendered page text and `mailto:` recipients, normalizes addresses, deduplicates them and records source labels.
- **Results workspace:** search results by email, source, page title or URL; copy one address or the full result set; save or export results.
- **Saved collection:** stores contacts in `chrome.storage.local`, merges duplicates, retains source metadata, supports search, individual removal and clear-all.
- **CSV export:** downloads an Excel-friendly UTF-8 CSV with a BOM and quoted/escaped fields.
- **Bulk scanner:** scans up to 20 user-entered public HTTP(S) URLs after requesting per-site host permission. Requests omit cookies, limit each response to 2 MB and time out after 12 seconds. Failed URLs are reported separately.
- **Search-based discovery:** searches Google via SerpAPI, YouTube, Reddit and Instagram hashtag results through user-configured APIs, then scans public result pages after a separate site-access approval.
- **Resumable jobs and contact groups:** saves per-provider pagination checkpoints, supports pause/resume/retry, globally deduplicates emails, merges source attribution and exports named lists as CSV.

## Search-based lead discovery

The next version turns Brandit Punching from a page extractor into a search-driven public business-contact discovery tool.

The intended workflow:

1. Enter one search query, for example `digital marketing agencies in USA`.
2. Select one or more supported platforms and apply filters.
3. Start discovery. The selected source adapters search their permitted public data and extract publicly displayed business contact emails.
4. Save results into a named group/list.
5. Pause, close the popup or restart Chrome, then resume each source job from its last safely saved checkpoint.
6. Keep one globally unique email record. If the same address appears again, do not create another contact; append the new source, page and search attribution.

### Two-milestone delivery plan

| Milestone | Scope | Acceptance criteria |
|---|---|---|
| **M7 — Search & platform discovery** | Add a dedicated Search page; query input; platform selection; filters; source-adapter interface; search job creation; public result discovery and email extraction; per-platform progress and error reporting. Start with source adapters that can be implemented using documented/authorized access. | A user can create a search, choose platforms and filters, start discovery, see per-platform results/progress, and save discovered contacts into a named list. Unsupported or unavailable providers are clearly identified; no provider is falsely reported as searched. |
| **M8 — Resumable engine, deduplication & groups** | Persist search history and job state; per-platform checkpoints/cursors; processed-result tracking; pause/resume/retry; atomic result-plus-checkpoint persistence; global normalized-email uniqueness; merge source attribution; list management; progress/history UI; regression tests and release documentation. | Restarting the extension resumes from the last committed checkpoint without intentionally reprocessing completed result pages. Duplicate email addresses never create duplicate master contacts. Repeated discoveries enrich source metadata and can associate one contact with multiple lists. Users can review, rename, delete list membership and export each list as CSV. |

### Configure search providers

Open the Search tab, expand **API Provider Settings**, enter the credentials for the providers you intend to use, and save. Credentials remain in this browser profile's local extension storage; they are not sent to a Brandit Punching server.

- **Google:** use a SerpAPI key for Google web search. The adapter calls SerpAPI's Google engine and supports offset pagination. This is a third-party service with its own plans and quotas. The legacy Google Custom Search JSON API fields remain for existing customers only; Google has closed it to new customers and states that the service will be discontinued on 1 January 2027.
- **YouTube:** enable YouTube Data API v3 in a Google Cloud project and provide an API key.
- **Reddit:** create an approved Reddit application and provide a valid OAuth bearer access token with read/search access. Tokens expire; replace an expired token in settings.
- **Instagram:** connect an Instagram Business/Creator account to the Meta Graph API, provide its account ID and an access token with the required hashtag-search permissions. Enter a single hashtag such as `#marketing`; arbitrary keyword search and private-account access are not supported.

Use provider credentials with appropriate API restrictions and quotas. Because this is a browser extension, anyone with access to the Chrome profile or extension storage can access locally stored credentials. Do not use unrestricted production secrets in a shared browser profile. Revoke credentials if the profile is compromised.

### Search workflow status and platform access

The Search screen now includes live provider adapters for Google search via SerpAPI (with a legacy Custom Search JSON API fallback for existing customers), YouTube Data API v3, Reddit OAuth search and Instagram Graph API hashtag discovery. Provider result snippets/captions are also checked for publicly supplied email addresses before result URLs are scanned. Users must supply their own provider credentials in the Search screen's API settings; credentials are stored locally in Chrome storage. Instagram requires a connected Business/Creator account ID and a single-hashtag query. API quotas, account permissions, scopes and provider availability still apply. The public-website adapter continues to scan URLs supplied by the user. Search results are then scanned as public HTTP(S) pages using the existing bounded scanner. Because API result domains are not known in advance, the extension pauses after discovery and asks the user to grant access to those specific site origins before scanning them.


"All platforms" is a provider-integration roadmap, not a promise that every website exposes searchable email data. Each adapter must use an official API, an approved data provider, or public pages that the user is permitted to access. Platform terms, API scopes, rate limits, robots/access restrictions and privacy requirements apply.

- **Google/search engines:** Google search uses a user-provided SerpAPI key; the legacy Google Custom Search API is supported only for existing customers until its announced shutdown.
- **YouTube:** YouTube Data API v3 searches public channels/videos using a user-provided API key. Only contact information intentionally made public is collected.
- **Instagram:** Instagram Graph API hashtag discovery requires a connected Business/Creator account and authorized token. It does not search arbitrary private accounts or bypass platform restrictions.
- **Reddit:** Reddit search uses a user-provided OAuth access token and applicable Reddit terms. Refresh expired tokens through Reddit's authorized flow.
- **Other websites:** support explicitly permitted public pages and contact pages through a generic adapter.

Provider availability and credentials may be required before an adapter can run. A platform without an approved access path must remain marked unavailable until a compliant integration is configured. The extension must not bypass authentication, CAPTCHAs, paywalls, rate limits or access controls.

### Search, resume and deduplication rules

- A search is identified by a stable search ID and stores its query, selected providers, filters, destination list, creation time and status.
- Each provider has an independent job record and checkpoint. One provider failing must not reset or block the others.
- Store provider cursor/page token where available, last completed result/page, and processed canonical result URLs/IDs.
- Commit extracted contacts and the corresponding checkpoint together. Never advance a checkpoint before its page's extracted results are safely persisted.
- Resume from the last committed provider checkpoint. If a provider does not expose a stable cursor, use its documented pagination plus processed-result fingerprints and clearly label resume as best-effort.
- Normalize email addresses consistently (trim whitespace, lowercase domain/address for matching, validate syntax) and enforce a unique master key on the normalized address.
- On duplicate discovery, retain the existing contact and merge source platform, source URL, page title, query/job attribution and first/last-seen timestamps.
- A contact may belong to multiple named lists; list membership must not duplicate the master contact.
- Keep a transparent audit trail for skipped duplicates, provider errors, quota/rate-limit pauses and completed pages.

## Stack and architecture

- Flutter/Dart powers the popup interface.
- Chrome Manifest V3 provides browser integration.
- `web/bridge.js` exposes a small typed-by-contract bridge between Flutter Web and Chrome APIs.
- `extension/content.js` extracts the active tab's rendered text and mailto links.
- `extension/background.js` handles explicit bulk URL scans in the service worker.
- `chrome.storage.local` stores saved contacts on the user's device.
- No backend, analytics or telemetry service is currently configured.

Flutter Web cannot call Chrome extension APIs directly. The JavaScript bridge and MV3 service worker are therefore required browser-integration layers; product UI and workflows remain Flutter-based.

**Architecture decision for M7/M8:** keep the popup as the UI and use provider adapters behind a job coordinator. Chrome local storage can persist modest local job state, but it is not a reliable shared database for large-scale crawling or cross-device synchronization. Do not silently add a backend or transmit contact data. If provider credentials, larger datasets or durable cross-device jobs require a backend, document the exact service, data flow, retention and cost and obtain approval before enabling it.

## Project structure

```text
brandit-punching/
├── lib/main.dart
├── lib/search_screen.dart
├── web/index.html
├── web/bridge.js
├── extension/
│   ├── manifest.json
│   ├── background.js
│   ├── content.js
│   └── icons/
├── tests/
│   ├── content_extractor.test.js
│   ├── bulk_scanner.test.js
│   ├── bridge_storage.test.js
│   ├── search_jobs.test.js
│   └── provider_adapters.test.js
├── pubspec.yaml
└── README.md
```

## Build and install

Requirements: Flutter with web support, Dart, Node.js 20+ and Google Chrome.

Run the local JavaScript regression suite and Flutter checks manually:

```bash
node --test tests/*.test.js
flutter doctor
flutter pub get
flutter analyze --fatal-infos
flutter build web --release --base-href ./ --output=extension/popup
```

Then:

1. Open `chrome://extensions`.
2. Enable **Developer mode**.
3. Choose **Load unpacked**.
4. Select the repository's `extension/` directory (after building the popup).
5. Open a regular website, click the extension and test current-page extraction.
6. Test bulk scanning with a public contact page and accept the requested site permission.

## Permissions

| Permission | Purpose |
|---|---|
| `activeTab` | Access the active page after the user opens the extension and starts extraction |
| `scripting` | Run the extractor in the active tab |
| `storage` | Save the user's local contact collection |
| `downloads` | Download CSV exports |
| `clipboardWrite` | Copy addresses after a user action |
| Optional host permissions | Access configured search APIs and user-approved public result sites; discovered site origins are requested separately before scanning |

Bulk scanning does not send cookies or reuse the user's authenticated browser session. It is a best-effort scan of the server-returned HTML; JavaScript-rendered content and content hidden by complex page CSS may not be represented accurately. It does not crawl links or bypass authentication, CAPTCHAs, paywalls or other access controls.

## Privacy and responsible use

- Current-page extraction is initiated by the user and limited to rendered page text and `mailto:` links.
- Bulk scans are limited to URLs explicitly entered by the user and require a Chrome site-access prompt.
- Local saved data stays in Chrome local storage unless the user exports it.
- No addresses are transmitted to a Brandit Punching backend. When a provider is selected, the search query is sent to that provider; public result pages are fetched directly by the extension.
- Provider API keys/tokens are stored in local Chrome extension storage and are transmitted to the corresponding provider only when that provider is used. Treat access to the Chrome profile as access to those credentials.
- Use only for legitimate contact discovery. Follow applicable privacy, anti-spam and website terms.
- Search results retain the source provider, source URL and query attribution where available. Use only for legitimate contact discovery. Do not collect private, restricted or non-public personal information.

## Milestone tracker

| Milestone | Scope | Implementation status |
|---|---|---|
| M0 — Foundation | Flutter popup, MV3 shell, bridge and project setup | Implemented |
| M1 — Current-page extraction | Visible text, mailto links, normalization, deduplication and source metadata | Implemented |
| M2 — Results workspace | Search, copy actions, result metadata, empty/loading/error states | Implemented |
| M3 — Saved collection | Local persistence, duplicate merging, search, remove and clear | Implemented |
| M4 — Export | UTF-8 BOM CSV export from current, bulk or saved results | Implemented |
| M5 — Bulk scanner | Explicit URL list, per-site permission, bounded fetches, results and per-URL errors | Implemented |
| M6 — QA and release | Regression tests, manual browser verification and production build | Tests added; Flutter build and Chrome runtime QA still required |
| **M7 — Search & platform discovery** | Search page, provider adapters, API credential settings, discovery and public page scanning | **Implemented; provider credentials and live account/API validation required** |
| **M8 — Resumable engine, deduplication & groups** | Search history, per-provider cursors, pause/resume, global uniqueness, source merging and named lists | **Implemented; manual QA pending** |

## Branch and validation policy

- The project uses a single branch: `main`. Work is committed directly to `main`; do not create feature branches.
- GitHub Actions is **manual-only** via `workflow_dispatch`. Pushes and pull requests do not start CI. Do not trigger the workflow unless explicitly requested.

The assistant's editing environment did not have the Flutter/Dart SDK or a Chrome extension runtime, so no Flutter analyzer/build or live Chrome QA is claimed as passed. Run the commands above locally before publishing the extension.

## Progress log

### 2026-12-31 — M0/M1 foundation

- Established Flutter + Chrome Manifest V3 architecture.
- Implemented current-page visible-text and mailto extraction.
- Added normalization, deduplication and source attribution.
- Added Node.js regression coverage for the current-page extractor.

### 2026-12-31 — M2/M5 product workflows

- Built a three-tab Flutter workspace for Current, Bulk scan and Saved contacts.
- Added result search, copy-one, copy-all, save-one and save-all actions.
- Added Chrome local storage persistence, duplicate merging, individual removal and clear-all.
- Added CSV export with UTF-8 BOM, escaped values and page/source metadata.
- Added user-entered bulk scanning with explicit per-origin permission requests, no cookies, a 2 MB response limit, 12-second timeout and per-URL error reporting.
- Added regression tests for bulk extraction, private-network rejection, non-HTML responses and saved collection persistence.
- Disabled automatic push and pull-request CI triggers; workflow remains manually triggerable.

### 2026-12-31 — M7/M8 initial implementation

- Added a dedicated Search workspace with query context, provider selection, URL input, optional domain filter and destination list name.
- Implemented a public-website URL adapter using the existing bounded, cookie-free scanner and explicit host permission requests.
- Added Google via SerpAPI (with a legacy Custom Search JSON API fallback for existing customers), YouTube Data API v3, Reddit OAuth search and Instagram Graph API hashtag adapters, with user-supplied credentials stored locally.
- Added provider-specific pagination cursors, discovered-result URL queues, optional API host permissions and email extraction from provider-provided snippets/captions.
- Added locally persisted search jobs, per-URL progress checkpoints, resumable processing, safe pause controls, failed-page retry, job history and result saving.
- Added global normalized-email deduplication, source/page/query/platform attribution merging and named contact-list membership with rename/remove controls and per-list CSV export.
- Added Node.js regression tests for job checkpointing, resume behavior, global deduplication, list membership and provider API adapter pagination.
- Search queries are submitted only to the selected configured providers. Their discovered public URLs are scanned using the existing bounded page scanner.

### 2026-12-31 — M7/M8 planning

- Defined the search-first lead discovery workflow and two-milestone delivery plan.
- Specified platform adapter boundaries and approved/public data access requirements.
- Defined independent provider checkpoints, safe resume semantics, global email uniqueness, source attribution merging and named contact lists.
- Recorded the architecture constraint that a backend must not be introduced without explicit approval.

### Remaining release gate

- Run `node --test tests/*.test.js` locally.
- Run Flutter dependency resolution, analyzer and production web build.
- Load the unpacked extension in Chrome and validate current-page extraction, permission prompts, copy, persistence, CSV download and bulk-scan failures.
- Confirm popup layout at the actual Chrome extension popup dimensions before publishing.
- For M7/M8, obtain and configure approved provider access/credentials where required, then complete provider-specific tests and verify checkpoint recovery after forced worker/browser restarts.
