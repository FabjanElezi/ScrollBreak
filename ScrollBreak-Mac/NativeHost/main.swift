import Foundation
import ScrollBreakCore

/// Chrome Native Messaging Host binary embedded inside `ScrollBreakMac.app/Contents/MacOS/ScrollBreakNativeHost`.
/// Reads length-prefixed JSON requests from Chrome on stdin and writes length-prefixed JSON responses on stdout.
struct NativeMessagingBridge {
    static func run() {
        while let request = readMessage() {
            let response = handle(request: request)
            writeMessage(response)
        }
    }

    private static func readMessage() -> [String: Any]? {
        let stdinHandle = FileHandle.standardInput
        guard let lengthData = try? stdinHandle.read(upToCount: 4), lengthData.count == 4 else {
            return nil
        }

        let length = lengthData.withUnsafeBytes { ptr -> UInt32 in
            ptr.load(as: UInt32.self).littleEndian
        }

        guard length > 0, length < 1_048_576 else {
            return nil
        }

        guard let payloadData = try? stdinHandle.read(upToCount: Int(length)), payloadData.count == Int(length) else {
            return nil
        }

        return (try? JSONSerialization.jsonObject(with: payloadData)) as? [String: Any]
    }

    private static func writeMessage(_ dict: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: dict) else {
            return
        }
        var length = UInt32(data.count).littleEndian
        let lengthData = withUnsafeBytes(of: &length) { Data($0) }
        FileHandle.standardOutput.write(lengthData)
        FileHandle.standardOutput.write(data)
    }

    private static func handle(request: [String: Any]) -> [String: Any] {
        let store = resolveStore()
        let now = Date()
        let type = request["type"] as? String ?? "getState"

        let payload: BrowserBlockingPayload
        switch type {
        case "recordBlockedAttempt":
            let updated = store.recordBlockedAttempt(sourceBrowser: .chrome, at: now)
            payload = FocusSessionEngine().browserPayload(for: updated, at: now)
        default:
            payload = store.recordBrowserHeartbeat(.chrome, at: now)
        }

        if let data = try? JSONEncoder().encode(payload),
           let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return dict
        }
        return ["error": "Failed to encode ScrollBreak state"]
    }

    private static func resolveStore() -> LocalStateStore {
        LocalStateStore.shared
    }
}

NativeMessagingBridge.run()
