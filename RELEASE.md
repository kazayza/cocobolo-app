# Cocobolo Android draft release

The workflow `.github/workflows/release-draft.yml` builds Android APKs and
creates a **Draft** GitHub Release. It never publishes. Ahmed reviews the
draft and publishes it himself when ready.

## APKs

- `cocobolo-<version>-arm64-v8a.apk` — modern phones
- `cocobolo-<version>-armeabi-v7a.apk` — older phones
- `cocobolo-<version>-universal.apk` — both ARM ABIs in one file

No x86 APK is built (Ahmed's decision). The in-app updater picks the asset
matching the device ABI and falls back to the universal APK.

## How to build a new draft

1. Bump `version:` in `pubspec.yaml` (for example `1.0.13+14`).
2. Push to `main`.
3. In GitHub: **Actions → Build Android draft release → Run workflow**.
   Pushing a `v*` tag also starts it.
4. When the run is green, open **Releases**, check the draft and its three
   APKs, then publish it manually.

## Signing

Without secrets the draft is debug-signed (the previous project setting) and
must not be distributed as an update over a differently signed install.

For a real release key, add these repository secrets in
**Settings → Secrets and variables → Actions** (never commit them):

- `ANDROID_KEYSTORE_BASE64` — the `.jks`/`.keystore` file, base64-encoded
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`

The workflow then writes `android/key.properties` and
`android/app/release.keystore` only inside the CI runner; both are
git-ignored. Keep the original keystore backed up outside GitHub: losing it
means future updates cannot install over existing installs.
