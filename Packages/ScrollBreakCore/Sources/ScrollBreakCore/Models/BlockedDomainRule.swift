import Foundation

/// A website blocking rule used by the Mac Safari and Chrome extensions.
public struct BlockedDomainRule: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: UUID
    public var domain: String
    public var includeSubdomains: Bool
    public var isEnabled: Bool
    public var isDefault: Bool

    public init(
        id: UUID = UUID(),
        domain: String,
        includeSubdomains: Bool = true,
        isEnabled: Bool = true,
        isDefault: Bool = false
    ) {
        self.id = id
        self.domain = Self.normalizeDomain(domain)
        self.includeSubdomains = includeSubdomains
        self.isEnabled = isEnabled
        self.isDefault = isDefault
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

    /// Default core rules for Instagram and TikTok across root and subdomains.
    public static func defaultRules() -> [BlockedDomainRule] {
        [
            BlockedDomainRule(domain: "instagram.com", includeSubdomains: true, isEnabled: true, isDefault: true),
            BlockedDomainRule(domain: "www.instagram.com", includeSubdomains: true, isEnabled: true, isDefault: true),
            BlockedDomainRule(domain: "tiktok.com", includeSubdomains: true, isEnabled: true, isDefault: true),
            BlockedDomainRule(domain: "www.tiktok.com", includeSubdomains: true, isEnabled: true, isDefault: true)
        ]
    }
}
