import Foundation

/// A website blocking rule used by the Mac Safari and Chrome extensions.
public struct BlockedDomainRule: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: UUID
    public var domain: String
    public var includeSubdomains: Bool
    public var isEnabled: Bool
    public var isDefault: Bool
    /// When true, this domain is temporarily unblocked during Eating/Resting Break mode (e.g. YouTube).
    public var allowDuringBreak: Bool

    public init(
        id: UUID = UUID(),
        domain: String,
        includeSubdomains: Bool = true,
        isEnabled: Bool = true,
        isDefault: Bool = false,
        allowDuringBreak: Bool = false
    ) {
        self.id = id
        self.domain = Self.normalizeDomain(domain)
        self.includeSubdomains = includeSubdomains
        self.isEnabled = isEnabled
        self.isDefault = isDefault
        self.allowDuringBreak = allowDuringBreak
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        domain = try c.decode(String.self, forKey: .domain)
        includeSubdomains = try c.decode(Bool.self, forKey: .includeSubdomains)
        isEnabled = try c.decode(Bool.self, forKey: .isEnabled)
        isDefault = try c.decode(Bool.self, forKey: .isDefault)
        allowDuringBreak = try c.decodeIfPresent(Bool.self, forKey: .allowDuringBreak) ?? false
    }

    /// Normalizes user input such as "https://www.Instagram.com/reels/" -> "instagram.com" or "www.instagram.com".
    public static func normalizeDomain(_ raw: String) -> String {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let range = cleaned.range(of: "://") {
            cleaned = String(cleaned[range.upperBound...])
        }
        if let slashIndex = cleaned.firstIndex(of: "/") {
            cleaned = String(cleaned[..<slashIndex])
        }
        if let portIndex = cleaned.firstIndex(of: ":") {
            cleaned = String(cleaned[..<portIndex])
        }
        while cleaned.hasPrefix(".") {
            cleaned.removeFirst()
        }
        while cleaned.hasSuffix(".") {
            cleaned.removeLast()
        }
        return cleaned
    }

    /// Validates that a normalized domain looks like a real hostname.
    public var isValidHost: Bool {
        guard !domain.isEmpty, domain.contains("."), !domain.contains(" ") else {
            return false
        }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-"))
        return domain.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    /// Checks whether a given hostname matches this rule.
    public func matches(host: String) -> Bool {
        guard isEnabled, isValidHost else { return false }
        let normalizedHost = Self.normalizeDomain(host)
        if normalizedHost == domain {
            return true
        }
        if includeSubdomains {
            return normalizedHost.hasSuffix(".\(domain)")
        }
        return false
    }

    /// Default core rules for Instagram, TikTok, and YouTube (with YouTube allowed during breaks).
    public static func defaultRules() -> [BlockedDomainRule] {
        [
            BlockedDomainRule(domain: "instagram.com", includeSubdomains: true, isEnabled: true, isDefault: true, allowDuringBreak: false),
            BlockedDomainRule(domain: "www.instagram.com", includeSubdomains: true, isEnabled: true, isDefault: true, allowDuringBreak: false),
            BlockedDomainRule(domain: "tiktok.com", includeSubdomains: true, isEnabled: true, isDefault: true, allowDuringBreak: false),
            BlockedDomainRule(domain: "www.tiktok.com", includeSubdomains: true, isEnabled: true, isDefault: true, allowDuringBreak: false),
            BlockedDomainRule(domain: "youtube.com", includeSubdomains: true, isEnabled: true, isDefault: true, allowDuringBreak: true),
            BlockedDomainRule(domain: "youtu.be", includeSubdomains: true, isEnabled: true, isDefault: true, allowDuringBreak: true)
        ]
    }
}
