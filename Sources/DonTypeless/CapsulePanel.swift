import AppKit
import SwiftUI

@MainActor
final class CapsulePanelController: NSWindowController {
    init(coordinator: DictationCoordinator) {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 48),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovableByWindowBackground = false
        let hosting = NSHostingView(rootView: CapsuleView(coordinator: coordinator) { [weak panel] size in
            panel?.resizeKeepingCenter(to: size)
        })
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = .clear
        panel.contentView = hosting
        super.init(window: panel)
    }

    required init?(coder: NSCoder) { nil }

    func show() {
        guard let panel = window else { return }
        if let screen = NSScreen.main {
            let frame = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.minY + 6))
        }
        panel.orderFrontRegardless()
    }

    func hide() { window?.orderOut(nil) }
}

private extension NSWindow {
    /// Resizes the panel to fit its SwiftUI content while keeping both the
    /// horizontal AND vertical centre fixed — the capsule only ever grows or
    /// shrinks in width (waveform ⇄ status text), never in height, and stays
    /// visually anchored to the same spot instead of drifting or looking
    /// like a new popup.
    func resizeKeepingCenter(to size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let current = frame
        let centerX = current.midX
        let centerY = current.midY
        let newOrigin = NSPoint(x: centerX - size.width / 2, y: centerY - size.height / 2)
        setFrame(NSRect(origin: newOrigin, size: size), display: true, animate: true)
    }
}

private struct CapsuleView: View {
    @ObservedObject var coordinator: DictationCoordinator
    let onSizeChange: (CGSize) -> Void
    private static let barCount = 13
    private static let capsuleHeight: CGFloat = 48
    private static let capsulePadding: CGFloat = 8

    var body: some View {
        HStack(spacing: 9) {
            if let delivery = coordinator.lastDelivery {
                deliveryContent(delivery)
            } else {
                captureContent
            }
        }
        .padding(.horizontal, 7)
        .frame(height: 38, alignment: .center)
        .fixedSize(horizontal: true, vertical: false)
        .clipped()
        // Same treatment as the primary button on Home: amber gradient, lit rim,
        // warm shadow. Solid fill — never a material, which would drag a
        // rectangular NSVisualEffectView along behind the panel.
        .background(Theme.amberGradient, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.8))
        .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
        .padding(Self.capsulePadding)
        // Height is pinned to the recording-state size always — only width
        // is left to size-to-fit — so the capsule never grows/shrinks
        // vertically between the waveform, processing, and delivered states.
        .frame(height: 38 + Self.capsulePadding * 2, alignment: .center)
        .fixedSize(horizontal: true, vertical: false)
        .background(
            GeometryReader { proxy in
                Color.clear
                    .onChange(of: proxy.size) { onSizeChange(proxy.size) }
                    .onAppear { onSizeChange(proxy.size) }
            }
        )
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: coordinator.lastDelivery)
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: coordinator.state)
    }

    @ViewBuilder private func deliveryContent(_ delivery: DeliveryOutcome) -> some View {
        Text(tr(delivery.statusMessage))
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(Theme.inkDeep)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 6)
    }

    @ViewBuilder private var captureContent: some View {
        Button(action: coordinator.cancel) {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Theme.inkDeep)
                .frame(width: 28, height: 28)
                .background(Color.black.opacity(0.14), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tr("Cancel"))

        if coordinator.state == .processing {
            ThinkingDots().frame(width: 66, height: 24)
        } else {
            HStack(spacing: 2.5) {
                ForEach(0..<Self.barCount, id: \.self) { index in
                    WaveBar(level: coordinator.audioLevel, index: index, total: Self.barCount)
                }
            }
            .frame(width: 66, height: 24)
        }

        // Temporary: exact elapsed speaking time, so a benchmark can tell
        // apart "the audio is long" from "the engine is slow" instead of only
        // seeing a final total after the fact.
        if coordinator.state == .recording {
            Text(String(format: "%.1fs", coordinator.elapsedSeconds))
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(Theme.inkDeep.opacity(0.72))
                .monospacedDigit()
        }

        if coordinator.state == .recording {
            Button(action: coordinator.confirm) {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.amberBright)
                    .frame(width: 28, height: 28)
                    .background(Theme.inkDeep, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("Finish recording"))
        } else if let phase = coordinator.processingPhase {
            Image(systemName: phase.icon)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.amberBright)
                .frame(width: 28, height: 28)
                .background(Theme.inkDeep, in: Circle())
                .transition(.opacity)
                .id(phase)
        } else {
            Color.clear.frame(width: 28, height: 28)
        }
    }
}

/// Sequential pulse — the familiar "working on it" rhythm, in ink so it stays
/// legible on the amber pill (white washes out completely).
private struct ThinkingDots: View {
    @State private var animating = false

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(Theme.inkDeep.opacity(0.85))
                    .frame(width: 7, height: 7)
                    .scaleEffect(animating ? 1.0 : 0.45)
                    .opacity(animating ? 1.0 : 0.35)
                    .animation(
                        .easeInOut(duration: 0.55).repeatForever().delay(Double(index) * 0.18),
                        value: animating
                    )
            }
        }
        .onAppear { animating = true }
    }
}

private struct WaveBar: View {
    let level: Float
    let index: Int
    let total: Int

    /// Symmetric envelope so the bars read as one waveform, tallest at the centre.
    private var height: CGFloat {
        let mid = Double(total - 1) / 2
        let distance = abs(Double(index) - mid) / mid
        let envelope = 0.30 + 0.70 * cos(distance * .pi / 2)
        let jitter = [1.0, 0.72, 0.9, 0.64][index % 4]
        return 3 + CGFloat(Double(level) * 18 * envelope * jitter)
    }

    var body: some View {
        Capsule().fill(Theme.inkDeep.opacity(0.82)).frame(width: 2.5, height: height)
            .animation(.easeOut(duration: 0.08), value: level)
    }
}
