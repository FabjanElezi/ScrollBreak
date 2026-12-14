# Physical iPhone Installation & Verification Guide (iPhone 15 Pro / 15 Pro Max · iOS 26)

## 1. Verified Device & Build Configuration

- **Target Device:** iPhone 15 Pro / iPhone 15 Pro Max (`UIDeviceFamily = [1]`, Dynamic Island supported)
- **Deployment Target:** `iOS 26.0` (`IPHONEOS_DEPLOYMENT_TARGET = 26.0` on app and all 4 extensions)
- **SDK Verified:** `iOS 27.2 SDK` (`Xcode 27.2`)
- **Bundle Identifiers & Entitlements:**
  - `com.scrollbreak.app` (`ScrollBreak`) — Family Controls, App Group (`group.com.scrollbreak.shared`), iCloud CloudKit (`iCloud.com.scrollbreak.shared`), Live Activities (`NSSupportsLiveActivities = YES`), URL Scheme (`scrollbreak://`)
  - `com.scrollbreak.app.shield-configuration` (`ScrollBreakShieldConfiguration`) — Family Controls, App Group
  - `com.scrollbreak.app.shield-action` (`ScrollBreakShieldAction`) — Family Controls, App Group
  - `com.scrollbreak.app.device-activity-monitor` (`ScrollBreakDeviceActivityMonitor`) — Family Controls, App Group
  - `com.scrollbreak.app.widgets` (`ScrollBreakWidgets`) — App Group (Home Screen `.systemSmall`/`.systemMedium` + Lock Screen `.accessoryCircular`/`.accessoryRectangular`/`.accessoryInline` + Dynamic Island & Lock Screen Live Activities)

---

## 2. Personal Team Option (`ScrollBreakFree` Scheme — Apple Shortcuts Mode)

If you are signing with a standard Apple ID (Personal Team) rather than an enrolled Apple Developer Program membership:
- Apple restricts `com.apple.developer.family-controls` (Screen Time APIs), `App Groups`, and `CloudKit` to paid accounts.
- Use the **`ScrollBreakFree`** scheme instead (`ScrollBreakFree` + `ScrollBreakFreeWidgets`), which avoids paid-only entitlements so Xcode's **Personal Team** signs and installs it onto your iPhone 15 Pro / Pro Max (valid for 7 days per Xcode install; just press `⌘R` again to refresh):
  1. Open `ScrollBreak.xcodeproj` in Xcode.
  2. Sign in with your free Apple ID under **Xcode → Settings → Accounts**.
  3. Select your Personal Team under **Signing & Capabilities** for **`ScrollBreakFree`** and **`ScrollBreakFreeWidgets`** (change bundle ID prefix if needed).
  4. Select the **`ScrollBreakFree`** scheme and your physical iPhone, then press **`⌘R`**.
  5. **Free Automatic Instagram & TikTok Blocking on iPhone:**
     - Open the Apple **Shortcuts** app on your iPhone → **Automation** → **`+`** → **App**.
     - Select **Instagram** and **TikTok**, choose **Is Opened** and **Run Immediately**.
     - Add **Is ScrollBreak Blocking Active** (`ScrollBreakFree`).
     - Add **If** (`Is ScrollBreak Blocking Active` is `Yes`) → **Open App → ScrollBreak** (or **Go to Home Screen**).
     - Optionally pair with iOS **Settings → Screen Time → App Limits** (1 min/day on Instagram & TikTok).

---

## 3. Paid Apple Developer Option (`ScrollBreak` Scheme — Full Screen Time Shields)

1. **Paid Apple Developer Program Membership (Required for Physical Installation):**
   - `com.apple.developer.family-controls` (Screen Time APIs), `com.apple.security.application-groups`, and `com.apple.developer.icloud-services` cannot be provisioned with a free personal Apple ID. You must sign in with a **paid Apple Developer account** in Xcode.
   - *Local development builds* installed directly from Xcode onto your registered iPhone 15 Pro / Pro Max work once your Developer Team enables **Family Controls** under Signing & Capabilities.
2. **Apple Family Controls Distribution Approval (Required for TestFlight / App Store):**
   - Before distributing via TestFlight or the App Store, the Account Holder must submit Apple’s **Family Controls (Distribution)** request in the Apple Developer Portal for **all 4 Screen Time bundle IDs** (`com.scrollbreak.app`, `.shield-configuration`, `.shield-action`, `.device-activity-monitor`).

---

## 3. Exact Xcode Installation Steps

1. **Open the Project:**
   ```bash
   open ScrollBreak.xcodeproj
   ```
2. **Sign in to Xcode:**
   - Open **Xcode → Settings (`⌘,`) → Accounts**, click **`+` → Apple ID**, and sign in with your paid Apple Developer account.
3. **Connect & Prepare Your iPhone 15 Pro / 15 Pro Max:**
   - Connect via USB cable, unlock iPhone, and tap **Trust This Computer**.
   - On iPhone, enable **Settings → Privacy & Security → Developer Mode** (restart if prompted).
   - Open **Xcode → Window → Devices and Simulators (`⇧⌘2`)** and verify your iPhone appears as connected/ready.
4. **Configure Automatic Signing on All 5 iOS Targets:**
   In the project navigator, select **`ScrollBreak`** (root project) and for each of:
   - `ScrollBreak`
   - `ScrollBreakShieldConfiguration`
   - `ScrollBreakShieldAction`
   - `ScrollBreakDeviceActivityMonitor`
   - `ScrollBreakWidgets`

   Under **Signing & Capabilities**:
   - Check **Automatically manage signing** and select your **Team**.
   - If `com.scrollbreak.app` is claimed globally, rename the bundle ID prefix consistently across all 5 targets (e.g., `com.<yourname>.scrollbreak.app*`) and match `ScrollBreakIdentifiers` in `Packages/ScrollBreakCore/Sources/ScrollBreakCore/Persistence/LocalStateStore.swift` + your App Group ID (`group.com.<yourname>.scrollbreak.shared`) in all 5 `.entitlements` files.
5. **Install & Launch:**
   - Select the **`ScrollBreak`** scheme and your physical iPhone destination in Xcode’s toolbar, then press **Run (`⌘R`)**.
   - If prompted on first launch, trust your developer certificate under **iPhone Settings → General → VPN & Device Management**.

---

## 4. Physical Device Test Plan

Once installed on your **iPhone 15 Pro / 15 Pro Max (iOS 26)**:

1. **Screen Time Authorization & Picker:**
   - Open **Blocking** tab → tap **Authorize Screen Time** (approve Individual authorization) → tap **Choose Apps with FamilyActivityPicker** → select **Instagram**, **TikTok**, and any other apps.
2. **Dynamic Island & Lock Screen Live Activity:**
   - Start a 25-minute Focus Ritual with an objective → exit to Home Screen and verify:
     - **Compact:** Shield icon + live circular progress ring (leading) and system date-based countdown (trailing).
     - **Minimal:** Shield icon inside compact progress ring when another Live Activity is active.
     - **Expanded (long-press Dynamic Island):** Study task, status, countdown, objective, progress bar, shielded count, interactive **Pause/Resume** (`TogglePauseLiveActivityIntent`), and **Open**.
     - **Lock Screen:** Large countdown, study objective, progress bar, blocked target count, and **Pause/Resume**.
3. **Home Screen & Lock Screen Widgets:**
   - Add **ScrollBreak Focus** widgets to the Home Screen (`Small` / `Medium`) and Lock Screen (`Circular`, `Rectangular`, `Inline`) and verify live countdowns, goal progress, and quick-launch links (`scrollbreak://start?minutes=25`, `scrollbreak://ritual`).
4. **Background Enforcement & Reboot Recovery:**
   - Start a session or enable a recurring study schedule → swipe ScrollBreak closed in the App Switcher and lock the screen → attempt opening Instagram/TikTok and verify the ScrollBreak shield appears.
   - Let a scheduled window or session reach its end time while closed → verify shields clear automatically and the local completion notification arrives.
   - Restart the iPhone during an active session → verify shields persist across reboot and reopening ScrollBreak reconciles elapsed time / clears expired sessions cleanly.
