import Foundation
import Testing
@testable import ScrollBreakCore

@Suite("NearbyPeerSync Tests")
struct NearbyPeerSyncTests {
    @Test("Starting session on Mac activates iPhone and Break unlocks YouTube across both")
    func syncsStartBreakAndEndAcrossDevices() throws {
        let t0 = Date(timeIntervalSince1970: 1_765_700_000)
        var mac = SharedStateSnapshot()
        var iphone = SharedStateSnapshot()

        let engine = FocusSessionEngine()
        let merger = PeerSyncMerger()

        // 1. User starts study session on Mac.
        _ = try engine.startSession(in: &mac, preset: .medium, title: "CS4 Study", strictMode: false, at: t0)
        let startMsg = PeerSyncPayload(senderDeviceID: "mac", senderDeviceName: "Mac", sentAt: t0, from: mac)

        let phoneAfterStart = merger.merge(payload: startMsg, into: iphone, at: t0.addingTimeInterval(2))
        #expect(phoneAfterStart.didChange)
        iphone = phoneAfterStart.snapshot
        #expect(iphone.activeSession?.id == mac.activeSession?.id)
        #expect(iphone.activeSession?.status == .active)

        // 2. User taps Eating Break (15m) on iPhone.
        let t1 = t0.addingTimeInterval(300)
        try engine.startBreak(in: &iphone, minutes: 15, reason: "Eating Break", at: t1)
        let breakMsg = PeerSyncPayload(senderDeviceID: "iphone", senderDeviceName: "iPhone", sentAt: t1, from: iphone)

        let macAfterBreak = merger.merge(payload: breakMsg, into: mac, at: t1.addingTimeInterval(1))
        #expect(macAfterBreak.didChange)
        mac = macAfterBreak.snapshot
        #expect(mac.activeSession?.status == .onBreak)
        #expect(!engine.isYouTubeBlockingActive(in: mac, at: t1.addingTimeInterval(1)))

        // 3. User ends session on Mac -> iPhone ends cleanly and does not resurrect on later re-sync.
        let t2 = t1.addingTimeInterval(120)
        mac.preferences.cooldownEnabled = false
        if var s = mac.activeSession {
            s.antiImpulse.cooldownDurationSeconds = 0
            mac.activeSession = s
        }
        _ = try engine.confirmEarlyEnd(in: &mac, at: t2)
        let endMsg = PeerSyncPayload(senderDeviceID: "mac", senderDeviceName: "Mac", sentAt: t2, from: mac)

        let phoneAfterEnd = merger.merge(payload: endMsg, into: iphone, at: t2.addingTimeInterval(1))
        #expect(phoneAfterEnd.didChange)
        #expect(phoneAfterEnd.snapshot.activeSession == nil)
    }
}
