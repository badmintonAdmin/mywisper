# MyWhisper — Mac App Store edition

This repo builds two editions from one codebase:

| | Website (DMG) | Mac App Store |
|---|---|---|
| Build | `scripts/create_dmg.sh` | `scripts/build_appstore.sh` |
| Signing | Developer ID + notarization | Apple Distribution + Mac Installer Distribution |
| Sandbox | off | **on** |
| Arch | arm64 + x86_64 (separate DMGs) | **arm64 only** |
| Result | auto-paste into the focused field (Accessibility) | **copy to clipboard**; user presses ⌘V |
| Hotkeys | CGEvent tap + NSEvent (Accessibility) | ⌥Space via Carbon `RegisterEventHotKey` (no permission); Fn / right ⌥ / right ⌘ via listen-only tap (optional Input Monitoring) |
| Legacy `mywisper` migration | yes | no (container-migration.plist instead) |

The App Store code paths are behind the `APPSTORE` Swift compilation condition. The
build script sets it on the command line, so the Xcode project has no extra
configuration.

## Folder contents

- `container-migration.plist`: moves an existing website-edition install (models,
  settings) into the sandbox container on first launch.
- `metadata/en-US`, `metadata/ru`: App Store listing text (name, subtitle, keywords,
  description, promotional text).
- `screenshots/raw`: raw app screenshots (light + dark) for the artist. Regenerate with
  `bash scripts/make_screenshots.sh`. This command uses a separate bundle ID and demo data.
  It never shows your real history or API key.
- `PRIVACY_POLICY.md`: publish at https://mywhisper.cloud/privacy.
- `REVIEW_NOTES.md`: paste into App Store Connect → App Review Information.
- `MyWhisper_Mac_App_Store.provisionprofile`: **you add it** (not in git).

## One-time setup (developer.apple.com, Team 7KH9QVNN54)

1. **Certificates** (Certificates → +), each from a CSR:
   - "Apple Distribution"
   - "Mac Installer Distribution"
   Download both and double-click them to install into the login keychain.
2. **App ID** (Identifiers → +, App IDs, macOS): explicit `com.barssoft.mywhisper`. No
   extra capabilities are needed.
3. **Profile** (Profiles → +, "Mac App Store Connect"): App ID `com.barssoft.mywhisper`,
   certificate Apple Distribution. Save it as
   `appstore/MyWhisper_Mac_App_Store.provisionprofile`.
4. **App Store Connect** → Apps → + New App: platform macOS, name "MyWhisper", bundle ID
   `com.barssoft.mywhisper`, SKU `mywhisper-mac`. Set Pricing to **Free**, Category to
   **Productivity**.
5. **Upload password** (optional; used for `UPLOAD=1`): create an app-specific password
   at appleid.apple.com, then run:
   `xcrun altool --store-password-in-keychain-item MyWhisperUpload -u <apple id> -p <app-specific password>`

## Build & upload

```bash
SIGN=0 bash scripts/build_appstore.sh   # unsigned smoke build → build/appstore/MyWhisper.app
bash scripts/build_appstore.sh          # signed → build/appstore/MyWhisper.pkg
UPLOAD=1 APPLE_ID=<apple id> bash scripts/build_appstore.sh   # + validate & upload
```

You can also upload the `.pkg` with the **Transporter** app from the Mac App Store.
After you upload, test through TestFlight (macOS), then submit for review.

## App Privacy answers (App Store Connect → App Privacy)

- "Do you or your third-party partners collect data from this app?" → **No**.
  Audio and text stay on the device. OpenAI is used only with the user's own key and
  after explicit consent. The data goes directly from the user to their own OpenAI
  account. We don't receive it.
- Encryption: `ITSAppUsesNonExemptEncryption = false` (the build script sets it; HTTPS
  only).

## Before each submission

- [ ] Bump `MARKETING_VERSION` / build number. App Store Connect rejects a reused
      build number.
- [ ] `SIGN=0` build, run it, dictate once with Apple Speech and once with Whisper.
- [ ] Check that no UI text says "paste" where the App Store edition only copies.
- [ ] Privacy policy URL is live.
