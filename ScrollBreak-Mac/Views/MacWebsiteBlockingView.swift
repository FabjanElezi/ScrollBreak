import ScrollBreakCore
import SwiftUI

struct MacWebsiteBlockingView: View {
    @Bindable var store: MacScrollBreakStore
    @State private var newDomainText = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Website Blocking & Browser Extensions")
                    .font(.title2.weight(.semibold))

                VStack(spacing: 16) {
                    chromeExtensionCard
                    safariExtensionCard
                }

                blockedDomainsCard
                limitationsCard
            }
            .padding(28)
        }
        .onAppear {
            store.refreshFromDiskAndExtensions()
        }
    }

    private var safariExtensionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Safari Web Extension", systemImage: "safari")
                    .font(.headline)
                Spacer()
                BlockingStatusPill(
                    isBlocking: store.browserBridge.safariStatus.isReady,
                    label: store.browserBridge.safariStatus.label
                )
            }

            Text("Uses Apple's Declarative Net Request API inside Safari to block Instagram and TikTok domains during active sessions and schedules.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if case .unavailable = store.browserBridge.safariStatus {
                Text("Safari requires signing ScrollBreakMac & ScrollBreakSafariExtension with an Apple Developer Team in Xcode (or enabling Safari → Develop → Allow Unsigned Extensions). Chrome & Brave work immediately without an Apple Developer certificate.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                Button("Open Safari Extension Settings") {
                    store.browserBridge.openSafariExtensionPreferences()
                }
                .liquidGlassProminentButton(tint: ScrollBreakTheme.accent)

                Button("Refresh") {
                    store.browserBridge.checkSafariExtensionState()
                }
                .liquidGlassSecondaryButton()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .scrollBreakCard(padding: 18)
    }

    private var chromeExtensionCard: some View {
        let chromeStatus = store.browserBridge.chromeStatusSummary(
            lastHeartbeat: store.snapshot.lastChromeHeartbeat,
            now: store.now
        )

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Chrome MV3 Extension", systemImage: "globe")
                    .font(.headline)
                Spacer()
                BlockingStatusPill(
                    isBlocking: chromeStatus.connected,
                    label: chromeStatus.connected ? "Connected" : "Setup Required"
                )
            }

            Text(chromeStatus.description)
                .font(.caption)
                .foregroundStyle(.secondary)

            if let err = store.browserBridge.chromeBridgeError {
                Text(err)
                    .font(.caption)
                    .foregroundStyle(ScrollBreakTheme.dangerCoral)
            }

            Text("Extension ID: \(BrowserExtensionService.chromeExtensionID)")
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 4) {
                Text("Quick 3-Step Setup (works in Chrome & Brave):")
                    .font(.caption.weight(.semibold))
                Text("1. Click Copy Path below (bridge auto-installs on launch).")
                Text("2. In Chrome/Brave, go to chrome://extensions & enable Developer mode.")
                Text("3. Click Load unpacked, press ⌘⇧G, paste (⌘V), and press Enter.")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Button(store.browserBridge.copiedExtensionPath ? "Path Copied ✓" : "Copy Extension Path") {
                    store.browserBridge.copyChromeExtensionPath()
                }
                .liquidGlassProminentButton(tint: ScrollBreakTheme.accent)

                Button("Open Chrome") {
                    store.browserBridge.copyChromeExtensionPath()
                    store.browserBridge.openChromeApp()
                }
                .liquidGlassSecondaryButton()

                Button("Reveal Folder") {
                    store.browserBridge.revealChromeExtensionFolder()
                }
                .liquidGlassSecondaryButton()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .scrollBreakCard(padding: 18)
    }

    private var blockedDomainsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Blocked Domains")
                .font(.headline)

            HStack(spacing: 10) {
                TextField("Add domain (e.g. youtube.com)", text: $newDomainText)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { addDomain() }

                Button("Add Domain") {
                    addDomain()
                }
                .liquidGlassProminentButton(tint: ScrollBreakTheme.accent)
            }

            if let err = store.lastActionError {
                Text(err)
                    .font(.caption)
                    .foregroundStyle(ScrollBreakTheme.dangerCoral)
            }

            Divider()

            ForEach(store.snapshot.blockedDomains) { rule in
                HStack {
                    Toggle("", isOn: Binding(
                        get: { rule.isEnabled },
                        set: { store.toggleDomain(rule.id, isEnabled: $0) }
                    ))
                    .labelsHidden()
                    .tint(ScrollBreakTheme.accent)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(rule.domain)
                            .font(.subheadline.monospaced())
                        Text(rule.includeSubdomains ? "Includes all subdomains" : "Exact host only")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Toggle("Open on Break", isOn: Binding(
                        get: { rule.allowDuringBreak },
                        set: { store.toggleDomainBreakAllowance(rule.id, allowDuringBreak: $0) }
                    ))
                    .toggleStyle(.checkbox)
                    .font(.caption2)

                    if rule.isDefault {
                        Text("Default")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    } else {
                        Button(role: .destructive) {
                            store.removeDomain(rule.id)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(ScrollBreakTheme.dangerCoral)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .scrollBreakCard(padding: 18)
    }

    private var limitationsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Honest Browser Extension Limitations", systemImage: "info.circle")
                .font(.subheadline.weight(.semibold))

            Text("• Scope: Safari and Chrome extensions enforce declarative network blocking inside those browsers when enabled, including instagram.com, tiktok.com, youtube.com, and subdomains. Sites marked Open on Break automatically unlock during Eating/Resting Breaks.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("• Unsupported Browsers & Desktop Apps: Browser extensions cannot block websites inside unbridged browsers (such as Firefox) or standalone macOS apps without a system-level Network Extension / content filter.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("• User Control: A user on macOS can disable extensions in browser settings. ScrollBreak uses local enforcement + anti-impulse friction rather than claiming tamper-proof blocking.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .scrollBreakCard(padding: 16)
    }

    private func addDomain() {
        let trimmed = newDomainText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        store.addBlockedDomain(trimmed)
        if store.lastActionError == nil {
            newDomainText = ""
        }
    }
}
