import SwiftUI

// Liquid Glass on macOS 26+ (Tahoe, Golden Gate), with a material fallback
// for macOS 13–15 so the app keeps its deployment target.

extension View {
    /// Rounded glass panel used for every card.
    @ViewBuilder
    func glassPanel(cornerRadius: CGFloat = 20, tint: Color? = nil) -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(.regular.tint(tint), in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            self
                .background(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.regularMaterial)
                )
                .background(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill((tint ?? .clear).opacity(0.12))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                )
        }
    }

    /// Small pressable glass tile (quick-action buttons).
    @ViewBuilder
    func glassTile(cornerRadius: CGFloat = 12, tint: Color? = nil) -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(.regular.tint(tint).interactive(), in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            self.background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill((tint ?? Color.primary).opacity(tint == nil ? 0.06 : 0.18))
            )
        }
    }

    /// Glass capsule (status pill, key caps).
    @ViewBuilder
    func glassCapsule(tint: Color? = nil) -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(.regular.tint(tint), in: Capsule())
        } else {
            self.background(Capsule().fill((tint ?? Color.primary).opacity(tint == nil ? 0.08 : 0.14)))
        }
    }

    /// The main call-to-action button.
    @ViewBuilder
    func primaryButtonStyle() -> some View {
        if #available(macOS 26.0, *) {
            self.buttonStyle(.glassProminent)
        } else {
            self.buttonStyle(.borderedProminent)
        }
    }

    /// Secondary buttons.
    @ViewBuilder
    func secondaryButtonStyle() -> some View {
        if #available(macOS 26.0, *) {
            self.buttonStyle(.glass)
        } else {
            self.buttonStyle(.bordered)
        }
    }

    /// Groups glass shapes so they render together and blend when close.
    @ViewBuilder
    func glassGroup(spacing: CGFloat = 12) -> some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { self }
        } else {
            self
        }
    }
}

/// Soft brand-coloured backdrop so the glass has something to refract.
struct GlassBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            VisualEffectBackground()
            LinearGradient(
                colors: [Color(red: 0.37, green: 0.92, blue: 0.60), Color(red: 0.09, green: 0.76, blue: 0.60), Color(red: 0.04, green: 0.43, blue: 0.55)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .opacity(scheme == .dark ? 0.22 : 0.16)
            RadialGradient(colors: [Color.white.opacity(scheme == .dark ? 0.06 : 0.35), .clear],
                           center: .topLeading, startRadius: 0, endRadius: 420)
        }
        .ignoresSafeArea()
    }
}
