# Rank Checker desktop app

The app (`src-tauri/`) is a Tauri 2 window around the Python dashboard, built the same way as Engineer's Notebook. On launch it starts the bundled server (`app.py --app`, built with PyInstaller into `src-tauri/resources/rank-checker-server/`), waits for the `RANK_CHECKER_URL` line, and loads that address. Results live in `%APPDATA%\uk.co.paramountdigital.rank-checker\results`; the server's output is logged to `%LOCALAPPDATA%\uk.co.paramountdigital.rank-checker\logs\server.log`. Checks use the browser picked in the dashboard: the installed Chrome or Edge, or "Safari", which is Playwright's WebKit (Safari's engine) downloaded by the bundled Playwright driver on first use into its usual cache (`%LOCALAPPDATA%\ms-playwright`, `~/Library/Caches/ms-playwright`). No browser is bundled. Real Safari isn't used because it can only be driven through safaridriver, which locks the window (so nobody can solve a CAPTCHA in it) and can't intercept requests the way the checker does when it resolves Google's redirect links.

Links that leave the local dashboard open in the default browser. Downloads land in Downloads and File Explorer (Finder on a Mac) opens to show them.

On macOS the same app builds as `Rank Checker.app` and a `.dmg` (settings in `src-tauri/tauri.macos.conf.json`). Results live in `~/Library/Application Support/uk.co.paramountdigital.rank-checker/results` and the server log in `~/Library/Logs/uk.co.paramountdigital.rank-checker/server.log`. Release builds come for Apple Silicon (`_aarch64.dmg`) and Intel (`_x64.dmg`), each built on its own runner because PyInstaller can't cross-build. The app is ad-hoc signed, not notarised, so on first launch macOS blocks it until the user clicks **Open Anyway** in System Settings > Privacy & Security. Removing that step needs an Apple Developer account ($99 a year) and notarisation in the workflow.

## Prerequisites

- Node 20 or newer, Rust stable, and the [Tauri prerequisites](https://v2.tauri.app/start/prerequisites/) for Windows (or macOS: Xcode Command Line Tools)
- Python 3.9 or newer with the `.venv` set up (double-click `Rank Checker.bat`, or `Rank Checker.command` on a Mac, once), plus PyInstaller:

```bash
.venv/Scripts/python -m pip install -r requirements.txt -r requirements-build.txt
```

On a Mac the Python is `.venv/bin/python`.

```bash
npm install
```

## Development

```bash
npm run tauri dev
```

Dev builds run `app.py` from this folder with `.venv`'s Python, so Python edits only need an app restart. Set `RANK_CHECKER_DATA_DIR` to a scratch folder to keep test checks out of your real results.

Icons come from `icons/app-icon.svg` (`npm run icons`, then delete `src-tauri/icons/android` and `ios`). The favicon is `icons/favicon.svg`, also inlined in the `<head>` of `dashboard_template.html` so exported client pages carry it; keep the two in step.

## Releasing a new version

Installers and updates are published as releases of this repo. The updater can only read public releases, so this repo must stay public (which also makes `results/` public).

1. Bump `version` in `package.json`, `src-tauri/tauri.conf.json` and `src-tauri/Cargo.toml`.
2. Commit, then tag and push:

```bash
git tag v0.1.1
```

```bash
git push origin main --tags
```

3. The `release` workflow builds the Windows installer on `windows-latest` and the Mac app and `.dmg` on `macos-latest` (Apple Silicon) and `macos-15-intel` (Intel), signs the updater files and attaches everything, including one `latest.json` covering all three, to a **draft** release.
4. Check the draft, then publish it. Installed apps only see published releases.

### Updater signing key

Updates are signed. The private key and its password were generated on Jake's machine at `%USERPROFILE%\.tauri\rank-checker.key` (password in `rank-checker.key.password.txt` beside it). They are stored as the repo secrets `TAURI_SIGNING_PRIVATE_KEY` and `TAURI_SIGNING_PRIVATE_KEY_PASSWORD`. Keep a copy of both in a password manager: if the key is lost, installed copies can no longer be updated and everyone has to reinstall by hand. The public key is in `src-tauri/tauri.conf.json`. Never commit the private key.

To build an installer locally without releasing (PowerShell):

```powershell
$env:TAURI_SIGNING_PRIVATE_KEY = Get-Content "$HOME\.tauri\rank-checker.key" -Raw
$env:TAURI_SIGNING_PRIVATE_KEY_PASSWORD = Get-Content "$HOME\.tauri\rank-checker.key.password.txt" -Raw
npx tauri build
```

The installer is written to `src-tauri/target/release/bundle/nsis/`.

On a Mac, the same with `export TAURI_SIGNING_PRIVATE_KEY="$(cat ~/.tauri/rank-checker.key)"` (and the password likewise) and `npx tauri build`; the app and `.dmg` land in `src-tauri/target/release/bundle/macos/` and `dmg/`. To skip the updater signing locally, leave the variables unset and ignore the signing error at the end: the `.app` is still built.
