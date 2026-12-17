import FamilyControls
import ManagedSettings
import ScrollBreakCore
import SwiftUI

struct AppBlockingView: View {
    @Bindable var store: ScrollBreakStore
    @State private var showPicker = false
    @State private var showBreakAllowedPicker = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if ScreenTimeManager.isFreePersonalSigningBuild {
                        freePersonalShortcutsCard
                    } else {
                        permissionCard
                        selectionCard
                    }
                    honestLimitationsCard
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }
            .background {
                ScrollBreakBackdropView(isBlockingActive: store.isBlockingActive)
            }
            .navigationTitle("App Blocking")
            .familyActivityPicker(
                isPresented: $showPicker,
                selection: Binding(
                    get: { store.screenTime.selection },
                    set: { store.screenTime.selection = $0 }
                )
            )
            .familyActivityPicker(
                isPresented: $showBreakAllowedPicker,
                selection: Binding(
                    get: { store.screenTime.breakAllowedSelection },
                    set: { store.screenTime.breakAllowedSelection = $0 }
                )
            )
        }
    }

    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Screen Time Permission", systemImage: "checkmark.shield")
                    .font(.headline)
                Spacer()
                BlockingStatusPill(
                    isBlocking: store.screenTime.isAuthorized,
                    label: store.screenTime.statusDescription
                )
            }

            Text("ScrollBreak uses Apple's FamilyControls, ManagedSettings, and DeviceActivity APIs with Individual Authorization to shield distracting apps on your device.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let error = store.screenTime.lastAuthorizationError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(ScrollBreakTheme.cooldownAmber)
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(ScrollBreakTheme.cooldownAmber.opacity(0.12))
                    )
            }

            if !store.screenTime.isAuthorized {
                Button {
                    Task {
                        await store.screenTime.requestAuthorization()
                    }
                } label: {
                    Text("Authorize Screen Time")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .liquidGlassProminentButton(tint: ScrollBreakTheme.accent)
            }
        }
        .scrollBreakCard(padding: 18)
    }

    private var selectionCard: some View {
        let selection = store.screenTime.selection
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Blocked Apps & Domains")
                        .font(.headline)
                    Text("Select Instagram, TikTok, YouTube, and other apps to shield.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(store.screenTime.selectedCount) selected")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Button {
                showPicker = true
            } label: {
                Label("Choose Apps with FamilyActivityPicker", systemImage: "plus.app")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .liquidGlassSecondaryButton()

            if store.screenTime.hasSelectedTargets {
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(selection.applicationTokens), id: \.self) { token in
                        Label(token)
                            .font(.subheadline)
                    }
                    ForEach(Array(selection.categoryTokens), id: \.self) { token in
                        Label(token)
                            .font(.subheadline)
                    }
                    ForEach(Array(selection.webDomainTokens), id: \.self) { token in
                        Label(token)
                            .font(.subheadline)
                    }
                }
            } else {
                Text("No applications or domains chosen yet. Because iOS protects app privacy with opaque tokens, you must pick Instagram and TikTok manually inside Apple's picker.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                Circle()
                    .fill(store.screenTime.isShieldAppliedToOS ? ScrollBreakTheme.activeGreen : Color.secondary.opacity(0.4))
                    .frame(width: 8, height: 8)
                Text(
                    store.screenTime.isShieldAppliedToOS
                    ? "ManagedSettingsStore shields are actively enforced by iOS."
                    : "Shields are currently inactive (start a focus session or enable a schedule)."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Divider()

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Allowed During Break (e.g. YouTube)")
                        .font(.subheadline.weight(.medium))
                    Text("Apps chosen here stay blocked during focus, then automatically unlock during Eating/Resting Breaks.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Choose") {
                    showBreakAllowedPicker = true
                }
                .font(.caption.weight(.semibold))
                .liquidGlassSecondaryButton()
            }
        }
        .scrollBreakCard(padding: 18)
    }

    private var honestLimitationsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Platform Capabilities & Limitations", systemImage: "info.circle")
                .font(.subheadline.weight(.semibold))

            Text("• Whole-App Blocking: Apple's public Screen Time APIs block entire applications (such as Instagram or TikTok) and cannot selectively block only Instagram Reels while leaving Instagram DMs open.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("• Entitlement Requirement: Real blocking requires a physical iPhone and the com.apple.developer.family-controls capability (Development for Xcode testing, Distribution approval from Apple for App Store/TestFlight).")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("• Honest Bypass Disclosure: On a personal device using Individual authorization, a user can still revoke Screen Time access in iOS Settings. Strict Mode and the 5-minute cooldown reduce impulsive exits inside ScrollBreak.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .scrollBreakCard(padding: 16)
    }

    private var freePersonalShortcutsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Personal Team Mode", systemImage: "bolt.shield.fill")
                    .font(.headline)
                Spacer()
                BlockingStatusPill(isBlocking: store.isBlockingActive, label: "Shortcuts Ready")
            }

            Text("Apple restricts the FamilyControls Screen Time API to enrolled Apple Developer Program memberships. Instead, ScrollBreakFree uses iPhone's built-in Apple Shortcuts Automation to automatically block Instagram, TikTok, and YouTube:")
                .font(.caption)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 8) {
                Text("Instagram & TikTok (Always blocked during Focus & Break)")
                    .font(.caption.weight(.semibold))
                Text("1. Open Apple Shortcuts → Automation → + → App → select Instagram & TikTok → Is Opened → Run Immediately.")
                Text("2. Add Action: Is ScrollBreak Blocking Active → If (Yes) → Open App → ScrollBreakFree.")

                Divider().padding(.vertical, 2)

                Text("YouTube (Blocked during Focus, Opens on Break)")
                    .font(.caption.weight(.semibold))
                Text("1. Create a second App Automation for YouTube → Is Opened → Run Immediately.")
                Text("2. Add Action: Is YouTube Blocking Active → If (Yes) → Open App → ScrollBreakFree.")
            }
            .font(.caption)
            .foregroundStyle(.primary)

            Divider()

            Text("German Word Challenge: While focus protection is active, trying to open Instagram, TikTok, or YouTube opens ScrollBreakFree. Complete 5 German word exercises to earn a 5-minute Scroll Pass (unless Strict Mode is locked).")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("You can also pair this with iOS Settings → Screen Time → App Limits (1 min/day on Instagram & TikTok) for native OS locking.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .scrollBreakCard(padding: 18)
    }
}
