# Signed builds: install the iPhone/iPad app from the brain

Feather re-signs the whole app with **one** provisioning profile. A profile for a single App ID only
covers the app itself, so iOS refuses to run the widgets and the Share extension (they have their own
IDs, `…​.Widgets` and `…​.Share`). Wildcard profiles cover them but drop push notifications.

So the release pipeline can sign the app itself, the way Xcode does: the app, the widgets and the Share
extension each get their own App ID and development profile (with push for the app), for every device
registered in your Apple Developer account. Profiles are created and renewed automatically through an
App Store Connect API key.

The repo is public, so the signed `.ipa` (whose profiles list your devices) is **encrypted** with a
passphrase only you know before it's attached to the release as `SecondBrain-v1.0.N-signed.ipa.enc`.
The brain downloads it, decrypts it with the same passphrase and serves an install link over its
`https://` Tailscale address. You tap **Install** and iOS installs it — no Feather.

The unsigned `.ipa` for Feather is still published, so nothing changes until you set this up.

## One-time setup

### 1. App Store Connect API key
developer.apple.com → **Users and Access → Integrations → App Store Connect API → Team Keys → +**
(appstoreconnect.apple.com/access/integrations/api).
- Name it "Second Brain CI", access **Admin** (automatic signing registers App IDs and creates profiles,
  which needs it).
- Download the `.p8` (only once!) and note the **Key ID** and the **Issuer ID** at the top of the page.

### 2. Your development certificate as a `.p12`
The certificate you sign with, *with its private key*:
- On a Mac: Keychain Access → My Certificates → right-click "Apple Development: …" → Export → `.p12`.
- From the OpenSSL commands you used to make it: `openssl pkcs12 -export -legacy -inkey dev.key -in dev.pem -out dev.p12`.

Then turn it into one line of base64:
- Mac/Linux: `base64 -i dev.p12 | tr -d '\n'` (copy the output)
- Windows (PowerShell): `[Convert]::ToBase64String([IO.File]::ReadAllBytes("dev.p12"))`

### 3. GitHub secrets
github.com/srector13/household-agent → **Settings → Secrets and variables → Actions → New repository secret**:

| Secret | Value |
|---|---|
| `IOS_TEAM_ID` | Your Team ID (top right of developer.apple.com, 10 characters) |
| `IOS_P12_BASE64` | The base64 line from step 2 |
| `IOS_P12_PASSWORD` | The `.p12`'s password |
| `ASC_KEY_ID` | The API key's Key ID |
| `ASC_ISSUER_ID` | The Issuer ID |
| `ASC_KEY_P8` | The whole `.p8` file, opened in a text editor and pasted (BEGIN/END lines included) |
| `IOS_DIST_PASSPHRASE` | A long passphrase you make up — it encrypts the signed app |

Optional repository **variable** (same page, Variables tab): `IOS_BUNDLE_ID`, if Apple won't register
`PolarReality.SecondBrain` for your team (the release log says so). The widgets and Share follow it.

### 4. The brain
- **Settings → App Updates → Passphrase**: the same `IOS_DIST_PASSPHRASE` (iPhone/iPad, or the web
  dashboard's Settings → App updates). Brain ≥ 0.28.
- **Dashboard URL** (Settings → Advanced → Discord & Alerts) must be the brain's `https://` Tailscale name, e.g.
  `https://brain.your-tailnet.ts.net`: iOS only installs over https with a trusted certificate.

### 5. Install
Run **Build release**. When it's published, open **Settings → App Updates** in the app (or
`https://<brain>/install` in Safari on the phone) and tap **Install**. The first time, delete the copy
you signed with Feather — iOS won't install over an app signed by a different team or ID. Then open it,
add the widgets and paste the connection code once (Settings → Widgets & Share).

## Notes
- New iPhone or iPad? Register it at developer.apple.com → Devices, then run Build release: the next
  profiles include it.
- Development-signed apps need **Developer Mode** on (Settings → Privacy & Security).
- Profiles last a year; every release renews them.
- The release log prints only what each part is signed for and how many devices — never the devices or
  the certificate. Build logs stay on the runner.
- A release without `…-signed.ipa.enc`: if the signing job got no Mac machine, the release waits — re-run
  the cancelled job. If a release was already published without it, run **Attach signed build** with that
  run's id and the tag once the signing job has passed.
