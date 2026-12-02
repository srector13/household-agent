# Second Brain — working rules

## Every platform moves together

Second Brain runs on four clients over one brain:

| Client | Where | Notes |
|---|---|---|
| iPhone app | `ios/SecondBrain` | SwiftUI, compact width |
| iPad app | same target, regular width | sidebar, split views, inspector, menu bar + ⌘ shortcuts, drag-to-capture |
| Widgets & controls | `ios/SecondBrainWidgets` | iPhone sizes, iOS 27 tall, iPad extra large, Lock Screen, Control Center |
| Windows app | `windows/` (Rust + Slint) | tray, Win+Shift+Space capture, toasts |
| Mac agent | `mac-agent/` | the data source (not a UI) |

**Any user-facing feature or change ships on every client in the same change** — or the change says
plainly which client is deferred and why, and adds a row to the "Gaps" section of
[docs/PARITY.md](docs/PARITY.md). Concretely, before calling a feature done:

1. Brain: endpoint + tests (`brain/tests`), and `WRITE_FIXTURES=1` so the Kit fixtures stay current.
2. `ios/SecondBrainKit`: model + API call + a decoding test.
3. iPhone: the screen/flow.
4. iPad: check it at regular width — does it belong in the sidebar, a split view's detail, the
   inspector, the menu bar (`BrainCommands` in `ios/SecondBrain/App/IPadShell.swift`) or a shortcut?
5. Widgets: does it change what a widget shows (Today, To-Dos, Up Next, Week, Lock Screen)?
6. Windows: the same feature in `windows/` (models mirror SecondBrainKit; same endpoints).
7. Update the feature table in `docs/PARITY.md`.

Design: mockups live in the "Second Brain redesign mockups" design canvas; new screens get a board
for iPhone, iPad and Windows before they're built.

## Builds

- Brain: `cd brain && python -m pytest -q` (Linux).
- iOS: built on GitHub Actions (`.github/workflows/ios.yml`, `build-ipa.yml`); there's no Xcode here.
  Release an IPA by dispatching `build-ipa.yml` on the working branch.
- Windows: `cd windows && cargo test` (Linux runs the non-Windows parts); `.github/workflows/build-windows.yml`
  builds and releases the `.exe`.
