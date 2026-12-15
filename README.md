# ScrollBreak

A native digital wellbeing system for **iPhone** and **macOS** built with Swift 6, SwiftUI, Apple's Screen Time frameworks (`FamilyControls`, `ManagedSettings`, `ManagedSettingsUI`, `DeviceActivity`), `ActivityKit`, `WidgetKit`, `AppIntents`, a **Safari Web Extension**, and a **Chrome Manifest V3 Extension** backed by a native messaging host.

ScrollBreak is engineered to interrupt compulsive social media usage (such as Instagram, TikTok, and YouTube) during focus sessions and recurring study schedules, while keeping all blocking rules local-first and privacy-preserving.

---

## Highlights

- **Cross-Device Live Sync (iPhone ↔ Mac)**: Uses `MultipeerConnectivity` (`NearbyPeerSyncService`) for instant, zero-configuration sync over local Wi-Fi / Bluetooth (compatible with Personal Team installs), plus CloudKit (`CloudKitSyncEngine`) when enrolled signing is enabled. Starting a study session or taking a break on either iPhone or Mac updates the other immediately.
- **Eating / Resting Break Mode + YouTube Unlock**: Pause your study timer for a 10–30 minute meal or rest break—YouTube automatically unlocks while Instagram and TikTok remain blocked, and focus protection auto-resumes when the break timer ends.
- **iPhone Screen Time Enforcement (`ScrollBreak` scheme)**: Uses `FamilyControls` individual authorization, `FamilyActivityPicker` (including break-allowed app selection), `ManagedSettingsStore` shields, custom `ShieldConfigurationDataSource` / `ShieldActionDelegate` extensions, and `DeviceActivityMonitor` background schedule & session expiration enforcement.
- **Personal Team / Shortcuts Compatibility (`ScrollBreakFree` scheme)**: Dedicated zero-entitlement iOS scheme runnable on a free Apple Personal Team with App Intents (`IsScrollBreakBlockingActiveIntent`, `IsYouTubeBlockedIntent`, `TakeBreakIntent`, `StartFocusIntent`) for Apple Shortcuts personal automations.
- **Dynamic Island & Live Activities**: Native `ActivityKit` Live Activities across Compact, Minimal, Expanded, and Lock Screen presentations using system-rendered date timers (`Text(timerInterval:...)`) and interactive App Intent controls (`TogglePauseLiveActivityIntent`).
- **Home Screen & Lock Screen Widgets**: `WidgetKit` widgets (`systemSmall`, `systemMedium`, `accessoryCircular`, `accessoryRectangular`, `accessoryInline`) displaying daily focus progress, active session timers, and deep links (`scrollbreak://`).
- **macOS Companion + Menu Bar + Browser Extensions**: Native macOS SwiftUI app and menu bar extra paired with a `declarativeNetRequest` **Safari Web Extension** (`ScrollBreakSafariExtension`) and a **Chrome Manifest V3 Extension** communicating over stdio via `ScrollBreakNativeHost`.
- **Calendar Study Advisor (`EventKit`)**: Read-only, on-device integration with Apple Calendar that lets you filter which calendars to include, ignores all-day holidays and declined invites, measures Today & Tomorrow busyness, and recommends open focus windows with transition buffers.
- **Anti-Impulse & Focus Rituals**: Optional 5-minute exit cooldown, Strict Mode commitment periods, intentional scroll-intervention prompts, daily study missions with one-tap focus launch, consistency heatmap analytics, tactile iOS haptics, and context-aware Markdown task extraction (`MarkdownTaskImporter`).
- **Local-First Architecture, Nearby Sync, iCloud & JSON Backup**: Shared persistence (`LocalStateStore`) using App Groups with Application Support fallback, local peer-to-peer session sync (`NearbyPeerSyncService`), opportunistic CloudKit sync (`CloudKitSyncEngine`), and portable JSON backup export/merge (`SnapshotTransferCodec`). Blocking never depends on internet connectivity.

---

## Project Structure

```text
ScrollBreak/
├── Packages/
│   └── ScrollBreakCore/               # Shared Swift 6 domain models, engines, persistence, sync & unit tests
│       ├── Sources/ScrollBreakCore/
│       │   ├── Engine/                # FocusSessionEngine, AntiImpulsePolicy, ScheduleEvaluator, StatisticsAggregator, MarkdownTaskImporter, CalendarStudyAdvisor
│       │   ├── Models/                # FocusSession, FocusSchedule, BlockedDomainRule, StudyTask, DailyMission, DailyStatistics
│       │   ├── Persistence/           # LocalStateStore (App Group + Application Support fallback)
│       │   └── Sync/                  # NearbyPeerSyncService, CloudKitSyncEngine, SnapshotTransferCodec, CalendarAccessService
│       └── Tests/ScrollBreakCoreTests/# Swift Testing suite
├── SharedUI/                          # Reusable SwiftUI components, liquid-glass controls, timer ring, heatmap, ritual & intervention sheets
├── SharedIntents/                     # App Intents for Apple Shortcuts and interactive Live Activities
├── ScrollBreak-iOS/                   # Native iOS application & extensions
│   ├── App/                           # ScrollBreakApp entry point & deep-link routing
│   ├── Services/                      # ScreenTimeManager, ScrollBreakStore, LiveActivityManager
│   ├── Views/                         # Dashboard, FocusSession, AppBlocking, Schedule, Statistics, Settings
│   └── Extensions/
│       ├── DeviceActivityMonitor/     # Background scheduled & session lifecycle enforcement
│       ├── ShieldConfiguration/       # Dark-mode Screen Time shield customization
│       ├── ShieldAction/              # Shield button handling & blocked attempt tracking
│       └── Widgets/                   # Home Screen, Lock Screen & Dynamic Island widgets
├── ScrollBreak-Mac/                   # Native macOS companion app, menu bar & bridges
│   ├── App/                           # ScrollBreakMacApp + MenuBarExtra
│   ├── Services/                      # MacScrollBreakStore, BrowserExtensionService, SafariExtensionBridge
│   ├── Views/                         # MacDashboard, MacFocusSession, MacWebsiteBlocking, MacSchedule, MacStatistics, MacSettings
│   ├── Extensions/SafariExtension/    # SafariWebExtensionHandler
│   └── NativeHost/                    # Stdio Native Messaging Host binary (`com.scrollbreak.host`)
├── BrowserExtensions/
│   ├── ChromeExtension/               # Unpacked Chrome Manifest V3 extension (`declarativeNetRequest` + nativeMessaging)
│   ├── WebExtension/                  # Safari Web Extension resources
│   └── SharedJS/                      # Shared browser blocking logic & blocked-page UI
├── docs/                              # Signing, entitlement & physical device verification guides
├── scripts/                           # Xcode project generator, icon asset generator & macOS local installer
└── ScrollBreak.xcodeproj/             # Multi-target iOS & macOS Xcode project
```

---

## Tech Stack & Apple Frameworks

| Layer | Technologies |
| --- | --- |
| **Language & UI** | Swift 6, SwiftUI, `@Observable` (Observation framework), SF Symbols |
| **iOS System Enforcement** | `FamilyControls`, `ManagedSettings`, `ManagedSettingsUI`, `DeviceActivity` |
| **System Surfaces** | `ActivityKit` (Dynamic Island & Lock Screen), `WidgetKit`, `AppIntents`, `UserNotifications` |
| **macOS & Browsers** | AppKit / `SafariServices`, WebExtensions (`declarativeNetRequest`, `nativeMessaging`), Chrome MV3 |
| **Data & Sync** | Local JSON snapshot store (`LocalStateStore`), `CloudKit` (`CloudKitSyncEngine`) |
| **Testing** | Swift Testing (`@Suite`, `@Test`, `#expect`) |

---

## Verification & Building

### 1. Run Core Unit Tests

```bash
cd Packages/ScrollBreakCore && swift test
```

### 2. Build iOS Targets

```bash
# Full Screen Time build (Simulator / Signed Physical Device)
xcodebuild -project ScrollBreak.xcodeproj -scheme ScrollBreak -destination 'generic/platform=iOS Simulator' -configuration Debug CODE_SIGNING_ALLOWED=NO build

# Personal Team compatible build (no Family Controls / App Group entitlements)
xcodebuild -project ScrollBreak.xcodeproj -scheme ScrollBreakFree -destination 'generic/platform=iOS' -configuration Debug CODE_SIGNING_ALLOWED=NO build
```

### 3. Build macOS Companion + Safari Extension + Native Host

```bash
xcodebuild -project ScrollBreak.xcodeproj -scheme ScrollBreakMac -destination 'platform=macOS,arch=arm64' -configuration Debug CODE_SIGNING_ALLOWED=NO build
```

---

## Privacy, Security & Technical Limitations

- **Zero Telemetry / Local-First**: All schedules, focus sessions, study tasks, and statistics stay on your devices (and optionally your personal iCloud private database when enabled). No analytics servers or third-party tracking SDKs are used.
- **No App Sub-Feature Filtering on iOS**: Apple's `FamilyControls` / `ManagedSettings` APIs shield entire app tokens (`ApplicationToken`) rather than sub-views such as Instagram Reels alone.
- **Entitlement Requirements**: Full Screen Time shielding (`com.apple.developer.family-controls`) and shared App Groups require a paid Apple Developer Program membership (plus Apple distribution approval for TestFlight/App Store). See [docs/SETUP_AND_SIGNING.md](docs/SETUP_AND_SIGNING.md) and [docs/IPHONE_INSTALL_AND_VERIFICATION.md](docs/IPHONE_INSTALL_AND_VERIFICATION.md) for setup details.
- **Browser Scope on macOS**: The Safari and Chrome extensions enforce rules in Safari and Chromium browsers with native messaging enabled; they do not restrict unbridged browsers or native desktop apps.
