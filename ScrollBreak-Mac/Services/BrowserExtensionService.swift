import AppKit
import Foundation
import Observation
import SafariServices
import ScrollBreakCore

public enum SafariExtensionStatus: Equatable, Sendable {
    case unknown
    case enabled
    case disabled
    case unavailable(String)

    public var label: String {
        switch self {
        case .unknown: return "Checking..."
        case .enabled: return "Enabled in Safari"
        case .disabled: return "Disabled in Safari"
        case .unavailable(let reason): return reason
        }
    }

    public var isReady: Bool {
        if case .enabled = self { return true }
        return false
    }
}

@MainActor
@Observable
public final class BrowserExtensionService {
    public static let chromeExtensionID = "ghmfcdddencnkebfnejcpkggfpelcgph"

    public private(set) var safariStatus: SafariExtensionStatus = .unknown
    public private(set) var chromeBridgeInstalled: Bool = false
    public private(set) var chromeBridgeError: String?
    public private(set) var nativeHostExecutableExists: Bool = false
    public private(set) var copiedExtensionPath: Bool = false

    public init() {
        checkChromeNativeBridge()
        if nativeHostExecutableExists && !chromeBridgeInstalled {
            installChromeNativeBridge()
        }
        checkSafariExtensionState()
    }

    public var nativeHostExecutableURL: URL {
        Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/ScrollBreakNativeHost")
    }

    public var chromeNativeManifestURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return appSupport
            .appendingPathComponent("Google/Chrome/NativeMessagingHosts", isDirectory: true)
            .appendingPathComponent("\(ScrollBreakIdentifiers.chromeNativeHostName).json")
    }

    public func refreshStatus() {
        checkSafariExtensionState()
        checkChromeNativeBridge()
    }

    public func checkSafariExtensionState() {
        SafariExtensionBridge.queryExtensionState(
            forIdentifier: ScrollBreakIdentifiers.safariExtensionBundleID
        ) { [weak self] isEnabled, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let error {
                    self.safariStatus = Self.mapSafariError(error)
                } else {
                    self.safariStatus = isEnabled ? .enabled : .disabled
                }
            }
        }
    }

    public func openSafariExtensionPreferences() {
        SFSafariApplication.showPreferencesForExtension(
            withIdentifier: ScrollBreakIdentifiers.safariExtensionBundleID
        ) { [weak self] error in
            if let error {
                Task { @MainActor [weak self] in
                    self?.safariStatus = Self.mapSafariError(error)
                }
            }
        }
    }

    private static func mapSafariError(_ error: Error) -> SafariExtensionStatus {
        let nsErr = error as NSError
        if nsErr.domain == SFErrorDomain || nsErr.localizedDescription.contains("SFErrorDomain") {
            return .unavailable("Xcode Signing Needed")
        }
        return .unavailable(error.localizedDescription)
    }

    public func checkChromeNativeBridge() {
        let hostURL = nativeHostExecutableURL
        nativeHostExecutableExists = FileManager.default.isExecutableFile(atPath: hostURL.path)

        let manifestURL = chromeNativeManifestURL
        guard let data = try? Data(contentsOf: manifestURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let configuredPath = json["path"] as? String else {
            chromeBridgeInstalled = false
            return
        }

        chromeBridgeInstalled = (configuredPath == hostURL.path) && nativeHostExecutableExists
    }

    public func installChromeNativeBridge() {
        chromeBridgeError = nil
        let hostURL = nativeHostExecutableURL
        guard FileManager.default.isExecutableFile(atPath: hostURL.path) else {
            chromeBridgeError = "Native host binary missing at \(hostURL.path). Build the ScrollBreakMac Xcode target."
            return
        }

        let manifest: [String: Any] = [
            "name": ScrollBreakIdentifiers.chromeNativeHostName,
            "description": "ScrollBreak native messaging bridge for Chrome focus blocking",
            "path": hostURL.path,
            "type": "stdio",
            "allowed_origins": [
                "chrome-extension://\(Self.chromeExtensionID)/"
            ]
        ]

        do {
            let data = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
            let fileManager = FileManager.default
            let targets = nativeMessagingDirectories()

            for directory in targets {
                try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
                let fileURL = directory.appendingPathComponent("\(ScrollBreakIdentifiers.chromeNativeHostName).json")
                try data.write(to: fileURL, options: .atomic)
            }
            checkChromeNativeBridge()
        } catch {
            chromeBridgeError = "Could not install Chrome bridge: \(error.localizedDescription)"
        }
    }

    public func chromeStatusSummary(lastHeartbeat: Date?, now: Date) -> (connected: Bool, description: String) {
        if !chromeBridgeInstalled {
            return (false, "Native bridge not installed")
        }
        guard let lastHeartbeat else {
            return (false, "Bridge ready · Waiting for Chrome extension")
        }
        let age = now.timeIntervalSince(lastHeartbeat)
        if age <= 90 {
            return (true, "Connected · Active \(Int(max(0, age)))s ago")
        }
        let formatted = DateFormatter.localizedString(from: lastHeartbeat, dateStyle: .none, timeStyle: .short)
        return (false, "Bridge installed · Last seen at \(formatted)")
    }

    public var chromeExtensionFolderURL: URL? {
        let candidates = [
            Bundle.main.resourceURL?.appendingPathComponent("ChromeExtension"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("BrowserExtensions/ChromeExtension")
        ].compactMap { $0 }
        return candidates.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    public func copyChromeExtensionPath() {
        guard let url = chromeExtensionFolderURL else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.path, forType: .string)
        copiedExtensionPath = true
    }

    public func openChromeApp() {
        if let chromeURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome") {
            NSWorkspace.shared.openApplication(at: chromeURL, configuration: NSWorkspace.OpenConfiguration())
        } else if let braveURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.brave.Browser") {
            NSWorkspace.shared.openApplication(at: braveURL, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    public func revealChromeExtensionFolder() {
        if let url = chromeExtensionFolderURL {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }

    private func nativeMessagingDirectories() -> [URL] {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let fm = FileManager.default

        var dirs = [
            appSupport.appendingPathComponent("Google/Chrome/NativeMessagingHosts", isDirectory: true)
        ]

        // Also register for Chromium-based browsers if installed on the user's Mac
        let optionalBrowsers = [
            "BraveSoftware/Brave-Browser",
            "Microsoft Edge",
            "Arc/User Data"
        ]
        for browser in optionalBrowsers {
            let browserRoot = appSupport.appendingPathComponent(browser, isDirectory: true)
            if fm.fileExists(atPath: browserRoot.path) {
                dirs.append(browserRoot.appendingPathComponent("NativeMessagingHosts", isDirectory: true))
            }
        }
        return dirs
    }
}
