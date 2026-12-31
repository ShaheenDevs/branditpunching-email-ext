# Brandit Punching

A Flutter-powered Chrome extension for extracting, reviewing, saving and exporting email addresses from webpages.

## Product capabilities

- **Current-page extraction:** reads rendered page text and `mailto:` recipients, normalizes addresses, deduplicates them and records source labels.
- **Results workspace:** search results by email, source, page title or URL; copy one address or the full result set; save or export results.
- **Saved collection:** stores contacts in `chrome.storage.local`, merges duplicates, retains source metadata, supports search, individual removal and clear-all.
- **CSV export:** downloads an Excel-friendly UTF-8 CSV with a BOM and quoted/escaped fields.
- **Bulk scanner:** scans up to 20 user-entered public HTTP(S) URLs after requesting per-site host permission. Requests omit cookies, limit each response to 2 MB and time out after 12 seconds. Failed URLs are reported separately.

## Stack and architecture

- Flutter/Dart powers the popup interface.
- Chrome Manifest V3 provides browser integration.
- `web/bridge.js` exposes a small typed-by-contract bridge between Flutter Web and Chrome APIs.
- `extension/content.js` extracts the active tab's rendered text and mailto links.
- `extension/background.js` handles explicit bulk URL scans in the service worker.
- `chrome.storage.local` stores saved contacts on the user's device.
- No backend, analytics or telemetry service is configured.

Flutter Web cannot call Chrome extension APIs directly. The JavaScript bridge and MV3 service worker are therefore required browser-integration layers; product UI and workflows remain Flutter-based.

## Project structure

```text
brandit-punching/
├── lib/main.dart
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
│   └── bridge_storage.test.js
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
| Optional host permissions | Access only the specific public sites the user chooses for bulk scanning |

Bulk scanning does not send cookies or reuse the user's authenticated browser session. It is a best-effort scan of the server-returned HTML; JavaScript-rendered content and content hidden by complex page CSS may not be represented accurately. It does not crawl links or bypass authentication, CAPTCHAs, paywalls or other access controls.

## Privacy and responsible use

- Current-page extraction is initiated by the user and limited to rendered page text and `mailto:` links.
- Bulk scans are limited to URLs explicitly entered by the user and require a Chrome site-access prompt.
- Local saved data stays in Chrome local storage unless the user exports it.
- No addresses are transmitted to a Brandit Punching backend.
- Use only for legitimate contact discovery. Follow applicable privacy, anti-spam and website terms.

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

## Branch and validation policy

- The project uses a single branch: `main`. Work is committed directly to `main`; do not create feature branches.
GitHub Actions is **manual-only** via `workflow_dispatch`. Pushes and pull requests do not start CI. Do not trigger the workflow unless explicitly requested.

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

### Remaining release gate

- Run `node --test tests/*.test.js` locally.
- Run Flutter dependency resolution, analyzer and production web build.
- Load the unpacked extension in Chrome and validate current-page extraction, permission prompts, copy, persistence, CSV download and bulk-scan failures.
- Confirm popup layout at the actual Chrome extension popup dimensions before publishing.
