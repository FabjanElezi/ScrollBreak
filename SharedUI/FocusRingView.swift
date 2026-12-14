import SwiftUI

/// Minimalist focus timer ring with smooth progress animation, subtle active depth,
/// and numeric SF Rounded typography.
public struct FocusRingView: View {
    @Environment(\.colorScheme) private var colorScheme

    public let progress: Double
    public let primaryText: String
    public let secondaryText: String
    public let isBlockingActive: Bool
    public let accentColor: Color
    public var size: CGFloat = 232

    public init(
        progress: Double,
        primaryText: String,
        secondaryText: String,
        isBlockingActive: Bool,
        accentColor: Color = ScrollBreakTheme.accent,
        size: CGFloat = 232
    ) {
        self.progress = progress
        self.primaryText = primaryText
        self.secondaryText = secondaryText
        self.isBlockingActive = isBlockingActive
        self.accentColor = accentColor
        self.size = size
    }

    public var body: some View {
        ZStack {
            // Subtle ambient glow behind the ring when actively blocking
            Circle()
                .fill(accentColor.opacity(isBlockingActive ? 0.12 : 0.04))
                .blur(radius: 22)
                .scaleEffect(isBlockingActive ? 1.02 : 0.94)
                .animation(.easeInOut(duration: 0.7), value: isBlockingActive)

            // Recessed track ring
            Circle()
                .stroke(
                    ScrollBreakTheme.border(for: colorScheme),
                    style: StrokeStyle(lineWidth: 11, lineCap: .round)
                )

            // Progress arc
            Circle()
                .trim(from: 0, to: min(1.0, max(0.02, progress)))
                .stroke(
                    AngularGradient(
                        colors: [
                            accentColor.opacity(isBlockingActive ? 0.72 : 0.35),
                            accentColor
                        ],
                        center: .center,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(270)
                    ),
                    style: StrokeStyle(lineWidth: 11, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.smooth(duration: 0.55), value: progress)

            VStack(spacing: 6) {
                Text(primaryText)
                    .font(.system(size: size * 0.21, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
                    .foregroundStyle(.primary)
                    .animation(.smooth(duration: 0.25), value: primaryText)

                Text(secondaryText)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(primaryText), \(secondaryText)")
    }
}

/// Compact rounded metric card for Dashboard and Statistics views.
public struct MetricCardView: View {
    public let title: String
    public let value: String
    public let subtitle: String
    public let systemImage: String
    public let tint: Color

    public init(
        title: String,
        value: String,
        subtitle: String,
        systemImage: String,
        tint: Color = ScrollBreakTheme.accent
    ) {
        self.title = title
        self.value = value
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.tint = tint
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            Text(value)
                .font(.system(size: 28, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(.primary)

            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .scrollBreakCard(padding: 16)
    }
}

/// Floating Liquid Glass status pill indicating active protection vs standby.
public struct BlockingStatusPill: View {
    public let isBlocking: Bool
    public let label: String

    public init(isBlocking: Bool, label: String) {
        self.isBlocking = isBlocking
        self.label = label
    }

    public var body: some View {
        HStack(spacing: 7) {
            Image(systemName: isBlocking ? "shield.lefthalf.filled" : "shield")
                .font(.caption.weight(.semibold))
                .foregroundStyle(isBlocking ? ScrollBreakTheme.activeGreen : .secondary)
                .symbolEffect(.pulse, isActive: isBlocking)

            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isBlocking ? .primary : .secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .liquidGlassCapsule(
            tint: isBlocking ? ScrollBreakTheme.activeGreen : nil,
            interactive: false
        )
    }
}
