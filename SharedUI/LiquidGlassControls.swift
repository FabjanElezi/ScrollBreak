import ScrollBreakCore
import SwiftUI

/// Applies Apple's native `.glassProminent` button style on iOS 26+ / macOS 26+,
/// with a refined solid-tinted rounded fallback on earlier OS versions.
public struct LiquidGlassProminentButtonModifier: ViewModifier {
    public let tint: Color

    public func body(content: Content) -> some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            content
                .buttonStyle(.glassProminent)
                .tint(tint)
        } else {
            content
                .buttonStyle(.borderedProminent)
                .tint(tint)
        }
    }
}

/// Applies Apple's native `.glass` button style on iOS 26+ / macOS 26+,
/// falling back cleanly to `.bordered` on earlier OS versions.
public struct LiquidGlassSecondaryButtonModifier: ViewModifier {
    public var tint: Color?

    public func body(content: Content) -> some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            if let tint {
                content
                    .buttonStyle(.glass)
                    .tint(tint)
            } else {
                content
                    .buttonStyle(.glass)
            }
        } else {
            if let tint {
                content
                    .buttonStyle(.bordered)
                    .tint(tint)
            } else {
                content
                    .buttonStyle(.bordered)
            }
        }
    }
}

/// Floating Liquid Glass pill container for interactive badges and compact floating chrome.
public struct LiquidGlassCapsuleModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    public var tint: Color?
    public var interactive: Bool = false

    public func body(content: Content) -> some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            let base = tint.map { Glass.regular.tint($0.opacity(0.22)) } ?? Glass.regular
            let configured = interactive ? base.interactive() : base
            content.glassEffect(configured, in: .capsule)
        } else {
            content
                .background(
                    Capsule(style: .continuous)
                        .fill(.ultraThinMaterial)
                        .overlay(
                            Capsule(style: .continuous)
                                .fill((tint ?? ScrollBreakTheme.accent).opacity(0.12))
                        )
                )
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(ScrollBreakTheme.border(for: colorScheme), lineWidth: 0.8)
                )
        }
    }
}

public extension View {
    func liquidGlassProminentButton(tint: Color = ScrollBreakTheme.accent) -> some View {
        modifier(LiquidGlassProminentButtonModifier(tint: tint))
    }

    func liquidGlassSecondaryButton(tint: Color? = nil) -> some View {
        modifier(LiquidGlassSecondaryButtonModifier(tint: tint))
    }

    func liquidGlassCapsule(tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(LiquidGlassCapsuleModifier(tint: tint, interactive: interactive))
    }
}

/// Morphing Liquid Glass preset selector (25 / 50 / 90 min) using `GlassEffectContainer`
/// on iOS 26+ / macOS 26+ with matched capsule transitions.
public struct SessionPresetPicker: View {
    @Environment(\.colorScheme) private var colorScheme
    @Binding public var selection: SessionPreset
    @Namespace private var glassNamespace

    public init(selection: Binding<SessionPreset>) {
        self._selection = selection
    }

    public var body: some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(SessionPreset.allCases) { preset in
                        let isSelected = (selection == preset)
                        Button {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                                selection = preset
                            }
                        } label: {
                            VStack(spacing: 2) {
                                Text(preset.title)
                                    .font(.subheadline.weight(.semibold))
                                Text(preset.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(isSelected ? .primary : .secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(
                            isSelected
                            ? .regular.tint(ScrollBreakTheme.accent.opacity(0.32)).interactive()
                            : .regular.interactive(),
                            in: .rect(cornerRadius: 14)
                        )
                        .glassEffectID(preset.id, in: glassNamespace)
                    }
                }
            }
        } else {
            HStack(spacing: 8) {
                ForEach(SessionPreset.allCases) { preset in
                    let isSelected = (selection == preset)
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            selection = preset
                        }
                    } label: {
                        VStack(spacing: 2) {
                            Text(preset.title)
                                .font(.subheadline.weight(.semibold))
                            Text(preset.subtitle)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(isSelected ? ScrollBreakTheme.accent.opacity(0.22) : ScrollBreakTheme.elevatedSurface(for: colorScheme))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(isSelected ? ScrollBreakTheme.accent : Color.clear, lineWidth: 1.2)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
