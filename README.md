# Brandit Punching

Premium Chrome extension for extracting, reviewing, saving and exporting publicly visible email addresses.

## Stack and architecture

- Flutter/Dart powers the popup UI.
- Chrome Manifest V3 provides browser integration.
- `web/bridge.js` is the minimal JavaScript bridge between Flutter Web and Chrome APIs.
- `extension/content.js` extracts visible page text and `mailto:` links.
- `extension/background.js` handles user-initiated bulk URL scans.
- `chrome.storage.local` stores saved addresses on the user's device.

Flutter does not expose Chrome extension APIs directly, so the small JavaScript bridge and MV3 service worker are required. The product UI and workflows remain Flutter-based.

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
├── tests/content_extractor.test.js
├── pubspec.yaml
└── README.md
```

## Build and install

Requires Flutter with web support, Node.js 20+ and Google Chrome.

```bash
node --test tests/content_extractor.test.js
flutter doctor
flutter pub get
flutter analyze --fatal-infos
flutter build web --release --base-href ./ --output=extension/popup
```

Then open `chrome://extensions`, enable Developer mode, click **Load unpacked**, and select the `extension/` directory.

## Milestones

| Milestone | Scope | Status |
|---|---|---|
| M0 — Foundation | Flutter project, MV3 shell, bridge, README, CI baseline | Implemented; CI/browser validation pending |
| M1 — Current-page extraction | Visible text, mailto links, normalization and deduplication | Implemented; 4 Node tests pass; Chrome QA pending |
| M2 — Results workspace | Search, copy, source metadata and states | Planned |
| M3 — Saved collection | Local persistence, search and clear | Planned |
| M4 — Export | CSV export with Excel-compatible UTF-8 BOM | Planned |
| M5 — Bulk scanner | Explicit URL list, permission request, progress outcome and errors | Planned |
| M6 — QA and release | Automated tests, icon polish, browser validation and packaging | Not started |

## M1 extraction behavior

- Reads `document.body.innerText`, rather than scraping raw HTML, so hidden markup and scripts are not intentionally scanned.
- Reads recipient addresses from `mailto:` links, including URL-encoded addresses and multiple recipients.
- Normalizes addresses to lowercase, removes surrounding punctuation, validates basic address structure and deduplicates results.
- Preserves source labels when an address appears in both visible text and a mailto link.
- Returns the page URL, title, scan timestamp and extracted addresses.
- Does not crawl linked pages, inspect hidden DOM attributes, or bypass access controls.

## Privacy and safety

- Current-page extraction is limited to visible page text and mailto links.
- Bulk scan only processes URLs the user explicitly enters; it fetches public HTTP(S) pages without cookies.
- Requests optional host permissions before bulk scanning.
- Does not bypass authentication, CAPTCHAs, paywalls, or access controls.
- Saved data remains in Chrome local storage; no backend or telemetry is configured.
- Use responsibly and comply with applicable privacy, anti-spam, and website terms.

## Progress log

### 2026-12-31 — Milestone 0 / initial scaffold

- Confirmed product name: Brandit Punching.
- Confirmed Flutter for the popup interface and Chrome Manifest V3 for browser integration.
- Added Flutter app scaffold and JavaScript bridge.
- Added initial current-page extraction, local saved collection, CSV export and user-submitted bulk scan workflows.
- Added the Manifest V3 WebAssembly CSP directive required by Flutter Web's production renderer.
- Added README milestone tracker and project setup instructions.
- Repository target: https://github.com/ShaheenDevs/branditpunching-email-ext
- Branch policy: one branch only, `main`.
- **Validation note:** Flutter SDK is not available in the assistant build environment. Run the commands above and perform Chrome QA before marking milestones complete.

### 2026-12-31 — Milestone 1 / current-page extraction

- Reworked extraction to read visible page text and mailto recipients.
- Added URL-decoding, lowercase normalization, basic malformed-address rejection and deduplication.
- Added source attribution when an address is found through more than one source.
- Updated the Flutter popup to show page metadata, extraction status and source labels.
- Added four Node.js tests covering visible text, multiple mailto recipients, deduplication and malformed input; all four pass locally.
- Added the extraction tests to GitHub Actions.
- **Remaining validation:** load the unpacked extension in Chrome and test against real pages. Flutter analysis/build remains pending in CI.

### Next

1. Verify the GitHub Actions run and fix any Flutter analyzer/build errors.
2. Load the unpacked extension in Chrome and confirm extraction on a normal website.
3. Proceed to M2 — results workspace.
