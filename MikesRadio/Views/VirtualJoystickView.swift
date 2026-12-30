import SwiftUI
import UIKit

/// 360-degree neon analog thumbstick matching Android's VirtualJoystickView (136x136pt, 0.24 deadzone -> WASD).
struct VirtualJoystickView: View {
    var onMove: (_ dx: Float, _ dy: Float) -> Void

    @State private var knobOffset: CGSize = .zero
    @State private var isDragging: Bool = false

    private let size: CGFloat = 136
    private var outerRadius: CGFloat { size * 0.44 }
    private var knobRadius: CGFloat { outerRadius * 0.38 }
    private var maxTravel: CGFloat { outerRadius - knobRadius * 0.45 }

    var body: some View {
        ZStack {
            // Outer glass ring
            Circle()
                .fill(Color(hex: 0x0B051B, alpha: 0.45))
                .frame(width: outerRadius * 2, height: outerRadius * 2)
                .overlay(
                    Circle()
                        .stroke(
                            isDragging ? ClubTheme.accentNeon.opacity(0.9) : ClubTheme.accentViolet.opacity(0.65),
                            lineWidth: 2
                        )
                )

            // N / S / E / W directional ticks
            ForEach(0..<4, id: \.self) { idx in
                Capsule()
                    .fill(ClubTheme.accentNeon.opacity(0.45))
                    .frame(width: 3, height: 8)
                    .offset(y: -(outerRadius - 8))
                    .rotationEffect(.degrees(Double(idx) * 90))
            }

            // Neon radial knob
            Circle()
                .fill(
                    RadialGradient(
                        colors: [ClubTheme.accentNeon, ClubTheme.accentViolet],
                        center: .center,
                        startRadius: 2,
                        endRadius: knobRadius
                    )
                )
                .frame(width: knobRadius * 2, height: knobRadius * 2)
                .overlay(Circle().stroke(Color.white.opacity(0.7), lineWidth: 1.5))
                .shadow(color: ClubTheme.accentNeon.opacity(0.6), radius: 8)
                .offset(knobOffset)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    if !isDragging {
                        isDragging = true
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                    let center = CGPoint(x: size / 2, y: size / 2)
                    let rawX = value.location.x - center.x
                    let rawY = value.location.y - center.y
                    let dist = hypot(rawX, rawY)
                    let clampedDist = min(dist, maxTravel)
                    let angle = atan2(rawY, rawX)
                    let cx = cos(angle) * clampedDist
                    let cy = sin(angle) * clampedDist
                    knobOffset = CGSize(width: cx, height: cy)
                    let nx = Float(cx / maxTravel)
                    let ny = Float(cy / maxTravel)
                    onMove(nx, ny)
                }
                .onEnded { _ in
                    isDragging = false
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.7)) {
                        knobOffset = .zero
                    }
                    onMove(0, 0)
                }
        )
    }
}
