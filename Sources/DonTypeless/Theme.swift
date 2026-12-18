import SwiftUI

// Deep-black + amber design system.
enum Theme {
    static let inkDeep = Color(red: 0.020, green: 0.020, blue: 0.024)
    static let ink = Color(red: 0.039, green: 0.039, blue: 0.047)
    static let surface = Color(red: 0.078, green: 0.078, blue: 0.090)
    static let surfaceTop = Color(red: 0.113, green: 0.113, blue: 0.129)
    static let surfaceSunken = Color(red: 0.055, green: 0.055, blue: 0.066)

    static let hairline = Color.white.opacity(0.075)
    static let hairlineStrong = Color.white.opacity(0.14)

    static let amber = Color(red: 1.0, green: 0.776, blue: 0.239)
    static let amberBright = Color(red: 1.0, green: 0.878, blue: 0.451)
    static let amberDeep = Color(red: 0.788, green: 0.545, blue: 0.055)

    static let danger = Color(red: 1.0, green: 0.451, blue: 0.353)
    static let success = Color(red: 0.400, green: 0.867, blue: 0.561)

    static let textPrimary = Color(white: 0.965)
    static let textSecondary = Color(white: 0.635)
    static let textTertiary = Color(white: 0.435)

    static let radius: CGFloat = 16
    static let radiusLarge: CGFloat = 22
    static let pageSpacing: CGFloat = 18

    static var surfaceGradient: LinearGradient {
        LinearGradient(colors: [surfaceTop, surface], startPoint: .top, endPoint: .bottom)
    }

    static var edgeHighlight: LinearGradient {
        LinearGradient(colors: [Color.white.opacity(0.16), Color.white.opacity(0.04), Color.white.opacity(0.02)],
                       startPoint: .top, endPoint: .bottom)
    }

    static var amberGradient: LinearGradient {
        LinearGradient(colors: [amberBright, amber, amberDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Technical grid mesh used behind every page, faded with a radial mask.
struct MeshCanvas: View {
    var spacing: CGFloat = 30
    var lineOpacity: Double = 0.055
    var dotOpacity: Double = 0.16

    var body: some View {
        Canvas(rendersAsynchronously: true) { context, size in
            var lines = Path()
            var x: CGFloat = 0
            while x <= size.width {
                lines.move(to: CGPoint(x: x, y: 0))
                lines.addLine(to: CGPoint(x: x, y: size.height))
                x += spacing
            }
            var y: CGFloat = 0
            while y <= size.height {
                lines.move(to: CGPoint(x: 0, y: y))
                lines.addLine(to: CGPoint(x: size.width, y: y))
                y += spacing
            }
            context.stroke(lines, with: .color(.white.opacity(lineOpacity)), lineWidth: 0.5)

            var dots = Path()
            var dy: CGFloat = 0
            while dy <= size.height {
                var dx: CGFloat = 0
                while dx <= size.width {
                    dots.addEllipse(in: CGRect(x: dx - 0.9, y: dy - 0.9, width: 1.8, height: 1.8))
                    dx += spacing
                }
                dy += spacing
            }
            context.fill(dots, with: .color(.white.opacity(dotOpacity)))
        }
        .allowsHitTesting(false)
    }
}

/// Full-window background: deep black, faded mesh, amber bloom.
struct AppBackground: View {
    var body: some View {
        ZStack {
            Theme.inkDeep
            MeshCanvas()
                .mask(
                    LinearGradient(colors: [.white, .white.opacity(0.85), .white.opacity(0.35), .white.opacity(0.12)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                )
            RadialGradient(colors: [Theme.amber.opacity(0.13), .clear],
                           center: UnitPoint(x: 0.06, y: -0.08), startRadius: 0, endRadius: 660)
            RadialGradient(colors: [Color(red: 0.35, green: 0.22, blue: 0.02).opacity(0.22), .clear],
                           center: UnitPoint(x: 1.05, y: 1.1), startRadius: 0, endRadius: 700)
        }
        .ignoresSafeArea()
    }
}

/// Raised panel with gradient fill and a lit top edge.
struct SurfaceCard<Content: View>: View {
    var radius: CGFloat = Theme.radius
    var padding: CGFloat = 18
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surfaceGradient, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Theme.edgeHighlight, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.55), radius: 18, x: 0, y: 10)
    }
}

/// Amber pill button used for the primary action.
struct AmberButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.inkDeep)
            .padding(.horizontal, 22)
            .frame(height: 42)
            .background(Theme.amberGradient, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.8))
            .shadow(color: Theme.amber.opacity(configuration.isPressed ? 0.18 : 0.35), radius: 16, y: 6)
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

/// Quiet outlined button for secondary actions on dark surfaces.
struct GhostButtonStyle: ButtonStyle {
    var destructive = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(destructive ? Theme.danger : Theme.textPrimary)
            .padding(.horizontal, 14)
            .frame(height: 32)
            .background(Color.white.opacity(configuration.isPressed ? 0.10 : 0.05),
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.hairline))
    }
}

/// Small uppercase caption used above groups of controls.
struct Eyebrow: View {
    let text: String
    var body: some View {
        Text(tr(text).uppercased())
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .tracking(1.4)
            .foregroundStyle(Theme.textTertiary)
    }
}
