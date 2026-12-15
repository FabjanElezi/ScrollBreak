import Foundation

/// Identifiers shared across main apps, Screen Time extensions, Safari extension, and Chrome Native Host.
public enum ScrollBreakIdentifiers {
    public static let appGroupID = "group.com.scrollbreak.shared"
    public static let cloudKitContainerID = "iCloud.com.scrollbreak.shared"
    public static let iOSBundleID = "com.scrollbreak.app"
    public static let macBundleID = "com.scrollbreak.mac"
    public static let safariExtensionBundleID = "com.scrollbreak.mac.safari-extension"
    public static let chromeNativeHostName = "com.scrollbreak.host"
    public static let managedSettingsStoreName = "scrollbreak.focus"

    // Shared UserDefaults keys (primarily for Screen Time FamilyActivitySelection Data)
    public static let familyActivitySelectionKey = "scrollbreak.familyActivitySelectionData"
    public static let snapshotFileName = "scrollbreak-state.json"
    public static let browserPayloadFileName = "browser-blocking-state.json"
}

/// Thread-safe local JSON + App Group storage with graceful fallback when App Group container is unavailable
/// (e.g. unsigned local development or unit tests).
public final class LocalStateStore: @unchecked Sendable {
    public static let shared = LocalStateStore()

    private let lock = NSLock()
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let fileManager: FileManager
    private let storageDirectoryURL: URL
    private let sharedDefaults: UserDefaults

    public var activeStorageDirectoryURL: URL { storageDirectoryURL }

    public init(
        appGroupID: String = ScrollBreakIdentifiers.appGroupID,
        customDirectoryURL: URL? = nil,
        fileManager: FileManager = .default
    ) {
        self.fileManager = fileManager

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder

        if let customDirectoryURL {
            self.storageDirectoryURL = customDirectoryURL
            self.sharedDefaults = UserDefaults.standard
            try? fileManager.createDirectory(at: storageDirectoryURL, withIntermediateDirectories: true)
        } else if let groupURL = fileManager.containerURL(forSecurityApplicationGroupIdentifier: appGroupID),
                  Self.canUseStorageDirectory(
                      groupURL.appendingPathComponent("ScrollBreak", isDirectory: true),
                      fileManager: fileManager
                  ) {
            self.storageDirectoryURL = groupURL.appendingPathComponent("ScrollBreak", isDirectory: true)
            self.sharedDefaults = UserDefaults(suiteName: appGroupID) ?? .standard
        } else {
            let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? fileManager.temporaryDirectory
            self.storageDirectoryURL = appSupport.appendingPathComponent("ScrollBreak", isDirectory: true)
            self.sharedDefaults = .standard
            try? fileManager.createDirectory(at: storageDirectoryURL, withIntermediateDirectories: true)
        }
    }

    private static func canUseStorageDirectory(_ dirURL: URL, fileManager: FileManager) -> Bool {
        do {
            try fileManager.createDirectory(at: dirURL, withIntermediateDirectories: true)
            let probe = dirURL.appendingPathComponent(".write-probe")
            try Data("ok".utf8).write(to: probe, options: .atomic)
            try? fileManager.removeItem(at: probe)
            return true
        } catch {
            return false
        }
    }

    private var snapshotURL: URL {
        storageDirectoryURL.appendingPathComponent(ScrollBreakIdentifiers.snapshotFileName)
    }

    private var browserPayloadURL: URL {
        storageDirectoryURL.appendingPathComponent(ScrollBreakIdentifiers.browserPayloadFileName)
    }

    /// Loads the latest persisted snapshot, or returns a fresh default snapshot.
    public func loadSnapshot() -> SharedStateSnapshot {
        lock.lock()
        defer { lock.unlock() }
        return unlockedLoadSnapshot()
    }

    /// Saves a snapshot and updates the compact browser payload alongside it.
    public func saveSnapshot(_ snapshot: SharedStateSnapshot, at now: Date = Date()) {
        lock.lock()
        defer { lock.unlock() }
        unlockedSaveSnapshot(snapshot, at: now)
    }

    /// Atomically mutates the persisted snapshot and writes updated state + browser payload.
    @discardableResult
    public func updateSnapshot(at now: Date = Date(), _ transform: (inout SharedStateSnapshot) -> Void) -> SharedStateSnapshot {
        lock.lock()
        defer { lock.unlock() }
        var snapshot = unlockedLoadSnapshot()
        transform(&snapshot)
        unlockedSaveSnapshot(snapshot, at: now)
        return snapshot
    }

    /// Convenience helper for extensions (ShieldAction, Safari, Chrome Native Host) to record a blocked attempt.
    @discardableResult
    public func recordBlockedAttempt(sourceBrowser: BrowserSource? = nil, at now: Date = Date()) -> SharedStateSnapshot {
        updateSnapshot(at: now) { snapshot in
            let engine = FocusSessionEngine()
            engine.recordBlockedAttempt(in: &snapshot, at: now)
            switch sourceBrowser {
            case .chrome:
                snapshot.lastChromeHeartbeat = now
            case .safari:
                snapshot.lastSafariHeartbeat = now
            case nil:
                break
            }
        }
    }

    /// Records a heartbeat from Safari or Chrome extension and returns the latest blocking payload.
    public func recordBrowserHeartbeat(_ browser: BrowserSource, at now: Date = Date()) -> BrowserBlockingPayload {
        let updated = updateSnapshot(at: now) { snapshot in
            switch browser {
            case .chrome:
                snapshot.lastChromeHeartbeat = now
            case .safari:
                snapshot.lastSafariHeartbeat = now
            }
        }
        return FocusSessionEngine().browserPayload(for: updated, at: now)
    }

    /// Reads the raw serialized `FamilyActivitySelection` data for iOS Screen Time extensions.
    public func loadFamilyActivitySelectionData() -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return sharedDefaults.data(forKey: ScrollBreakIdentifiers.familyActivitySelectionKey)
    }

    /// Saves the serialized `FamilyActivitySelection` data for iOS Screen Time extensions.
    public func saveFamilyActivitySelectionData(_ data: Data?) {
        lock.lock()
        defer { lock.unlock() }
        if let data {
            sharedDefaults.set(data, forKey: ScrollBreakIdentifiers.familyActivitySelectionKey)
        } else {
            sharedDefaults.removeObject(forKey: ScrollBreakIdentifiers.familyActivitySelectionKey)
        }
    }

    private func unlockedLoadSnapshot() -> SharedStateSnapshot {
        guard let data = try? Data(contentsOf: snapshotURL),
              var decoded = try? decoder.decode(SharedStateSnapshot.self, from: data) else {
            return SharedStateSnapshot()
        }
        if !decoded.didSeedYouTubeRules {
            for rule in BlockedDomainRule.defaultRules() where rule.allowDuringBreak {
                if !decoded.blockedDomains.contains(where: { $0.domain.caseInsensitiveCompare(rule.domain) == .orderedSame }) {
                    decoded.blockedDomains.append(rule)
                }
            }
            decoded.didSeedYouTubeRules = true
        }
        return decoded
    }

    private func unlockedSaveSnapshot(_ snapshot: SharedStateSnapshot, at now: Date) {
        try? fileManager.createDirectory(at: storageDirectoryURL, withIntermediateDirectories: true)
        if let data = try? encoder.encode(snapshot) {
            try? data.write(to: snapshotURL, options: .atomic)
        }
        let payload = FocusSessionEngine().browserPayload(for: snapshot, at: now)
        if let payloadData = try? encoder.encode(payload) {
            try? payloadData.write(to: browserPayloadURL, options: .atomic)
        }
    }
}

public enum BrowserSource: String, Sendable {
    case safari
    case chrome
}

public extension Notification.Name {
    static let scrollBreakExternalStateDidChange = Notification.Name("com.scrollbreak.externalStateDidChange")
}
