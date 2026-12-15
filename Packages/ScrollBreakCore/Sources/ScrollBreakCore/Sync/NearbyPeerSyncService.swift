import Foundation
import Observation
#if canImport(MultipeerConnectivity)
@preconcurrency import MultipeerConnectivity
#endif
#if os(iOS)
import UIKit
#endif

/// Wire message exchanged directly between nearby iPhone and Mac ScrollBreak instances.
public struct PeerSyncPayload: Codable, Sendable, Equatable {
    public var senderDeviceID: String
    public var senderDeviceName: String
    public var sentAt: Date
    public var activeSession: FocusSession?
    public var recentlyEndedSession: FocusSession?
    public var schedules: [FocusSchedule]
    public var blockedDomains: [BlockedDomainRule]
    public var dailyStats: [String: DailyStatistics]
    public var preferences: ScrollBreakPreferences

    public init(
        senderDeviceID: String,
        senderDeviceName: String,
        sentAt: Date = Date(),
        from snapshot: SharedStateSnapshot
    ) {
        self.senderDeviceID = senderDeviceID
        self.senderDeviceName = senderDeviceName
        self.sentAt = sentAt
        self.activeSession = snapshot.activeSession
        self.recentlyEndedSession = snapshot.sessionHistory.first
        self.schedules = snapshot.schedules
        self.blockedDomains = snapshot.blockedDomains
        self.dailyStats = snapshot.dailyStats
        self.preferences = snapshot.preferences
    }
}

/// Pure deterministic conflict resolver for merging incoming iPhone/Mac sync payloads.
public struct PeerSyncMerger: Sendable {
    public init() {}

    public func merge(
        payload: PeerSyncPayload,
        into local: SharedStateSnapshot,
        at now: Date = Date()
    ) -> (snapshot: SharedStateSnapshot, didChange: Bool) {
        var merged = local
        let engine = FocusSessionEngine()
        engine.reconcile(snapshot: &merged, at: now)

        var incomingActive = payload.activeSession
        if let active = incomingActive {
            var temp = SharedStateSnapshot(activeSession: active)
            if engine.reconcile(snapshot: &temp, at: now) != nil {
                incomingActive = nil
            } else {
                incomingActive = temp.activeSession
            }
        }

        // 1. Propagate ended session to stop an active session on the peer device cleanly.
        if let localActive = merged.activeSession,
           let ended = payload.recentlyEndedSession,
           ended.id == localActive.id,
           ended.updatedAt > localActive.updatedAt {
            merged.activeSession = nil
            if !merged.sessionHistory.contains(where: { $0.id == ended.id }) {
                merged.sessionHistory.insert(ended, at: 0)
            }
        }

        // 2. Adopt newer or missing active session state (Start, Break, Pause, Resume, Cooldown).
        if let remoteActive = incomingActive {
            let alreadyEndedLocally = merged.sessionHistory.contains {
                $0.id == remoteActive.id && $0.updatedAt >= remoteActive.updatedAt
            }
            if !alreadyEndedLocally {
                if let localActive = merged.activeSession {
                    if remoteActive.updatedAt > localActive.updatedAt {
                        merged.activeSession = remoteActive
                    }
                } else {
                    merged.activeSession = remoteActive
                }
            }
        }

        // 3. Merge schedules (latest updatedAt wins per UUID).
        var scheduleMap = Dictionary(uniqueKeysWithValues: merged.schedules.map { ($0.id, $0) })
        for remote in payload.schedules {
            if let existing = scheduleMap[remote.id] {
                if remote.updatedAt > existing.updatedAt {
                    scheduleMap[remote.id] = remote
                }
            } else {
                scheduleMap[remote.id] = remote
            }
        }
        merged.schedules = scheduleMap.values.sorted {
            ($0.startTime.hour, $0.startTime.minute, $0.name) < ($1.startTime.hour, $1.startTime.minute, $1.name)
        }

        // 4. Merge custom blocked domains cleanly.
        for remote in payload.blockedDomains where !remote.isDefault {
            if !merged.blockedDomains.contains(where: { $0.domain.caseInsensitiveCompare(remote.domain) == .orderedSame }) {
                merged.blockedDomains.append(remote)
            }
        }

        // 5. Merge daily statistics using per-day maximums.
        for (key, remote) in payload.dailyStats {
            if var existing = merged.dailyStats[key] {
                existing.focusedSeconds = max(existing.focusedSeconds, remote.focusedSeconds)
                existing.completedSessions = max(existing.completedSessions, remote.completedSessions)
                existing.blockedAttempts = max(existing.blockedAttempts, remote.blockedAttempts)
                existing.interventionsCompleted = max(existing.interventionsCompleted, remote.interventionsCompleted)
                existing.cancelledSessions = max(existing.cancelledSessions, remote.cancelledSessions)
                existing.updatedAt = max(existing.updatedAt, remote.updatedAt)
                merged.dailyStats[key] = existing
            } else {
                merged.dailyStats[key] = remote
            }
        }

        // 6. Merge preferences if remote was edited more recently.
        if payload.preferences.updatedAt > merged.preferences.updatedAt {
            merged.preferences = payload.preferences
        }

        let changed = (merged != local)
        return (merged, changed)
    }
}

/// Real-time peer-to-peer synchronization over local Wi-Fi / Bluetooth (MultipeerConnectivity)
/// requiring zero paid entitlements, keeping iPhone and Mac study sessions & breaks in sync.
@MainActor
@Observable
public final class NearbyPeerSyncService: NSObject {
    public private(set) var connectedPeerNames: [String] = []
    public private(set) var lastSyncedAt: Date?
    public private(set) var isRunning: Bool = false

    public var statusDescription: String {
        if !isRunning {
            return "Nearby sync off"
        }
        if connectedPeerNames.isEmpty {
            return "Searching for nearby Mac/iPhone..."
        }
        return "Connected: \(connectedPeerNames.joined(separator: ", "))"
    }

    private let deviceID: String
    private let deviceName: String
    private var snapshotProvider: (() -> SharedStateSnapshot)?
    private var onRemoteMerge: ((PeerSyncPayload) -> Void)?

    private let encoder: JSONEncoder = {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        return enc
    }()

    private let decoder: JSONDecoder = {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return dec
    }()

    #if canImport(MultipeerConnectivity)
    private final class SessionBox: @unchecked Sendable {
        private let lock = NSLock()
        private var current: MCSession?

        func set(_ session: MCSession?) {
            lock.withLock { current = session }
        }

        func get() -> MCSession? {
            lock.withLock { current }
        }
    }

    private static let serviceType = "scrollbreak"
    private let localPeerID: MCPeerID
    private let sessionBox = SessionBox()
    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    #endif

    public override init() {
        let defaults = UserDefaults.standard
        let idKey = "scrollbreak.nearby.deviceID"
        let resolvedID: String
        if let saved = defaults.string(forKey: idKey) {
            resolvedID = saved
        } else {
            resolvedID = UUID().uuidString
            defaults.set(resolvedID, forKey: idKey)
        }
        self.deviceID = resolvedID

        #if os(iOS)
        let name = UIDevice.current.name
        #elseif os(macOS)
        let name = Host.current().localizedName ?? "Mac"
        #else
        let name = "ScrollBreak"
        #endif
        self.deviceName = name

        #if canImport(MultipeerConnectivity)
        self.localPeerID = MCPeerID(displayName: String(name.prefix(40)))
        #endif
        super.init()
    }

    public func start(
        snapshotProvider: @escaping () -> SharedStateSnapshot,
        onRemoteMerge: @escaping (PeerSyncPayload) -> Void
    ) {
        self.snapshotProvider = snapshotProvider
        self.onRemoteMerge = onRemoteMerge
        guard !isRunning else { return }

        #if canImport(MultipeerConnectivity) && !targetEnvironment(simulator)
        let session = MCSession(peer: localPeerID, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        self.session = session
        sessionBox.set(session)

        let advertiser = MCNearbyServiceAdvertiser(
            peer: localPeerID,
            discoveryInfo: ["id": deviceID],
            serviceType: Self.serviceType
        )
        advertiser.delegate = self
        advertiser.startAdvertisingPeer()
        self.advertiser = advertiser

        let browser = MCNearbyServiceBrowser(peer: localPeerID, serviceType: Self.serviceType)
        browser.delegate = self
        browser.startBrowsingForPeers()
        self.browser = browser

        isRunning = true
        #else
        isRunning = false
        #endif
    }

    public func stop() {
        #if canImport(MultipeerConnectivity)
        sessionBox.set(nil)
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session?.disconnect()
        advertiser = nil
        browser = nil
        session = nil
        #endif
        connectedPeerNames = []
        isRunning = false
    }

    public func broadcast(snapshot: SharedStateSnapshot, at now: Date = Date()) {
        #if canImport(MultipeerConnectivity)
        guard let session, !session.connectedPeers.isEmpty else { return }
        let payload = PeerSyncPayload(
            senderDeviceID: deviceID,
            senderDeviceName: deviceName,
            sentAt: now,
            from: snapshot
        )
        guard let data = try? encoder.encode(payload) else { return }
        try? session.send(data, toPeers: session.connectedPeers, with: .reliable)
        lastSyncedAt = now
        #endif
    }

    #if canImport(MultipeerConnectivity)
    private func handleSessionStateChange(session: MCSession) {
        connectedPeerNames = session.connectedPeers.map(\.displayName)
        if !session.connectedPeers.isEmpty, let snapshot = snapshotProvider?() {
            broadcast(snapshot: snapshot)
        }
    }

    private func handleReceivedData(_ data: Data) {
        guard let payload = try? decoder.decode(PeerSyncPayload.self, from: data),
              payload.senderDeviceID != deviceID else {
            return
        }
        lastSyncedAt = Date()
        onRemoteMerge?(payload)
    }
    #endif
}

#if canImport(MultipeerConnectivity)
extension NearbyPeerSyncService: MCSessionDelegate {
    public nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        Task { @MainActor in
            self.handleSessionStateChange(session: session)
        }
    }

    public nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        Task { @MainActor in
            self.handleReceivedData(data)
        }
    }

    public nonisolated func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    public nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    public nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

extension NearbyPeerSyncService: MCNearbyServiceAdvertiserDelegate {
    public nonisolated func advertiser(
        _ advertiser: MCNearbyServiceAdvertiser,
        didReceiveInvitationFromPeer peerID: MCPeerID,
        withContext context: Data?,
        invitationHandler: @escaping (Bool, MCSession?) -> Void
    ) {
        let currentSession = sessionBox.get()
        invitationHandler(currentSession != nil, currentSession)
    }
}

extension NearbyPeerSyncService: MCNearbyServiceBrowserDelegate {
    public nonisolated func browser(
        _ browser: MCNearbyServiceBrowser,
        foundPeer peerID: MCPeerID,
        withDiscoveryInfo info: [String: String]?
    ) {
        let remoteID = info?["id"] ?? peerID.displayName
        let myID = deviceID
        let activeSession = sessionBox.get()
        guard let activeSession,
              remoteID != myID,
              !activeSession.connectedPeers.contains(peerID) else {
            return
        }
        // Deterministic tie-breaker prevents simultaneous mutual invitations between Mac & iPhone.
        if myID < remoteID {
            browser.invitePeer(peerID, to: activeSession, withContext: nil, timeout: 15)
        }
    }

    public nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}
}
#endif
