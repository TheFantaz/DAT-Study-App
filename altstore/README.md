# AltStore Classic Auto-Update Setup for DAT Study App

This repo uses GitHub Actions ([`ios-unsigned.yml`](../.github/workflows/ios-unsigned.yml)) to build an unsigned iOS `.ipa` on every push to `master` (or `main`) and publish it — along with an up-to-date [`source.json`](source.json) and `icon.png` — to the rolling `latest` GitHub Release.

No commits are pushed back to the repo by CI, so there are no commit loops or branch-protection conflicts.

## Source URL

Add this URL inside **AltStore Classic**:

```text
https://github.com/TheFantaz/DAT-Study-App/releases/latest/download/source.json
```

---

## 1. One-Time AltStore Classic Setup (Mac + iPhone)

AltStore Classic uses your Mac's **own local Anisette** — zero public Anisette servers, zero pairing files, and zero local VPN profile on your iPhone (so Cloudflare stays ON on your phone).

1. **Install AltServer on your Mac** from [altstore.io](https://altstore.io/) and enable **Launch at login** from the menu bar icon.
2. **Connect your iPhone once via USB**, unlock it, and tap **Trust**.
3. Click the **AltServer** icon in the Mac menu bar → **Install AltStore → [Your iPhone]**, and enter your Apple ID *(free Apple IDs allow up to 3 active sideloaded apps including AltStore, with a 7-day signing window)*.
4. On your iPhone:
   - **Settings → General → VPN & Device Management → [Your Apple ID] → Trust**
   - Ensure **Developer Mode** is enabled under **Settings → Privacy & Security**.
5. *(Recommended for Wi-Fi sync)* In **Finder** with your iPhone connected once, check **Show this iPhone when on Wi-Fi** and click **Apply**.

---

## 2. Add This Source & Install DAT Study App

1. Open **AltStore** on your iPhone → **Sources** → **`+`**.
2. Paste:
   ```text
   https://github.com/TheFantaz/DAT-Study-App/releases/latest/download/source.json
   ```
3. Tap **Add Source**.
4. Find **DAT Study App** and tap **Free / Install** (or **Update** if already installed — **do not delete your existing app first**, so your Hive streaks and progress stay intact since both share `com.example.datStudyApp`).

---

## 3. Pushing Updates from Your Mac

1. Commit and push to `master` (or `main`):
   ```bash
   git add -A
   git commit -m "Describe your change"
   git push
   ```
   *(Or trigger manually from **GitHub → Actions → Build Unsigned iOS IPA → Run workflow**.)*
2. Wait for GitHub Actions to run `flutter analyze --no-fatal-infos`, `flutter test`, build the unsigned IPA, and update the `latest` release (incrementing `--build-number` automatically to `github.run_number`).
3. Open **AltStore** on your iPhone while both devices are on the same network (with **AltServer** running in your Mac menu bar), pull to refresh, and tap **Update**.

> Note: Markdown-only pushes (`*.md`, `README.md`, `altstore/README.md`, `notes-for-me.txt`) are ignored by the workflow to skip unnecessary macOS CI runs.

---

## 4. Cloudflare WARP & University Wi-Fi (No Cable Needed)

- **At home with Cloudflare WARP:** In WARP settings on both Mac and iPhone, exclude your local network (`192.168.0.0/16` / *Exclude local networks* in Split Tunnels) so your iPhone can reach AltServer over Wi-Fi without turning WARP off.
- **On university Wi-Fi (`eduroam` / client isolation):** Campus Wi-Fi blocks device-to-device discovery even with VPNs off. Turn on your **iPhone Personal Hotspot**, connect your Mac to it wirelessly for ~15 seconds, and tap **Refresh All** / **Update** in AltStore — zero cable required.

---

## 5. Troubleshooting

- **AltStore says "Could not find AltServer":** Make sure AltServer is running in your Mac menu bar, both devices are on the same non-isolated Wi-Fi (or iPhone Personal Hotspot), and Cloudflare WARP excludes local LAN traffic.
- **Source URL returns 404:** Confirm `TheFantaz/DAT-Study-App` is public and that the **Build Unsigned iOS IPA** workflow completed successfully at least once.
- **No update shown after pushing:** Check the GitHub Actions tab to verify the latest run passed, then pull to refresh inside AltStore.
