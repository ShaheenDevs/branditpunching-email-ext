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
├── pubspec.yaml
└── README.md
```

## Build and install

Requires Flutter with web support and Google Chrome.

```bash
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
| M1 — Current-page extraction | Visible text, mailto links, normalization and deduplication | Implemented; awaiting local Chrome QA |
| M2 — Results workspace | Search, copy, source metadata and states | Implemented; awaiting local Chrome QA |
| M3 — Saved collection | Local persistence, search and clear | Implemented; awaiting local Chrome QA |
| M4 — Export | CSV export with Excel-compatible UTF-8 BOM | Implemented; awaiting local Chrome QA |
| M5 — Bulk scanner | Explicit URL list, permission request, progress outcome and errors | Implemented; awaiting local Chrome QA |
| M6 — QA and release | Automated tests, icon polish, browser validation and packaging | Not started |

## Privacy and safety

- Extracts only addresses exposed in page text or `mailto:` links for current-page scans.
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
- Added current-page extraction, local saved collection (including persistent clear), CSV export and user-submitted bulk scan workflows.
- Added the Manifest V3 WebAssembly CSP directive required by Flutter Web's production renderer.
- Added README milestone tracker and project setup instructions.
- Repository target: https://github.com/ShaheenDevs/branditpunching-email-ext
- Branch policy: one branch only, `main`.
- **Validation note:** Flutter SDK is not available in the current build environment. Run the commands above and perform Chrome QA before marking milestones complete.

### 2026-12-31 — Milestone 0 / foundation closeout

- Corrected the canonical repository URL and confirmed the single-branch policy (`main`).
- Added a GitHub Actions workflow to resolve Flutter dependencies, run static analysis and produce the release web build on pushes and pull requests.
- M0 source foundation is in place. It is not marked runtime-verified until CI succeeds and the unpacked extension is loaded in Chrome.

### Next
1. Run CI and resolve any analyzer/build failures.
2. Load the unpacked extension in Chrome and validate current-page extraction.
3. Continue M1–M5 browser QA and record results here.
