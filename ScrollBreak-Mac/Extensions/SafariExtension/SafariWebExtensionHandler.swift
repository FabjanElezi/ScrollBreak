import Darwin
import Foundation
import os.log
import SafariServices
import ScrollBreakCore

/// Handles `browser.runtime.sendNativeMessage` requests from the ScrollBreak Safari Web Extension.
final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    private let logger = Logger(subsystem: ScrollBreakIdentifiers.safariExtensionBundleID, category: "WebExtension")

    func beginRequest(with context: NSExtensionContext) {
        let request = context.inputItems.first as? NSExtensionItem
        let messageDict = request?.userInfo?[SFExtensionMessageKey] as? [String: Any]
        let messageType = messageDict?["type"] as? String ?? "getState"

        logger.debug("Safari extension message: \(messageType, privacy: .public)")

        let store = resolveSharedStore()
        let now = Date()
        let payload: BrowserBlockingPayload

        switch messageType {
        case "recordBlockedAttempt":
            let updated = store.recordBlockedAttempt(sourceBrowser: .safari, at: now)
            payload = FocusSessionEngine().browserPayload(for: updated, at: now)
        default:
            payload = store.recordBrowserHeartbeat(.safari, at: now)
        }

        let response = NSExtensionItem()
        if let jsonData = try? JSONEncoder().encode(payload),
           let dict = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] {
            response.userInfo = [SFExtensionMessageKey: dict]
        } else {
            response.userInfo = [SFExtensionMessageKey: ["error": "Failed to encode blocking state"]]
        }

        context.completeRequest(returningItems: [response], completionHandler: nil)
    }

    /// Uses App Group storage when signed with a paid Team ID, or falls back to the real user's
    /// `~/Library/Application Support/ScrollBreak` (permitted via sandbox temporary exception).
    private func resolveSharedStore() -> LocalStateStore {
        let fm = FileManager.default
        if let groupURL = fm.containerURL(forSecurityApplicationGroupIdentifier: ScrollBreakIdentifiers.appGroupID) {
            let groupDir = groupURL.appendingPathComponent("ScrollBreak", isDirectory: true)
            let stateFile = groupDir.appendingPathComponent(ScrollBreakIdentifiers.snapshotFileName)
            if fm.fileExists(atPath: stateFile.path) {
                return LocalStateStore(customDirectoryURL: groupDir)
            }
        }

        if let pw = getpwuid(getuid()), let homeCString = pw.pointee.pw_dir {
            let realHome = URL(fileURLWithPath: String(cString: homeCString), isDirectory: true)
            let appSupportDir = realHome.appendingPathComponent("Library/Application Support/ScrollBreak", isDirectory: true)
            return LocalStateStore(customDirectoryURL: appSupportDir)
        }

        return LocalStateStore.shared
    }
}
