import ScrollBreakCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Restrained, dark-mode-first visual system with Apple Liquid Glass support.
public enum ScrollBreakTheme {
    public static func background(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.039, green: 0.047, blue: 0.063) // #0A0C10
            : Color(red: 0.949, green: 0.957, blue: 0.976) // #F2F4F9
    }

    public static func surface(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.086, green: 0.102, blue: 0.133).opacity(0.78)
            : Color.white.opacity(0.80)
    }

    public static func elevatedSurface(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.08)
            : Color.black.opacity(0.05)
    }

    public static func border(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.11)
            : Color.black.opacity(0.08)
    }

    public static let accent = Color(red: 0.357, green: 0.486, blue: 0.980)        // #5B7CFA
    public static let activeGreen = Color(red: 0.243, green: 0.812, blue: 0.557)   // #3ECF8E
    public static let cooldownAmber = Color(red: 0.898, green: 0.663, blue: 0.235) // #E5A93C
    public static let dangerCoral = Color(red: 0.878, green: 0.365, blue: 0.365)   // #E05D5D

    public static func preferredColorScheme(from preference: AppearancePreference) -> ColorScheme? {
        switch preference {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }

    public static func formatCountdown(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }

    public static func greeting(for date: Date = Date()) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        case 17..<22: return "Good evening"
        default: return "Late study"
        }
    }

    public static func formattedTodayDate(_ date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMM d"
        return formatter.string(from: date)
    }
}

/// Subtle ambient depth canvas behind content so Liquid Glass controls refract light naturally
/// without introducing noisy or distracting gradients.
public struct ScrollBreakBackdropView: View {
    @Environment(\.colorScheme) private var colorScheme
    public var isBlockingActive: Bool = false

    public init(isBlockingActive: Bool = false) {
        self.isBlockingActive = isBlockingActive
    }

    public var body: some View {
        ZStack {
            ScrollBreakTheme.background(for: colorScheme)

            RadialGradient(
                colors: [
                    (isBlockingActive ? ScrollBreakTheme.activeGreen : ScrollBreakTheme.accent)
                        .opacity(colorScheme == .dark ? 0.14 : 0.09),
                    Color.clear
                ],
                center: .top,
                startRadius: 20,
                endRadius: 520
            )
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.6), value: isBlockingActive)
    }
}

/// Layered translucent surface for readable content cards (kept distinct from Liquid Glass chrome/controls).
public struct ScrollBreakCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var padding: CGFloat = 18
    var cornerRadius: CGFloat = 20

    public func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(ScrollBreakTheme.surface(for: colorScheme))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(ScrollBreakTheme.border(for: colorScheme), lineWidth: 0.8)
            )
    }
}

public extension View {
    func scrollBreakCard(padding: CGFloat = 18, cornerRadius: CGFloat = 20) -> some View {
        modifier(ScrollBreakCardModifier(padding: padding, cornerRadius: cornerRadius))
    }
}

/// Tactile native haptics for focus session transitions on iPhone.
@MainActor
public enum ScrollBreakHaptics {
    public static func sessionStarted() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        #endif
    }

    public static func lightTap() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    public static func success() {
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }

    public static func warning() {
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        #endif
    }
}
