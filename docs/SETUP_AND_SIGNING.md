# ScrollBreak Setup, Signing & Technical Limitations

## 1. Apple Screen Time Entitlements (`FamilyControls`)

Real app blocking on iPhone uses `FamilyControls`, `ManagedSettings`, `ManagedSettingsUI`, and `DeviceActivity`. Apple gates these APIs behind a special entitlement:

- **Entitlement key**: `com.apple.developer.family-controls`
- **Targets requiring the entitlement**:
  1. `ScrollBreak` (`com.scrollbreak.app`)
  2. `ScrollBreakShieldConfiguration` (`com.scrollbreak.app.shield-configuration`)
  3. `ScrollBreakShieldAction` (`com.scrollbreak.app.shield-action`)
  4. `ScrollBreakDeviceActivityMonitor` (`com.scrollbreak.app.device-activity-monitor`)

### Development vs Distribution
- **Development (local Xcode + physical iPhone)**: When you select your Apple Developer Team in Xcode **Signing & Capabilities** for all 4 iOS targets and add the **Family Controls** capability, Xcode provisions `com.apple.developer.family-controls` for development testing on your own device.
- **Distribution (TestFlight / App Store)**: Before archiving for TestFlight or App Store submission, the Apple Developer Account Holder must submit Apple's **Family Controls Distribution Request** in Developer Portal (`Certificates, Identifiers & Profiles` → `Capability Requests`) for **every** bundle ID listed above.

### App Group & CloudKit Setup
Update the bundle identifiers (if needed for your Team) and verify these shared identifiers match across targets and `ScrollBreakIdentifiers`:
- **App Group**: `group.com.scrollbreak.shared` (required on all 4 iOS targets and `ScrollBreakMac` + `ScrollBreakSafariExtension` so extensions and apps share state, `FamilyActivitySelection`, and blocked attempt counters).
- **iCloud / CloudKit Container**: `iCloud.com.scrollbreak.shared` (enabled on `ScrollBreak` and `ScrollBreakMac`).

---

## 2. Running & Testing on Physical iPhone

1. Open `ScrollBreak.xcodeproj` in Xcode.
2. Select your Development Team under **Signing & Capabilities** for `ScrollBreak` and all 3 extension targets (adjust bundle IDs from `com.scrollbreak.app*` to your domain if needed, keeping the App Group consistent).
3. Connect a physical iPhone running iOS 17+ and run the `ScrollBreak` scheme.
   - *Note*: Apple's `FamilyControls` individual authorization (`AuthorizationCenter.shared.requestAuthorization(for: .individual)`) and `ManagedSettings` shields do **not** enforce real app blocking in the iOS Simulator; ScrollBreak detects authorization errors honestly and displays the exact OS/entitlement status.
4. In the **Blocking** tab:
   - Tap **Authorize Screen Time** and approve Individual authorization.
   - Tap **Choose Apps with FamilyActivityPicker** and select **Instagram**, **TikTok**, and any other distracting apps.
5. Start a 25/50/90-minute focus session or enable a recurring study schedule, then verify:
   - Opening Instagram/TikTok displays the dark ScrollBreak shield (`ScrollBreakShieldConfiguration`).
   - Tapping **Return to Focus** closes the app (`ScrollBreakShieldAction`) and increments **Blocked Attempts**.
   - Enabling a schedule triggers background enforcement via `ScrollBreakDeviceActivityMonitor` when the interval begins/ends.

---

## 3. Running & Connecting the Mac App and Browser Extensions

### Mac App & Safari Web Extension
1. Select your Team for `ScrollBreakMac` and `ScrollBreakSafariExtension` in Xcode (or build locally for testing).
2. Run `ScrollBreakMac`.
3. Open **Safari → Settings → Extensions** (or click **Open Safari Extension Settings** inside ScrollBreakMac's **Website Blocking** view).
4. Enable **ScrollBreak Safari Extension** and grant site access (`Always Allow on Every Website` so `declarativeNetRequest` redirects `instagram.com`, `www.instagram.com`, `tiktok.com`, `www.tiktok.com`, and subdomains).
   - *Note*: Unsigned Safari Web Extensions only appear in Safari if you enable Safari's **Develop → Allow Unsigned Extensions** setting (which resets on Safari relaunch). Signing with your Xcode Development Team avoids this.

### Chrome Manifest V3 Extension
1. Inside `ScrollBreakMac` → **Website Blocking**, click **Install Chrome Native Bridge**.
   - This writes `~/Library/Application Support/Google/Chrome/NativeMessagingHosts/com.scrollbreak.host.json` pointing to `ScrollBreakMac.app/Contents/MacOS/ScrollBreakNativeHost` and authorizes extension ID `ghmfcdddencnkebfnejcpkggfpelcgph`.
2. Open `chrome://extensions` in Google Chrome and turn on **Developer mode**.
3. Click **Load unpacked** and select `BrowserExtensions/ChromeExtension` (click **Reveal ChromeExtension** in ScrollBreakMac to jump directly to the folder).
4. Start a focus session in `ScrollBreakMac` and visit `instagram.com` or `tiktok.com` in Safari or Chrome — top-level visits redirect to ScrollBreak's blocked page and subresources (`xmlhttprequest`, `sub_frame`, `media`, `script`) are blocked via `declarativeNetRequest`.

---

## 4. Honest Technical Limitations

1. **No Reels-Only Sub-Feature Blocking on iOS**: Apple's public `FamilyControls` / `ManagedSettings` APIs shield entire apps via opaque `ApplicationToken`s. It is not possible for a third-party App Store app to block only Instagram Reels while leaving Instagram Stories or DMs accessible.
2. **Individual Screen Time Revocation**: Because ScrollBreak uses `.individual` authorization (appropriate for personal wellbeing rather than parent-managed Family Sharing), iOS permits the device owner to revoke Screen Time permission in **Settings → Screen Time**. ScrollBreak's Strict Mode and 5-minute exit cooldown provide meaningful friction inside the app rather than claiming impossibility of OS-level bypass.
3. **Mac Browser Scope**: The Safari and Chrome extensions enforce blocking inside Safari and Chrome (plus Chromium browsers with native messaging enabled). They do not block unbridged browsers (such as Firefox) or standalone desktop applications without a system-level Network Extension content filter.
4. **Offline-First Persistence**: All blocking rules, schedules, sessions, and statistics are stored locally first and never require an internet connection to enforce blocks. iCloud CloudKit syncs preferences, schedules, and daily statistics opportunistically when signed into iCloud and online.
