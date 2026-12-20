# SideStore Auto-Update Setup for DAT Study App

This repo uses GitHub Actions ([`ios-unsigned.yml`](../.github/workflows/ios-unsigned.yml)) to build an unsigned iOS `.ipa` on every push to `master` (or `main`) and publish it—along with an up-to-date [`source.json`](source.json) and `icon.png`—to the rolling `latest` GitHub Release.

No commits are pushed back to the repo by CI, so there is no risk of commit loops or branch-protection conflicts.

## Source URL

Add this URL in SideStore (or AltStore):

```text
https://github.com/TheFantaz/DAT-Study-App/releases/latest/download/source.json
```

> **Public vs. Private Repo:** SideStore fetches `source.json` and the `.ipa` without GitHub authentication.
> - **Public repo:** The URL above works directly.
> - **Private repo:** SideStore cannot download from a private repo's release URLs. Either make the repo public (recommended if it contains no secrets), download `DAT-Study-App-unsigned.ipa` manually on your iPhone while signed into GitHub and open it in SideStore, or host the three release files (`source.json`, `DAT-Study-App-unsigned.ipa`, `icon.png`) from a separate public repo / authenticated endpoint.

---

## 1. One-Time SideStore Setup (iPhone + Mac)

If you haven't set up SideStore on your iPhone yet:

1. **Install SideStore** onto your iPhone over USB from your Mac using SideStore's current official installer (e.g., AltServer / iloader — follow the [official SideStore guide](https://docs.sidestore.io/)).
2. **Sign in with your Apple ID** inside SideStore (free Apple IDs allow up to 3 active apps including SideStore, with a 7-day signing window).
3. **Generate & import the pairing file** while the iPhone is connected to your Mac via USB (e.g., using `idevice_pair` / `JitterbugPair` as described in SideStore's docs). Keep this file — it lets SideStore re-sign apps on-device without plugging back into your Mac.
4. **Install and enable StosVPN** (or the local VPN loopback tool currently recommended by SideStore) from the App Store / official guide. Make sure **Wi-Fi is on** and the VPN is connected whenever you install, update, or refresh apps in SideStore.
5. **Trust your developer certificate** on iPhone: **Settings → General → VPN & Device Management → [Your Apple ID] → Trust** (and enable **Developer Mode** under **Settings → Privacy & Security** if prompted).

---

## 2. Add This Source & Install DAT Study App

1. Run the workflow at least once (push to `master` or trigger it manually in **GitHub → Actions → Build Unsigned iOS IPA → Run workflow**) so the `latest` release exists.
2. On your iPhone, connect to **Wi-Fi** and turn on **StosVPN**.
3. Open **SideStore → Browse**.
4. Tap **Sources** (or **+**) in the top corner and paste:
   ```text
   https://github.com/TheFantaz/DAT-Study-App/releases/latest/download/source.json
   ```
5. Tap **Add Source**.
6. Select **DAT Study App** from the source and tap **Free / Install** (keep SideStore open until installation finishes).

---

## 3. Pushing Updates from Your Mac

Whenever you want a new build on your iPhone:

1. Commit and push changes to `master` (or `main`):
   ```bash
   git add -A
   git commit -m "Describe your change"
   git push
   ```
   *(You can also trigger a build without pushing code from **Actions → Build Unsigned iOS IPA → Run workflow**.)*
2. Wait for GitHub Actions to run `flutter analyze`, `flutter test`, build the unsigned IPA, and update the `latest` release (typically a few minutes).
3. Each run automatically sets `--build-number` to `github.run_number` (leaving `version` matched to `pubspec.yaml`), so SideStore sees a strictly increasing `buildVersion` and offers an update.
4. On your iPhone (with **Wi-Fi** + **StosVPN** on), open **SideStore**, pull to refresh, and tap **Update** next to **DAT Study App**.

> Note: Markdown-only pushes (`*.md`, `README.md`, `sidestore/README.md`, `notes-for-me.txt`) are ignored by the workflow to avoid unnecessary macOS CI runs.

---

## 4. Optional: 6-Day Auto-Refresh Shortcut

Free Apple ID signatures expire every **7 days**. You can automate refreshing on day 6 using iOS **Shortcuts**:

1. Open **Shortcuts → Automation → + → Create Personal Automation**.
2. Choose **Time of Day** (e.g., 2:00 AM), set to repeat **Weekly** (or add two triggers spaced ≤6 days apart so it never crosses 7 days; alternatively use a **Shortcuts** daily check against a stored last-refresh date).
3. Add actions:
   - **Set VPN** → Connect **StosVPN**
   - **Wait** → 3 seconds
   - **SideStore → Refresh All Apps**
   - *(Optional)* **Wait** → 15 seconds, then **Set VPN** → Disconnect **StosVPN**
4. Turn on **Run Immediately** (disable *Ask Before Running*).

**Caveats:** Your iPhone needs to be on Wi-Fi, and the VPN connection must succeed. Occasionally check SideStore's **My Apps** tab to confirm the days-remaining counter resets.

---

## 5. Troubleshooting

- **Source URL returns 404 or fails to add:** Confirm the repository is **public** and that the **Build Unsigned iOS IPA** workflow has completed successfully at least once to create the `latest` release with `source.json`.
- **No update shown after pushing:** Check the GitHub Actions tab to verify the latest run passed (note: `flutter analyze` or `flutter test` failures stop publication). Then pull to refresh in SideStore.
- **Install/refresh hangs or errors:** Confirm **Wi-Fi** is enabled, **StosVPN** is connected, and your pairing file hasn't been invalidated by an iOS update or password reset (if so, regenerate the pairing file over USB).
