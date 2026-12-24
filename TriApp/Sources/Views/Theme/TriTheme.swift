import SwiftUI
import TriCore

/// Centralized TriFlow visual design system: atmospheric dark surfaces, glass cards,
/// signature triathlon discipline colors, and tactile button styles across iOS & macOS.
public enum TriTheme {
    public static let canvasTop = Color(red: 0.05, green: 0.07, blue: 0.12)
    public static let canvasBottom = Color(red: 0.02, green: 0.03, blue: 0.06)
    public static let cardSurface = Color.white.opacity(0.06)
    public static let cardBorder = Color.white.opacity(0.11)

    public static let electricCyan = Color(red: 0.06, green: 0.78, blue: 0.96)
    public static let coralOrange = Color(red: 1.00, green: 0.42, blue: 0.22)
    public static let swimBlue = Color(red: 0.20, green: 0.56, blue: 1.00)
    public static let runEmerald = Color(red: 0.20, green: 0.84, blue: 0.52)
    public static let healthPink = Color(red: 1.00, green: 0.24, blue: 0.48)

    public static var brandGradient: LinearGradient {
        LinearGradient(
            colors: [electricCyan, coralOrange],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public static var heroBackground: some View {
        ZStack {
            LinearGradient(
                colors: [canvasTop, canvasBottom],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [electricCyan.opacity(0.20), .clear],
                center: .topTrailing,
                startRadius: 20,
                endRadius: 340
            )
            RadialGradient(
                colors: [coralOrange.opacity(0.14), .clear],
                center: .bottomLeading,
                startRadius: 20,
                endRadius: 360
            )
        }
        .ignoresSafeArea()
    }

    public static func color(for discipline: TrainingDiscipline) -> Color {
        switch discipline {
        case .cycling: return electricCyan
        case .lifting: return coralOrange
        case .swimming: return swimBlue
        case .running: return runEmerald
        case .physicalTherapy: return Color(red: 0.22, green: 0.74, blue: 0.97)
        case .mobility: return Color(red: 0.08, green: 0.72, blue: 0.65)
        case .pilates: return Color(red: 0.75, green: 0.52, blue: 0.99)
        case .yoga: return Color(red: 0.65, green: 0.55, blue: 0.98)
        case .coreStability: return Color(red: 0.96, green: 0.62, blue: 0.04)
        case .walking: return Color(red: 0.52, green: 0.80, blue: 0.09)
        case .hiking: return Color(red: 0.06, green: 0.73, blue: 0.51)
        }
    }

    public static func zoneColor(_ zone: PowerZone) -> Color {
        switch zone {
        case .recovery: return Color(red: 0.56, green: 0.64, blue: 0.72)
        case .endurance: return Color(red: 0.20, green: 0.55, blue: 1.00)
        case .tempo: return Color(red: 0.14, green: 0.80, blue: 0.48)
        case .threshold: return Color(red: 1.00, green: 0.78, blue: 0.16)
        case .vo2Max: return Color(red: 1.00, green: 0.46, blue: 0.16)
        case .anaerobic: return Color(red: 1.00, green: 0.24, blue: 0.38)
        }
    }
}

/// Reusable elevated dark glass card container.
public struct TriGlassCard<Content: View>: View {
    public let accent: Color?
    @ViewBuilder public let content: () -> Content

    public init(accent: Color? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.accent = accent
        self.content = content
    }

    public var body: some View {
        content()
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(TriTheme.cardSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(
                                accent.map { $0.opacity(0.45) } ?? TriTheme.cardBorder,
                                lineWidth: accent == nil ? 1 : 1.5
                            )
                    )
            )
    }
}

/// Primary gradient pill CTA button.
public struct TriPrimaryButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(TriTheme.brandGradient)
                    .opacity(configuration.isPressed ? 0.85 : 1.0)
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}
